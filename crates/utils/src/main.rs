//! Questions the bench scripts ask a Casper or Qdrant collection over HTTP:
//! what it looks like (`info`) and whether it is ready for a load test
//! (`wait-ready`). And the memory bandwidth of the machine (`membw`).

mod membw;
mod ready;

use anyhow::{Context, Result, bail};
use clap::{Args, Parser, Subcommand, ValueEnum};
use ready::{Check, Verdict};
use reqwest::blocking::Client;
use serde_json::Value;
use std::path::{Path, PathBuf};
use std::time::{Duration, Instant};

#[derive(Debug, Clone, Copy, PartialEq, Eq, ValueEnum)]
#[clap(rename_all = "lowercase")]
enum Backend {
    Casper,
    Qdrant,
}

#[derive(Parser, Debug)]
#[command(name = "utils", about = "Collection info and readiness checks for Casper and Qdrant, memory bandwidth.")]
struct Cli {
    #[command(subcommand)]
    command: Command,
}

#[derive(Args, Debug)]
struct Target {
    /// Engine to ask.
    #[arg(long, value_enum)]
    backend: Backend,

    /// HTTP base URL [default: localhost, port 7222 for casper, 6333 for qdrant].
    #[arg(long)]
    base_url: Option<String>,

    /// Collection name.
    #[arg(long)]
    collection: String,
}

#[derive(Subcommand, Debug)]
enum Command {
    /// Print the engine's answer to GET /collections/{name} as is.
    Info {
        #[command(flatten)]
        target: Target,

        /// Write it to this file instead of stdout.
        #[arg(long)]
        out: Option<PathBuf>,
    },
    /// Wait until the index is built: Casper index.state=ready, Qdrant
    /// status=green. Exits with an error on a failed build or a timeout.
    WaitReady {
        #[command(flatten)]
        target: Target,

        /// (Qdrant) Also wait until one segment holds all points, indexed, on
        /// two polls in a row.
        #[arg(long)]
        one_segment: bool,

        /// (Qdrant) Save the telemetry that passed --one-segment to this file.
        #[arg(long, requires = "one_segment")]
        telemetry_out: Option<PathBuf>,

        /// Give up after this many seconds.
        #[arg(long, default_value_t = 1800)]
        timeout: u64,

        /// Seconds between polls.
        #[arg(long, default_value_t = 2)]
        interval: u64,
    },
    /// Measure the memory bandwidth of every NUMA node and of all of them at once.
    Membw {
        /// Size of an array of one thread, which has up to three.
        #[arg(long, default_value_t = 128)]
        mib_per_array: usize,

        /// Passes over the arrays, the first one is not counted.
        #[arg(long, default_value_t = 21)]
        passes: usize,
    },
}

/// One collection of one engine, and the client to ask about it.
struct Api {
    client: Client,
    backend: Backend,
    base_url: String,
    collection: String,
}

impl Api {
    fn new(target: Target) -> Result<Self> {
        let default_url = match target.backend {
            Backend::Casper => "http://localhost:7222",
            Backend::Qdrant => "http://localhost:6333",
        };
        let base_url = target.base_url.as_deref().unwrap_or(default_url);
        Ok(Api {
            client: Client::builder().timeout(Duration::from_secs(30)).build()?,
            backend: target.backend,
            base_url: base_url.trim_end_matches('/').to_string(),
            collection: target.collection,
        })
    }

    fn get(&self, path: &str) -> Result<String> {
        let url = format!("{}{path}", self.base_url);
        let resp = self.client.get(&url).send().with_context(|| format!("GET {url}"))?;
        let status = resp.status();
        let body = resp.text().with_context(|| format!("GET {url}: reading the body"))?;
        if !status.is_success() {
            bail!("GET {url} returned {status}: {body}");
        }
        Ok(body)
    }

    /// Both engines serve it under the same path.
    fn info(&self) -> Result<String> {
        self.get(&format!("/collections/{}", self.collection))
    }

    /// One poll. The telemetry comes along when it was asked for.
    fn check(&self, one_segment: bool) -> Result<(Check, Option<String>)> {
        let info: Value = serde_json::from_str(&self.info()?).context("the collection info is not JSON")?;
        Ok(match self.backend {
            Backend::Casper => (ready::casper(&info), None),
            Backend::Qdrant if one_segment => {
                let body = self.get("/telemetry?details_level=4")?;
                let telemetry: Value = serde_json::from_str(&body).context("the telemetry is not JSON")?;
                (ready::qdrant_one_segment(&info, &telemetry, &self.collection), Some(body))
            }
            Backend::Qdrant => (ready::qdrant(&info), None),
        })
    }
}

fn write_file(path: &Path, body: &str) -> Result<()> {
    if let Some(dir) = path.parent() {
        std::fs::create_dir_all(dir).with_context(|| format!("creating {}", dir.display()))?;
    }
    std::fs::write(path, format!("{}\n", body.trim_end())).with_context(|| format!("writing {}", path.display()))
}

fn wait_ready(api: &Api, one_segment: bool, telemetry_out: Option<&Path>, timeout: Duration, interval: Duration) -> Result<()> {
    // One target segment is reached by merges, and between two of them the
    // collection can look finished.
    let polls_needed = if one_segment { 2 } else { 1 };
    let started = Instant::now();
    let mut polls = 0;
    let mut last = String::new();

    println!("Waiting for collection '{}' to be ready (timeout {}s)", api.collection, timeout.as_secs());
    loop {
        // A request that fails is a state like any other: the server may be busy.
        let (check, telemetry) = api.check(one_segment).unwrap_or_else(|e| {
            let state = format!("{e:#}");
            (
                Check {
                    verdict: Verdict::NotYet,
                    state,
                },
                None,
            )
        });
        let elapsed = started.elapsed().as_secs();
        if check.state != last {
            println!("[{elapsed}s] {}", check.state);
            last = check.state;
        }
        match check.verdict {
            Verdict::Failed(reason) => bail!("collection '{}': {reason}", api.collection),
            Verdict::NotYet => polls = 0,
            Verdict::Ready => polls += 1,
        }
        if polls >= polls_needed {
            if let (Some(path), Some(body)) = (telemetry_out, &telemetry) {
                write_file(path, body)?;
            }
            println!("Collection '{}' is ready after ~{elapsed}s", api.collection);
            return Ok(());
        }
        if started.elapsed() + interval > timeout {
            bail!("collection '{}' is not ready within {}s (last: {last})", api.collection, timeout.as_secs());
        }
        std::thread::sleep(interval);
    }
}

fn main() -> Result<()> {
    match Cli::parse().command {
        Command::Info { target, out } => {
            let body = Api::new(target)?.info()?;
            match out {
                Some(path) => {
                    write_file(&path, &body)?;
                    println!("Collection info: {}", path.display());
                }
                None => println!("{}", body.trim_end()),
            }
            Ok(())
        }
        Command::Membw { mib_per_array, passes } => membw::measure(mib_per_array, passes),
        Command::WaitReady {
            target,
            one_segment,
            telemetry_out,
            timeout,
            interval,
        } => {
            if one_segment && target.backend != Backend::Qdrant {
                bail!("--one-segment is only for --backend qdrant");
            }
            let api = Api::new(target)?;
            wait_ready(
                &api,
                one_segment,
                telemetry_out.as_deref(),
                Duration::from_secs(timeout),
                Duration::from_secs(interval),
            )
        }
    }
}
