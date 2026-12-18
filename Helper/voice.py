"""Cappuccino's voice helper: Caramel-2 male on MLX.

Usage: python voice.py <caramel-2 dir>
stdin: one JSON object per line, {"id": 3, "text": "...", "steps": 12} to make a line, {"cancel": 3} to drop lines up to 3.
stdout: frames, as HelperFrameDecoder in CappuccinoCore reads them. Logs go to stderr.
Exits when stdin closes.
"""

import json
import os
import queue
import struct
import sys
import threading
import time
from pathlib import Path

import mlx.core as mx

FRAMES = os.dup(1)
os.dup2(2, 1)

VOICE = "caramel-2-male"
WARM_UP = "Hello there. This warms the model up."
DEFAULT_STEPS = 12


def write_frame(line: int, samples=None) -> None:
    count = 0 if samples is None else len(samples)
    data = struct.pack("<Ii", line, count)
    if count:
        data += samples.astype("<f4").tobytes()
    view = memoryview(data)
    while view:
        view = view[os.write(FRAMES, view):]


def stream(engine, text: str, steps: int):
    """CaramelEngine.stream, with the flow steps it fixes at 7 made a choice."""
    state = {}
    pending = []
    for patch in engine._patches(text, VOICE, 697, steps, "normal", "cosine125_180"):
        pending.append(patch)
        if len(pending) == 2:
            yield engine.vocoder.decode(mx.concatenate(pending, axis=1), state)
            pending.clear()
    if pending:
        yield engine.vocoder.decode(pending[0], state)


class Requests:
    def __init__(self) -> None:
        self.lines: queue.Queue = queue.Queue()
        self.cancelled_through = 0

    def read(self) -> None:
        for raw in sys.stdin:
            message = json.loads(raw)
            if "cancel" in message:
                self.cancelled_through = max(self.cancelled_through, int(message["cancel"]))
            else:
                steps = min(max(int(message.get("steps", DEFAULT_STEPS)), 1), 32)
                self.lines.put((int(message["id"]), str(message["text"]), steps))
        self.cancelled_through = sys.maxsize
        self.lines.put(None)


def main() -> None:
    weights = Path(sys.argv[1])
    sys.path.insert(0, str(weights))
    import caramel

    started = time.monotonic()
    engine = caramel.CaramelEngine(weights)
    for _ in stream(engine, WARM_UP, DEFAULT_STEPS):
        pass
    print(f"loaded and warm in {time.monotonic() - started:.1f}s", file=sys.stderr, flush=True)

    requests = Requests()
    threading.Thread(target=requests.read, daemon=True).start()
    write_frame(0)
    while (request := requests.lines.get()) is not None:
        line, text, steps = request
        if line > requests.cancelled_through:
            started = time.monotonic()
            made = 0
            try:
                for chunk in stream(engine, text, steps):
                    if line <= requests.cancelled_through:
                        break
                    write_frame(line, chunk)
                    made += len(chunk)
            except Exception as error:
                print(f"line {line} failed: {error!r}", file=sys.stderr, flush=True)
            took = time.monotonic() - started
            seconds = made / caramel.SAMPLE_RATE
            print(f"line {line}: {seconds:.2f}s of audio in {took:.2f}s at {steps} steps", file=sys.stderr, flush=True)
        write_frame(line)


if __name__ == "__main__":
    try:
        main()
    except BrokenPipeError:
        pass
