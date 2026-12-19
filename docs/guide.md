# Vocodr guide

How each part behaves, and what was measured. The README has the short version.

## Use

- **⌥Space**: hold to talk and release to paste, or tap once to start and tap again to stop.
- On first launch (while the microphone, paste access or a hearing model is missing, until
  finished or dismissed), Vocodr opens a setup window that walks through permissions, models, the
  talk key, a live test take, and installing the voice skill.
- It refuses to paste while secure input is on (a password field has focus). Pasted dictations are
  marked transient and auto-generated so clipboard history tools skip them, and the previous
  clipboard is restored afterward.
- Pressing ⌥Space while it speaks stops the voice at once, then records as usual.
- A pill at the bottom of the screen with the front window shows what it does: an ember
  enamel capsule with a rocking knob, a navy wave from the mic and the words as they are heard
  while it listens, a Liquid Glass spinner while it transcribes and pastes, and a night-blue
  capsule with an ember wave and "Speaking  esc to stop" while it speaks.
  Esc cancels a take while listening, cancels a pending send, or stops the voice while speaking;
  Vocodr takes Esc only while the pill offers it. With Reduce Motion on, the
  pill fades without moving and the knob stays still. VoiceOver says each change.
- The words in the pill come from reading the last 8 seconds again every 0.7 s with the loaded
  hearing model; the pasted text still comes from the whole take.
- A soft haptic tap when listening starts and stops (a Force Touch trackpad, with a finger on
  it; Settings › General turns it off).
- Select text in any app, then **Services › Read Aloud with Vocodr** speaks it.
- The menu bar knob swings between ticks while it listens or speaks: a few angles drawn at
  launch, four a second (still with Reduce Motion on).
- The menu shows the status light (lit: ready; half lit: loading; dark: not loaded) and what it
  is doing, a hint for the talk key, **Stop Speaking** (while it speaks), **Paste Last
  Dictation** (the last take again; it keeps the audio when a transcription fails), and the **Voice** (the downloaded voices),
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
| `parakeet-ultra` | hearing, 25 languages | FluidAudio | 632 MB + Silero 1 MB |
| `parakeet-redux` | hearing, 25 languages | FluidAudio | 220 MB + Silero 1 MB |
| `caramel-2-male` | voice (default) | MLX helper | Caramel-2 2.39 GB + helper 505 MB |
| `caramel-2-female` | voice | MLX helper | Caramel-2 2.39 GB (shared) + helper 505 MB |
| `qwen3-tts-ryan` | voice | MLX helper | Qwen3-TTS 2.70 GB + helper 505 MB |
| `qwen3-tts-aiden` | voice | MLX helper | Qwen3-TTS 2.70 GB (shared) + helper 505 MB |
| `kokoro-heart` | voice | FluidAudio, native | Kokoro 144 MB |
| `kokoro-bella` | voice | FluidAudio, native | 2.7 MB + Kokoro 144 MB (shared) |

Silero VAD, the voice helper and each voice family's weights (`caramel-2`, `qwen3-tts-1-7b`,
`kokoro-82m`) are parts: they come with the first model that needs them and go with the last.
A voice is a speaker on its family's weights, so a second voice of a family downloads nothing
more (a Kokoro voice: its pinned voice pack, 2.7 MB). A speaker with no files of its own counts
as downloaded while its folder exists. The helper is a uv env made from `Helper/uv.lock` (bundled in the app);
Vocodr installs its own pinned `uv` binary (checked by sha256) or falls back to Homebrew's `uv`. A voice that needs it says its size before the download.
Picking another hearing model or voice takes effect at once. If the picked voice can't speak
(not downloaded, helper missing, or it keeps stopping), a downloaded native voice speaks and
the menu's status line says why. The active models can't be deleted.

`scripts/pin.py <repo> <commit> [--folder <dir>] <path>...` prints a catalog source with a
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
vocodr say --tone happy "All the tests pass."   # normal (default), serious, thinking or happy
vocodr stop      # stop now, drop the queue
vocodr status    # {"queued":0,"state":"ready","voice":"caramel-2-male"}
vocodr skill     # the voice mode rules for agents; works without the app
vocodr --help
```

Every paste ends with the voice line: "(Voice mode, this message only: I'm listening, not reading,
so speak a short plain answer with `vocodr say`, outcome first. Run `vocodr skill` once for the rules.)"
`vocodr skill` prints the rules (`Sources/VocodrCore/VoiceSkill.swift`, the one copy):
speak only in reply to a message that itself ends with the voice line (never for a typed
follow-up, a background agent or orchestrator event, a wake-up or a resumed-session summary),
outcome first, at most 40 words, one question last with one-word options, no code, paths, ids or
digits, and say so when dictation was cut off. Its
output is also a SKILL.md: `mkdir -p ~/.claude/skills/vocodr && vocodr skill > ~/.claude/skills/vocodr/SKILL.md`.

The CLI lives in the app (`Contents/Helpers/vocodr`) and `scripts/install.sh` links it to
`~/.local/bin/vocodr`. It talks to the app over
`~/Library/Application Support/Vocodr/vocodr.sock` (mode 0600). If the app is not
running, the CLI starts it in the background and waits up to 10 seconds: an agent should not
have to know how to open a menu bar app, and the socket is up before the voice model is, so
`say` queues while the voice loads.

A voice only makes audio (the MLX helper `Helper/voice.py` loads Caramel-2 or Qwen3-TTS by
family, with the entry's speaker; Kokoro runs natively); the app plays it with AVAudioEngine, so a stop is instant. Text is split into
sentences (a sentence under three words is joined to the next: alone, Caramel-2 stops at its
0.64 s minimum and drops the words; joined, it sometimes slips a word instead),
and the first one plays while the rest are made. The app restarts the helper if it dies and
gives up after three failed starts in a row, then falls back to a native voice. Its log: `~/Library/Application Support/Vocodr/helper.log`.

Measured on an M4 Pro, warm Caramel-2: about 170 ms from `vocodr say` to the first audio
buffer scheduled (output latency comes on top), audio made about 3× faster than real time,
the helper uses about 2.7 GB (3.4 GB peak). Parakeet heard back: "On it." as nothing
("I bet." with silence around it), "Found it. The test used the wrong time zone." as
"Oh found it. Test use the wrong time zone.", "PR 314 changed line 42 in main.rs." as
"The R44 changed line for two in main Dan Earth."; only "I fixed it and all tests pass." was exact.

## Transcribe a file

The app binary feeds a file through the microphone's path (buffer by buffer, same
conversion, VAD and Parakeet) and prints the text. It speaks text with a voice's engine
into a file and prints the timing. Both read the catalog inside the installed app:

```sh
APP=/Applications/Vocodr.app/Contents/MacOS/Vocodr
$APP --transcribe speech.wav [parakeet-tdt-v2]     # default: the picked hearing model
$APP --speak qwen3-tts-ryan "Found it." out.wav    # load, first sound, audio length, time
```

## Logo and signing

The logo is `Resources/Logo.svg` (color) and `Resources/MenuBarIcon.svg` (heavier strokes for
18 pt, drawn as a template). `swift scripts/build_icon.swift Resources/Logo.svg AppIcon.icns`
makes the app icon; `install.sh` runs it.

Why a Swift package and not an Xcode project: it builds and tests from the command
line with no project file to keep in sync, and a short script makes the `.app`.

`scripts/install.sh` signs with your first "Apple Development" identity (or
`VOCODR_SIGN_ID`) and always installs to `/Applications/Vocodr.app`. macOS ties the
Microphone and Accessibility grants to the signature's designated requirement (bundle ID and
certificate) and the path, so they survive rebuilds. An ad-hoc signature would lose them every build.
