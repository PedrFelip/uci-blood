# Non-Stockfish UCI captures

These two sessions record stdout from fresh engine processes on x86-64 Linux.
The `.uci` files preserve the handshake, search, and any engine diagnostics,
with trailing horizontal whitespace removed. Cipher's `EvalFile` option
contains the original local path emitted by the engine.

| Fixture | Version from `id name` | Upstream revision | Runtime |
|---|---|---|---|
| `cipher.uci` | Cipher 1.0 | [d47ba48b92c5ed972f7f9f8b23270ea72aa105ee](https://github.com/Div-2417/Cipher/tree/d47ba48b92c5ed972f7f9f8b23270ea72aa105ee) | GCC 16.2.1, upstream Makefile and bundled NNUE file |
| `wukong.uci` | WukongJS 1.5a | [671685e0e7b83a9fae3993ae6f9d8615832e46fa](https://github.com/maksimKorzh/wukongJS/tree/671685e0e7b83a9fae3993ae6f9d8615832e46fa) | Node.js v26.13.1, upstream `uci.js` |

## Offline replay

Run from the repository root with the Blood workspace toolchain.

```sh
for engine in cipher wukong; do
  blood run uci_tools.replay.main -- "fixtures/engines/$engine.uci" |
    diff -u "fixtures/engines/$engine.expected" - || exit 1
done
```

The snapshots record the current replay tool's output. It skips empty lines
and reports handshake lines and diagnostics as `invalid`, since it only
renders `info` and `bestmove`. Both engines sent three scored `info` lines at
depths 1 through 3. Cipher reported `bestmove d2d4` and WukongJS reported
`bestmove b1c3`.

## Live capture

Build or check out the pinned engines in a temporary directory.

```sh
engines=$(mktemp -d)
git clone https://github.com/Div-2417/Cipher "$engines/cipher"
git -C "$engines/cipher" checkout --detach d47ba48b92c5ed972f7f9f8b23270ea72aa105ee
make -C "$engines/cipher" build
git clone https://github.com/maksimKorzh/wukongJS "$engines/wukong"
git -C "$engines/wukong" checkout --detach 671685e0e7b83a9fae3993ae6f9d8615832e46fa
```

Save the following as `capture.py` in that directory. Send each command on
its own line and wait for the indicated response before advancing. In
particular, wait for `bestmove` before sending `quit`.

```python
import subprocess
import sys

with subprocess.Popen(sys.argv[1:], stdin=subprocess.PIPE, stdout=subprocess.PIPE) as engine:
    try:
        for command, response in [
            (b"uci", b"uciok"),
            (b"isready", b"readyok"),
            (b"position startpos moves e2e4 e7e5", None),
            (b"go depth 3", b"bestmove "),
            (b"quit", None),
        ]:
            engine.stdin.write(command + b"\n")
            engine.stdin.flush()
            if response is not None:
                for line in engine.stdout:
                    sys.stdout.buffer.write(line)
                    if (line.startswith(response) if response == b"bestmove "
                        else line.strip() == response):
                        break
                else:
                    raise RuntimeError(f"Missing response to {command!r}")
        sys.stdout.buffer.write(engine.stdout.read())
        if engine.wait():
            raise RuntimeError(f"Engine exited with status {engine.returncode}")
    finally:
        if engine.poll() is None:
            engine.kill()
```

```sh
timeout 15s python3 "$engines/capture.py" "$engines/cipher/cipher" > "$engines/cipher.raw"
timeout 15s python3 "$engines/capture.py" node "$engines/wukong/uci.js" > "$engines/wukong.raw"
for engine in cipher wukong; do
  sed 's/[[:blank:]]\+$//' "$engines/$engine.raw" > "$engines/$engine.uci"
done
```

For live comparisons, compare the handshake and search messages in order.
Allow the path prefix of Cipher's NNUE file to differ and ignore search
`time` and `nps` values. WukongJS also prints a board diagram, a position key,
and a diagnostic containing an epoch timestamp. Those lines are part of the
offline capture but are outside the live UCI comparison.
