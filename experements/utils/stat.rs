//! Statistics for one bench directory.
//!
//! Reads `<quant>/k=<k>.log` (Goose final transaction metrics) and the paired
//! `k=<k>.hw.csv` (host CPU, per-thread CPU, server RSS, one row per second).
//! Every CSV row is included. Thread min / p50 / p90 / max are taken over the
//! per-thread means. p50 and p90 are inclusive linear quantiles (Hyndman-Fan
//! type 7, the same definition as `numpy.percentile`).
//!
//! ```text
//! rustc --edition 2021 experements/utils/stats.rs -o /tmp/stats
//! /tmp/stats [results_dir] [summary.md]
//! ```
//!
//! `summary.md` is optional. When it is passed, the two tables in it are
//! checked against these numbers at the precision they display.

use std::env;
use std::fs;
use std::path::Path;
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
    /// Mean of `cpu_total`.
    cpu_mean: f64,
    /// Max of `cpu_total`.
    cpu_max: f64,
    rss_gib: f64,
    thread_min: f64,
    thread_p50: f64,
    thread_p90: f64,
    thread_max: f64,
    /// Mean of the thread means on NUMA node 0 (cpus 0–31 and 64–95). `None` unless there are 128 threads.
    socket0: Option<f64>,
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
    let mut args = env::args().skip(1);
    let results = args.next().unwrap_or_else(|| DEFAULT_RESULTS.to_string());
    let summary = args.next();
    match compute(&results, summary.as_deref()) {
        Ok(true) => ExitCode::SUCCESS,
        Ok(false) => ExitCode::from(1),
        Err(err) => {
            eprintln!("error: {err}");
            ExitCode::from(2)
        }
    }
}

/// Returns `Ok(true)` when there is nothing to flag.
fn compute(results: &str, summary: Option<&str>) -> Result<bool, String> {
    let runs = load_runs(Path::new(results))?;
    if runs.is_empty() {
        return Err(format!("no k=<k>.hw.csv under {results}"));
    }

    println!("results: {results}");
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

fn load_runs(root: &Path) -> Result<Vec<Run>, String> {
    let mut found = Vec::new();
    let quant_dirs = fs::read_dir(root).map_err(|err| format!("{}: {err}", root.display()))?;
    for entry in quant_dirs {
        let entry = entry.map_err(|err| err.to_string())?;
        let quant_path = entry.path();
        if !quant_path.is_dir() {
            continue;
        }
        let quant = entry.file_name().to_string_lossy().into_owned();
        let files = fs::read_dir(&quant_path).map_err(|err| format!("{}: {err}", quant_path.display()))?;
        for file in files {
            let file = file.map_err(|err| err.to_string())?;
            let path = file.path();
            let Some(name) = path.file_name().and_then(|n| n.to_str()) else {
                continue;
            };
            let Some(k) = parse_k_csv(name) else {
                continue;
            };
            let log_path = quant_path.join(format!("k={k}.log"));
            found.push((quant.clone(), k, path, log_path));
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
            hw: parse_hw(&csv)?,
        });
    }
    Ok(runs)
}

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
        let (s0, s1, delta) = match (hw.socket0, hw.socket1) {
            (Some(a), Some(b)) => (format!("{a:7.2}%"), format!("{b:7.2}%"), format!("{:7.2}", (a - b).abs())),
            _ => ("—".into(), "—".into(), "—".into()),
        };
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

fn parse_hw(text: &str) -> Result<Hw, String> {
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

    let mut cpu_sum: i64 = 0;
    let mut cpu_max: i64 = i64::MIN;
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
        cpu_max = cpu_max.max(cpu);
        for (thread, &idx) in thread_i.iter().enumerate() {
            thread_sum[thread] += parse_centi(cells[idx])?;
        }
        rss_sum += cells[rss_i].parse::<u128>().map_err(|err| format!("rss: {err}"))?;
        samples += 1;
    }
    if samples == 0 {
        return Err("no csv samples".into());
    }

    let n = samples as f64;
    let thread_means: Vec<f64> = thread_sum.iter().map(|sum| *sum as f64 / n / 100.0).collect();
    let mut sorted = thread_means.clone();
    sorted.sort_by(f64::total_cmp);
    let threads_in_15_35 = thread_means.iter().filter(|value| (15.0..=35.0).contains(*value)).count();

    let (socket0, socket1) = sockets(&thread_means);
    let core_p50 = core_median(&thread_means);

    Ok(Hw {
        samples,
        threads: thread_means.len(),
        cpu_mean: cpu_sum as f64 / n / 100.0,
        cpu_max: cpu_max as f64 / 100.0,
        rss_gib: rss_sum as f64 / n / GIB,
        thread_min: sorted[0],
        thread_p50: quantile_type7(&sorted, 0.50),
        thread_p90: quantile_type7(&sorted, 0.90),
        thread_max: sorted[sorted.len() - 1],
        socket0,
        socket1,
        core_p50,
        threads_in_15_35,
        first_unix_ms,
        last_unix_ms,
    })
}

/// EPYC layout from this host's `lscpu`: node0 is 0–31,64–95 and node1 is 32–63,96–127.
fn sockets(thread_means: &[f64]) -> (Option<f64>, Option<f64>) {
    if thread_means.len() != 128 {
        return (None, None);
    }
    let mean = |ids: &[usize]| ids.iter().map(|&i| thread_means[i]).sum::<f64>() / ids.len() as f64;
    let socket0: Vec<usize> = (0..32).chain(64..96).collect();
    let socket1: Vec<usize> = (32..64).chain(96..128).collect();
    (Some(mean(&socket0)), Some(mean(&socket1)))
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
    if tables.len() < 2 {
        return Err(format!("expected 2 markdown tables, found {}", tables.len()));
    }
    if tables[0].len() != tables[1].len() {
        return Err(format!("main rows {} vs thread rows {}", tables[0].len(), tables[1].len()));
    }
    let mut out = Vec::new();
    for (main, threads) in tables[0].iter().zip(&tables[1]) {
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
