//! Memory bandwidth of the machine, in the manner of STREAM: every thread goes
//! through arrays of its own that are far larger than its share of the L3 cache.
//! Measured on the cores and the memory of each NUMA node alone, then on all
//! nodes at once, a thread per physical core.

use anyhow::{Context, Result, bail};
use std::collections::BTreeSet;
use std::hint::black_box;
use std::path::Path;
use std::sync::Barrier;
use std::time::Instant;

const MIB: usize = 1 << 20;

#[derive(Clone, Copy)]
enum Kernel {
    /// Sum of one array: only reads, as a search does.
    Read,
    /// a[i] = b[i] + s * c[i], the Triad of STREAM. Counted as STREAM counts it,
    /// 3 arrays: the read of `a` that comes before a write to it is left out.
    Triad,
}

impl Kernel {
    fn arrays(self) -> usize {
        match self {
            Kernel::Read => 1,
            Kernel::Triad => 3,
        }
    }
}

struct Group {
    name: String,
    /// CPUs to pin the threads to, one each.
    cpus: Vec<usize>,
}

/// "0-31,64-95" -> the CPUs in it.
fn parse_cpu_list(list: &str) -> Result<Vec<usize>> {
    let mut cpus = Vec::new();
    for part in list.trim().split(',').filter(|p| !p.is_empty()) {
        let (first, last) = part.split_once('-').unwrap_or((part, part));
        let first: usize = first.parse().with_context(|| format!("CPU list '{list}'"))?;
        let last: usize = last.parse().with_context(|| format!("CPU list '{list}'"))?;
        cpus.extend(first..=last);
    }
    Ok(cpus)
}

fn read_cpu_list(path: &Path) -> Result<Vec<usize>> {
    let list = std::fs::read_to_string(path).with_context(|| format!("reading {}", path.display()))?;
    parse_cpu_list(&list)
}

/// The NUMA nodes that have CPUs, then all of them together when there are several.
fn groups(sys: &Path) -> Result<Vec<Group>> {
    let mut nodes = Vec::new();
    for node in read_cpu_list(&sys.join("node/online"))? {
        // The first hardware thread of every core.
        let mut cores = BTreeSet::new();
        for cpu in read_cpu_list(&sys.join(format!("node/node{node}/cpulist")))? {
            let siblings = read_cpu_list(&sys.join(format!("cpu/cpu{cpu}/topology/thread_siblings_list")))?;
            cores.insert(siblings.into_iter().min().unwrap_or(cpu));
        }
        if !cores.is_empty() {
            nodes.push(Group {
                name: format!("node {node}"),
                cpus: cores.into_iter().collect(),
            });
        }
    }
    if nodes.len() > 1 {
        nodes.push(Group {
            name: "all nodes".to_string(),
            cpus: nodes.iter().flat_map(|n| n.cpus.clone()).collect(),
        });
    }
    Ok(nodes)
}

fn mem_available() -> Result<usize> {
    let meminfo = std::fs::read_to_string("/proc/meminfo").context("reading /proc/meminfo")?;
    let kb: usize = meminfo
        .lines()
        .find_map(|l| l.strip_prefix("MemAvailable:"))
        .and_then(|v| v.split_whitespace().next())
        .context("no MemAvailable in /proc/meminfo")?
        .parse()?;
    Ok(kb * 1024)
}

#[cfg(target_os = "linux")]
fn pin_to(cpu: usize) -> Result<()> {
    // SAFETY: cpu_set_t is a plain bit mask, all zeroes is the empty set, and
    // CPU_SET checks the index.
    let rc = unsafe {
        let mut set: libc::cpu_set_t = std::mem::zeroed();
        libc::CPU_SET(cpu, &mut set);
        libc::sched_setaffinity(0, size_of::<libc::cpu_set_t>(), &set)
    };
    if rc != 0 {
        bail!("pinning a thread to CPU {cpu}: {}", std::io::Error::last_os_error());
    }
    Ok(())
}

#[cfg(not(target_os = "linux"))]
fn pin_to(_cpu: usize) -> Result<()> {
    bail!("membw works on Linux only")
}

fn read_pass(a: &[u64]) -> u64 {
    a.iter().fold(0, |sum, x| sum.wrapping_add(*x))
}

fn triad_pass(a: &mut [f64], b: &[f64], c: &[f64], s: f64) {
    for ((a, b), c) in a.iter_mut().zip(b).zip(c) {
        *a = b + s * c;
    }
}

/// Every pass of every thread as (start, end).
fn run(cpus: &[usize], kernel: Kernel, len: usize, passes: usize, pin: fn(usize) -> Result<()>) -> Result<Vec<Vec<(Instant, Instant)>>> {
    let barrier = Barrier::new(cpus.len());
    std::thread::scope(|scope| {
        let threads: Vec<_> = cpus
            .iter()
            .map(|&cpu| {
                let barrier = &barrier;
                scope.spawn(move || {
                    // A thread that failed to pin still takes part, or the others
                    // would wait for it for ever.
                    let pinned = pin(cpu);
                    // Filled after the pinning: Linux takes a page from the node
                    // of the thread that writes to it first.
                    let times = match kernel {
                        Kernel::Read => {
                            let a: Vec<u64> = (0..len as u64).collect();
                            timed(barrier, passes, || {
                                black_box(read_pass(black_box(&a)));
                            })
                        }
                        Kernel::Triad => {
                            let mut a: Vec<f64> = (0..len).map(|i| i as f64).collect();
                            let b = a.clone();
                            let c = a.clone();
                            timed(barrier, passes, || {
                                triad_pass(black_box(&mut a), black_box(&b), black_box(&c), black_box(3.0));
                            })
                        }
                    };
                    pinned.map(|()| times)
                })
            })
            .collect();
        threads.into_iter().map(|t| t.join().expect("a membw thread panicked")).collect()
    })
}

fn timed(barrier: &Barrier, passes: usize, mut pass: impl FnMut()) -> Vec<(Instant, Instant)> {
    (0..passes)
        .map(|_| {
            barrier.wait();
            let start = Instant::now();
            pass();
            (start, Instant::now())
        })
        .collect()
}

/// (best, median) GB/s. A pass lasts from the first thread to start until the
/// last one to finish. The first pass is a warm-up, as in STREAM.
fn bandwidth(times: &[Vec<(Instant, Instant)>], bytes: usize) -> (f64, f64) {
    let mut rates: Vec<f64> = (1..times[0].len())
        .map(|p| {
            let start = times.iter().map(|t| t[p].0).min().expect("there are threads");
            let end = times.iter().map(|t| t[p].1).max().expect("there are threads");
            bytes as f64 / (end - start).as_secs_f64() / 1e9
        })
        .collect();
    rates.sort_by(f64::total_cmp);
    (rates[rates.len() - 1], rates[rates.len() / 2])
}

pub fn measure(mib_per_array: usize, passes: usize) -> Result<()> {
    if mib_per_array == 0 || passes < 2 {
        bail!("--mib-per-array must be at least 1 and --passes at least 2");
    }
    let groups = groups(Path::new("/sys/devices/system"))?;
    let threads = groups.iter().map(|g| g.cpus.len()).max().context("no NUMA node with CPUs")?;
    let needed = threads * Kernel::Triad.arrays() * mib_per_array * MIB;
    let available = mem_available()?;
    if needed > available / 2 {
        bail!(
            "needs {} MiB, more than half of the {} MiB available; lower --mib-per-array",
            needed / MIB,
            available / MIB
        );
    }

    println!(
        "GB/s (10^9 bytes), {mib_per_array} MiB per array and thread, a thread per core, {} passes",
        passes - 1
    );
    println!(
        "{:<10} {:>7} {:>10} {:>12} {:>11} {:>13}",
        "cores", "threads", "read best", "read median", "triad best", "triad median"
    );
    let len = mib_per_array * MIB / 8;
    for group in &groups {
        let measure = |kernel: Kernel| -> Result<(f64, f64)> {
            let times = run(&group.cpus, kernel, len, passes, pin_to)?;
            Ok(bandwidth(&times, group.cpus.len() * kernel.arrays() * len * 8))
        };
        let read = measure(Kernel::Read)?;
        let triad = measure(Kernel::Triad)?;
        println!(
            "{:<10} {:>7} {:>10.1} {:>12.1} {:>11.1} {:>13.1}",
            group.name,
            group.cpus.len(),
            read.0,
            read.1,
            triad.0,
            triad.1
        );
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::Duration;

    #[test]
    fn cpu_lists() {
        assert_eq!(parse_cpu_list("0-2,64-65\n").unwrap(), [0, 1, 2, 64, 65]);
        assert_eq!(parse_cpu_list("7").unwrap(), [7]);
        assert!(parse_cpu_list("\n").unwrap().is_empty());
        assert!(parse_cpu_list("a-b").is_err());
    }

    /// Two nodes of two cores with two hardware threads, numbered as on the EPYC:
    /// the second threads come after all the first ones.
    #[test]
    fn a_thread_per_core_of_every_node() {
        let sys = std::env::temp_dir().join(format!("membw-test-{}", std::process::id()));
        let write = |path: String, body: &str| {
            let path = sys.join(path);
            std::fs::create_dir_all(path.parent().unwrap()).unwrap();
            std::fs::write(path, body).unwrap();
        };
        write("node/online".into(), "0-1\n");
        write("node/node0/cpulist".into(), "0-1,4-5\n");
        write("node/node1/cpulist".into(), "2-3,6-7\n");
        for cpu in 0..8 {
            write(format!("cpu/cpu{cpu}/topology/thread_siblings_list"), &format!("{},{}\n", cpu % 4, cpu % 4 + 4));
        }
        let groups = groups(&sys).unwrap();
        std::fs::remove_dir_all(&sys).unwrap();
        let got: Vec<_> = groups.iter().map(|g| (g.name.as_str(), g.cpus.clone())).collect();
        assert_eq!(got, [("node 0", vec![0, 1]), ("node 1", vec![2, 3]), ("all nodes", vec![0, 1, 2, 3])]);
    }

    #[test]
    fn a_pass_lasts_until_the_last_thread() {
        let t = Instant::now();
        let at = |ms| t + Duration::from_millis(ms);
        let times = vec![
            vec![(at(0), at(1)), (at(10), at(20)), (at(100), at(150))],
            vec![(at(0), at(1)), (at(15), at(110)), (at(100), at(120))],
        ];
        let (best, median) = bandwidth(&times, 1_000_000_000);
        assert!((best - 20.0).abs() < 1e-6, "{best}");
        assert!((median - 20.0).abs() < 1e-6, "{median}");
    }

    #[test]
    fn kernels_run_and_count() {
        assert_eq!(read_pass(&[1, 2, 3]), 6);
        let mut a = [0.0; 2];
        triad_pass(&mut a, &[1.0, 2.0], &[10.0, 20.0], 3.0);
        assert_eq!(a, [31.0, 62.0]);
        for kernel in [Kernel::Read, Kernel::Triad] {
            let times = run(&[0, 1], kernel, 1 << 16, 3, |_| Ok(())).unwrap();
            assert_eq!(times.iter().map(Vec::len).collect::<Vec<_>>(), [3, 3]);
            assert!(run(&[0, 1], kernel, 1 << 10, 3, |cpu| if cpu == 1 { bail!("no") } else { Ok(()) }).is_err());
        }
    }
}
