#!/usr/bin/env bash
set -euo pipefail
export UCI_STOCKFISH="${UCI_STOCKFISH:-$(command -v stockfish || true)}"
if [[ ! -x "$UCI_STOCKFISH" || -d "$UCI_STOCKFISH" ]]; then
  echo "Set UCI_STOCKFISH to a Stockfish executable" >&2
  exit 1
fi
echo "Live integration using $UCI_STOCKFISH"
BLOOD_NO_VERDICT_CACHE=1 blood test -k 'live shell engine and optional external integration'
