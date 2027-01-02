# uci-blood

A parser for the [Universal Chess Interface](https://backscattering.de/chess/uci/)
written in [Blood](https://github.com/anomalyco/blood). It parses individual engine lines
without allocating heap memory.

The 1.0 source API has two packages. Use `uci` for commands, messages,
batches and protocol state without I/O. Add `uci_client` for real engines,
scripted replay, pools and parallel transcripts. See the [API contract](docs/api.md)
and [roadmap](docs/roadmap.md).

## Try this checkout

Use Blood 0.0.26 and run `blood pkg fetch`, then `blood test` at the workspace
root. The examples below use the 1.0 sources. This checkout does not require a
release tag. The older v0.1.0 tag has a different API.

## Use

Pass a complete line as `[u8]`. A `str` also works. This example runs in a Blood test.

```blood
let line = "info depth 24 score cp -37 pv e2e4 e7e5"
let assert .Some(info) = uci.parse_info(line)
assert info.depth == 24 && info.kind == .Cp && info.score == -37
assert info.has(.Pv)
let moves = info.pv.of(line)
assert (std.text.from_utf8_slice(moves) ?? "") == "e2e4 e7e5"
```

Ranges borrow no storage. Keep the original line and call `range.of(line)` to
read bytes between its start and exclusive end.

Write commands to a buffer you reuse, then send it to the engine:

```blood
let out = std.bytes.Bytes.with_capacity(256)
uci.write_command(mut out, .Position { fen: "", moves: "e2e4 e7e5" })?
uci.write_command(mut out, .Go(.{ wtime: .Some(60000), btime: .Some(58000) }))?
assert out.to_str()? == "position startpos moves e2e4 e7e5\ngo wtime 60000 btime 58000\n"
let assert .Some(.SetOption { name, value }) = uci.parse_command("setoption name Hash value 128")
assert (std.text.from_utf8_slice(name) ?? "") == "Hash" && value.is_some()
```

## Behavior

All parsers accept non-UTF-8 bytes, split on bytes 0 through 32, and reject
lines longer than 4,294,967,295 bytes. See the [migration notes](CHANGELOG.md).

`uci.parse(line) -> Option<uci.Message>` returns `.None` for unknown messages
or invalid required fields. Match the payload as in this example.

```blood
let line = "  id name Stockfish  19\r\n"
let assert .Some(.IdName(name)) = uci.parse(line)
assert (std.text.from_utf8_slice(name.of(line)) ?? "") == "Stockfish  19"
```

- `.Info(Info)` and `.BestMove(BestMove)` follow the specialized parsers below.
- `.IdName(Range)` and `.IdAuthor(Range)` preserve internal spacing and require
  nonempty text. `.UciOk` and `.ReadyOk` stand alone.
- `.CopyProtection(Status)` and `.Registration(Status)` require exactly one
  status word (`.Checking`, `.Ok` or `.Error`).
- `.Option(EngineOption)` requires a nonempty name before the first `type`
  token and a known kind (`.Spin`, `.Check`, `.Button`, `.String` or `.Combo`).
  Read `name` and `default_value` as ranges. Missing defaults are empty.
  String defaults take the rest of the line, including literal `<empty>`.
  Spin limits `min` and `max` are optional signed 32-bit values.
  Malformed limits are ignored. The parser does not enforce min <= max.
  Combo defaults end at the first `var`. Copy `o.choices` into a local
  `c` and call `c.next(line)` with the original line until it returns
  `.None`. A length mismatch returns None without advancing. The cursor cannot
  detect substitutions of equal length. Each nonempty choice is a range and may contain spaces.

`parse_info` returns a 64-byte record.

- Depth defaults to 0 and MultiPV rank to 1. Use `has(.Depth)`, `has(.Multipv)`
  and the other field flags to distinguish defaults from reported values.
- A score has a signed value, a kind (`.None`, `.Cp` or `.Mate`) and a bound.
  Invalid depth, rank or score, rank zero, repeated scores or bounds, and
  bounds before a score reject the line.
- Optional fields include seldepth, nodes, nps, hashfull, tbhits, time and
  the win/draw/loss triple. Malformed values leave the next keyword available.
  Repeated fields keep their last valid value.
- Unknown words are skipped. `string` ends parsing. `pv` captures the trimmed
  remainder, preserving internal spacing. An empty PV is absent.

`parse_info_extra` scans independently for currmove, currmovenumber, cpuload,
refutation, currline with optional CPU number, and text after `string`.
Missing values use zero or empty ranges. Move lists stop at the first
non-coordinate token. A PV ends this scan too.

`parse_bestmove`

- Accepts coordinate moves, `0000` and `(none)`.
- Keeps a valid best move when the ponder move is malformed.

`parse_command`

- Borrows names, values, FENs and move lists from the line, with inner spacing kept.
  An empty FEN is the start position. An empty move list is absent.
- Rejects a `position` with a malformed move and a `go` with a malformed limit,
  because dropping either would change the search. `go` skips unknown words.
- Tells an empty option value (`.Some("")`) from no value (`.None`, a button).
- Rejects a line feed or carriage return inside the command.

`write_command`

- Appends one line ending in a line feed. It allocates only if the buffer has to grow.
- Fails with `InvalidCommand`, leaving the buffer unchanged, when the text would not
  read back the same: an empty name, separators at either end, a line break, a
  malformed move, or `value`, `code` or `moves` as a word that would end the text early.

Nothing here checks whether moves are legal or a FEN is valid.

## Client

`client/` is a second package, `uci_client`. It starts an engine and exchanges lines
with it. The search API uses the session reducer. `Connection` is linear, so code that forgets
to close an engine doesn't compile.

```blood
provide { uci_client.Engine.Live, std.sys.SystemProcess } {
    let c = uci_client.Engine.start(uci_client.Command.new("stockfish"))?
    defer { let _ = uci_client.Engine.close(move c, 1_000_000_000) }
    uci_client.handshake(mut c, 1, 5_000_000_000)?
    let result = uci_client.search(mut c, "position startpos", "go depth 8",
        5_000_000_000, 500_000_000, .None)?
    assert !result.best.is_empty()
}
```

The caller owns the connection. Use one task per engine. Do not mix manual
commands with handshake, negotiate and search. Pass complete lines without CR, LF or NUL.
The handshake sets Threads before isready unless the count is zero. Search
keeps one owned line and Info per MultiPV rank. An absent ponder is empty.
A timeout or cancellation attempts stop and waits for bestmove for the grace
interval. Close on failure. Only a drained search can be reused. Deadlines
and grace periods are in nanoseconds. Cleanup requires the owner to run its
deferred close. Abrupt host termination and detached helpers are outside
the process group guarantee.

To read the engine's identity and options, or to set more than Threads, call
`negotiate` instead of `handshake`:

```blood
let info = uci_client.negotiate(mut c, [
    uci_client.OptionSetting { name: "Hash", value: .Some("256"), missing: .Fail }
    uci_client.OptionSetting { name: "MultiPV", value: .Some("3"), missing: .Fail }
    uci_client.OptionSetting { name: "UCI_ShowWDL", value: .Some("true"), missing: .Skip }
], 5_000_000_000)?
let shows_wdl = !info.skipped.contains("UCI_ShowWDL")
```

Each setting says what happens when the engine doesn't announce it. `.Fail`
stops with `MissingOption` before any option is sent. `.Skip` leaves it out and
lists its name in `info.skipped`. The [contract](docs/api.md#negotiated-handshake)
has the details.

To run the optional real-engine smoke test, set UCI_STOCKFISH to the executable
path and run `bash tools/stockfish_smoke.sh`. The script requires an executable.

In tests, provide `uci_client.Engine.Replay(script)` instead: no process runs, and
time is virtual. The [plan](docs/plans/0.6-client.md) lists the rules and limits.

## Develop

```sh
blood pkg fetch
blood check
bash tools/check_api.sh
blood lint
blood test
blood test --seeds 256 # property tests only
blood bench tools --hw --json | python3 tools/check_bench.py
blood bench bench --hw --json | python3 tools/check_bench.py bench/baseline.json
tools/compare.sh # local Strobe control and comparison, outside CI
taskset -c 2 target/speed # alternating corpus timing after compare.sh
```

`fixtures/*.uci` holds four Stockfish 19 searches and two handwritten files of
edge cases. `fixtures/*.expected` holds the parser's reviewed output, which was
checked against [EngineRoom](https://github.com/PedrFelip/EngineRoom)'s Rust
parser. To capture new searches, run `python3 tools/capture.py /path/to/stockfish`.
Results vary between runs, so review the fixtures and update the expected output.

## Streams and sessions

Feed arbitrary byte chunks into a [reusable batch](docs/plans/0.5-stream.md).
Ranges are relative to individual lines. Keep the batch until you have
consumed the messages and their text. Call `finish` once at end of input.

The [session reducer](docs/plans/0.5-session.md) returns a phase and an
effect for each event. A stop request leaves the search pending until
`bestmove`, exit or timeout. The caller supplies deadlines. Run
`blood pkg fetch` before testing to fetch the tools-only model checker.

## Parallel work

Provide `std.tasks.PoolTasks` and an Engine layer. Call
`pool.run(command, jobs)` with a `uci_client.Pool` and a slice of
`uci_client.Job { position, go }` values. Each job uses complete UCI lines
without terminators. Set positive `cpu` and `threads` with threads at most
cpu. The pool starts at most floor(cpu / threads) concurrent engines and
sets the Threads option of each engine to `threads`.
The budget assumes the engine honors that option. It does not enforce an OS
CPU quota. Each handshake and each search has its own `timeout_ns`.
`grace_ns` applies separately to stopping a search and closing the engine.

The shared queue holds one index per job. Results retain input order. A
failed job returns its error and retires that engine. Workers reuse healthy
engines, so searches can share hash tables. Invalid limits fail the whole
call, even for an empty queue.

For offline data, `uci_client.parse_transcript(bytes, workers)` needs only
Tasks. It rejects zero workers, borrows input until the tasks join and
returns owned batches in input order. A long line stays in one batch.


## License

[MIT](LICENSE)
