# Vocodr

Press a hotkey, talk, and your words are pasted into the front app, followed by a
short voice line for the agent. All speech recognition runs on this Mac. See
[PLAN.md](PLAN.md) for the full design.

Slice 1 works: menu bar app, hotkey, recording, Parakeet TDT v3 + Silero VAD
(via [FluidAudio](https://github.com/FluidInference/FluidAudio)), paste, and an overlay.

Slice 2 works: the agent talks back with `vocodr say`, in Caramel-2's male voice.

Slice 4a works: a model catalog and a Models page to download, pick and delete hearing
models and voices.

## Use

- **⌥Space**: hold to talk and release to paste, or tap once to start and tap again to stop.
- The first launch downloads the picked hearing model (Parakeet TDT v3 and Silero VAD, 484 MB)
  if none is on disk. The menu says "Ready" when it is loaded.
- The first press asks for Accessibility (to send Cmd-V). The next press asks for the
  Microphone. Press once more to talk.
- It refuses to paste while secure input is on (a password field has focus).
- Pressing ⌥Space while it speaks stops the voice at once, then records as usual.
- A pill at the bottom of the screen with the front window shows what it does: an ember
  enamel capsule with a rocking knob, a navy wave from the mic and the words as they are heard
  while it listens, a Liquid Glass spinner while it transcribes and pastes, and a night-blue
  capsule with an ember wave and "Speaking  esc to stop" while it speaks.
  Esc stops the voice; Vocodr takes Esc only while it speaks. With Reduce Motion on, the
  pill fades without moving and the knob stays still. VoiceOver says each change.
- The words in the pill come from reading the last 8 seconds again every 0.7 s with the loaded
  hearing model; the pasted text still comes from the whole take.
- A soft haptic tap when listening starts and stops (a Force Touch trackpad, with a finger on
  it; Settings › General turns it off).
- Select text in any app, then **Services › Read Aloud with Vocodr** speaks it.
- The menu bar knob swings between ticks while it listens or speaks: a few angles drawn at
  launch, four a second (still with Reduce Motion on).
- The menu shows the status light (lit: ready; half lit: loading; dark: not loaded) and what it
  is doing, **Talk**, **Stop Speaking**, and the **Voice** (the downloaded voices),
  **Microphone** and **Speaker** submenus.
- **Settings…** (⌘,), on kagan's night palette: the talk shortcut (it needs ⌘, ⌥ or ⌃), the
  haptic tap, open at login (off by default), the voice line, a live mic level, the listening
  click; the Voice page's pedal with three knobs, **Voice**, **Quality** (Caramel-2's 7, 12 or 16
  steps) and **Pace** (0.85× to 1.2×, the pitch kept; every voice); a voice sample; the models
  (plug one in to download it, right-click to delete); licenses. Turn a knob by dragging up or
  down, dragging round from its ring, scrolling, the arrow keys, or a click for the next choice.
  A Dock icon shows while Settings is open: a menu bar app may not take focus from the app in
  front, so the window would open behind it.
- Microphone and speaker default to **System Default** and follow the system. A picked
  device is saved by its UID; while it is unplugged Vocodr uses System Default, and it
  goes back to the pick when the device returns. A speaker change (picked, unplugged or
  plugged in) stops the voice and drops what was queued, as Stop does.

## Models

`Resources/catalog.json` lists every model: name, description, languages, license, engine,
size, and per file its Hugging Face repo, pinned commit and sha256. **Settings › Models**
downloads them into `~/Library/Application Support/Vocodr/models/<id>/`, one at a time in
the background (closing Settings does not stop them), in 64 MB ranges into `<file>.partial`, so
a cancel or a quit resumes where it stopped. A file takes its name only when its sha256
matches; a bad file is deleted and the row says so. FluidAudio's own downloads (from a moving
`main` branch) are pointed at an address that does not exist, so nothing unpinned is fetched.

| id | kind | engine | on disk |
|---|---|---|---|
| `parakeet-tdt-v3` | hearing, 25 languages (default) | FluidAudio | 483 MB + Silero 1 MB |
| `parakeet-tdt-v2` | hearing, English | FluidAudio | 464 MB + Silero 1 MB |
| `caramel-2-male` | voice (default) | MLX helper | 2.39 GB + helper 505 MB |
| `qwen3-tts-ryan` | voice | MLX helper | 2.70 GB + helper 505 MB |
| `kokoro-heart` | voice | FluidAudio, native | 144 MB |

Silero VAD and the voice helper are parts: they come with the first model that needs them and
go with the last. The helper is a uv env made from `Helper/uv.lock` (bundled in the app) and
needs `uv` (`brew install uv`); a voice that needs it says its size before the download.
Picking another hearing model or voice takes effect at once. If the picked voice can't speak
(not downloaded, helper missing, or it keeps stopping), a downloaded native voice speaks and
the menu's status line says why. The active models can't be deleted.

`Scripts/pin.py <repo> <commit> [--folder <dir>] <path>...` prints a catalog source with a
sha256 per file, for adding or updating an entry.

Measured on an M4 Pro, warm, from `vocodr say` to the first audio buffer and with
`--speak` (below), and Parakeet v3 reading the audio back:

| voice | first sound | speed | "PR 314 changed line 42 in main.rs." heard as |
|---|---|---|---|
| Kokoro Heart | 0.12 s | ~33x real time | "P R 314 changed line 42 and main dot r s" |
| Qwen3-TTS Ryan | 0.14 s | ~3x | "PR three hundred fourteen changed line forty two in main dot RS." |
| Caramel-2 male | 0.26 s | ~1.6x at 12 steps | "PR three hundred fourteen change line forty two in main dot RS." |

## Speak

```sh
vocodr say "Found it. The test used the wrong time zone."   # queues it, returns at once
echo "Done." | vocodr say
vocodr stop      # stop now, drop the queue
vocodr status    # {"queued":0,"state":"ready","voice":"caramel-2-male"}
vocodr skill     # the voice mode rules for agents; works without the app
vocodr --help
```

Every paste ends with the voice line: "(Voice mode: I'm listening, not reading, so speak a short
plain answer with `vocodr say`, outcome first. Run `vocodr skill` once for the rules.)"
`vocodr skill` prints the rules (`Sources/VocodrCore/VoiceSkill.swift`, the one copy):
speak only for a message with the voice line, outcome first, at most 40 words, one question last
with one-word options, no code, paths, ids or digits, and say so when dictation was cut off. Its
output is also a SKILL.md: `mkdir -p ~/.claude/skills/vocodr && vocodr skill > ~/.claude/skills/vocodr/SKILL.md`.

The CLI lives in the app (`Contents/Helpers/vocodr`) and `Scripts/install.sh` links it to
`~/.local/bin/vocodr`. It talks to the app over
`~/Library/Application Support/Vocodr/vocodr.sock` (mode 0600). If the app is not
running, the CLI starts it in the background and waits up to 10 seconds: an agent should not
have to know how to open a menu bar app, and the socket is up before the voice model is, so
`say` queues while the voice loads.

A voice only makes audio (the MLX helper `Helper/voice.py` loads Caramel-2 or Qwen3-TTS by
catalog id; Kokoro runs natively); the app plays it with AVAudioEngine, so a stop is instant. Text is split into
sentences (a sentence under three words is joined to the next: alone, Caramel-2 stops at its
0.64 s minimum and drops the words; joined, it sometimes slips a word instead),
and the first one plays while the rest are made. The app restarts the helper if it dies and
gives up after three failed starts in a row, then falls back to a native voice. Its log: `~/Library/Application Support/Vocodr/helper.log`.

Measured in slice 2 on an M4 Pro, warm Caramel-2: about 170 ms from `vocodr say` to the first audio
buffer scheduled (output latency comes on top), audio made about 3× faster than real time,
the helper uses about 2.7 GB (3.4 GB peak). Parakeet heard back: "On it." as nothing
("I bet." with silence around it), "Found it. The test used the wrong time zone." as
"Oh found it. Test use the wrong time zone.", "PR 314 changed line 42 in main.rs." as
"The R44 changed line for two in main Dan Earth."; only "I fixed it and all tests pass." was exact.

## Skill eval

`eval/` checks that agents follow `vocodr skill`, with [promptfoo](https://www.promptfoo.dev/docs/guides/test-agent-skills/)
and real Claude Haiku 5.5 sessions (`claude-haiku-5-5`, the weakest target):

```sh
eval/run.sh mine --repeat 3 --filter-providers '^(today|shipped)$'   # about 3 minutes, results/mine.*
```

It needs Node and a signed-in Claude Code (no API key). Each case is one session through the
Claude Agent SDK (`eval/provider.js`) in an empty temp folder, with only Bash, no user settings
and no MCP servers. A stub `vocodr` (`eval/stub/`) is first on PATH: it records each call and
never speaks. 26 made-up cases (`eval/cases.yaml`): reports, decisions,
errors, status, cut-off dictation, a typed follow-up after a spoken turn, code-heavy results.
`eval/oracles.js` grades the stub's log, not the agent's prose: ran `skill` before `say`, spoke
exactly when the voice line was there, one or two `say` calls, at most 45 words, nothing
unspeakable, the outcome first, one question last with short options. `node eval/tone.js
results/<run>.json` adds an LLM judge for tone only (subjective, kept out of the score).

Strict pass (every check on a case passes), mean of 3 runs, min-max in brackets, run `final`:

| arm | strict pass | words ≤ 45 | nothing unspeakable | outcome first | turns |
|---|---|---|---|---|---|
| today (old voice line, no skill) | 0.31 [0.27-0.35] | 0.61 | 0.58 | 0.85 | 4.0 |
| skill v1 | 0.79 [0.65-0.88] | 0.96 | 0.96 | 0.88 | 3.1 |
| shipped (v3) | 0.96 [0.92-1.00] | 1.00 | 1.00 | 0.96 | 3.0 |

Each new arm changes the voice line and the skill together, so the gain is theirs together.
Noise floor: the same v1 text scored 0.82, 0.86 and 0.79 in three runs (`results/iter0`,
`iter1`, `final`), so a difference under about 0.07 is noise; v3 against v2 (0.95, 0.92) is
inside it, and only fixed the cut-off case (1 of 3 runs to 3 of 3). Each version's text is in
`eval/arms/` and its scores in `eval/results/`; `node eval/report.js results/<run>.json --fails`
re-scores a saved run. One arm costs about $0.05 per 26 cases on Haiku (notional on a
subscription), so the command above about $0.30; the tone judge adds about $0.90 and gave 1.00
to every arm, today too, so it tells them apart not at all.

Where this differs from promptfoo's guide: the skill reaches the agent through `vocodr skill`,
not `.claude/skills`, so `skill-used` does not apply, and `eval/provider.js` calls the SDK itself
to give each session its own stub log and a second turn. Sessions use the real home folder and
see the CLI's built-in skills; every arm has the same, so the differences hold. Sources:
promptfoo [Test agent skills](https://www.promptfoo.dev/docs/guides/test-agent-skills/),
[Evaluate coding agents](https://www.promptfoo.dev/docs/guides/evaluate-coding-agents/),
[Claude Agent SDK provider](https://www.promptfoo.dev/docs/providers/claude-agent-sdk/).

## Build

Needs Xcode 26 or later (Swift 6.2) on macOS 26 or later and Apple Silicon. The helper voices
need `uv` (`brew install uv`) and about 3 GB of disk each.

```sh
swift test            # unit tests: voice line, skill, hotkey, sentences, CLI, socket, speech queue, catalog, models, pill
Scripts/install.sh    # build, icon, sign, install to /Applications/Vocodr.app, launch (models: Settings)
```

The logo is `Resources/Logo.svg` (color) and `Resources/MenuBarIcon.svg` (heavier strokes for
18 pt, drawn as a template). `swift Scripts/build_icon.swift Resources/Logo.svg AppIcon.icns`
makes the app icon; `install.sh` runs it.

Why a Swift package and not an Xcode project: it builds and tests from the command
line with no project file to keep in sync, and a short script makes the `.app`.

`Scripts/install.sh` signs with your first "Apple Development" identity (or
`VOCODR_SIGN_ID`) and always installs to `/Applications/Vocodr.app`. macOS ties the
Microphone and Accessibility grants to the signature's designated requirement (bundle ID and
certificate) and the path, so they survive rebuilds. An ad-hoc signature would lose them every build.

## Transcribe a file

The app binary feeds a file through the microphone's path (buffer by buffer, same
conversion, VAD and Parakeet) and prints the text. It speaks text with a voice's engine
into a file and prints the timing. Both read the catalog inside the installed app:

```sh
APP=/Applications/Vocodr.app/Contents/MacOS/Vocodr
$APP --transcribe speech.wav [parakeet-tdt-v2]     # default: the picked hearing model
$APP --speak qwen3-tts-ryan "Found it." out.wav    # load, first sound, audio length, time
```
