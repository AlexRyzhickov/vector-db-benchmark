//! Host CPU-per-core and memory sampler.
//!
//! The first `sysinfo` CPU refresh is always ~0% (usage is a delta). Callers must wait at least
//! `interval` after [`Sampler::prime`] before the first [`Sampler::snapshot`].

use std::fs::{self, File};
use std::io::{self, BufWriter, Write};
use std::path::Path;
use std::sync::mpsc::{self, RecvTimeoutError};
use std::thread::{self, JoinHandle};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

use sysinfo::{CpuRefreshKind, MemoryRefreshKind, Pid, ProcessesToUpdate, RefreshKind, System};

#[derive(Debug)]
pub struct Error {
    message: String,
}

impl Error {
    pub fn new(message: impl Into<String>) -> Self {
        Self { message: message.into() }
    }
}

impl std::fmt::Display for Error {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(&self.message)
    }
}

impl std::error::Error for Error {}

impl From<io::Error> for Error {
    fn from(err: io::Error) -> Self {
        Self::new(err.to_string())
    }
}

#[derive(Debug, Clone)]
pub struct Sample {
    pub unix_ms: u64,
    pub elapsed_ms: u64,
    pub cpu_total: f32,
    pub cpu_per_core: Vec<f32>,
    pub mem_used_bytes: u64,
    pub mem_total_bytes: u64,
    pub mem_available_bytes: u64,
    pub swap_used_bytes: u64,
    pub swap_total_bytes: u64,
    pub server_rss_bytes: Option<u64>,
}

pub struct Sampler {
    system: System,
    server_pid: Option<Pid>,
    started: Option<Instant>,
}

impl Sampler {
    pub fn new(server_pid: Option<u32>) -> Self {
        let system = System::new_with_specifics(
            RefreshKind::nothing()
                .with_cpu(CpuRefreshKind::everything())
                .with_memory(MemoryRefreshKind::everything()),
        );
        Self {
            system,
            server_pid: server_pid.map(Pid::from_u32),
            started: None,
        }
    }

    /// First CPU sample is always ~0%. Call once, then wait `interval` before [`snapshot`].
    pub fn prime(&mut self) {
        self.refresh();
    }

    pub fn snapshot(&mut self) -> Sample {
        self.refresh();
        let started = *self.started.get_or_insert_with(Instant::now);
        let unix_ms = SystemTime::now().duration_since(UNIX_EPOCH).unwrap_or_default().as_millis() as u64;
        Sample {
            unix_ms,
            elapsed_ms: started.elapsed().as_millis() as u64,
            cpu_total: self.system.global_cpu_usage(),
            cpu_per_core: self.system.cpus().iter().map(|cpu| cpu.cpu_usage()).collect(),
            mem_used_bytes: self.system.used_memory(),
            mem_total_bytes: self.system.total_memory(),
            mem_available_bytes: self.system.available_memory(),
            swap_used_bytes: self.system.used_swap(),
            swap_total_bytes: self.system.total_swap(),
            server_rss_bytes: self.server_pid.and_then(|pid| self.system.process(pid).map(|process| process.memory())),
        }
    }

    fn refresh(&mut self) {
        self.system.refresh_cpu_all();
        self.system.refresh_memory();
        if let Some(pid) = self.server_pid {
            self.system.refresh_processes(ProcessesToUpdate::Some(&[pid]), true);
        }
    }
}

pub struct CsvWriter {
    writer: BufWriter<File>,
    n_cores: Option<usize>,
}

impl CsvWriter {
    pub fn create(path: impl AsRef<Path>) -> Result<Self, Error> {
        let path = path.as_ref();
        if let Some(parent) = path.parent() {
            if !parent.as_os_str().is_empty() {
                fs::create_dir_all(parent)?;
            }
        }
        let file = File::create(path)?;
        Ok(Self {
            writer: BufWriter::new(file),
            n_cores: None,
        })
    }

    pub fn write(&mut self, sample: &Sample) -> Result<(), Error> {
        let n_cores = sample.cpu_per_core.len();
        if self.n_cores.is_none() {
            write_header(&mut self.writer, n_cores)?;
            self.n_cores = Some(n_cores);
        }
        write_row(&mut self.writer, sample, self.n_cores.expect("n_cores set above"))?;
        self.writer.flush()?;
        Ok(())
    }
}

fn write_header(writer: &mut impl Write, n_cores: usize) -> io::Result<()> {
    write!(
        writer,
        "unix_ms,elapsed_ms,cpu_total,mem_used_bytes,mem_total_bytes,mem_available_bytes,swap_used_bytes,swap_total_bytes,server_rss_bytes"
    )?;
    for i in 0..n_cores {
        write!(writer, ",cpu_{i}")?;
    }
    writeln!(writer)
}

fn write_row(writer: &mut impl Write, sample: &Sample, n_cores: usize) -> io::Result<()> {
    write!(
        writer,
        "{},{},{:.2},{},{},{},{},{},",
        sample.unix_ms,
        sample.elapsed_ms,
        sample.cpu_total,
        sample.mem_used_bytes,
        sample.mem_total_bytes,
        sample.mem_available_bytes,
        sample.swap_used_bytes,
        sample.swap_total_bytes,
    )?;
    if let Some(rss) = sample.server_rss_bytes {
        write!(writer, "{rss}")?;
    }
    for i in 0..n_cores {
        match sample.cpu_per_core.get(i) {
            Some(usage) => write!(writer, ",{usage:.2}")?,
            None => write!(writer, ",")?,
        }
    }
    writeln!(writer)
}

/// Background sampler. Call [`Handle::stop`] when the load test finishes.
pub struct Handle {
    stop: mpsc::Sender<()>,
    join: JoinHandle<Result<(), Error>>,
}

impl Handle {
    pub fn stop(self) -> Result<(), Error> {
        let _ = self.stop.send(());
        match self.join.join() {
            Ok(result) => result,
            Err(_) => Err(Error::new("hwmon thread panicked")),
        }
    }
}

/// Opens `path` on this thread, then samples in a dedicated OS thread until [`Handle::stop`].
pub fn start_to_file(path: impl AsRef<Path>, interval: Duration, server_pid: Option<u32>) -> Result<Handle, Error> {
    if interval.is_zero() {
        return Err(Error::new("sample interval must be > 0"));
    }
    let mut writer = CsvWriter::create(path)?;
    let (stop, rx) = mpsc::channel();
    let join = thread::Builder::new()
        .name("hwmon".into())
        .spawn(move || sample_loop(&mut writer, interval, server_pid, None, &rx))
        .map_err(|err| Error::new(format!("failed to spawn hwmon thread: {err}")))?;
    Ok(Handle { stop, join })
}

/// Sample until `stop` receives a value, the sender is dropped, or `duration` elapses.
pub fn run_to_file(
    path: impl AsRef<Path>,
    interval: Duration,
    server_pid: Option<u32>,
    duration: Option<Duration>,
    stop: &mpsc::Receiver<()>,
) -> Result<(), Error> {
    if interval.is_zero() {
        return Err(Error::new("sample interval must be > 0"));
    }
    let mut writer = CsvWriter::create(path)?;
    sample_loop(&mut writer, interval, server_pid, duration, stop)
}

fn sample_loop(
    writer: &mut CsvWriter,
    interval: Duration,
    server_pid: Option<u32>,
    duration: Option<Duration>,
    stop: &mpsc::Receiver<()>,
) -> Result<(), Error> {
    let mut sampler = Sampler::new(server_pid);
    sampler.prime();
    if wait_or_stop(stop, interval)? {
        return Ok(());
    }

    let deadline = duration.map(|d| Instant::now() + d);
    loop {
        if deadline.is_some_and(|d| Instant::now() >= d) {
            break;
        }
        writer.write(&sampler.snapshot())?;
        if wait_or_stop(stop, interval)? {
            break;
        }
    }
    Ok(())
}

/// Returns `true` when the caller asked to stop.
fn wait_or_stop(stop: &mpsc::Receiver<()>, timeout: Duration) -> Result<bool, Error> {
    match stop.recv_timeout(timeout) {
        Ok(()) | Err(RecvTimeoutError::Disconnected) => Ok(true),
        Err(RecvTimeoutError::Timeout) => Ok(false),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn csv_header_and_row() {
        let mut buf = Vec::new();
        write_header(&mut buf, 2).unwrap();
        let sample = Sample {
            unix_ms: 1000,
            elapsed_ms: 0,
            cpu_total: 12.5,
            cpu_per_core: vec![10.0, 20.0],
            mem_used_bytes: 1,
            mem_total_bytes: 2,
            mem_available_bytes: 3,
            swap_used_bytes: 4,
            swap_total_bytes: 5,
            server_rss_bytes: None,
        };
        write_row(&mut buf, &sample, 2).unwrap();
        let text = String::from_utf8(buf).unwrap();
        assert_eq!(
            text,
            "unix_ms,elapsed_ms,cpu_total,mem_used_bytes,mem_total_bytes,mem_available_bytes,swap_used_bytes,swap_total_bytes,server_rss_bytes,cpu_0,cpu_1\n1000,0,12.50,1,2,3,4,5,,10.00,20.00\n"
        );
    }
}
