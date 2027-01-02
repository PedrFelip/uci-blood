# Design

## Intent

Be a good UCI library in Blood that works on its own: first the fastest, most
tolerant parser we can write, then a safe way to control engines. It started in
EngineRoom, whose Rust parser stayed because calling Blood from Rust cost more
than it saved.

## Goals

- Cover the whole protocol, in both directions.
- Read a line without heap allocations.
- Keep a usable score or move when other fields are unknown or malformed.
- Use a Blood feature only where it pays for itself in speed, safety or tests.

## Non-goals

- Move legality, board state and evaluation policy.
- C or Rust bindings. That bridge stays in EngineRoom.
- Parsing one line on several threads. A line takes about 150 ns, less than
  handing it to another thread.

## Layers

```text
uci_client   processes, timeouts, cancellation, pool    needs host access
───────────────────── package boundary ─────────────────────
session      which messages are valid now               pure state machine
stream       byte chunks → batches of messages          reused buffers
message      parse(line)         command: write bytes   0 allocations
scan         where each word starts and ends            SIMD
```

`uci` keeps `caps: []`: no layer in it can touch files, processes, threads or the
clock. `uci_client` lives in the same repository as a second package. Each layer
uses only the ones below it.

API approaches considered:

1. `scan` and `message` only. Smallest, but every caller has to rebuild
   buffering and protocol state.
2. The full core, with the client as a separate package. **Chosen.**
3. One package. Parser-only users would also get code that starts processes.

## Data-oriented design

Start from the data. The engine sends bytes in chunks, most lines are `info`,
and callers mostly want the latest score per MultiPV rank and the best move.

### Decisions and evidence

Prototype results on 68 captured Stockfish 19 `info` lines, Ryzen 5 3600X, Blood
0.0.26. The batch rows repeat them 2,000 times (19 MB). Prototypes skip some
malformed-input handling. The local Clang 23.1.5 has a known optimizer bug, so
repeat these on another version before relying on small differences.

| Question | Result | Decision |
|---|---|---|
| `str` or bytes? | 250 → 173 ns | Take `[u8]`. A `str` still works at the call site |
| Final 0.1 → 0.2, median ns/line | 246.20 → 152.37, 247.33 → 153.20, 245.98 → 152.47 | All three runs below 160 ns |
| Final 0.2, best ns/line | 150.05, 150.80, 150.42 | Full checksums, including WDL and bounds |
| Strobe 0.44.0, cpu.work | −37.84% (95.16% CI −38.01% to −37.68%) | Better, A/A same (+0.05%, CI −0.23% to +0.25%) |
| Scalar or SIMD scan? | 173 → 124 ns, or 142 ns reading all fields | 32-byte whitespace mask |
| Guess the field order? | 142 → 139 ns | No, too little for the extra code |
| Record size | 104 → 64 bytes, with more fields | One cache line |
| Write rows or columns while parsing? | 147 or 170 ns | Rows |
| Latest line per rank: map, rows or columns? | 36–41, 10 or 10 ns at 8 ranks | Rows, guessing index `rank - 1` before a scan |
| Sum one field over rows or columns? | 3.2 or 0.29 ns per row | Columns for analysis, on request |
| Send messages across threads one by one or in 32s? | 268 or 7.5 ns each | Batches only |
| Parse a large transcript on 1, 6 or 12 threads? | 147, 26 or 22 ns | Split by chunk, from 0.7 |

Final measurements used the same CPU, Blood and Clang versions as the prototype.
Each run alternated 60 rounds of 500 passes per parser on CPU 2. Strobe used
20 pairs per experiment and 20,000 passes per process over the same 68 lines.
The three parser benchmarks recorded no allocations or buffer copies.

### What changes in the code

**`Info` becomes plain data.** Version 0.1 had five `Option` fields that each carry a
tag and padding. The new record holds integers and one `seen` bitset, with the
largest fields first:

```blood
@derive(Copy, std.SoA)
pub struct Info {
    pub nodes: u64 = 0
    pub nps: u64 = 0
    pub tbhits: u64 = 0
    pub score: i32 = 0     // centipawns or mate distance, see `kind`
    pub time_ms: u32 = 0
    pub pv: Range = .{}    // two u32 offsets into the input line
    pub depth: u16 = 0
    pub seldepth: u16 = 0
    pub multipv: u16 = 1
    pub hashfull: u16 = 0
    pub wdl: [u16; 3] = [0, 0, 0]
    pub seen: u16 = 0      // which fields were present
    pub kind: ScoreKind = .None
    pub bound: Bound = .Exact
}
```

`info.has(.Nodes)` reads the bitset, so callers can still tell a missing field from
a zero. A value too large for its field counts as malformed.

**Hot and cold data split.** Rare or variable-length data (`string`, `refutation`,
`currline`, option choices) stays out of `Info` and is stored as ranges.

**Commands hold slices.** A `Command` is used at once, and a writer takes its name,
value, FEN and moves from different buffers, which offsets into one line can't
express. Slices also make `==` compare contents. The compiler rejects code that keeps
a command longer than its text. See the [0.4 plan](plans/0.4-command.md).

**A batch is a set of tables, not a list of mixed objects.**

```text
Batch
  text     the received bytes, owned once
  tape     message order: (kind, index)
  infos    [Info]          64 bytes each
  others   [Message]       everything else
```

Loops over evaluations read only `infos`. Clearing a batch keeps its memory, so a
warmed-up stream stops allocating. Ranges are offsets, so moving a batch to
another thread moves four buffers and copies no text.

**Columns are a conversion.** `infos` can become `Info.SoA` for analysis over many
rows. The live path never pays for it.

## Concurrency

Blood uses structured concurrency, not `async`/`await`: functions block, a scope
owns its tasks, and leaving the scope cancels and joins them. All of it lives in
`uci_client`. The rules:

1. **The protocol does no I/O.** `session` takes messages and returns what to
   send or report. It runs the same under a real engine, a replay or a model
   checker.
2. **One task owns each engine:** its process, buffers and `session`. Nothing is
   shared, so there are no locks. Others talk to it through bounded channels.
3. **Batch what has arrived, never wait to fill a batch.** One read becomes one
   batch, so a busy engine gets throughput and a quiet one keeps low latency.
4. **Slow readers can't stall the engine.** Progress keeps only the newest `Info`
   per MultiPV rank. `bestmove` and errors are never dropped.
5. **Cancelling is a sequence:** send `stop`, wait for `bestmove` until a deadline,
   then kill and reap the process. The next search starts only after the previous
   `bestmove`, because UCI messages don't say which search they belong to.
6. **Engine handles are `linear`.** The compiler rejects code that forgets to
   close one.
7. **The pool counts CPU, not engines.** Engines × threads per engine stays within
   the limit. Idle workers take the next position from one queue.

### Session states

```text
Starting ─uciok→ Syncing ─readyok→ Idle ─go→ Searching ─bestmove→ Idle
                                               │ stop
                                               ▼
                                            Stopping ─bestmove→ Idle
any state ─exit or deadline→ Dead
```

`pkg/verify` explores every state of this model. It must show that each search
ends in exactly one `bestmove` or an error, that a late `bestmove` is never given
to the next search, and that no command is sent in a state that forbids it.

### Testing

`uci_client` depends on an `Engine` service with two layers: a real process, and a
replay of a script with its own virtual clock. Timeouts and cancellation are therefore
deterministic. A script replays a captured Stockfish search. Cleanup tests use
real sh processes, and an optional smoke test starts Stockfish. Race exploration
across tasks remains outside the replay model.

### Waiting for output and commands

The task that owns an engine must react to both process output and a new command.
Waiting on the pipe and a signal together took 0.02 ms to react, against 2.7 ms on
average for reads in 5 ms slices. But Blood's process handle hides its descriptors, so the
faster option means C calls and our own process cleanup. The client uses 5 ms slices, and
only during waits that can be cancelled. See the [measurements](plans/0.6-client.md#how-to-wait).

## Repository

- Expected output is committed, so tests need neither Rust nor an engine.
- `tools/` is a separate package with the replay program, benchmarks and capture
  script.
- `bench/` holds the client benchmark. Its own program keeps the client from
  changing how the parser benchmarks are compiled.
