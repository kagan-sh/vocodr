"""Cappuccino's voice helper: the MLX voices, loaded by catalog id.

Usage: python voice.py <catalog id> <model dir>
stdin: one JSON object per line, {"id": 3, "text": "...", "steps": 12} to make a line, {"cancel": 3} to drop lines up to 3.
stdout: frames of 48 kHz audio, as HelperFrameDecoder in CappuccinoCore reads them. Logs go to stderr.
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
import numpy as np
from scipy import signal

FRAMES = os.dup(1)
os.dup2(2, 1)

RATE = 48_000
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


def load_caramel(folder: Path):
    """Caramel-2 male at 48 kHz. CaramelEngine.stream, with the flow steps it fixes at 7 made a choice."""
    sys.path.insert(0, str(folder))
    import caramel

    engine = caramel.CaramelEngine(folder)

    def stream(text: str, steps: int):
        state = {}
        pending = []
        for patch in engine._patches(text, "caramel-2-male", 697, steps, "normal", "cosine125_180"):
            pending.append(patch)
            if len(pending) == 2:
                yield np.asarray(engine.vocoder.decode(mx.concatenate(pending, axis=1), state))
                pending.clear()
        if pending:
            yield np.asarray(engine.vocoder.decode(pending[0], state))

    return stream


class Upsample:
    """Doubles the sample rate across chunks without clicks at their edges: zeros between samples, then a low-pass that keeps its state."""

    def __init__(self) -> None:
        self.taps = signal.firwin(63, 0.5) * 2
        self.state = np.zeros(len(self.taps) - 1)

    def __call__(self, audio):
        doubled = np.zeros(2 * len(audio))
        doubled[::2] = audio
        out, self.state = signal.lfilter(self.taps, 1.0, doubled, zi=self.state)
        return out.astype(np.float32)


def load_qwen3(folder: Path, speaker: str):
    """A Qwen3-TTS CustomVoice speaker through mlx-audio, from 24 kHz up to 48 kHz."""
    from mlx_audio.tts.utils import load_model

    model = load_model(str(folder))
    assert model.sample_rate * 2 == RATE

    def stream(text: str, steps: int):
        upsample = Upsample()
        for result in model.generate(text=text, voice=speaker, lang_code="english", stream=True, streaming_interval=0.3):
            yield upsample(np.asarray(result.audio, dtype=np.float32))

    return stream


VOICES = {
    "caramel-2-male": load_caramel,
    "qwen3-tts-ryan": lambda folder: load_qwen3(folder, "ryan"),
}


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
    voice, folder = sys.argv[1], Path(sys.argv[2])
    started = time.monotonic()
    stream = VOICES[voice](folder)
    for _ in stream(WARM_UP, DEFAULT_STEPS):
        pass
    print(f"{voice} loaded and warm in {time.monotonic() - started:.1f}s", file=sys.stderr, flush=True)

    requests = Requests()
    threading.Thread(target=requests.read, daemon=True).start()
    write_frame(0)
    while (request := requests.lines.get()) is not None:
        line, text, steps = request
        if line > requests.cancelled_through:
            started = time.monotonic()
            made = 0
            try:
                for chunk in stream(text, steps):
                    if line <= requests.cancelled_through:
                        break
                    write_frame(line, chunk)
                    made += len(chunk)
            except Exception as error:
                print(f"line {line} failed: {error!r}", file=sys.stderr, flush=True)
            took = time.monotonic() - started
            seconds = made / RATE
            print(f"line {line}: {seconds:.2f}s of audio in {took:.2f}s at {steps} steps", file=sys.stderr, flush=True)
        write_frame(line)


if __name__ == "__main__":
    try:
        main()
    except BrokenPipeError:
        pass
