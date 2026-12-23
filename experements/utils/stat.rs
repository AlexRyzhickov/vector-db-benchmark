//! Statistics for one bench directory.
//!
//! Reads `k=<k>/bench.log` (Goose final transaction metrics) and the paired
//! `k=<k>/hw.csv` (host CPU, per-thread CPU, server RSS, one row per second)
//! of one `users-<n>`; its quantization is in `run.env` above it. Older results,
//! `users-<n>/<quant>/k=<k>.log` and `k=<k>.hw.csv`, are read as well, both
//! quantizations at once.
//! Every CSV row is included. Thread min / p50 / p90 / max are taken over the
//! per-thread means. p50 and p90 are inclusive linear quantiles (Hyndman-Fan
//! type 7, the same definition as `numpy.percentile`).
//!
//! CPU mean / max come from machine-wide `cpu_total`, and the thread stats
//! cover every `cpu_N`. Pass `--server-node` to count those stats only on the
//! server NUMA node: `SERVER_NUMA_NODE` in `run.env` of the scenario, or the
//! one named in the directory of older results (`server1` in
//! `users-128-server1-load0` is cpus 32–63 and 96–127). The load-generator
//! node is left out. Node 0 is 0–31 and 64–95.
//!
//! ```text
//! rustc --edition 2021 experements/utils/stats.rs -o /tmp/stats
//! /tmp/stats [--server-node] [results_dir] [summary.md]
//! ```
//!
//! `summary.md` is optional. When it is passed, the two tables in it are
//! checked against these numbers at the precision they display.

use std::env;
use std::fs;
use std::path::{Path, PathBuf};
use std::process::ExitCode;

const GIB: f64 = 1024.0 * 1024.0 * 1024.0;
const DEFAULT_RESULTS: &str =
    "experements/20261205T162701Z/results/deep-image-96-angular.hdf5/casper@0.2.0/users-32";

#[derive(Clone, Debug)]
struct Goose {
    requests: u64,
    fails: u64,
    rps: f64,
    avg_ms: f64,
    median_ms: f64,
    max_ms: f64,
    users: u64,
    final_seconds: u64,
    first_utc: String,
    last_utc: String,
}

#[derive(Clone, Debug)]
struct Hw {
    samples: usize,
    threads: usize,
    /// Mean CPU of the in-scope threads. Machine-wide `cpu_total` when the server is not pinned; the server NUMA node when it is.
    cpu_mean: f64,
    /// Max over samples of that same in-scope mean.
    cpu_max: f64,
    rss_gib: f64,
    thread_min: f64,
    thread_p50: f64,
    thread_p90: f64,
    thread_max: f64,
    /// Mean of the thread means on NUMA node 0 (cpus 0–31 and 64–95). `None` when the server is pinned to the other node, or the CSV is not 128 threads.
    socket0: Option<f64>,
    /// Mean of the thread means on NUMA node 1 (cpus 32–63 and 96–127). `None` when the server is pinned to the other node, or the CSV is not 128 threads.
    socket1: Option<f64>,
    /// Median of physical-core means. Core `i` is threads `i` and `i + n/2`.
    core_p50: Option<f64>,
    threads_in_15_35: usize,
    first_unix_ms: u64,
    last_unix_ms: u64,
}

#[derive(Clone, Debug)]
struct Run {
    quant: String,
    k: u64,
    goose: Goose,
    hw: Hw,
}

#[derive(Clone, Debug)]
struct Published {
    quant: String,
    k: u64,
    rps: f64,
    requests: u64,
    avg_ms: f64,
    avg_dp: i32,
    median_ms: f64,
    max_ms: f64,
    cpu_mean: f64,
    cpu_max: f64,
    rss_gib: f64,
    thread_min: f64,
    thread_p50: f64,
    thread_p90: f64,
    thread_max: f64,
}

fn main() -> ExitCode {
    let mut server_node_scope = false;
    let mut positionals = Vec::new();
    for arg in env::args().skip(1) {
        match arg.as_str() {
            "--server-node" => server_node_scope = true,
            other if other.starts_with('-') => {
                eprintln!("error: unknown flag {other}");
                return ExitCode::from(2);
            }
            _ => positionals.push(arg),
        }
    }
    let results = positionals.first().cloned().unwrap_or_else(|| DEFAULT_RESULTS.to_string());
    let summary = positionals.get(1).cloned();
    match compute(&results, summary.as_deref(), server_node_scope) {
        Ok(true) => ExitCode::SUCCESS,
        Ok(false) => ExitCode::from(1),
        Err(err) => {
            eprintln!("error: {err}");
            ExitCode::from(2)
        }
    }
}

/// Returns `Ok(true)` when there is nothing to flag.
fn compute(results: &str, summary: Option<&str>, server_node_scope: bool) -> Result<bool, String> {
    let root = Path::new(results);
    let server_node = if server_node_scope {
        Some(server_node(root)?.ok_or_else(|| {
            format!("--server-node set, but {} has no server NUMA node (SERVER_NUMA_NODE in run.env, or serverN in the name)", root.display())
        })?)
    } else {
        None
    };
    let runs = load_runs(root, server_node)?;
    if runs.is_empty() {
        return Err(format!("no k=<k>/hw.csv or k=<k>.hw.csv under {results}"));
    }

    let scope_threads = runs[0].hw.threads;
    println!("results: {results}");
    match server_node {
        Some(node) => println!("cpu scope: NUMA node {node}, {scope_threads} threads"),
        None => println!("cpu scope: all {scope_threads} threads"),
    }
    println!();
    print_table(&runs);
    print_ratios(&runs);
    print_host(&runs);

    let Some(summary) = summary else {
        return Ok(true);
    };
    let md = fs::read_to_string(summary).map_err(|err| format!("{summary}: {err}"))?;
    let published = parse_summary_md(&md)?;
    println!();
    println!("summary: {summary}");
    let mismatches = diff(&runs, &published);
    if mismatches.is_empty() {
        println!("summary matches at the displayed precision");
        Ok(true)
    } else {
        println!("{} mismatch(es):", mismatches.len());
        for item in &mismatches {
            println!("  {item}");
        }
        Ok(false)
    }
}

fn load_runs(root: &Path, server_node: Option<u32>) -> Result<Vec<Run>, String> {
    let mut found = Vec::new();
    for (quant, quant_path) in quant_dirs(root)? {
        let files = fs::read_dir(&quant_path).map_err(|err| format!("{}: {err}", quant_path.display()))?;
        for file in files {
            let file = file.map_err(|err| err.to_string())?;
            let path = file.path();
            let Some(name) = path.file_name().and_then(|n| n.to_str()) else {
                continue;
            };
            let (k, csv_path, log_path) = if let Some(k) = parse_k_dir(name) {
                (k, path.join("hw.csv"), path.join("bench.log"))
            } else if let Some(k) = parse_k_csv(name) {
                (k, path.clone(), quant_path.join(format!("k={k}.log")))
            } else {
                continue;
            };
            // No trace with HWMON=false.
            if !csv_path.is_file() {
                continue;
            }
            found.push((quant.clone(), k, csv_path, log_path));
        }
    }
    found.sort_by(|a, b| (&a.0, a.1).cmp(&(&b.0, b.1)));

    let mut runs = Vec::with_capacity(found.len());
    for (quant, k, csv_path, log_path) in found {
        let csv = fs::read_to_string(&csv_path).map_err(|err| format!("{}: {err}", csv_path.display()))?;
        let log = fs::read_to_string(&log_path).map_err(|err| format!("{}: {err}", log_path.display()))?;
        runs.push(Run {
            quant,
            k,
            goose: parse_goose(&log)?,
            hw: parse_hw(&csv, server_node)?,
        });
    }
    Ok(runs)
}

/// The directories with the `k` of each quantization: `users-<n>` itself, or
/// every `users-<n>/<quant>` in older results.
fn quant_dirs(root: &Path) -> Result<Vec<(String, PathBuf)>, String> {
    if let Some((scenario, env)) = scenario_of(root)? {
        let quant = env_value(&env, "QUANTIZATION")
            .ok_or_else(|| format!("no QUANTIZATION in {}", scenario.join("run.env").display()))?;
        return Ok(vec![(quant.to_string(), root.to_path_buf())]);
    }
    let mut dirs = Vec::new();
    for entry in fs::read_dir(root).map_err(|err| format!("{}: {err}", root.display()))? {
        let entry = entry.map_err(|err| err.to_string())?;
        if entry.path().is_dir() {
            dirs.push((entry.file_name().to_string_lossy().into_owned(), entry.path()));
        }
    }
    Ok(dirs)
}

/// The directory of the run, above `users-<n>`, and its `run.env`. `None` for older
/// results, where `run.env` is not above `users-<n>`.
fn scenario_of(root: &Path) -> Result<Option<(PathBuf, String)>, String> {
    let root = root.canonicalize().map_err(|err| format!("{}: {err}", root.display()))?;
    let Some(scenario) = root.parent() else {
        return Ok(None);
    };
    let path = scenario.join("run.env");
    if !path.is_file() {
        return Ok(None);
    }
    let env = fs::read_to_string(&path).map_err(|err| format!("{}: {err}", path.display()))?;
    Ok(Some((scenario.to_path_buf(), env)))
}

/// `<name>=<value>` of a `run.env`. `None` when it is empty too.
fn env_value<'a>(env: &'a str, name: &str) -> Option<&'a str> {
    env.lines()
        .find_map(|line| line.strip_prefix(name)?.strip_prefix('='))
        .filter(|value| !value.is_empty())
}

/// The NUMA node the server is pinned to. `None` when it is not pinned.
fn server_node(root: &Path) -> Result<Option<u32>, String> {
    let Some((scenario, env)) = scenario_of(root)? else {
        return server_node_from_path(root);
    };
    env_value(&env, "SERVER_NUMA_NODE")
        .map(|node| node.parse().map_err(|err| format!("SERVER_NUMA_NODE in {}: {err}", scenario.join("run.env").display())))
        .transpose()
}

/// `k=<k>`, the directory of one k.
fn parse_k_dir(name: &str) -> Option<u64> {
    name.strip_prefix("k=")?.parse().ok()
}

/// `k=<k>.hw.csv`, from before every k had a directory.
fn parse_k_csv(name: &str) -> Option<u64> {
    name.strip_prefix("k=")?.strip_suffix(".hw.csv")?.parse().ok()
}

fn print_table(runs: &[Run]) {
    println!(
        "{:<6} {:>7} {:>10} {:>12} {:>7} {:>6} {:>5} {:>7} {:>7} {:>7} {:>7} {:>7} {:>7} {:>7} {:>4}",
        "quant", "k", "rps", "requests", "avg_ms", "median", "max", "cpu_avg", "cpu_max", "rss_GiB", "thr_min", "thr_p50", "thr_p90", "thr_max", "n"
    );
    for run in runs {
        let hw = &run.hw;
        println!(
            "{:<6} {:>7} {:>10.2} {:>12} {:>7.2} {:>6.0} {:>5.0} {:>7.2} {:>7.2} {:>7.3} {:>7.2} {:>7.2} {:>7.2} {:>7.2} {:>4}",
            run.quant,
            run.k,
            run.goose.rps,
            run.goose.requests,
            run.goose.avg_ms,
            run.goose.median_ms,
            run.goose.max_ms,
            hw.cpu_mean,
            hw.cpu_max,
            hw.rss_gib,
            hw.thread_min,
            hw.thread_p50,
            hw.thread_p90,
            hw.thread_max,
            hw.samples
        );
    }
}

fn print_ratios(runs: &[Run]) {
    let mut quants: Vec<&str> = Vec::new();
    for run in runs {
        if !quants.iter().any(|q| *q == run.quant) {
            quants.push(&run.quant);
        }
    }
    if quants.len() != 2 {
        return;
    }
    println!();
    println!("{} / {} RPS:", quants[1], quants[0]);
    for base in runs.iter().filter(|run| run.quant == quants[0]) {
        let Some(other) = runs.iter().find(|run| run.quant == quants[1] && run.k == base.k) else {
            continue;
        };
        let ratio = other.goose.rps / base.goose.rps;
        println!("  k={:<7} {ratio:.4}  ({:.2}×)", base.k, ratio);
    }
}

fn print_host(runs: &[Run]) {
    println!();
    println!(
        "{:<6} {:>7} {:>8} {:>8} {:>8} {:>8} {:>10}  {}",
        "quant", "k", "socket0", "socket1", "delta", "core_p50", "in_15_35", "utc"
    );
    for run in runs {
        let hw = &run.hw;
        let pct = |value: Option<f64>| value.map(|v| format!("{v:7.2}%")).unwrap_or_else(|| "—".into());
        let delta = match (hw.socket0, hw.socket1) {
            (Some(a), Some(b)) => format!("{:7.2}", (a - b).abs()),
            _ => "—".into(),
        };
        let (s0, s1) = (pct(hw.socket0), pct(hw.socket1));
        let core = hw.core_p50.map(|v| format!("{v:7.2}%")).unwrap_or_else(|| "—".into());
        let (h0, m0) = unix_ms_utc_plus(hw.first_unix_ms, 5);
        let (h1, m1) = unix_ms_utc_plus(hw.last_unix_ms, 5);
        println!(
            "{:<6} {:>7} {:>8} {:>8} {:>8} {:>8} {:>5}/{:<4}  {:02}:{:02}–{:02}:{:02} UTC+5  goose {}–{} UTC  users {}  fails {}  maintain {}s",
            run.quant,
            run.k,
            s0,
            s1,
            delta,
            core,
            hw.threads_in_15_35,
            hw.threads,
            h0,
            m0,
            h1,
            m1,
            run.goose.first_utc,
            run.goose.last_utc,
            run.goose.users,
            run.goose.fails,
            run.goose.final_seconds
        );
    }
    if let (Some(first), Some(last)) = (
        runs.iter().map(|run| run.hw.first_unix_ms).min(),
        runs.iter().map(|run| run.hw.last_unix_ms).max(),
    ) {
        let (h0, m0) = unix_ms_utc_plus(first, 5);
        let (h1, m1) = unix_ms_utc_plus(last, 5);
        println!("csv span UTC+5: {h0:02}:{m0:02} – {h1:02}:{m1:02}");
    }
}

fn diff(runs: &[Run], published: &[Published]) -> Vec<String> {
    let mut mismatches = Vec::new();
    if runs.len() != published.len() {
        mismatches.push(format!("summary has {} rows, directory has {}", published.len(), runs.len()));
    }
    for (run, row) in runs.iter().zip(published) {
        let label = format!("{} k={}", run.quant, run.k);
        if run.quant != row.quant || run.k != row.k {
            mismatches.push(format!("{label}: summary row is {} k={}", row.quant, row.k));
            continue;
        }
        cmp_exact(&mut mismatches, &label, "RPS", run.goose.rps, row.rps);
        cmp_exact(&mut mismatches, &label, "requests", run.goose.requests as f64, row.requests as f64);
        cmp_rounded(&mut mismatches, &label, "avg ms", run.goose.avg_ms, row.avg_ms, row.avg_dp);
        cmp_exact(&mut mismatches, &label, "median ms", run.goose.median_ms, row.median_ms);
        cmp_exact(&mut mismatches, &label, "max ms", run.goose.max_ms, row.max_ms);
        cmp_rounded(&mut mismatches, &label, "CPU mean", run.hw.cpu_mean, row.cpu_mean, 1);
        cmp_rounded(&mut mismatches, &label, "CPU max", run.hw.cpu_max, row.cpu_max, 1);
        cmp_rounded(&mut mismatches, &label, "RSS GiB", run.hw.rss_gib, row.rss_gib, 2);
        cmp_rounded(&mut mismatches, &label, "thread min", run.hw.thread_min, row.thread_min, 1);
        cmp_rounded(&mut mismatches, &label, "thread p50", run.hw.thread_p50, row.thread_p50, 1);
        cmp_rounded(&mut mismatches, &label, "thread p90", run.hw.thread_p90, row.thread_p90, 1);
        cmp_rounded(&mut mismatches, &label, "thread max", run.hw.thread_max, row.thread_max, 1);
    }
    mismatches
}

fn cmp_exact(mismatches: &mut Vec<String>, label: &str, name: &str, got: f64, expected: f64) {
    if (got - expected).abs() > 1e-6 {
        mismatches.push(format!("{label} {name}: summary {expected}, source {got}"));
    }
}

fn cmp_rounded(mismatches: &mut Vec<String>, label: &str, name: &str, got: f64, expected: f64, dp: i32) {
    let rounded = round_dp(got, dp);
    if (rounded - expected).abs() > 10f64.powi(-dp) / 100.0 {
        mismatches.push(format!("{label} {name}: summary {expected}, source {got:.4} rounds to {rounded}"));
    }
}

fn round_dp(x: f64, dp: i32) -> f64 {
    let factor = 10f64.powi(dp);
    let scaled = x * factor;
    let bumped = if scaled >= 0.0 { scaled + 1e-9 } else { scaled - 1e-9 };
    bumped.round() / factor
}

fn unix_ms_utc_plus(unix_ms: u64, offset_hours: i64) -> (u64, u64) {
    let shifted = unix_ms as i64 / 1000 + offset_hours * 3600;
    let day = shifted.rem_euclid(86_400) as u64;
    (day / 3600, (day % 3600) / 60)
}

fn parse_goose(text: &str) -> Result<Goose, String> {
    let final_at = text.rfind("printing final metrics").ok_or("no final metrics")?;
    let line_start = text[..final_at].rfind('\n').map(|i| i + 1).unwrap_or(0);
    let line_end = text[final_at..].find('\n').map(|i| final_at + i).unwrap_or(text.len());
    let final_line = &text[line_start..line_end];
    let final_seconds = final_line
        .split_whitespace()
        .find_map(|token| token.parse::<u64>().ok())
        .ok_or_else(|| format!("no second count in {final_line}"))?;

    let tail = &text[final_at..];
    let tx_at = tail.find("PER TRANSACTION METRICS").ok_or("no transaction metrics")?;
    let overview_at = tail.find("OVERVIEW").ok_or("no overview")?;
    let metrics = &tail[tx_at..overview_at];
    let metrics = metrics.split("Slowest page load").next().unwrap_or(metrics);

    let mut data_rows = Vec::new();
    for line in metrics.lines() {
        if !line.contains('|') || !line.contains("1:") {
            continue;
        }
        let fields: Vec<&str> = line.split('|').skip(1).map(str::trim).collect();
        if fields.len() >= 4 {
            data_rows.push(fields);
        }
    }
    if data_rows.len() < 2 {
        return Err(format!("expected 2 transaction rows, found {}", data_rows.len()));
    }
    let counts = &data_rows[0];
    let latency = &data_rows[1];
    let scenario = &tail[..tx_at];
    let users = scenario
        .lines()
        .filter(|line| line.contains("vector_search") && line.contains('|'))
        .find_map(|line| line.split('|').nth(1).and_then(|cell| cell.trim().replace(',', "").parse::<u64>().ok()))
        .ok_or("no scenario user count")?;

    Ok(Goose {
        requests: parse_u64(counts[0])?,
        fails: counts[1].split_whitespace().next().unwrap_or("").replace(',', "").parse::<u64>().map_err(|err| err.to_string())?,
        rps: counts[2].replace(',', "").parse::<f64>().map_err(|err| err.to_string())?,
        avg_ms: latency[0].parse::<f64>().map_err(|err| err.to_string())?,
        max_ms: latency[2].parse::<f64>().map_err(|err| err.to_string())?,
        median_ms: latency[3].parse::<f64>().map_err(|err| err.to_string())?,
        users,
        final_seconds,
        first_utc: first_info_clock(text)?,
        last_utc: last_info_clock(text)?,
    })
}

fn info_clocks(text: &str) -> Vec<&str> {
    text.lines()
        .filter(|line| line.len() >= 8 && line.as_bytes().get(2) == Some(&b':') && line.contains("[INFO]") && line.as_bytes()[0].is_ascii_digit())
        .map(|line| &line[..8])
        .collect()
}

fn first_info_clock(text: &str) -> Result<String, String> {
    info_clocks(text).first().map(|clock| (*clock).to_string()).ok_or_else(|| "no [INFO] timestamps".into())
}

fn last_info_clock(text: &str) -> Result<String, String> {
    info_clocks(text).last().map(|clock| (*clock).to_string()).ok_or_else(|| "no [INFO] timestamps".into())
}

fn parse_u64(text: &str) -> Result<u64, String> {
    text.replace([',', ' ', '\u{00a0}', '\u{202f}'], "").parse::<u64>().map_err(|err| err.to_string())
}

fn parse_hw(text: &str, server_node: Option<u32>) -> Result<Hw, String> {
    let mut lines = text.lines();
    let header = lines.next().ok_or("empty csv")?;
    let cols: Vec<&str> = header.split(',').collect();
    let col = |name: &str| cols.iter().position(|c| *c == name).ok_or_else(|| format!("no column {name}"));
    let cpu_total_i = col("cpu_total")?;
    let rss_i = col("server_rss_bytes")?;
    let unix_i = col("unix_ms")?;
    let thread_i: Vec<usize> = (0..)
        .map(|i| col(&format!("cpu_{i}")))
        .take_while(Result::is_ok)
        .collect::<Result<Vec<_>, _>>()?;
    if thread_i.is_empty() {
        return Err("no cpu_N columns".into());
    }
    let scope = match server_node {
        Some(node) => {
            let cpus = numa_cpus(node)?;
            if let Some(&cpu) = cpus.iter().find(|cpu| **cpu >= thread_i.len()) {
                return Err(format!("NUMA node {node} includes cpu_{cpu}, csv has {} threads", thread_i.len()));
            }
            Some(cpus)
        }
        None => None,
    };

    let mut cpu_sum: i64 = 0;
    let mut cpu_total_max: i64 = i64::MIN;
    let mut scope_sum: i64 = 0;
    let mut scope_max_sum: i64 = i64::MIN;
    let mut thread_sum = vec![0i64; thread_i.len()];
    let mut rss_sum: u128 = 0;
    let mut samples = 0usize;
    let mut first_unix_ms = 0u64;
    let mut last_unix_ms = 0u64;

    for (line_no, line) in lines.enumerate() {
        if line.is_empty() {
            continue;
        }
        let cells: Vec<&str> = line.split(',').collect();
        if cells.len() != cols.len() {
            return Err(format!("line {} has {} cells, header has {}", line_no + 2, cells.len(), cols.len()));
        }
        let unix_ms = cells[unix_i].parse::<u64>().map_err(|err| err.to_string())?;
        if samples == 0 {
            first_unix_ms = unix_ms;
        }
        last_unix_ms = unix_ms;
        let cpu = parse_centi(cells[cpu_total_i])?;
        cpu_sum += cpu;
        cpu_total_max = cpu_total_max.max(cpu);
        let mut sample_centi = vec![0i64; thread_i.len()];
        for (thread, &idx) in thread_i.iter().enumerate() {
            let centi = parse_centi(cells[idx])?;
            sample_centi[thread] = centi;
            thread_sum[thread] += centi;
        }
        if let Some(scope) = &scope {
            let sample_sum: i64 = scope.iter().map(|&cpu| sample_centi[cpu]).sum();
            scope_sum += sample_sum;
            scope_max_sum = scope_max_sum.max(sample_sum);
        }
        rss_sum += cells[rss_i].parse::<u128>().map_err(|err| format!("rss: {err}"))?;
        samples += 1;
    }
    if samples == 0 {
        return Err("no csv samples".into());
    }

    let n = samples as f64;
    let thread_means: Vec<f64> = thread_sum.iter().map(|sum| *sum as f64 / n / 100.0).collect();
    let (cpu_mean, cpu_max, stat_idx) = if let Some(scope) = &scope {
        let width = scope.len() as f64;
        (scope_sum as f64 / n / width / 100.0, scope_max_sum as f64 / width / 100.0, scope.clone())
    } else {
        (cpu_sum as f64 / n / 100.0, cpu_total_max as f64 / 100.0, (0..thread_means.len()).collect())
    };
    let mut stat_means: Vec<f64> = stat_idx.iter().map(|&cpu| thread_means[cpu]).collect();
    let threads_in_15_35 = stat_means.iter().filter(|value| (15.0..=35.0).contains(*value)).count();
    stat_means.sort_by(f64::total_cmp);

    let (socket0, socket1) = match server_node {
        Some(0) => (Some(cpu_mean), None),
        Some(1) => (None, Some(cpu_mean)),
        Some(_) => return Err("internal: server node has no socket slot".into()),
        None => sockets(&thread_means),
    };
    let core_p50 = match &scope {
        Some(scope) => core_median_scoped(&thread_means, scope),
        None => core_median(&thread_means),
    };

    Ok(Hw {
        samples,
        threads: stat_means.len(),
        cpu_mean,
        cpu_max,
        rss_gib: rss_sum as f64 / n / GIB,
        thread_min: stat_means[0],
        thread_p50: quantile_type7(&stat_means, 0.50),
        thread_p90: quantile_type7(&stat_means, 0.90),
        thread_max: stat_means[stat_means.len() - 1],
        socket0,
        socket1,
        core_p50,
        threads_in_15_35,
        first_unix_ms,
        last_unix_ms,
    })
}

/// `server1` in `users-128-server1-load0`. Absent when the server is not pinned.
fn server_node_from_path(path: &Path) -> Result<Option<u32>, String> {
    let text = path.to_string_lossy();
    let mut found = None;
    let mut rest = text.as_ref();
    while let Some(at) = rest.find("server") {
        let boundary = at == 0 || !rest.as_bytes()[at - 1].is_ascii_alphanumeric();
        let after = &rest[at + "server".len()..];
        let digits: String = after.chars().take_while(|c| c.is_ascii_digit()).collect();
        if boundary && !digits.is_empty() {
            let node: u32 = digits.parse().map_err(|err| format!("server NUMA node in {}: {err}", path.display()))?;
            if let Some(prev) = found {
                if prev != node {
                    return Err(format!("{} names server NUMA nodes {prev} and {node}", path.display()));
                }
            } else {
                found = Some(node);
            }
        }
        rest = &rest[at + "server".len()..];
    }
    Ok(found)
}

/// EPYC layout from this host's `lscpu`: node0 is 0–31,64–95 and node1 is 32–63,96–127.
fn numa_cpus(node: u32) -> Result<Vec<usize>, String> {
    match node {
        0 => Ok((0..32).chain(64..96).collect()),
        1 => Ok((32..64).chain(96..128).collect()),
        _ => Err(format!("no CPU list for NUMA node {node}; this host maps node 0 to 0-31,64-95 and node 1 to 32-63,96-127")),
    }
}

fn sockets(thread_means: &[f64]) -> (Option<f64>, Option<f64>) {
    if thread_means.len() != 128 {
        return (None, None);
    }
    let mean = |node: u32| {
        let ids = numa_cpus(node).expect("nodes 0 and 1 are mapped");
        ids.iter().map(|&i| thread_means[i]).sum::<f64>() / ids.len() as f64
    };
    (Some(mean(0)), Some(mean(1)))
}

/// Median of physical-core means inside `cpus`. On this host the SMT sibling of cpu `i` is `i + 64`, and both siblings sit on the same NUMA node.
fn core_median_scoped(thread_means: &[f64], cpus: &[usize]) -> Option<f64> {
    let mut on_node = vec![false; thread_means.len()];
    for &cpu in cpus {
        if cpu < on_node.len() {
            on_node[cpu] = true;
        }
    }
    let mut cores = Vec::new();
    for &cpu in cpus {
        let sibling = cpu + 64;
        if cpu < 64 && sibling < on_node.len() && on_node[sibling] {
            cores.push((thread_means[cpu] + thread_means[sibling]) / 2.0);
        }
    }
    if cores.is_empty() {
        return None;
    }
    cores.sort_by(f64::total_cmp);
    Some(quantile_type7(&cores, 0.50))
}

fn core_median(thread_means: &[f64]) -> Option<f64> {
    if thread_means.len() < 2 || thread_means.len() % 2 != 0 {
        return None;
    }
    let half = thread_means.len() / 2;
    let mut cores: Vec<f64> = (0..half).map(|i| (thread_means[i] + thread_means[i + half]) / 2.0).collect();
    cores.sort_by(f64::total_cmp);
    Some(quantile_type7(&cores, 0.50))
}

/// `21.48` → 2148. The hardware CSV writes CPU with two decimal places.
fn parse_centi(text: &str) -> Result<i64, String> {
    let text = text.trim();
    if text.is_empty() {
        return Err("empty cpu cell".into());
    }
    let (neg, text) = match text.strip_prefix('-') {
        Some(rest) => (true, rest),
        None => (false, text),
    };
    let (whole, frac) = text.split_once('.').unwrap_or((text, ""));
    if frac.len() > 2 {
        return Err(format!("cpu has more than 2 decimals: {text}"));
    }
    let mut cents = whole.parse::<i64>().map_err(|err| err.to_string())? * 100;
    if frac.len() == 1 {
        cents += frac.parse::<i64>().map_err(|err| err.to_string())? * 10;
    } else if frac.len() == 2 {
        cents += frac.parse::<i64>().map_err(|err| err.to_string())?;
    }
    Ok(if neg { -cents } else { cents })
}

fn quantile_type7(sorted: &[f64], p: f64) -> f64 {
    assert!(!sorted.is_empty());
    if sorted.len() == 1 {
        return sorted[0];
    }
    let idx = p * (sorted.len() - 1) as f64;
    let lo = idx.floor() as usize;
    let hi = idx.ceil() as usize;
    let weight = idx - lo as f64;
    sorted[lo] * (1.0 - weight) + sorted[hi] * weight
}

fn parse_summary_md(text: &str) -> Result<Vec<Published>, String> {
    let mut tables: Vec<Vec<Vec<String>>> = Vec::new();
    let mut current: Vec<Vec<String>> = Vec::new();
    for line in text.lines() {
        let trimmed = line.trim();
        if trimmed.starts_with('|') && !trimmed.contains("---") {
            let cells: Vec<String> = trimmed.trim_matches('|').split('|').map(|cell| cell.trim().to_string()).collect();
            if cells.first().is_some_and(|cell| cell != "Quant") {
                current.push(cells);
            }
        } else if !current.is_empty() {
            tables.push(std::mem::take(&mut current));
        }
    }
    if !current.is_empty() {
        tables.push(current);
    }
    let main = tables
        .iter()
        .find(|table| table.iter().all(|row| row.len() >= 10))
        .ok_or("summary has no metrics table")?;
    let threads_table = tables
        .iter()
        .find(|table| table.iter().all(|row| (6..10).contains(&row.len())) && table.first().is_some_and(|row| row[0] == "f32" || row[0] == "i8"))
        .ok_or("summary has no thread table")?;
    if main.len() != threads_table.len() {
        return Err(format!("main rows {} vs thread rows {}", main.len(), threads_table.len()));
    }
    let mut out = Vec::new();
    for (main, threads) in main.iter().zip(threads_table) {
        if main.len() < 10 || threads.len() < 6 {
            return Err(format!("short row: {main:?} / {threads:?}"));
        }
        if main[0] != threads[0] || parse_loose(&main[1])? != parse_loose(&threads[1])? {
            return Err(format!("row key mismatch: {main:?} vs {threads:?}"));
        }
        let avg_dp = main[4].split_once('.').map(|(_, frac)| frac.len() as i32).unwrap_or(0);
        out.push(Published {
            quant: main[0].clone(),
            k: parse_loose(&main[1])? as u64,
            rps: parse_loose(&main[2])?,
            requests: parse_loose(&main[3])? as u64,
            avg_ms: parse_loose(&main[4])?,
            avg_dp,
            median_ms: parse_loose(&main[5])?,
            max_ms: parse_loose(&main[6])?,
            cpu_mean: parse_loose(&main[7])?,
            cpu_max: parse_loose(&main[8])?,
            rss_gib: parse_loose(&main[9])?,
            thread_min: parse_loose(&threads[2])?,
            thread_p50: parse_loose(&threads[3])?,
            thread_p90: parse_loose(&threads[4])?,
            thread_max: parse_loose(&threads[5])?,
        });
    }
    Ok(out)
}

fn parse_loose(text: &str) -> Result<f64, String> {
    let cleaned: String = text.chars().filter(|c| !matches!(c, ' ' | '\u{00a0}' | '\u{202f}' | '%')).collect::<String>().replace("GiB", "");
    cleaned.trim().parse::<f64>().map_err(|err| format!("parse {text:?}: {err}"))
}
