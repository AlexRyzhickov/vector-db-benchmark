//! Latency and errors of the searches, measured around the client call.
//!
//! Goose does not see our requests, only transactions: it keeps whole
//! milliseconds, fills its percentile table only for its own HTTP client and
//! counts failed searches in its `trans/s`.

use std::fmt;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::{Mutex, OnceLock};
use std::time::{Duration, Instant};

use hdrhistogram::Histogram;

/// Results of one user. Aligned so that two users never share a cache line.
#[repr(align(128))]
struct UserStats {
    /// Successful requests only, microseconds.
    latency: Histogram<u64>,
    failed: u64,
}

/// Counts the requests that complete within `window` after the last user has
/// started, so neither the ramp-up nor the shutdown is in the result.
pub struct Recorder {
    window: Duration,
    waiting: AtomicUsize,
    begin: OnceLock<Instant>,
    users: Vec<Mutex<UserStats>>,
}

impl Recorder {
    pub fn new(users: usize, window: Duration) -> Self {
        let new_user = || {
            let latency = Histogram::new(3).expect("3 significant digits are valid");
            Mutex::new(UserStats { latency, failed: 0 })
        };
        Self {
            window,
            waiting: AtomicUsize::new(users),
            begin: OnceLock::new(),
            users: (0..users).map(|_| new_user()).collect(),
        }
    }

    /// Must be called once by every user, before its first request.
    pub fn user_started(&self) {
        if self.waiting.fetch_sub(1, Ordering::Relaxed) == 1 {
            let _ = self.begin.set(Instant::now());
        }
    }

    pub fn record(&self, user: usize, sent: Instant, received: Instant, ok: bool) {
        let Some(begin) = self.begin.get() else { return };
        if received < *begin || received > *begin + self.window {
            return;
        }
        // One lock per user, so it is never contended.
        let mut stats = self.users[user].lock().expect("no panics under the lock");
        if ok {
            let us = (received - sent).as_micros() as u64;
            stats.latency.record(us.max(1)).expect("the histogram grows on demand");
        } else {
            stats.failed += 1;
        }
    }

    /// `None` when not all the users have started: nothing was measured.
    pub fn summary(&self) -> Option<Summary> {
        let measured = self.begin.get()?.elapsed().min(self.window);
        let mut latency = Histogram::new(3).expect("3 significant digits are valid");
        let mut failed = 0;
        for user in &self.users {
            let user = user.lock().expect("no panics under the lock");
            latency.add(&user.latency).expect("the histogram grows on demand");
            failed += user.failed;
        }
        Some(Summary { measured, latency, failed })
    }
}

pub struct Summary {
    measured: Duration,
    latency: Histogram<u64>,
    failed: u64,
}

impl fmt::Display for Summary {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        let ok = self.latency.len();
        let total = ok + self.failed;
        let failed_percent = if total == 0 { 0.0 } else { 100.0 * self.failed as f64 / total as f64 };
        let seconds = self.measured.as_secs_f64();
        writeln!(
            f,
            "Requests: ok={ok} failed={} ({failed_percent:.2}%) seconds={seconds:.1} RPS={:.2}",
            self.failed,
            ok as f64 / seconds
        )?;
        if ok == 0 {
            return write!(f, "Latency (us): no successful requests");
        }
        let p = |q| self.latency.value_at_quantile(q);
        write!(
            f,
            "Latency (us): mean={:.0} p50={} p95={} p99={} p99.9={} max={}",
            self.latency.mean(),
            p(0.5),
            p(0.95),
            p(0.99),
            p(0.999),
            self.latency.max()
        )
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const MS: Duration = Duration::from_millis(1);

    #[test]
    fn nothing_is_measured_until_all_users_have_started() {
        let recorder = Recorder::new(2, Duration::from_secs(90));
        recorder.user_started();
        let now = Instant::now();
        recorder.record(0, now, now + MS, true);
        assert!(recorder.summary().is_none());

        recorder.user_started();
        assert_eq!(recorder.summary().unwrap().latency.len(), 0);
    }

    #[test]
    fn only_requests_completed_in_the_window_count() {
        let recorder = Recorder::new(1, Duration::from_secs(10));
        recorder.user_started();
        let begin = *recorder.begin.get().unwrap();
        recorder.record(0, begin - 2 * MS, begin - MS, true);
        recorder.record(0, begin - MS, begin + MS, true);
        recorder.record(0, begin + 9999 * MS, begin + 10001 * MS, true);
        let summary = recorder.summary().unwrap();
        assert_eq!((summary.latency.len(), summary.latency.max()), (1, 2000));
    }

    #[test]
    fn failures_are_not_in_rps_and_latency() {
        let recorder = Recorder::new(2, Duration::from_secs(3600));
        recorder.user_started();
        recorder.user_started();
        let begin = *recorder.begin.get().unwrap();
        for i in 1..=100 {
            recorder.record(i % 2, begin, begin + i as u32 * MS, true);
        }
        for _ in 0..300 {
            recorder.record(0, begin, begin + 10_000 * MS, false);
        }
        let mut summary = recorder.summary().unwrap();
        summary.measured = Duration::from_secs(10);
        let text = summary.to_string();
        assert!(text.starts_with("Requests: ok=100 failed=300 (75.00%) seconds=10.0 RPS=10.00\n"), "{text}");
        let p99 = summary.latency.value_at_quantile(0.99);
        assert!((98_900..=99_100).contains(&p99), "{p99}");
        assert!(summary.latency.max() < 101_000);
    }
}
