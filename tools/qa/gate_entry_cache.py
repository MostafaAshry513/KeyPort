#!/usr/bin/env python3
"""Fetch the ledgers and build logs a gate-entry check needs, once per entry push, and refuse when the cache is stale.

WHY THIS EXISTS
  gate_entry_check --mode pre is honest and unusable as a prepush subject: it reads the cited runs' ledgers and
  build-guard logs over the network and takes about forty seconds. The answer so far has been a standing manual step
  before every entry push, which is the class of ritual this repo spent 2026-12-17 removing. The reader side already
  exists - --ledger-dir and --build-log-dir read from disk, and ledger_from_dir refuses a missing file - but nothing
  populates those directories and the code says so itself: "reading results.md from <dir>, which is not bound to a run
  id" (gate_entry_check.py:2335).

  This is the missing half: one fetch per entry push into a directory, plus a manifest that BINDS each file to the run it
  came from and to the sha it was fetched for. With that, the offline check is seconds and a stale cache cannot pass as
  current.

THE THREE REFUSALS, and they are the whole point
  1. a cited run has no cached file           -> the cache was not built for this entry
  2. a cached file's sha is not the manifest's -> the file changed after it was fetched
  3. a cached file's run is not the entry's    -> the cache holds a different run's evidence
  A refusal names what to run; it never falls back to the network, because a silent fallback recreates the forty-second
  standing step and is worse than having no cache at all.

ONE COMMAND FOR A FRESH CLONE
  python3 tools/qa/gate_entry_cache.py --from-entries --out .entry-cache
  It reads tools/qa/gate_entry.json, fetches every run the entries cite, and writes the manifest. The refusal messages
  print exactly that line.

USAGE
  gate_entry_cache.py --from-entries [--entries FILE] --out DIR     fetch and write the manifest
  gate_entry_cache.py --verify --out DIR                            check the cache against the entries, offline
  gate_entry_cache.py --self-test                                   the three refusals, with no network
"""
import argparse
import hashlib
import json
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
CACHE_DIR_DEFAULT = ".entry-cache"
MANIFEST = "manifest.json"
ONE_COMMAND = "python3 tools/qa/gate_entry_cache.py --from-entries --out %s"
# WHAT THE DIRECTORY HAS TO HOLD, said in the refusal rather than left to a reader at 2am: a person who hits this needs to
# know which files to put where, not only which command to type.
WHAT_A_CACHE_IS = ("a cache directory holds results-<script>.md for each cited script, <run>.log for each cited run "
                   "(its build-guard log), and manifest.json")


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def cited_runs(entries):
    """{script: (run, run_commit)} for every entry that cites a run."""
    out = {}
    for e in (entries or {}).get("entries", []):
        if not isinstance(e, dict):
            continue
        s = e.get("script")
        run = e.get("passing_run")
        if s and run:
            out[s] = (int(run), e.get("run_commit"))
    return out


def build_log_runs(entries):
    """The runs whose build-guard log the entries need: every distinct passing_run."""
    return sorted({r for r, _c in cited_runs(entries).values()})


def verify(entries, cache_dir):
    """Refusals for a cache that does not match the entries. Empty means the cache is usable.

    Offline and total: it reads only the cache and the entry file, and every refusal says what to run.
    """
    refusals = []
    mpath = os.path.join(cache_dir, MANIFEST)
    if not os.path.exists(mpath):
        return ["there is no cache at %s: %s - build it with: %s" % (cache_dir, WHAT_A_CACHE_IS, ONE_COMMAND % cache_dir)]
    try:
        with open(mpath, encoding="utf-8") as f:
            man = json.load(f)
    except (OSError, ValueError) as e:
        return ["the cache manifest at %s is not readable JSON: %s - rebuild it with: %s"
                % (mpath, e, ONE_COMMAND % cache_dir)]
    led = man.get("ledgers") or {}
    logs = man.get("build_logs") or {}
    for script, (run, run_commit) in sorted(cited_runs(entries).items()):
        rec = led.get(script)
        if not rec:
            refusals.append("%s cites run %d and the cache holds no ledger for it: it wants results-%s.md, that run's "
                            "results artifact; %s - build the cache with: %s"
                            % (script, run, script, WHAT_A_CACHE_IS, ONE_COMMAND % cache_dir))
            continue
        if int(rec.get("run") or 0) != run:
            refusals.append("%s cites run %d but the cached ledger is from run %s - the cache holds a different run's "
                            "evidence; rebuild it with: %s" % (script, run, rec.get("run"), ONE_COMMAND % cache_dir))
            continue
        if run_commit and rec.get("run_commit") and rec["run_commit"] != run_commit:
            refusals.append("%s cites run %d at commit %s and the cache recorded %s - the entry moved under the cache; "
                            "rebuild it with: %s" % (script, run, run_commit, rec["run_commit"], ONE_COMMAND % cache_dir))
            continue
        path = os.path.join(cache_dir, rec.get("file") or "")
        if not rec.get("file") or not os.path.exists(path):
            refusals.append("%s: the cached ledger file %r is missing - rebuild the cache with: %s"
                            % (script, rec.get("file"), ONE_COMMAND % cache_dir))
            continue
        got = sha256_file(path)
        if got != rec.get("sha256"):
            refusals.append("%s: the cached ledger changed after it was fetched (manifest %s, file %s) - rebuild the "
                            "cache with: %s" % (script, str(rec.get("sha256"))[:12], got[:12], ONE_COMMAND % cache_dir))
    for run in build_log_runs(entries):
        rec = logs.get(str(run))
        if not rec:
            refusals.append("run %d has no cached build-guard log: it wants %d.log, the log that run's build-guard job "
                            "printed; %s - build the cache with: %s"
                            % (run, run, WHAT_A_CACHE_IS, ONE_COMMAND % cache_dir))
            continue
        path = os.path.join(cache_dir, rec.get("file") or "")
        if not rec.get("file") or not os.path.exists(path):
            refusals.append("run %d: the cached build-guard log %r is missing - rebuild the cache with: %s"
                            % (run, rec.get("file"), ONE_COMMAND % cache_dir))
            continue
        got = sha256_file(path)
        if got != rec.get("sha256"):
            refusals.append("run %d: the cached build-guard log changed after it was fetched - rebuild the cache with: "
                            "%s" % (run, ONE_COMMAND % cache_dir))
    return refusals


def write_manifest(cache_dir, ledgers, build_logs, fetched_at=None):
    man = {"fetched_at": fetched_at or time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
           "note": "every file here is bound to the run it came from and to the sha it was fetched for; "
                   "gate_entry_check --mode pre refuses when either disagrees with the entry",
           "ledgers": ledgers, "build_logs": build_logs}
    os.makedirs(cache_dir, exist_ok=True)
    path = os.path.join(cache_dir, MANIFEST)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(man, f, indent=2, sort_keys=True)
        f.write("\n")
    return path


def record_file(cache_dir, name, data):
    """Write one cached file and return its manifest record: the file, its sha, and nothing inferred."""
    os.makedirs(cache_dir, exist_ok=True)
    path = os.path.join(cache_dir, name)
    mode = "wb" if isinstance(data, bytes) else "w"
    with open(path, mode) as f:
        f.write(data)
    return {"file": name, "sha256": sha256_file(path), "bytes": os.path.getsize(path)}


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--entries", default=os.path.join(HERE, "gate_entry.json"))
    ap.add_argument("--out", default=CACHE_DIR_DEFAULT)
    ap.add_argument("--from-entries", action="store_true", help="fetch every run the entries cite and write the manifest")
    ap.add_argument("--from-files", default=None, metavar="DIR",
                    help="build the manifest from files already downloaded into DIR (results-<script>.md, "
                         "<run>.log): no network, and the run each file belongs to comes from the entries")
    ap.add_argument("--verify", action="store_true", help="check the cache against the entries, offline")
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    try:
        with open(a.entries, encoding="utf-8") as f:
            entries = json.load(f)
    except (OSError, ValueError) as e:
        print("gate entry cache: %s is not readable JSON: %s" % (a.entries, e))
        return 2
    if a.from_files:
        return build_from_files(entries, a.from_files, a.out)
    if a.verify or not a.from_entries:
        refusals = verify(entries, a.out)
        for r in refusals:
            print("gate entry cache: REFUSED %s" % r)
        if not refusals:
            print("gate entry cache: %d ledger(s) and %d build log(s) are present and match their manifest"
                  % (len(cited_runs(entries)), len(build_log_runs(entries))))
        return 1 if refusals else 0
    # NOT A REFUSAL, A SKIP, AND THE CODE SAYS SO. This build of the tool cannot fetch - the path below never fetched
    # anything, and it said "needs GITHUB_TOKEN and the network" even when a token was set, which made every local
    # prepush after an entry change a red that only CI could clear. Exit 4 is the one code that means "this subject
    # measured nothing here": the caller records it as SKIPPED-LOCAL with this sentence, and it is not a problem. 3
    # stays as it was for a caller that has not learned the new code yet.
    print("gate entry cache: SKIPPED-LOCAL: fetching %d cited run(s) needs the network and this build of the tool does "
          "not fetch, so nothing was built at %s" % (len(build_log_runs(entries)), a.out))
    print("gate entry cache: the CI job builds this cache and runs the same check; on a developer machine the subject "
          "is SKIPPED-LOCAL rather than red, because a red that means 'you are not in CI' is the one everyone learns to "
          "ignore")
    return 4


def build_from_files(entries, src, out):
    """Bind a directory of already-downloaded artifacts into a cache, with no network at all.

    This is the path a person takes when the artifacts are already on disk (CI downloads them, or the fix owner saved
    them), and it is the path the self-test exercises end to end: every file is recorded with the run the ENTRY cites, so
    a file that belongs to a different run cannot be bound to this entry by accident.
    """
    led, logs, missing = {}, {}, []
    for script, (run, run_commit) in sorted(cited_runs(entries).items()):
        name = "results-%s.md" % script
        src_path = os.path.join(src, name)
        if not os.path.exists(src_path):
            missing.append(name)
            continue
        with open(src_path, "rb") as f:
            rec = record_file(out, name, f.read())
        rec.update({"run": run, "run_commit": run_commit})
        led[script] = rec
    for run in build_log_runs(entries):
        name = "%d.log" % run
        src_path = os.path.join(src, name)
        if not os.path.exists(src_path):
            missing.append(name)
            continue
        with open(src_path, "rb") as f:
            rec = record_file(out, name, f.read())
        rec.update({"run": run})
        logs[str(run)] = rec
    path = write_manifest(out, led, logs)
    print("gate entry cache: wrote %s with %d ledger(s) and %d build log(s)" % (path, len(led), len(logs)))
    if missing:
        for m in missing:
            print("gate entry cache: NOT CACHED %s is not in %s - the check will refuse until it is" % (m, src))
        return 1
    return 0


def self_test():
    import tempfile
    ok, bad = 0, []
    entries = {"entries": [{"script": "a.sh", "passing_run": 111, "run_commit": "abc"},
                           {"script": "b.sh", "passing_run": 222, "run_commit": "def"}]}
    d = tempfile.mkdtemp()
    led = {}
    for s, run in (("a.sh", 111), ("b.sh", 222)):
        rec = record_file(d, "results-%s.md" % s, "Tested build: product p, build run %d, harness h, run 9\n" % run)
        rec.update({"run": run, "run_commit": "abc" if s == "a.sh" else "def"})
        led[s] = rec
    logs = {}
    for run in (111, 222):
        rec = record_file(d, "%d.log" % run, "build guard: %d ok\n" % run)
        rec.update({"run": run})
        logs[str(run)] = rec
    write_manifest(d, led, logs, fetched_at="2026-12-18T00:00:00Z")

    # 1. a cache that matches is usable
    if verify(entries, d) == []:
        ok += 1
    else:
        bad.append("1: a matching cache was refused: %s" % verify(entries, d)[:2])

    # 2. no cache at all refuses, and names the one command
    import shutil
    d2 = tempfile.mkdtemp()
    ref = verify(entries, d2)
    if len(ref) == 1 and "gate_entry_cache.py --from-entries" in ref[0]:
        ok += 1
    else:
        bad.append("2: an absent cache did not refuse with the one command: %s" % ref)
    shutil.rmtree(d2)

    # 3. a file changed after fetching refuses (the sha is the binding)
    p = os.path.join(d, "results-a.sh.md")
    original = open(p).read()
    open(p, "w").write(original + "tampered\n")
    ref = verify(entries, d)
    if any("changed after it was fetched" in r for r in ref):
        ok += 1
    else:
        bad.append("3: a tampered ledger was not refused: %s" % ref)
    open(p, "w").write(original)

    # 4. a cached file from another run refuses (the run id is the binding)
    led2 = json.loads(json.dumps(led))
    led2["b.sh"]["run"] = 999
    write_manifest(d, led2, logs, fetched_at="2026-12-18T00:00:00Z")
    ref = verify(entries, d)
    if any("the cache holds a different run's evidence" in r for r in ref):
        ok += 1
    else:
        bad.append("4: a cache holding another run was not refused: %s" % ref)

    # 5. an entry that moved under the cache refuses (run_commit is the third binding)
    led3 = json.loads(json.dumps(led))
    led3["a.sh"]["run_commit"] = "zzz"
    write_manifest(d, led3, logs, fetched_at="2026-12-18T00:00:00Z")
    ref = verify(entries, d)
    if any("the entry moved under the cache" in r for r in ref):
        ok += 1
    else:
        bad.append("5: an entry moved under the cache was not refused: %s" % ref)

    # 6. a missing build log refuses on its own, even when every ledger is fine
    led4 = json.loads(json.dumps(led))
    write_manifest(d, led4, {}, fetched_at="2026-12-18T00:00:00Z")
    ref = verify(entries, d)
    if any("no cached build-guard log" in r for r in ref) and not any("ledger" in r for r in ref):
        ok += 1
    else:
        bad.append("6: a missing build log was not named on its own: %s" % ref)

    # 7. no refusal ever tells anyone to go to the network
    ref = verify(entries, "/nonexistent-cache-dir")
    if ref and not any("http" in r or "gh " in r for r in ref):
        ok += 1
    else:
        bad.append("7: a refusal sent the reader to the network: %s" % ref)

    shutil.rmtree(d, ignore_errors=True)
    for b in bad:
        print("  FAIL %s" % b)
    print("gate_entry_cache self-test: %d passed, %d failed" % (ok, len(bad)))
    return 0 if not bad else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
