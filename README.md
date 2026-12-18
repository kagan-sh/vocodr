# Cappuccino

Press a hotkey, talk, and your words are pasted into the front app, followed by a
short voice line for the agent. All speech recognition runs on this Mac. See
[PLAN.md](PLAN.md) for the full design.

Slice 1 works: menu bar app, hotkey, recording, Parakeet TDT v3 + Silero VAD
(via [FluidAudio](https://github.com/FluidInference/FluidAudio)), paste, and an overlay.

Slice 2 works: the agent talks back with `cappuccino say`, in Caramel-2's male voice.

## Use

- **⌥Space**: hold to talk and release to paste, or tap once to start and tap again to stop.
- The first launch downloads the speech models (474 MB on disk) to
  `~/Library/Application Support/FluidAudio/Models`. The menu says "Ready" when they are loaded.
- The first press asks for Accessibility (to send Cmd-V). The next press asks for the
  Microphone. Press once more to talk.
- It refuses to paste while secure input is on (a password field has focus).
- Pressing ⌥Space while it speaks stops the voice at once, then records as usual.
- The menu shows the voice state and has **Stop Speaking**.

## Speak

```sh
cappuccino say "Found it. The test used the wrong time zone."   # queues it, returns at once
echo "Done." | cappuccino say
cappuccino stop      # stop now, drop the queue
cappuccino status    # {"queued":0,"state":"ready","voice":"caramel-2-male"}
cappuccino --help
```

The CLI lives in the app (`Contents/Helpers/cappuccino`) and `Scripts/install.sh` links it to
`~/.local/bin/cappuccino`. It talks to the app over
`~/Library/Application Support/Cappuccino/cappuccino.sock` (mode 0600). If the app is not
running, the CLI starts it in the background and waits up to 10 seconds: an agent should not
have to know how to open a menu bar app, and the socket is up before the voice model is, so
`say` queues while the voice loads.

The voice is a Python + MLX helper (`Helper/voice.py`, a uv project) that runs Caramel-2 and only
makes audio; the app plays it with AVAudioEngine, so a stop is instant. Text is split into
sentences (a sentence under three words is joined to the next: alone, Caramel-2 stops at its
0.64 s minimum and drops the words; joined, it sometimes slips a word instead),
and the first one plays while the rest are made. The app restarts the helper if it dies and
gives up after three failed starts in a row. Its log: `~/Library/Application Support/Cappuccino/helper.log`.

Measured on an M4 Pro, warm model: about 170 ms from `cappuccino say` to the first audio
buffer scheduled (output latency comes on top), audio made about 3× faster than real time,
the helper uses about 2.7 GB (3.4 GB peak). Parakeet heard back: "On it." as nothing
("I bet." with silence around it), "Found it. The test used the wrong time zone." as
"Oh found it. Test use the wrong time zone.", "PR 314 changed line 42 in main.rs." as
"The R44 changed line for two in main Dan Earth."; only "I fixed it and all tests pass." was exact.

## Build

Needs Xcode 26 or later (Swift 6.2) on macOS 15 or later, Apple Silicon, `uv`
(`brew install uv`) and about 3 GB of disk for the voice.

```sh
swift test            # unit tests: voice line, hotkey, sentences, CLI, socket, speech queue
Scripts/install.sh    # voice env + model, build, sign, install to ~/Applications/Cappuccino.app, launch
```

Why a Swift package and not an Xcode project: it builds and tests from the command
line with no project file to keep in sync, and a short script makes the `.app`.

`Scripts/install.sh` signs with your first "Apple Development" identity (or
`CAPPUCCINO_SIGN_ID`) and always installs to `~/Applications/Cappuccino.app`. macOS ties the
Microphone and Accessibility grants to the signature's designated requirement (bundle ID and
certificate) and the path, so they survive rebuilds. An ad-hoc signature would lose them every build.

## Transcribe a file

The app binary feeds a file through the microphone's path (buffer by buffer, same
conversion, VAD and Parakeet) and prints the text:

```sh
.build/debug/Cappuccino --transcribe speech.wav
```
