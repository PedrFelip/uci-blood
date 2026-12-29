# Roadmap

| Version | Delivers |
|---|---|
| 0.1 | Own repository, CI and docs, with the parser's existing behavior |
| 0.2 | Complete `info`: `seldepth`, `nps`, `hashfull`, `tbhits`, `wdl`, `currmove`, `currmovenumber`, `cpuload`, `string`, `refutation`, `currline` |
| 0.3 | Every engine message (`id`, `option`, `uciok`, `readyok`, `copyprotection`, `registration`) and one `parse(line)` that returns its type |
| 0.4 | GUI commands, read and written: `position`, `go`, `setoption` and the rest |
| 0.5 | Transcripts from other engines, fuzzing, performance limits in CI |
| 1.0 | Stable, documented API |

A client that starts and controls an engine is out of scope until after 1.0.
