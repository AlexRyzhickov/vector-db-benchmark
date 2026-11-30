use std::path::PathBuf;
use std::sync::mpsc;
use std::time::Duration;

use clap::Parser;
use bench::Error;

#[derive(Parser, Debug)]
#[command(name = "hwmon", about = "Sample per-core CPU and memory into a CSV file.")]
struct Args {
    /// Destination CSV path.
    #[arg(long)]
    output: PathBuf,

    /// Sampling interval in milliseconds.
    #[arg(long, default_value_t = 1000)]
    interval_ms: u64,

    /// Optional PID whose RSS is recorded in `server_rss_bytes`.
    #[arg(long)]
    pid: Option<u32>,

    /// Stop after this many seconds. Without it, run until SIGINT/SIGTERM.
    #[arg(long)]
    duration_seconds: Option<u64>,
}

fn main() -> Result<(), Error> {
    let args = Args::parse();
    if args.interval_ms == 0 {
        return Err(Error::new("interval-ms must be > 0"));
    }

    let (tx, rx) = mpsc::channel();
    let tx_ctrlc = tx.clone();
    ctrlc::set_handler(move || {
        let _ = tx_ctrlc.send(());
    })
    .map_err(|err| Error::new(format!("failed to install signal handler: {err}")))?;

    let interval = Duration::from_millis(args.interval_ms);
    let duration = args.duration_seconds.map(Duration::from_secs);
    eprintln!(
        "hwmon writing {} every {}ms{}",
        args.output.display(),
        args.interval_ms,
        match (args.pid, args.duration_seconds) {
            (Some(pid), Some(secs)) => format!(" (pid={pid}, duration={secs}s)"),
            (Some(pid), None) => format!(" (pid={pid})"),
            (None, Some(secs)) => format!(" (duration={secs}s)"),
            (None, None) => String::new(),
        }
    );
    bench::run_to_file(&args.output, interval, args.pid, duration, &rx)?;
    let _ = tx;
    eprintln!("hwmon stopped");
    Ok(())
}
