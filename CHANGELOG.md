# Changelog

## 1.0.0 (unreleased)

- Documented the stable source API and added a signature check.
- Added Cipher and WukongJS compatibility tests alongside Stockfish.
- Preserved useful evaluations across administrative output and retired
  connections with buffered data after a terminal reply.
- Replay skips empty chunks and never matches commands after exit.
- Added explicit process-aware close for mixed engine scopes.
- **Breaking:** `Progress.by_rank` is now `Progress.variations`, a flat `Vec` in
  first-reported order. Replace `by_rank.get_view(n)` with `rank(n)`.
- Added `negotiate`, a handshake that returns the engine's identity and options
  and sets options before `isready`. `handshake` is unchanged.

## 0.7.0 (unreleased)

- Added ordered engine pool searches and parallel transcript parsing.

## 0.6.0 (unreleased)

- Added a separate uci_client package with live and replay transports,
  cancellation, deadlines and linear engine handles.

## 0.5.0 (unreleased)

- Added Stream and Batch for fragmented input and ordered message access.
- Added a pure session reducer and a model check for safety and progress
  under fair completion. The core package still has no dependencies.

## 0.4.0 (unreleased)

- `parse_command` and `write_command` read and write every GUI command: `uci`,
  `debug`, `isready`, `setoption`, `register`, `ucinewgame`, `position`, `go`,
  `stop`, `ponderhit` and `quit`. Both use the new `Command` and `Go` types.
- A written command reads back to the same value. Text that wouldn't, such as an
  option value with a line feed, fails with `InvalidCommand` and leaves the output
  buffer unchanged.
- Existing parsers are unchanged.

## 0.3.0

- Added `parse` and `Message` for all engine output, including option
  declarations with lazy combo choices. Existing parsers are unchanged.

## 0.2.0

- All parsers take bytes (`[u8]`). Strings still work. Invalid UTF-8 is accepted.
  Every byte from 0 through 32 separates words, adding 0–8 and 14–31 to the
  previous whitespace set. This also affects trimming, moves and ponder tails.
- `Range` replaces `Span`. Its start and exclusive end are u32 offsets, so lines
  over 4,294,967,295 bytes are rejected. Use `.of(line)` and `.is_empty()`.
  PV and ponder now use empty ranges instead of absent options.
- `Info` is a 64-byte Copy record with SoA support. `ScoreKind` and an i32
  replace `Option<Score>` with its i64 payload. The accepted score interval is
  unchanged. `Bound` retains Exact, Lower and Upper.
- `Info.has(Field)` reads presence flags, including explicit zeroes and default
  depth and rank. Nodes and time are plain integers instead of options.
  Depth and rank above 65,535 now reject the line (previously up to 4,294,967,295).
  Time above 4,294,967,295 ms is ignored. Nodes still accept the full u64 range.
- The main parser also reads seldepth and hashfull (u16), nps and tbhits (u64),
  and all three WDL values (u16 each). Malformed optional fields preserve the
  last valid value and leave following keywords available.
- `parse_info_extra` exposes currmove, currmovenumber, cpuload, currline and its
  CPU number, refutation and string text without enlarging `Info`.
- Leading plus signs remain valid. Differential tests found no other differences
  in shared fields. Reviewed replay output is unchanged.
