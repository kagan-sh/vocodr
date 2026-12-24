"""Vocodr's voice helper: the MLX voices, loaded by family and speaker.

Usage: python voice.py <family> <speaker> <model dir>
The family is the catalog engine (caramel-2, qwen3-tts); the model dir holds its shared weights.
stdin: one JSON object per line, {"id": 3, "text": "...", "steps": 12, "tone": "serious", "speaker": "female"} to make a line (speaker optional), {"cancel": 3} to drop lines up to 3.
The tone is one of Caramel's styles (normal, serious, thinking, happy); other voices ignore it.
stdout: frames of 48 kHz audio, as HelperFrameDecoder in VocodrCore reads them. Logs go to stderr.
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


def load_caramel(folder: Path, speaker: str):
    """A Caramel-2 voice at 48 kHz. CaramelEngine.stream, with the flow steps it fixes at 7 made a choice."""
    sys.path.insert(0, str(folder))
    import caramel

    engine = caramel.CaramelEngine(folder)
    # Stronger guidance than Caramel's presets: fewer word slips on every seed and judged the most
    # natural in a blind listening test.
    caramel.SCHEDULES["cosine180_260"] = ("cosine", 1.80, 2.60)

    def stream(text: str, steps: int, tone: str, speaker_override: str | None = None):
        state = {}
        pending = []
        active_speaker = speaker_override or speaker
        for patch in engine._patches(text, active_speaker, 697, steps, tone, "cosine180_260"):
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
        from scipy import signal

        self.taps = signal.firwin(63, 0.5) * 2
        self.state = np.zeros(len(self.taps) - 1)
        self.lfilter = signal.lfilter

    def __call__(self, audio):
        doubled = np.zeros(2 * len(audio))
        doubled[::2] = audio
        out, self.state = self.lfilter(self.taps, 1.0, doubled, zi=self.state)
        return out.astype(np.float32)


def load_qwen3(folder: Path, speaker: str):
    """A Qwen3-TTS CustomVoice speaker through mlx-audio, from 24 kHz up to 48 kHz."""
    from mlx_audio.tts.utils import load_model

    model = load_model(str(folder))
    assert model.sample_rate * 2 == RATE

    def stream(text: str, steps: int, tone: str, speaker_override: str | None = None):
        upsample = Upsample()
        active_speaker = speaker_override or speaker
        for result in model.generate(text=text, voice=active_speaker, lang_code="english", stream=True, streaming_interval=0.3):
            yield upsample(np.asarray(result.audio, dtype=np.float32))

    return stream


FAMILIES = {
    "caramel-2": load_caramel,
    "qwen3-tts": load_qwen3,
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
                speaker_override = message.get("speaker")
                self.lines.put((
                    int(message["id"]),
                    str(message["text"]),
                    steps,
                    str(message.get("tone", "normal")),
                    str(speaker_override) if speaker_override else None,
                ))
        self.cancelled_through = sys.maxsize
        self.lines.put(None)


def main() -> None:
    family, voice, folder = sys.argv[1], sys.argv[2], Path(sys.argv[3])
    started = time.monotonic()
    stream = FAMILIES[family](folder, voice)
    for _ in stream(WARM_UP, DEFAULT_STEPS, "normal"):
        pass
    print(f"{voice} loaded and warm in {time.monotonic() - started:.1f}s", file=sys.stderr, flush=True)

    requests = Requests()
    threading.Thread(target=requests.read, daemon=True).start()
    write_frame(0)
    while (request := requests.lines.get()) is not None:
        line, text, steps, tone, speaker_override = request
        if line > requests.cancelled_through:
            started = time.monotonic()
            made = 0
            try:
                for chunk in stream(text, steps, tone, speaker_override):
                    if line <= requests.cancelled_through:
                        break
                    write_frame(line, chunk)
                    made += len(chunk)
            except Exception as error:
                print(f"line {line} failed: {error!r}", file=sys.stderr, flush=True)
            took = time.monotonic() - started
            seconds = made / RATE
            active = speaker_override or voice
            print(f"line {line}: {seconds:.2f}s of audio in {took:.2f}s at {steps} steps, {tone}, {active}", file=sys.stderr, flush=True)
        write_frame(line)


if __name__ == "__main__":
    try:
        main()
    except BrokenPipeError:
        pass
