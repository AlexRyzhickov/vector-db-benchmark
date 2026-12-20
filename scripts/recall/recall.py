#!/usr/bin/env python3
"""
recall@k of a Casper (or Qdrant) collection against exact nearest neighbours.

From scripts/recall/recall.py of the Casper repository. Added here: --ef-per-k,
and the cache records the dataset by its file name, so that it can be used from
another directory.

The ground truth has to order vectors as the index does, so it is described by
`--metric` and `--normalization`, the two keys of the collection's schema. Both
default to what the collection itself says; given explicitly, they are checked
against it, and a ground truth of another order stops the run.

The ground truth is, in order of preference (`--gt auto`):
  - the `neighbors` dataset of an ann-benchmarks HDF5 file, when the queries are
    that file's `test` dataset, it is at least as wide as the largest k, and the
    file's `distance` attribute says it has the order this run needs;
  - an exact search over the base vectors: FAISS Flat if `faiss` is installed,
    otherwise a chunked numpy brute force.

`--gt-cache FILE.npy` stores the exact ground truth (int32 document ids, one
row per query). `FILE.npy.json` beside it records how it was computed: metric,
normalization, the dataset (file, array, count, dim), the sha256 of the query
set, the number of queries and k.
Every run compares that record with what it needs, prints each difference, and
recomputes unless they agree; a cache with more queries or a larger k serves a
smaller run. The base vectors themselves are not checked: after rewriting a
dataset in place, delete its cache. `--gt-only` computes the ground truth and
exits, before any collection exists.

Every (k, ef_search) pair is a separate set of searches: a search with
`limit=k` runs with ef = max(ef_search, k), so the top 10 of a `limit=100`
search is not what a `limit=10` search returns.

`--json-out FILE` appends one JSON line per (k, ef_search), as soon as that pair
is measured, with the result and every `--tag key=value`.
"""
import argparse
import hashlib
import json
import os
import sys
import time
from typing import Dict, List, Optional, Tuple, Union

import numpy as np
import requests

import h5py  # pip install h5py


# --------------------------------------------------------------------------- input


def read_hdf5_vectors(path: str, dataset: str) -> Tuple[np.ndarray, np.ndarray]:
    """A 2D dataset [count, dim]; ids are 0..count-1, as scripts/import/import.py assigns them."""
    with h5py.File(path, "r") as f:
        if dataset not in f:
            available = ", ".join(sorted(f.keys())) or "<none>"
            raise ValueError(f"Dataset '{dataset}' not found in {path}. Available: {available}")
        ds = f[dataset]
        if len(ds.shape) != 2:
            raise ValueError(f"Dataset '{dataset}' must be 2D [count, dim], got shape={ds.shape}")
        vectors = np.asarray(ds[:], dtype=np.float32)
    return np.arange(vectors.shape[0], dtype=np.int64), vectors


# --------------------------------------------------------------------------- ground truth


def normalized(vectors: np.ndarray) -> np.ndarray:
    norms = np.linalg.norm(vectors, axis=1, keepdims=True)
    norms[norms == 0] = 1.0
    return (vectors / norms).astype(np.float32)


def has_unit_norms(vectors: np.ndarray) -> bool:
    return bool(np.all(np.abs(np.einsum("ij,ij->i", vectors, vectors) - 1.0) < 1e-4))


def order_of(metric: str, normalization: bool, unit_base: bool) -> str:
    """The order an index of this schema ranks by. Over unit vectors, normalized
    by the index or so in the file, ip, l2 and cosine are one order: cosine."""
    return "cosine" if normalization or unit_base else metric


def exact_topk(base: np.ndarray, queries: np.ndarray, k: int, metric: str, out: np.ndarray) -> None:
    """
    Row indices (0..N-1) of the exact top-k of every query, best first, into
    `out` of shape (Q, k). Queries go in chunks sized to k, so a k of 100000
    over thousands of queries stays within a few GB however large `out` is
    (it can be a memmap).
    """
    if metric == "cosine" and not has_unit_norms(base):
        base = normalized(base)  # the norm of a query does not change its order
    budget = 50_000_000  # elements of a chunk's working arrays
    started = time.time()

    def progress(done: int) -> None:
        print(f"  {done}/{queries.shape[0]} queries, {time.time() - started:.0f}s", flush=True)

    try:
        import faiss  # pip install faiss-cpu

        index = faiss.IndexFlatL2(base.shape[1]) if metric == "l2" else faiss.IndexFlatIP(base.shape[1])
        index.add(base)
        q_chunk = max(1, budget // k)
        for qs in range(0, queries.shape[0], q_chunk):
            _, indices = index.search(queries[qs:qs + q_chunk], k)
            out[qs:qs + indices.shape[0]] = indices
            progress(qs + indices.shape[0])
        return
    except ImportError:
        print("  faiss is not installed: exact search by numpy (slower)", flush=True)

    # Chunked brute force: a block of queries against a block of base vectors,
    # keeping a running top-k per query.
    b_chunk = 262144
    q_chunk = max(1, min(256, budget // (k + b_chunk)))
    base_sq = (base * base).sum(axis=1) if metric == "l2" else None
    for qs in range(0, queries.shape[0], q_chunk):
        q = queries[qs:qs + q_chunk]
        best_scores = np.full((q.shape[0], 0), -np.inf, dtype=np.float32)
        best_ids = np.empty((q.shape[0], 0), dtype=np.int32)
        for bs in range(0, base.shape[0], b_chunk):
            b = base[bs:bs + b_chunk]
            scores = q @ b.T  # higher is better
            if metric == "l2":
                # -|q-b|^2 up to the per-query constant |q|^2
                scores = 2.0 * scores - base_sq[bs:bs + b_chunk][None, :]
            ids = np.broadcast_to(np.arange(bs, bs + b.shape[0], dtype=np.int32), scores.shape)
            scores = np.concatenate([best_scores, scores], axis=1)
            ids = np.concatenate([best_ids, ids], axis=1)
            take = min(k, scores.shape[1])
            part = np.argpartition(-scores, take - 1, axis=1)[:, :take]
            best_scores = np.take_along_axis(scores, part, axis=1)
            best_ids = np.take_along_axis(ids, part, axis=1)
        order = np.argsort(-best_scores, axis=1)
        out[qs:qs + q.shape[0]] = np.take_along_axis(best_ids, order, axis=1)
        progress(qs + q.shape[0])


def hdf5_has(path: str, dataset: str) -> bool:
    with h5py.File(path, "r") as f:
        return dataset in f


def hdf5_neighbors(path: str, dataset: str) -> Optional[np.ndarray]:
    with h5py.File(path, "r") as f:
        if dataset not in f:
            return None
        return np.asarray(f[dataset][:], dtype=np.int64)


def hdf5_neighbors_metric(path: str) -> Optional[str]:
    """The metric of the file's `neighbors`, from the `distance` attribute ann-benchmarks writes."""
    with h5py.File(path, "r") as f:
        distance = f.attrs.get("distance")
    if isinstance(distance, bytes):
        distance = distance.decode()
    return {"angular": "cosine", "cosine": "cosine", "euclidean": "l2", "l2": "l2", "dot": "ip", "ip": "ip"}.get(distance)


def vectors_hash(vectors: np.ndarray) -> str:
    h = hashlib.sha256(f"{vectors.dtype}{vectors.shape}".encode())
    h.update(np.ascontiguousarray(vectors))
    return h.hexdigest()


def load_gt_cache(path: str, want: Dict[str, object], order: str, unit_base: bool) -> Optional[np.ndarray]:
    """The cached ground truth, if its record agrees with `want`; else says what differs."""
    if not os.path.isfile(path):
        return None
    meta: Dict[str, object] = {}
    if os.path.isfile(path + ".json"):
        with open(path + ".json") as f:
            meta = json.load(f)
    if any(field not in meta for field in want):
        print(f"Cache {path} has no full record of how it was computed: recomputing")
        return None
    print(f"Cache {path}: metric={meta['metric']} normalization={meta['normalization']} "
          f"queries={meta['queries']} k={meta['k']}")
    differs = [f"{field}: cache {meta[field]}, needed {want[field]}"
               for field in ("dataset", "array", "count", "dim", "queries_sha256") if meta[field] != want[field]]
    if order_of(meta["metric"], meta["normalization"], unit_base) != order:
        differs += [f"{field}: cache {meta[field]}, needed {want[field]}"
                    for field in ("metric", "normalization") if meta[field] != want[field]]
    differs += [f"{field}: cache {meta[field]}, needed {want[field]}"
                for field in ("queries", "k") if meta[field] < want[field]]
    if differs:
        print("  does not fit this run, recomputing:\n    " + "\n    ".join(differs))
        return None
    cached = np.load(path, mmap_mode="r", allow_pickle=False)
    if cached.shape != (meta["queries"], meta["k"]):
        print(f"  the file holds {cached.shape}, not what its record says: recomputing")
        return None
    return cached


def compute_gt(base: np.ndarray, queries: np.ndarray, order: str,
               cache: Optional[str], meta: Dict[str, object]) -> np.ndarray:
    """The exact top-k of `queries`, into the cache file if there is one. The old
    record goes first and the new one is renamed in last, so a run killed at any
    point leaves either a cache with its own record or one with none."""
    k = int(meta["k"])
    shape = (queries.shape[0], k)
    print(f"Exact search (metric={meta['metric']} normalization={meta['normalization']}, {shape[0]} queries x k={k}, "
          f"{shape[0] * k * 4 / 2**30:.2f} GiB of ids)...", flush=True)
    started = time.time()
    if not cache:
        out = np.empty(shape, dtype=np.int32)
        exact_topk(base, queries, k, order, out)
    else:
        os.makedirs(os.path.dirname(os.path.abspath(cache)), exist_ok=True)
        tmp = cache + ".tmp.npy"
        out = np.lib.format.open_memmap(tmp, mode="w+", dtype=np.int32, shape=shape)
        exact_topk(base, queries, k, order, out)
        out.flush()
        del out
        if os.path.exists(cache + ".json"):
            os.remove(cache + ".json")
        os.replace(tmp, cache)
        with open(cache + ".json.tmp", "w") as f:
            json.dump(meta, f, indent=2)
        os.replace(cache + ".json.tmp", cache + ".json")
        out = np.load(cache, mmap_mode="r", allow_pickle=False)
    print(f"  done in {time.time() - started:.1f}s")
    return out


# --------------------------------------------------------------------------- backends


def casper_schema(base_url: str, collection: str, timeout: float) -> Tuple[str, bool]:
    """(metric, normalization) of the collection's index, from GET /collections/{collection}."""
    resp = requests.get(f"{base_url.rstrip('/')}/collections/{collection}", timeout=timeout)
    if resp.status_code != 200:
        raise RuntimeError(f"GET /collections/{collection} answered {resp.status_code}: {resp.text[:500]}")
    index = resp.json()["index"]
    metric = {"inner-product": "ip", "cosine": "cosine", "euclidean": "l2", "l2sq": "l2"}[index["hnsw"]["metric"]]
    return metric, metric == "cosine" or bool(index["normalization"])


def qdrant_schema(base_url: str, collection: str, timeout: float) -> Tuple[str, bool]:
    """The same of a Qdrant collection: it normalizes for Cosine and for nothing else."""
    resp = requests.get(f"{base_url.rstrip('/')}/collections/{collection}", timeout=timeout)
    resp.raise_for_status()
    distance = resp.json()["result"]["config"]["params"]["vectors"]["distance"]
    metric = {"Dot": "ip", "Cosine": "cosine", "Euclid": "l2"}[distance]
    return metric, metric == "cosine"


def fetch_casper_topk(session: requests.Session, base_url: str, collection: str, vector: np.ndarray,
                      k: int, ef_search: Optional[int], timeout: float) -> List[int]:
    """POST {base_url}/collection/{collection}/search?limit=k[&ef_search=..] -> {"result": [{"id", "score"}, ...]}"""
    url = f"{base_url.rstrip('/')}/collection/{collection}/search"
    params = {"limit": str(k), "output": "json"}
    if ef_search is not None:
        params["ef_search"] = str(ef_search)
    resp = session.post(url, params=params, json={"vector": vector.astype(float).tolist()}, timeout=timeout)
    if resp.status_code != 200:
        raise RuntimeError(f"search answered {resp.status_code}: {resp.text[:500]}")
    return [int(item["id"]) for item in resp.json()["result"]][:k]


def fetch_qdrant_topk(session: requests.Session, base_url: str, collection: str, vector: np.ndarray,
                      k: int, ef_search: Optional[int], timeout: float) -> List[int]:
    """POST {base_url}/collections/{collection}/points/search, ef_search as params.hnsw_ef."""
    url = f"{base_url.rstrip('/')}/collections/{collection}/points/search"
    payload = {"vector": vector.astype(float).tolist(), "limit": k, "with_payload": False}
    if ef_search is not None:
        payload["params"] = {"hnsw_ef": int(ef_search)}
    resp = session.post(url, json=payload, timeout=timeout)
    resp.raise_for_status()
    return [int(item["id"]) for item in resp.json().get("result", [])][:k]


# --------------------------------------------------------------------------- main


def int_list(text: str) -> List[int]:
    return [int(x) for x in text.split(",") if x.strip()]


EF_IS_K = "k"


def ef_list(text: str) -> List[Union[int, str, None]]:
    """
    `k`: ef_search equal to the run's k, sent explicitly (ef_search = limit).
    `default`: no ef_search in the request, the server chooses (Casper: limit
    too, Qdrant: the collection's hnsw_ef). A number: that ef_search for every k.
    """
    out: List[Union[int, str, None]] = []
    for x in (x.strip() for x in text.split(",")):
        if not x:
            continue
        out.append(EF_IS_K if x == EF_IS_K else None if x == "default" else int(x))
    return out or [EF_IS_K]


def parse_tags(tags: List[str]) -> Dict[str, str]:
    out = {}
    for tag in tags:
        if "=" not in tag:
            raise ValueError(f"--tag must be key=value, got '{tag}'")
        key, value = tag.split("=", 1)
        out[key] = value
    return out


def main() -> int:
    p = argparse.ArgumentParser(description="recall@k of Casper/Qdrant against exact nearest neighbours.")
    p.add_argument("--dataset", required=True, help="An ann-benchmarks style .hdf5 file (train / test / neighbors)")
    p.add_argument("--queries", help="Queries .hdf5 (its --queries-dataset). Default: the test array of --dataset, else a sample of its train.")
    p.add_argument("--k", default="10", help="Comma-separated k values (default: 10)")
    p.add_argument("--ef-search", default=EF_IS_K,
                   help="Comma-separated ef_search values: numbers, 'k' (ef_search = limit of the run, sent explicitly), "
                        "'default' (not sent: the server's choice) (default: k)")
    p.add_argument("--ef-per-k", action="store_true",
                   help="--ef-search holds one value for every k, in the same order, instead of values to try with each k")
    p.add_argument("--metric", choices=["ip", "l2", "cosine"],
                   help="Metric of the ground truth (default: the collection's)")
    p.add_argument("--normalization", choices=["true", "false"],
                   help="Whether the ground truth is over normalized vectors, as index.normalization; always so for cosine "
                        "(default: the collection's, or false without one)")
    p.add_argument("--gt", choices=["auto", "hdf5", "exact"], default="auto",
                   help="Ground truth: the HDF5 'neighbors' dataset, an exact search, or auto (default)")
    p.add_argument("--gt-cache", help="A .npy file to keep the ground truth in between runs")
    p.add_argument("--gt-only", action="store_true",
                   help="Compute the ground truth (into --gt-cache) for the largest --k and exit; needs no collection if --metric is given")
    p.add_argument("--limit-queries", type=int, default=0, help="Use at most this many queries (0 = all)")
    p.add_argument("--num-queries", type=int, default=0, help="Without a queries dataset: sample N queries from the base (0 = all)")
    p.add_argument("--query-seed", type=int, default=42, help="Seed of that sample")
    p.add_argument("--train-dataset", default="train", help="Array of the file to search over (default: train)")
    p.add_argument("--queries-dataset", default="test", help="Array of the file with the queries (default: test)")
    p.add_argument("--neighbors-dataset", help="Array of the file with the ground truth (default: neighbors, if --train-dataset is train)")
    p.add_argument("--backend", choices=["casper", "qdrant"], default="casper")
    p.add_argument("--base-url", default="http://localhost:7222")
    p.add_argument("--collection", help="Collection to search (required unless --gt-only)")
    p.add_argument("--timeout", type=float, default=30.0, help="Per-search timeout, seconds")
    p.add_argument("--json-out", help="Append one JSON line per (k, ef_search) to this file")
    p.add_argument("--tag", action="append", default=[], help="key=value recorded in every JSON line (repeatable)")
    p.add_argument("--quiet", action="store_true", help="No per-50-queries progress")
    args = p.parse_args()

    efs = ef_list(args.ef_search)
    if args.ef_per_k:
        ks = int_list(args.k)
        if len(ks) != len(efs):
            print("--ef-per-k needs as many --ef-search values as --k values", file=sys.stderr)
            return 1
        runs = [(ef, [k]) for ef, k in zip(efs, ks)]
    else:
        ks = sorted(set(int_list(args.k)))
        runs = [(ef, ks) for ef in efs]
    tags = parse_tags(args.tag)
    if not ks or min(ks) <= 0:
        print("k must be > 0", file=sys.stderr)
        return 1
    if args.gt_only and not args.gt_cache:
        print("--gt-only needs --gt-cache", file=sys.stderr)
        return 1
    if args.gt_only and not (args.metric or args.collection):
        print("--gt-only needs --metric, or a --collection to take it from", file=sys.stderr)
        return 1
    if not args.gt_only and not args.collection:
        print("--collection is required", file=sys.stderr)
        return 1
    for path in [args.dataset] + ([args.queries] if args.queries else []):
        if not os.path.isfile(path):
            print(f"File not found: {path}", file=sys.stderr)
            return 1

    # What the index ranks by, asked before anything slow.
    index_schema = None
    if args.collection:
        schema_of = casper_schema if args.backend == "casper" else qdrant_schema
        index_schema = schema_of(args.base_url, args.collection, args.timeout)
    metric = args.metric or index_schema[0]
    if metric == "cosine":
        normalization = True
    elif args.normalization is not None:
        normalization = args.normalization == "true"
    else:
        normalization = index_schema[1] if index_schema else False

    print("Loading base...", flush=True)
    base_ids, base_vecs = read_hdf5_vectors(args.dataset, args.train_dataset)
    print(f"  Base: {base_vecs.shape[0]} vectors, D={base_vecs.shape[1]}")

    # Queries: an explicit file, else the HDF5 base's test dataset, else a sample of the base.
    from_hdf5_base = False
    if args.queries:
        _, query_vecs = read_hdf5_vectors(args.queries, args.queries_dataset)
        print(f"  Queries: {query_vecs.shape[0]} from {args.queries}")
    elif hdf5_has(args.dataset, args.queries_dataset):
        _, query_vecs = read_hdf5_vectors(args.dataset, args.queries_dataset)
        from_hdf5_base = True
        print(f"  Queries: {query_vecs.shape[0]} from HDF5 dataset '{args.queries_dataset}'")
    else:
        total = base_vecs.shape[0]
        n_q = min(args.num_queries, total) if args.num_queries > 0 else total
        chosen = np.random.RandomState(args.query_seed).choice(total, size=n_q, replace=False)
        query_vecs = base_vecs[chosen]
        print(f"  Queries: {n_q} sampled from the base (query seed {args.query_seed})")

    if query_vecs.shape[1] != base_vecs.shape[1]:
        raise ValueError(f"Query dimension ({query_vecs.shape[1]}) != base dimension ({base_vecs.shape[1]})")
    all_queries = query_vecs
    if args.limit_queries > 0:
        query_vecs = query_vecs[:args.limit_queries]
    num_queries = query_vecs.shape[0]
    # No more than the base holds: that is all a search can return either.
    k_max = min(max(ks), base_vecs.shape[0])

    unit_base = has_unit_norms(base_vecs)
    order = order_of(metric, normalization, unit_base)
    print(f"  Ground truth metric={metric} normalization={normalization}"
          + (" (the base is unit vectors already)" if unit_base else ""))
    if index_schema:
        print(f"  Index        metric={index_schema[0]} normalization={index_schema[1]}")
        if order_of(*index_schema, unit_base) != order:
            print("Error: the ground truth would not rank as the index does; drop --metric and --normalization "
                  "to take them from the collection", file=sys.stderr)
            return 1

    # Ground truth, as document ids, shape (Q, >= k_max).
    neighbors = None
    if args.gt in ("auto", "hdf5"):
        # Why the file's neighbors are no ground truth for this run, if they are not.
        name = args.neighbors_dataset or "neighbors"
        neighbors = hdf5_neighbors(args.dataset, name) if from_hdf5_base else None
        file_metric = hdf5_neighbors_metric(args.dataset)
        refusal = None
        if neighbors is None:
            refusal = f"no '{name}' for these queries in the file"
        elif args.train_dataset != "train" and not args.neighbors_dataset:
            refusal = f"'{name}' holds rows of 'train', not of '{args.train_dataset}'"
        elif neighbors.shape[1] < k_max:
            refusal = f"'{name}' has {neighbors.shape[1]} columns, k={k_max} needs more"
        elif file_metric is None and args.gt == "auto":
            refusal = f"the file does not say the metric of '{name}' (no known `distance` attribute); --gt hdf5 takes it on trust"
        elif file_metric is not None and order_of(file_metric, file_metric == "cosine", unit_base) != order:
            refusal = f"'{name}' is by {file_metric}"
        if refusal and args.gt == "hdf5":
            print(f"Error: --gt hdf5: {refusal}", file=sys.stderr)
            return 1
        if refusal:
            print(f"  Not using the file's ground truth: {refusal}")
            neighbors = None
        elif file_metric is None:
            print(f"  Warning: the file does not say the metric of '{name}': taken as {metric}")

    # base_ids are 0..N-1 (read_hdf5_vectors), so a row index is a document id.
    if neighbors is not None:
        gt_source = f"hdf5:{name}"
        gt_ids = neighbors[:num_queries, :k_max]
        if args.gt_only:
            print(f"'{name}' covers k={k_max}: nothing to compute")
            return 0
    else:
        gt_source = "exact"
        meta = {
            "metric": metric,
            "normalization": normalization,
            "dataset": os.path.basename(args.dataset),
            "array": args.train_dataset,
            "count": base_vecs.shape[0],
            "dim": base_vecs.shape[1],
            # Every query of the set, before --limit-queries: a cache of R rows serves any run of no more.
            "queries_sha256": vectors_hash(all_queries),
            "queries": num_queries,
            "k": k_max,
        }
        gt_ids = load_gt_cache(args.gt_cache, meta, order, unit_base) if args.gt_cache else None
        if gt_ids is None:
            gt_ids = compute_gt(base_vecs, query_vecs, order, args.gt_cache, meta)
        if args.gt_only:
            print(f"Ground truth in {args.gt_cache}")
            return 0
    print(f"Ground truth: {gt_source}")

    fetch = fetch_casper_topk if args.backend == "casper" else fetch_qdrant_topk
    session = requests.Session()
    for ef_arg, run_ks in runs:
        for k in run_ks:
            ef = k if ef_arg == EF_IS_K else ef_arg
            label = f"recall@{k}" + (f" ef_search={ef}" if ef is not None else "")
            print(f"\n{label}", flush=True)
            recalls = np.empty(num_queries, dtype=np.float64)
            started = time.time()
            for i in range(num_queries):
                approx = fetch(session, args.base_url, args.collection, query_vecs[i], k, ef, args.timeout)
                truth = set(gt_ids[i, :k].tolist())
                recalls[i] = len(truth.intersection(approx)) / float(len(truth))
                if not args.quiet and ((i + 1) % 50 == 0 or i == num_queries - 1):
                    print(f"  {i + 1}/{num_queries}, mean so far {recalls[:i + 1].mean():.4f}", flush=True)
            elapsed = time.time() - started
            mean = float(recalls.mean()) if num_queries else 0.0
            print(f"Final {label}: {mean:.6f} over {num_queries} queries ({num_queries / max(elapsed, 1e-9):.0f} q/s)")
            if args.json_out:
                line = {
                    **tags,
                    "collection": args.collection,
                    "k": k,
                    "ef_search": ef,
                    "recall": mean,
                    "recall_min": float(recalls.min()) if num_queries else 0.0,
                    "queries": num_queries,
                    "metric": metric,
                    "normalization": normalization,
                    "gt": gt_source,
                    "seconds": round(elapsed, 3),
                }
                with open(args.json_out, "a") as f:
                    f.write(json.dumps(line) + "\n")
    session.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
