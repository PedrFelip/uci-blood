# Design

## Intent

Be a good UCI parser in Blood that works on its own. It started as an experiment
in EngineRoom, where the Rust parser stayed because it was faster and calling
Blood from Rust cost more than either.

## Goals

- Cover the whole protocol, in both directions, by 1.0.
- Read a line without heap allocations. Tests enforce this with `@budget`.
- Tolerate unknown fields and engine quirks without losing a usable score or move.

## Non-goals

- Move legality, board state and evaluation policy.
- Running engine processes, until after 1.0.
- C or Rust bindings. That bridge stays in EngineRoom.

## API approaches

1. One function per message. Simple, but callers must identify the line first.
2. One `parse(line)` that returns a typed message, keeping the specific
   functions. Slightly more code, much easier to use.
3. A streaming byte reader. Useful to a client, too early for a parser.

**Chosen: 2**, arriving in 0.3.

## Structure

- The root package `uci` is the library. It declares `caps: []`, so it has no
  access to the host.
- `tools/` is a separate package with the replay program, benchmarks and capture
  script, so people who install `uci` don't get programs that need file access.
- Expected output is committed, so tests need neither Rust nor an engine.
