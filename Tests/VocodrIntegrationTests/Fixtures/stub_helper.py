"""A stand-in for Helper/voice.py: the same stdin and stdout protocol, no model.

Each line's audio is one frame per word, `steps` samples long, every sample the word's length.
"""

import json
import struct
import sys


def frame(line, samples=()):
    sys.stdout.buffer.write(struct.pack(f"<Ii{len(samples)}f", line, len(samples), *samples))
    sys.stdout.buffer.flush()


frame(0)
dropped = 0
for raw in sys.stdin:
    request = json.loads(raw)
    if "cancel" in request:
        dropped = max(dropped, request["cancel"])
        continue
    if request["id"] <= dropped:
        continue
    for word in request["text"].split():
        frame(request["id"], [float(len(word))] * request["steps"])
    frame(request["id"])
