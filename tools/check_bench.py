"""Check Blood benchmark JSON from stdin against instructions per iteration."""

import json
import math
import os
from pathlib import Path
import subprocess
import sys


def main():
    compiler = os.environ.get("BLOOD_CC", "clang")
    print(subprocess.check_output([compiler, "--version"], text=True).splitlines()[0])
    path = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).with_name("bench-baseline.json")
    baseline = json.loads(path.read_text())
    report = json.load(sys.stdin)
    if not report["ok"] or not baseline:
        sys.exit("Benchmark run failed or baseline is empty")
    missing = set(baseline)
    errors = []
    skipped = []
    for row in report["benchmarks"]:
        name = row["name"]
        missing.discard(name)
        for metric in ("allocs_per_iter", "buffer_copies_per_iter"):
            value = row["stats"][metric]
            if value != 0:
                errors.append(f"{name} {metric} = {value}, expected zero")
        count = (row.get("hw") or {}).get("instr_per_iter")
        if count is None:
            skipped.append(name)
            print(f"{name} instruction check skipped (no hardware counters)")
        elif name in baseline:
            limit = baseline[name] * 1.03
            print(f"{name} {count:.2f} instructions/iter, limit {limit:.2f}")
            if not math.isfinite(count) or count > limit:
                errors.append(f"{name} exceeds instruction baseline by more than 3%")
    if skipped and (summary := os.getenv("GITHUB_STEP_SUMMARY")):
        with open(summary, "a", encoding="utf-8") as stream:
            print("Instruction counts unavailable for " + ", ".join(skipped), file=stream)
    errors.extend(f"Missing benchmark {name}" for name in sorted(missing))
    if errors:
        sys.exit("\n".join(errors))


if __name__ == "__main__":
    main()
