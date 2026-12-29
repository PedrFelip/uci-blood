# uci-blood

A parser for the [Universal Chess Interface](https://backscattering.de/chess/uci/)
written in [Blood](https://github.com/anomalyco/blood). It reads engine output
without allocating heap memory.

Version 0.1 reads `info` and `bestmove`. The [roadmap](docs/roadmap.md) covers
the rest of the protocol. Blood is pre-alpha, so this package pins 0.0.26, and
its API can change before 1.0.

## Install

```sh
blood pkg add github:PedrFelip/uci-blood@v0.1.0 --name uci
```

## Use

Pass one complete line. Both functions return an option.

```blood
let line = "info depth 24 score cp -37 pv e2e4 e7e5"
if uci.parse_info(line) is .Some(info) {
    // info.depth == 24, info.score is .Some(.Cp(-37))
    if info.pv is .Some(pv) {
        let moves = line[pv.start..pv.end] // "e2e4 e7e5"
    }
}
```

The PV, best move and ponder move are byte ranges into your line, with an
exclusive end, so keep the line while you use them.

## Behavior

`parse_info`

- Reads depth, MultiPV rank, score, bound, nodes, time and PV. Depth defaults
  to 0 and rank to 1.
- Skips every other field, including `seldepth`, `nps`, `hashfull`, `tbhits`
  and `wdl`. Version 0.2 adds these.
- Returns `.None` for an invalid depth, rank or score, a second score, or a
  bound with no score before it.
- Ignores malformed `nodes` and `time` values and keeps the rest of the line.
- Stops at `string`. Everything after `pv` is returned as is.

`parse_bestmove`

- Accepts coordinate moves, `0000` and `(none)`.
- Keeps a valid best move when the ponder move is malformed.

Neither function checks whether moves are legal.

## Develop

```sh
blood check
blood lint
blood test
blood test --seeds 256 # property tests only
blood bench
```

`fixtures/*.uci` holds four Stockfish 19 searches and two handwritten files of
edge cases. `fixtures/*.expected` holds the parser's reviewed output, which was
checked against [EngineRoom](https://github.com/PedrFelip/EngineRoom)'s Rust
parser. To capture new searches, run `python3 tools/capture.py /path/to/stockfish`.
Results vary between runs, so review the fixtures and update the expected output.

## License

[MIT](LICENSE)
