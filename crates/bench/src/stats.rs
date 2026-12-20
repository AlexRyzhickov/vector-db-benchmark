//! What the engine says about itself during the load: one URL asked again and
//! again, every answer kept as it is, a JSON line per request.

use std::fs::File;
use std::io::{BufWriter, Write};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

use serde_json::{Value, json};
use tokio::sync::oneshot;
use tokio::task::JoinHandle;
use tokio::time::MissedTickBehavior;

const TIMEOUT: Duration = Duration::from_secs(30);

pub struct StatsSampler {
    stop: oneshot::Sender<()>,
    task: JoinHandle<std::io::Result<u64>>,
}

impl StatsSampler {
    pub fn start(url: String, path: &str, interval: Duration) -> Result<StatsSampler, String> {
        let client = reqwest::Client::builder().timeout(TIMEOUT).build().map_err(|e| e.to_string())?;
        let file = File::create(path).map_err(|e| format!("{path}: {e}"))?;
        eprintln!("Engine stats: {url} every {}s to {path}", interval.as_secs());
        let (stop, stopped) = oneshot::channel();
        let task = tokio::spawn(sample_until(client, url, BufWriter::new(file), interval, stopped));
        Ok(StatsSampler { stop, task })
    }

    /// Takes the last sample and returns how many there are.
    pub async fn finish(self) -> Result<u64, String> {
        let _ = self.stop.send(());
        self.task.await.map_err(|e| e.to_string())?.map_err(|e| e.to_string())
    }
}

/// The first sample is taken right away, the last one at the stop. One request at
/// a time: a server that answers slowly is asked less often, not more.
async fn sample_until(
    client: reqwest::Client,
    url: String,
    mut out: BufWriter<File>,
    interval: Duration,
    mut stopped: oneshot::Receiver<()>,
) -> std::io::Result<u64> {
    let mut timer = tokio::time::interval(interval);
    timer.set_missed_tick_behavior(MissedTickBehavior::Delay);
    let mut samples = 0;
    loop {
        let last = tokio::select! {
            _ = &mut stopped => true,
            _ = timer.tick() => false,
        };
        let unix_ms = SystemTime::now().duration_since(UNIX_EPOCH).unwrap_or_default().as_millis() as u64;
        let asked = Instant::now();
        let answer = ask(&client, &url).await;
        let line = line(unix_ms, asked.elapsed(), answer);
        // Flushed, so that an interrupted run keeps what it has.
        writeln!(out, "{line}")?;
        out.flush()?;
        samples += 1;
        if last {
            return Ok(samples);
        }
    }
}

async fn ask(client: &reqwest::Client, url: &str) -> Result<Value, String> {
    let response = client.get(url).send().await.map_err(|e| e.to_string())?;
    let status = response.status();
    let body = response.text().await.map_err(|e| e.to_string())?;
    if !status.is_success() {
        return Err(format!("{status}: {body}"));
    }
    serde_json::from_str(&body).map_err(|e| format!("not JSON: {e}"))
}

/// `unix_ms` is the clock of the hardware trace, so the two can be put together.
fn line(unix_ms: u64, took: Duration, answer: Result<Value, String>) -> Value {
    let took_ms = took.as_micros() as f64 / 1000.0;
    match answer {
        Ok(answer) => json!({"unix_ms": unix_ms, "took_ms": took_ms, "answer": answer}),
        Err(error) => json!({"unix_ms": unix_ms, "took_ms": took_ms, "error": error}),
    }
}
