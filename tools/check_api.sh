#!/usr/bin/env bash
set -euo pipefail
# The map covers type names and function signatures. Review fields and
# variants in source when changing a public type.
blood map --sig 'uci.*' 'uci_client.*' --limit 1000 |
  sed -n 's/^  pub /pub /p' | LC_ALL=C sort |
  diff -u docs/public-api.txt -
