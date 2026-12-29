#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p target
blood build uci_tools.speed.main -o target/speed
strobe=(bunx @hona/strobe@0.44.0)
if [[ -n ${STROBE:-} ]]; then strobe=("$STROBE"); fi
base="./target/speed v01 20000"
head="./target/speed v02 20000"
"${strobe[@]}" run --aa --head "$base" --pairs 20 --json > target/control.json
"${strobe[@]}" run --base "$base" --head "$head" --pairs 20 --require-verdict --json > target/comparison.json
python3 - <<'PY'
import json
for name, expected in [("control", "same"), ("comparison", "better")]:
    with open(f"target/{name}.json") as f:
        primary = json.load(f)["series"][0]["primary"]
    print(name, primary)
    if primary["metric"] != "cpu.work" or primary["verdict_kind"] != expected:
        raise SystemExit(f"{name} expected {expected}")
PY
