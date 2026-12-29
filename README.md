<h3 align="center">
  <img src="design/icon.svg" width="80" alt="" /><br />
  Vocodr
</h3>

<p align="center">Talk to any AI on your Mac. Hear it back.</p>

<p align="center">
  <img src="https://img.shields.io/github/v/release/kagan-sh/vocodr?style=flat-square&labelColor=111829&color=e2733f&label=release" alt="Latest release" />
  <img src="https://img.shields.io/github/actions/workflow/status/kagan-sh/vocodr/ci.yml?branch=main&style=flat-square&labelColor=111829&color=e2733f&label=CI" alt="CI status" />
  <img src="https://img.shields.io/github/license/kagan-sh/vocodr?style=flat-square&labelColor=111829&color=e2733f" alt="Apache 2.0" />
  <img src="https://img.shields.io/badge/macOS-26%2B%20%C2%B7%20Apple%20Silicon-efe9de?style=flat-square&labelColor=111829" alt="macOS 26 or later on Apple Silicon" />
</p>

<p align="center">
  <a href="#install">Install</a> · <a href="#quick-start">Quick start</a> · <a href="docs/guide.md">Guide</a>
</p>

A native macOS menu-bar app that adds 100% local two-way voice to any coding agent or AI chat
box. Focus **Claude Code, Codex, Cursor, OpenCode, Kagan**, or any terminal/chat input, hold
**⌥Space** to talk, and hear your agent answer out loud with `vocodr say`. Typed messages stay
silent. Tap **Tab** while talking to re-voice your take and paste an `.m4a` voice clip straight
into Telegram or Slack.

Try the interactive live demo at **[vocodr.app](https://vocodr.app/)**.

## Install

Requires macOS 26+ on Apple Silicon.

**Direct download (recommended):** grab the signed `.dmg` from [GitHub Releases](https://github.com/kagan-sh/vocodr/releases/latest), drag `Vocodr.app` to `/Applications`, and open it.

**Homebrew:**

```bash
brew tap kagan-sh/tap
brew trust --tap kagan-sh/tap
brew install --cask kagan-sh/tap/vocodr
```

## What you get

- **Two-way voice in any terminal or IDE:** works with every shell-capable agent without cloud lock-in or quota burn.
- **100% on-device, both ways:** local **Parakeet TDT v3** speech recognition paired with local **Caramel-2**, **Qwen3-TTS**, or **Kokoro** voices on Apple Silicon.
- **Talk and Draw (`⌥⇧D`):** circle anything on screen while speaking — Vocodr crops each stroke into a numbered photo attached to your prompt so agents see exactly what you mean.
- **Hands-free Call Mode:** lock onto one chat field, tab, or Kagan thread and talk back and forth without touching the keyboard (`⌥⇧M` to mute).
- **Dub voice clips (`Tab`) & CLI export:** tap **Tab** while listening to paste a synthesized `.m4a` voice note into chat apps, or render `.m4a`/`.wav` files with `vocodr export`.
- **Native macOS 26 Liquid Glass pill:** non-activating panel never steals focus, blocks password fields, restores your clipboard, and updates via Sparkle.

## Quick start

1. Open **Vocodr**: Setup walks through Microphone, Accessibility (to paste), downloading a speech model and voice, and installing the `vocodr` CLI.
2. Focus any chat input, hold **⌥Space** to talk, let go to paste, and let it auto-send (or press `Esc` to cancel and keep editing).
3. Optional: install the voice skill once for Claude Code so replies are sharp from the first turn:

```bash
mkdir -p ~/.claude/skills/vocodr && vocodr skill > ~/.claude/skills/vocodr/SKILL.md
```

## CLI

```bash
vocodr say "Found it. The tests pass now."       # speak out loud (--tone normal|serious|thinking|happy)
vocodr export -o reply.m4a "Meet me in ten."     # save synthesized speech to .m4a or .wav
vocodr stop                                      # stop immediately and clear the queue
vocodr status                                    # JSON status for agents
vocodr skill                                     # print the voice rules (works without the app)
```

## Build from source

Needs Xcode 27 (Swift 6.4) on macOS 26+ (Apple Silicon) and an Apple Development signing identity.

```bash
git config core.hooksPath .githooks
scripts/check.sh      # format, lint, tests, and smoke check
scripts/install.sh    # build, sign, install to /Applications/Vocodr.app, and launch
```

See [CONTRIBUTING.md](CONTRIBUTING.md), [docs/guide.md](docs/guide.md), and [SECURITY.md](SECURITY.md).

## Privacy & Licence

No account, no telemetry. Speech recognition and voice synthesis run locally on your Mac; the network is used only to download pinned models from Hugging Face and check for app updates via Sparkle.

[Apache 2.0](LICENSE) · Third-party credits in [NOTICE](NOTICE).

Built by [kagan-sh](https://github.com/kagan-sh) alongside **[Kagan](https://github.com/kagan-sh/kagan)** — a native Rust/GPUI agentic IDE you extend by asking.
