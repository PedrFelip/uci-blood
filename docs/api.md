# 1.0 source API

The compatibility boundary is the public source API of `uci` and `uci_client`
on Blood 0.0.26. The [signature list](public-api.txt) records names and
function signatures. CI compares it with `blood map`. Changing public fields,
enum cases, service methods or ownership rules also needs source review,
since the map lists type names without their definitions. Within 1.x, keep
existing calls, exhaustive matches and documented behavior compatible.
Compiler ABI, internal layouts other than the tested 64-byte Info size,
benchmark timings, the tools package and replay CLI text are outside this
promise.

## Pure protocol

- [Messages](../message.blood) use `parse` for dispatch. For a known line
  type, use `parse_info`, `parse_info_extra` or `parse_bestmove`. These
  functions accept bytes, allocate nothing and return None on invalid
  required fields. See the [field rules](../README.md#behavior).
- Range offsets are byte positions in the **original line**, start inclusive
  and end exclusive. Never apply a range or Choices cursor to other text.
  Invalid indexing can trap. Choices rejects changed lengths but cannot
  identify different contents of the same length.
- [Commands](../command.blood) borrow their text. Keep it alive until the
  last use. A successful write appends one LF-terminated command that reads
  back equal. InvalidCommand leaves the output untouched. A growing output
  buffer may allocate. The parser validates syntax without checking chess
  legality. Do not use tolerant parsing as a command authorization check.
- [Stream](../stream.blood) accepts CR, LF and CRLF, ignores empty lines and
  keeps an unfinished line across calls. Finish at EOF. Iterate the tape in
  order, using only indices below its length. Unknown lines have text and no
  message. Treat all tables as read-only. Resolve ranges before clearing
  the batch. Bound input externally when reading untrusted data.
- [Session](plans/0.5-session.md) returns one effect per event. The caller
  dispatches it and retains the new phase. Stop keeps the search pending.
  The model proves safety and conditional progress for ordered events,
  one terminal reply at most per search and eventual completion or failure.

## Engine ownership

Use [Engine.Live or Engine.Replay](../client/engine.blood) with a client
Command (program, arguments, working directory and unread byte threshold).
This type is distinct from a protocol command. Pair every successful start
with a deferred close in the same scope. A real process must be closed
under Live or with `connection.close_with_process(grace_ns)` where Process
is available. Calling Engine.close under Replay on a live process traps.
Reads, writes and clocks follow the connection. Never share a connection
between workers. Close sends quit, waits up to the grace interval and aborts
the remaining process group. Zero grace requests immediate termination.
See [platform and cleanup limits](plans/0.6-client.md).

Use either the low-level [connection](../client/connection.blood) methods
or the [search API](../client/search.blood) on a given connection.

- Create deadlines with deadline_after on that connection. All durations
  are nanoseconds. send_line adds LF and rejects CR, LF and NUL. read_line
  replaces its buffer, accepts LF and CRLF, and delivers a final EOF tail.
  read_some appends bytes. A completed buffered line wins over timeout.
  The unread threshold is checked before each fill. One chunk may cross it.
  On BufferFull, consume bytes with read_some or close.
- Handshake once. Search takes position and go lines without terminators.
  A result owns its moves and its progress. Per rank, a score or PV replaces
  the complete snapshot. A depth-only update can initialize an empty rank.
  Administrative messages and counters never overwrite an evaluation.
  Resolve the PV against the Variation's own line.
  `progress.rank(n)` borrows the snapshot of one rank. `progress.variations`
  holds them all, in the order their ranks were first reported.
- Cancellation or timeout while reading attempts stop and drains the final
  reply within the grace period. The original error is reported. Close on
  error unless you can tolerate Closed on reuse. After bestmove, extra
  buffered non-whitespace retires the connection, including partial lines.
  UCI has no search IDs. A duplicate that arrives only after the next go
  cannot reliably be distinguished from a valid response.
- Replay scripts match commands in order up to Exit. Empty output chunks
  are ignored. Use Wait for virtual time and Cancel for cancellation during
  a wait. Unexpected reports a mismatched command. Process errors distinguish
  startup failures, I/O failures, closed pipes and invalid lines.
- [Pool and transcript parsing](../README.md#parallel-work) return ordered
  results. A pool failure belongs to its job. Invalid limits reject the call.
  Each worker owns its engine, and a retired connection is closed before
  taking another job. Transcript parsing returns whole-line batches.

## Verification and remaining work

[Additional engine captures](../fixtures/engines/README.md) exercise headers,
options, scores and terminal moves offline. Run the [development checks](../README.md#develop)
and the separate Stockfish script for a live test. CI reports unavailable
hardware counters separately. A skipped counter is no evidence about
instruction regressions.

Before optimizing, measure full searches at MultiPV 1, 8 and 32, the cost of
allocating command buffers for short searches, and peak pool memory as job
count grows. The current queue and result storage scale with job count.
These are measurement tasks, not performance claims. Replay does not model
all task interleavings or blocked writes. Broader live/replay differential
coverage and type-level separation of live and replay close remain open.
