//! Background writes during the load: requests of new vectors, `batch` in each, at a
//! constant rate, and a check that the collection has grown by exactly what was written.

use std::time::{Duration, Instant};

use hdrhistogram::Histogram;
use qdrant_client::qdrant::{CountPointsBuilder, PointStruct, UpsertPointsBuilder};
use rand::rngs::StdRng;
use rand::{Rng, SeedableRng};
use tokio::sync::oneshot;
use tokio::task::{JoinHandle, JoinSet};

use crate::{casper_client, qdrant_client, run_config, vector_pool};
use casper_client::{BatchUpdateRequest, UpsertOperation};

/// How long the index is given to take in what is already acknowledged.
const CATCH_UP_TIMEOUT: Duration = Duration::from_secs(120);
const CATCH_UP_POLL: Duration = Duration::from_millis(200);
/// Length of the noise relative to the vector it is added to.
const NOISE: f64 = 0.2;
const ERRORS_PRINTED: u64 = 5;

/// How many vectors the collection holds, and how many of them a search can find.
#[derive(Clone, Copy, Debug, PartialEq)]
struct Count {
    stored: u64,
    visible: u64,
}

/// Casper tells the two apart: `size` is what is durably written, `applied_size`
/// what has reached the index. Qdrant has the exact count of the points it has
/// applied, and nothing about the ones still queued.
async fn count() -> Result<Count, String> {
    let cfg = run_config();
    if cfg.backend == "casper" {
        let info = casper_client().get_collection(&cfg.casper_collection).await.map_err(|e| e.to_string())?;
        return Ok(Count {
            stored: info.size.into(),
            visible: info.applied_size.into(),
        });
    }
    let request = CountPointsBuilder::new(&cfg.qdrant_collection).exact(true);
    let response = qdrant_client().count(request).await.map_err(|e| e.to_string())?;
    let count = response.result.ok_or("no result in the answer to count")?.count;
    Ok(Count { stored: count, visible: count })
}

/// Both engines answer once the write is accepted into the WAL, before it is in
/// the index: this is all Casper does, and `wait(false)` of Qdrant.
/// One request, the vectors of `ids`.
async fn write(ids: std::ops::Range<u64>) -> Result<(), String> {
    let cfg = run_config();
    let pool = vector_pool();
    if cfg.backend == "casper" {
        let request = BatchUpdateRequest {
            upserts: ids.map(|id| UpsertOperation { id, vector: new_vector(pool, id) }).collect(),
            delete: Vec::new(),
        };
        return casper_client().batch_update(&cfg.casper_collection, request).await.map_err(|e| e.to_string());
    }
    let points: Vec<PointStruct> =
        ids.map(|id| PointStruct::new(id, new_vector(pool, id), qdrant_client::Payload::default())).collect();
    let request = UpsertPointsBuilder::new(&cfg.qdrant_collection, points).wait(false);
    qdrant_client().upsert_points(request).await.map(|_| ()).map_err(|e| e.to_string())
}

/// A vector near one of the pool and of the same length: distributed as the data
/// is, and not a copy of anything in the index. The same id gives the same vector.
fn new_vector(pool: &[Vec<f64>], id: u64) -> Vec<f32> {
    let mut rng = StdRng::seed_from_u64(id);
    let base = &pool[rng.gen_range(0..pool.len())];
    let length = |v: &[f64]| v.iter().map(|x| x * x).sum::<f64>().sqrt();
    let base_length = length(base);
    // A uniform value of [-a, a] has the variance a^2 / 3.
    let a = NOISE * base_length * (3.0 / base.len() as f64).sqrt();
    let noisy: Vec<f64> = base.iter().map(|x| x + a * rng.gen_range(-1.0..=1.0)).collect();
    let scale = match length(&noisy) {
        0.0 => 1.0,
        noisy_length => base_length / noisy_length,
    };
    noisy.iter().map(|x| (x * scale) as f32).collect()
}

struct Written {
    /// Successful requests only, microseconds from the moment each was due.
    latency: Histogram<u64>,
    /// Requests.
    failed: u64,
    /// Vectors in each request.
    batch: u64,
    elapsed: Duration,
}

pub struct Writer {
    before: Count,
    stop: oneshot::Sender<()>,
    task: JoinHandle<Written>,
}

impl Writer {
    /// Counts the vectors and starts sending `rps` requests a second of `batch`
    /// vectors each, with ids from `first_id`.
    pub async fn start(rps: u64, batch: u64, first_id: u64) -> Result<Writer, String> {
        let before = count().await?;
        eprintln!(
            "Writes: {rps} requests per second, {batch} vectors in each, ids from {first_id}; vectors in the collection: {}",
            before.stored
        );
        let (stop, stopped) = oneshot::channel();
        let task = tokio::spawn(write_until(rps, batch, first_id, stopped));
        Ok(Writer { before, stop, task })
    }

    /// Stops writing, waits for the answers and for the index, and reports. The
    /// server may be too busy to answer right away, so a failed count is repeated.
    pub async fn finish(self) -> String {
        let _ = self.stop.send(());
        let written = self.task.await.expect("the writer does not panic");
        let expected = self.before.stored + written.latency.len() * written.batch;

        let loaded = Instant::now();
        let mut lag = None;
        loop {
            let after = count().await;
            let mut caught_up = false;
            if let Ok(after) = &after {
                let behind = expected.max(after.stored).saturating_sub(after.visible);
                lag.get_or_insert(behind);
                caught_up = behind == 0;
            }
            if caught_up || loaded.elapsed() >= CATCH_UP_TIMEOUT {
                return report(&written, self.before, after, lag.unwrap_or(0), caught_up, loaded.elapsed());
            }
            tokio::time::sleep(CATCH_UP_POLL).await;
        }
    }
}

/// The rate does not depend on how fast the server answers: every write is sent
/// when it is due, whether or not the earlier ones have been answered.
async fn write_until(rps: u64, batch: u64, first_id: u64, mut stopped: oneshot::Receiver<()>) -> Written {
    let started = Instant::now();
    let mut timer = tokio::time::interval(Duration::from_secs(1) / rps as u32);
    let mut requests = JoinSet::new();
    let mut id = first_id;
    loop {
        tokio::select! {
            _ = &mut stopped => break,
            due = timer.tick() => {
                let ids = id..id + batch;
                requests.spawn(async move {
                    let result = write(ids).await;
                    (due.elapsed(), result)
                });
                id += batch;
            }
        }
    }
    let elapsed = started.elapsed();

    let mut latency = Histogram::new(3).expect("3 significant digits are valid");
    let mut failed = 0;
    while let Some(done) = requests.join_next().await {
        match done.expect("a write does not panic") {
            (took, Ok(())) => latency.record((took.as_micros() as u64).max(1)).expect("the histogram grows on demand"),
            (_, Err(e)) => {
                failed += 1;
                if failed <= ERRORS_PRINTED {
                    eprintln!("write failed: {e}");
                }
            }
        }
    }
    Written { latency, failed, batch, elapsed }
}

fn report(written: &Written, before: Count, after: Result<Count, String>, lag: u64, caught_up: bool, waited: Duration) -> String {
    let ok = written.latency.len();
    let total = ok + written.failed;
    let failed_percent = if total == 0 { 0.0 } else { 100.0 * written.failed as f64 / total as f64 };
    let seconds = written.elapsed.as_secs_f64();
    let mut lines = vec![format!(
        "Writes: ok={ok} failed={} ({failed_percent:.2}%) seconds={seconds:.1} RPS={:.2} batch={} vectors={} vectors/s={:.2}",
        written.failed,
        ok as f64 / seconds,
        written.batch,
        ok * written.batch,
        (ok * written.batch) as f64 / seconds
    )];
    if ok > 0 {
        let p = |q| written.latency.value_at_quantile(q);
        lines.push(format!(
            "Write latency (us): mean={:.0} p50={} p95={} p99={} p99.9={} max={}",
            written.latency.mean(),
            p(0.5),
            p(0.95),
            p(0.99),
            p(0.999),
            written.latency.max()
        ));
    }

    let after = match after {
        Ok(after) => after,
        Err(e) => {
            let written = ok * written.batch;
            lines.push(format!("Vectors: before={} after=unknown written={written} NOT CHECKED: {e}", before.stored));
            return lines.join("\n");
        }
    };
    let added = after.stored as i64 - before.stored as i64;
    // A request that failed on our side, by a timeout, may still have been applied.
    let (ok, total) = (ok * written.batch, total * written.batch);
    let matches = added >= ok as i64 && added <= total as i64;
    lines.push(format!(
        "Vectors: before={} after={} added={added} written={ok} {}",
        before.stored,
        after.stored,
        if matches { "OK" } else { "MISMATCH" }
    ));
    lines.push(format!(
        "Index lag: {lag} vectors at the end of the load, {}caught up in {:.1}s",
        if caught_up { "" } else { "NOT " },
        waited.as_secs_f64()
    ));
    lines.join("\n")
}

#[cfg(test)]
mod tests {
    use super::*;

    fn written(ok: u64, failed: u64, batch: u64) -> Written {
        let mut latency = Histogram::new(3).unwrap();
        (0..ok).for_each(|_| latency.record(1000).unwrap());
        Written {
            latency,
            failed,
            batch,
            elapsed: Duration::from_secs(10),
        }
    }

    fn vectors_line(ok: u64, failed: u64, after: u64) -> String {
        vectors_line_of(ok, failed, 1, after)
    }

    fn vectors_line_of(ok: u64, failed: u64, batch: u64, after: u64) -> String {
        let count = |n| Count { stored: n, visible: n };
        let text = report(&written(ok, failed, batch), count(100), Ok(count(after)), 0, true, Duration::ZERO);
        text.lines().find(|l| l.starts_with("Vectors:")).unwrap().to_string()
    }

    #[test]
    fn the_collection_must_grow_by_what_was_written() {
        assert_eq!(vectors_line(50, 0, 150), "Vectors: before=100 after=150 added=50 written=50 OK");
        assert!(vectors_line(50, 0, 149).ends_with("MISMATCH"));
        assert!(vectors_line(50, 0, 151).ends_with("MISMATCH"));
        assert!(vectors_line(50, 2, 152).ends_with("OK"), "a failed write may have been applied");
        assert!(vectors_line(50, 2, 153).ends_with("MISMATCH"));
        assert!(vectors_line(0, 0, 90).ends_with("MISMATCH"));
    }

    #[test]
    fn a_request_writes_a_batch() {
        assert_eq!(vectors_line_of(50, 0, 10, 600), "Vectors: before=100 after=600 added=500 written=500 OK");
        assert!(vectors_line_of(50, 0, 10, 599).ends_with("MISMATCH"));
        assert!(vectors_line_of(50, 2, 10, 620).ends_with("OK"), "a failed request may have been applied");
        assert!(vectors_line_of(50, 2, 10, 621).ends_with("MISMATCH"));
    }

    #[test]
    fn a_new_vector_is_near_the_data_and_not_a_copy() {
        let pool: Vec<Vec<f64>> = vec![(0..96).map(|_| 1.0 / 96f64.sqrt()).collect()];
        let v = new_vector(&pool, 7);
        assert_eq!(v, new_vector(&pool, 7));
        assert_ne!(v, new_vector(&pool, 8));
        let cos: f64 = v.iter().zip(&pool[0]).map(|(a, b)| *a as f64 * b).sum();
        let length: f64 = v.iter().map(|x| (*x as f64).powi(2)).sum::<f64>().sqrt();
        assert!((length - 1.0).abs() < 1e-5);
        assert!((0.9..0.99).contains(&cos), "{cos}");
    }
}
