# Roadmap

Each version ships one layer of the [architecture](design.md) and has a gate it
must pass before release.

| Version | Layer | Delivers | Gate |
|---|---|---|---|
| 0.1 ✅ | | Own repository, CI and docs | Existing behavior unchanged |
| [0.2](plans/0.2-info.md) ✅ | `scan`, `info` | Byte input, SIMD token scanner, 64-byte `Info` with `seldepth`, `nps`, `hashfull`, `tbhits` and `wdl`, plus the rarer fields as ranges | At most 160 ns per captured Stockfish line on the reference machine, 0 heap allocations, every difference from 0.1 listed |
| [0.3](plans/0.3-message.md) ✅ | `message` | `parse(line)` and every engine message: `id`, `option`, `uciok`, `readyok`, `copyprotection`, `registration` | 0 allocations, fuzzing finds no traps |
| [0.4](plans/0.4-command.md) ✅ | `command` | Read and write `position`, `go`, `setoption` and the other GUI commands | Written commands read back to the same value |
| [0.5](plans/0.5-stream.md) ✅ | `stream`, `session` | Batches from arbitrary byte chunks, and the protocol state machine | Same result for any chunk split, [session model](plans/0.5-session.md) reported as `Proved` under fair completion |
| [0.6](plans/0.6-client.md) | `uci_client` | Start and control one engine, with timeouts, cancellation and a replay engine for tests | No process left behind on any exit path |
| [0.7](plans/0.7-pool.md) ✅ | `uci_client` | Engine pool and parallel transcript reading | Pool never exceeds its limits, output keeps input order |
| [1.0](plans/1.0-api.md) | Both packages | Other engines and a [stable API](api.md) | Offline captures agree and the public signature check passes |

From 0.2, CI rejects allocations, buffer copies, missing benchmarks and instruction
counts over 3% above baseline when hardware counters are available. It
doesn't check wall-clock time, which varies too much on shared runners.
