//! Is a collection ready to be measured? Decided from the engines' answers
//! alone, no I/O here.

use serde_json::Value;

#[derive(Debug, PartialEq, Eq)]
pub enum Verdict {
    Ready,
    NotYet,
    /// Waiting longer will not help.
    Failed(String),
}

/// The verdict and the state it was made from, for the log.
#[derive(Debug)]
pub struct Check {
    pub verdict: Verdict,
    pub state: String,
}

impl Check {
    fn new(ready: bool, state: String) -> Self {
        let verdict = if ready { Verdict::Ready } else { Verdict::NotYet };
        Check { verdict, state }
    }
}

/// Casper: `index.state` is "ready". The build is asynchronous, so
/// "not_started" after a start means that it failed.
pub fn casper(info: &Value) -> Check {
    let state = info.pointer("/index/state").and_then(Value::as_str).unwrap_or("unknown");
    let mut check = Check::new(state == "ready", format!("index.state={state}"));
    if state == "not_started" {
        check.verdict = Verdict::Failed("the index build is not running (index.state=not_started)".into());
    }
    check
}

/// Qdrant: the collection is green (HNSW and quantization are built).
pub fn qdrant(info: &Value) -> Check {
    let status = info.pointer("/result/status").and_then(Value::as_str).unwrap_or("unknown");
    Check::new(status == "green", format!("status={status}"))
}

/// Qdrant: the collection really is one segment. Green, the optimizer idle,
/// exactly one segment holds points, it holds all of them and every vector is
/// indexed. Qdrant keeps an empty appendable segment next to the big one, so
/// `segments_count` alone says nothing: the sizes come from the telemetry
/// (`/telemetry?details_level=4`).
pub fn qdrant_one_segment(info: &Value, telemetry: &Value, collection: &str) -> Check {
    let status = info.pointer("/result/status").and_then(Value::as_str).unwrap_or("unknown");
    // "ok", or an object with the error.
    let idle = info.pointer("/result/optimizer_status").and_then(Value::as_str) == Some("ok");
    let number = |key: &str| info.pointer(&format!("/result/{key}")).and_then(Value::as_u64).unwrap_or(0);
    let points = number("points_count");
    let indexed = number("indexed_vectors_count");
    let sizes = segment_sizes(telemetry, collection);

    let full: Vec<u64> = sizes.iter().flatten().copied().filter(|n| *n > 0).collect();
    let ready = status == "green" && idle && points > 0 && indexed >= points && full == [points];
    let sizes = sizes.map_or("unknown".to_string(), |sizes| format!("{sizes:?}"));
    Check::new(
        ready,
        format!("status={status} optimizer_idle={idle} points={points} indexed={indexed} segment_sizes={sizes}"),
    )
}

/// Points in each local segment of the collection, `None` if the telemetry
/// does not describe it or has another shape.
fn segment_sizes(telemetry: &Value, collection: &str) -> Option<Vec<u64>> {
    let collections = telemetry.pointer("/result/collections/collections")?.as_array()?;
    let found = collections.iter().find(|c| c["id"] == collection)?;
    let mut sizes = Vec::new();
    for shard in found["shards"].as_array()? {
        for segment in shard.pointer("/local/segments")?.as_array()? {
            sizes.push(segment.pointer("/info/num_points")?.as_u64()?);
        }
    }
    Some(sizes)
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn info(status: &str, optimizer: Value, points: u64, indexed: u64) -> Value {
        json!({"result": {"status": status, "optimizer_status": optimizer, "points_count": points, "indexed_vectors_count": indexed}, "status": "ok"})
    }

    fn telemetry(id: &str, sizes: &[u64]) -> Value {
        let segments: Vec<Value> = sizes.iter().map(|n| json!({"info": {"num_points": n}})).collect();
        json!({"result": {"collections": {"collections": [
            {"id": "other", "shards": [{"local": {"segments": [{"info": {"num_points": 7}}]}}]},
            {"id": id, "shards": [{"local": {"segments": segments}}]},
        ]}}})
    }

    fn one_segment(info: &Value, telemetry: &Value) -> Verdict {
        qdrant_one_segment(info, telemetry, "c").verdict
    }

    #[test]
    fn casper_states() {
        assert_eq!(casper(&json!({"index": {"state": "ready"}})).verdict, Verdict::Ready);
        assert_eq!(casper(&json!({"index": {"state": "building"}})).verdict, Verdict::NotYet);
        assert!(matches!(casper(&json!({"index": {"state": "not_started"}})).verdict, Verdict::Failed(_)));
        assert_eq!(casper(&json!({})).verdict, Verdict::NotYet);
    }

    #[test]
    fn qdrant_needs_green_only() {
        assert_eq!(qdrant(&info("green", json!("ok"), 100, 0)).verdict, Verdict::Ready);
        assert_eq!(qdrant(&info("yellow", json!("ok"), 100, 100)).verdict, Verdict::NotYet);
        assert_eq!(qdrant(&json!({"status": "green"})).verdict, Verdict::NotYet);
    }

    #[test]
    fn one_full_segment_is_ready() {
        let info = info("green", json!("ok"), 100, 100);
        assert_eq!(one_segment(&info, &telemetry("c", &[0, 100])), Verdict::Ready);
        assert_eq!(one_segment(&info, &telemetry("c", &[100])), Verdict::Ready);
    }

    #[test]
    fn anything_else_is_not_one_segment() {
        let good = telemetry("c", &[0, 100]);
        let ok = info("green", json!("ok"), 100, 100);
        assert_eq!(one_segment(&ok, &telemetry("c", &[40, 60])), Verdict::NotYet);
        assert_eq!(one_segment(&ok, &telemetry("c", &[0, 10, 20, 70])), Verdict::NotYet);
        assert_eq!(one_segment(&ok, &telemetry("c", &[0, 99])), Verdict::NotYet);
        assert_eq!(one_segment(&ok, &telemetry("d", &[0, 100])), Verdict::NotYet);
        assert_eq!(one_segment(&ok, &json!({})), Verdict::NotYet);
        assert_eq!(one_segment(&info("yellow", json!("ok"), 100, 100), &good), Verdict::NotYet);
        assert_eq!(one_segment(&info("green", json!({"error": "x"}), 100, 100), &good), Verdict::NotYet);
        assert_eq!(one_segment(&info("green", json!("ok"), 100, 90), &good), Verdict::NotYet);
        assert_eq!(one_segment(&info("green", json!("ok"), 0, 0), &telemetry("c", &[0])), Verdict::NotYet);
    }
}
