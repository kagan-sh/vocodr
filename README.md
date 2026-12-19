<h3 align="center">
  <img src="design/icon.svg" width="80" alt="" /><br />
  Vocodr
</h3>

<p align="center">The voice driver for your agents.</p>

<p align="center">
  <img src="https://img.shields.io/github/v/release/kagan-sh/vocodr?style=flat-square&labelColor=111829&color=e2733f&label=release" alt="Latest release" />
  <img src="https://img.shields.io/github/downloads/kagan-sh/vocodr/total?style=flat-square&labelColor=111829&color=e2733f" alt="Downloads" />
  <img src="https://img.shields.io/github/license/kagan-sh/vocodr?style=flat-square&labelColor=111829&color=e2733f" alt="Apache 2.0" />
  <img src="https://img.shields.io/badge/macOS-26%2B%20%C2%B7%20Apple%20Silicon-efe9de?style=flat-square&labelColor=111829" alt="macOS 26 or later on Apple Silicon" />
</p>

<p align="center">
  <a href="#install">Install</a> · <a href="#the-voice-skill">Voice skill</a> · <a href="docs/guide.md">Guide</a>
</p>

Hold a key, talk, and your words are pasted into the app in front: Claude Code in a terminal, Codex,
kagan, any agent with a chat box. The agent answers out loud with `vocodr say`, in a natural local
voice. Speech recognition and the voices run on your Mac.

- **Talk**: hold ⌥Space to talk and release to paste, or tap to start and tap to stop. A pill at the
  bottom of the screen shows the words as they are heard. Esc cancels a take while listening or
  stops the voice; ⌥Space also stops the voice at once.
- **Listen**: every paste ends with a short voice line that tells the agent to answer with
  `vocodr say`, outcome first, in a few plain words.
- **Read aloud**: select text in any app, then Services › Read Aloud with Vocodr.
- **Menu bar only**: no Dock icon. Settings holds the talk shortcut, the voice, its quality and pace,
  the microphone and speaker, and the models.

## Install

For macOS 26 or later on Apple Silicon.

From Homebrew:

```bash
brew tap kagan-sh/tap
brew trust --tap kagan-sh/tap
brew install --cask kagan-sh/tap/vocodr
```

Homebrew 7 loads a cask from a tap outside `homebrew/cask` only after you trust that tap. The cask
installs `Vocodr.app` in `/Applications` and adds `vocodr` to your `PATH`.

From the [releases page](https://github.com/kagan-sh/vocodr/releases):

1. Download the signed `.dmg`.
2. Move `Vocodr.app` to `/Applications`. Keep it there: macOS ties the permissions to that path.
3. Link the CLI: `ln -sf /Applications/Vocodr.app/Contents/Helpers/vocodr ~/.local/bin/vocodr`.

## First run

1. Open Vocodr. A setup window walks through **Microphone** and **Accessibility** (so Vocodr can
   send ⌘V to the app in front), downloads the default hearing model (Parakeet TDT v3, 484 MB) and
   a voice, lets you pick a talk key and test it, and shows the one-line voice skill install.
2. Kokoro Heart (144 MB) runs natively. Caramel-2 and Qwen3-TTS run in a Python helper (about 3 GB
   each); Vocodr downloads its own pinned `uv` binary (or uses Homebrew's `uv` if installed).

Vocodr refuses to paste while a password field has focus, keeps dictations out of clipboard history,
and restores your clipboard afterward.

## The voice skill

The voice line points the agent at `vocodr skill`, which prints the rules for a spoken reply: speak
only when the message has the voice line, outcome first, at most 40 words, one question last with
one-word options, no code, paths or ids. Install it as a skill so the agent has it before the first
reply:

```bash
mkdir -p ~/.claude/skills/vocodr && vocodr skill > ~/.claude/skills/vocodr/SKILL.md
```

[`eval/`](eval/README.md) checks that agents follow it, with promptfoo and real agent sessions.

## Models

Every model is pinned to a Hugging Face commit and a sha256 in `Resources/catalog.json`. Settings ›
Models downloads them in the background, resumes a stopped download, and keeps a file only when its
checksum matches.

| Model | Kind | On disk |
|---|---|---|
| Parakeet TDT v3 | hearing, 25 languages (default) | 484 MB |
| Parakeet TDT v2 | hearing, English | 465 MB |
| Caramel-2 male | voice (default) | 2.39 GB + helper 505 MB |
| Qwen3-TTS Ryan | voice | 2.70 GB + helper 505 MB |
| Kokoro Heart | voice, native | 144 MB |

If the picked voice cannot speak, a downloaded native voice speaks and the menu says why.

## CLI

```bash
vocodr say "Found it. The test used the wrong time zone."   # queues it, returns at once
echo "Done." | vocodr say
vocodr say --tone happy "All the tests pass."   # normal (default), serious, thinking or happy
vocodr stop      # stop now, drop the queue
vocodr status    # {"queued":0,"state":"ready","voice":"caramel-2-male"}
vocodr skill     # the voice rules for agents; works without the app
```

The CLI talks to the app over a Unix socket that only you can open
(`~/Library/Application Support/Vocodr/vocodr.sock`, mode 0600). If the app is not running, the CLI
starts it and waits up to 10 seconds. Exit codes: 1 the app refused, 2 a usage error, 4 no app.

## Build from source

Needs Xcode 27 (Swift 6.4) on macOS 26 or later, Apple Silicon, and an "Apple Development" signing
identity.

```bash
git config core.hooksPath .githooks
scripts/check.sh      # everything CI runs: format, comment rules, size, typos, duplicates, secrets, build, tests, smoke
scripts/install.sh    # build, sign, install to /Applications/Vocodr.app, start it
```

`install.sh` signs with a stable identity and always installs to the same path, so the Microphone
and Accessibility grants survive a rebuild. [CONTRIBUTING.md](CONTRIBUTING.md) has the setup, checks
and hooks, [AGENTS.md](AGENTS.md) the rules for every change, and [docs/guide.md](docs/guide.md) how
each part behaves. Report a vulnerability privately, as [SECURITY.md](SECURITY.md) says.

## Privacy

Vocodr has no account and sends no telemetry. What you say is heard and turned into text on your
Mac, and replies are spoken on your Mac. The network is used only to download the models you pick,
from pinned Hugging Face commits. Models and logs live in `~/Library/Application Support/Vocodr`.

## Licence

[Apache 2.0](LICENSE). Third-party credits, including the models, are in [NOTICE](NOTICE).
