<p align="center">
  <a href="https://vocodr.app/">
    <img src="design/banner.svg" alt="vocodr.app: Talk to any AI on your Mac. Hear it back." width="100%" />
  </a>
</p>

<p align="center">
  <a href="https://vocodr.app/"><strong>vocodr.app</strong></a> ·
  <a href="https://github.com/kagan-sh/vocodr/releases/latest"><strong>Download for Mac (.dmg)</strong></a> ·
  <a href="#install">Install</a> ·
  <a href="#quick-start">Quick start</a> ·
  <a href="docs/guide.md">Guide</a>
</p>

<p align="center">
  <img src="https://img.shields.io/github/v/release/kagan-sh/vocodr?style=flat-square&labelColor=111829&color=e2733f&label=release" alt="Latest release" />
  <img src="https://img.shields.io/github/downloads/kagan-sh/vocodr/total?style=flat-square&labelColor=111829&color=e2733f" alt="Downloads" />
  <img src="https://img.shields.io/github/license/kagan-sh/vocodr?style=flat-square&labelColor=111829&color=e2733f" alt="Apache 2.0" />
  <img src="https://img.shields.io/badge/macOS-26%2B%20%C2%B7%20Apple%20Silicon-efe9de?style=flat-square&labelColor=111829" alt="macOS 26 or later on Apple Silicon" />
</p>

A macOS menu-bar app that adds local voice-in and voice-out to any AI chat box or coding agent.
Focus any chat input (Claude, ChatGPT, terminal, or IDE), hold **⌥Space** to speak, let go to send,
and hear natural voice replies out loud with `vocodr say`. Typed messages stay silent.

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

No account, no telemetry. Speech recognition and voice synthesis run locally on your Mac; the network is used only to download pinned models from Hugging Face.

[Apache 2.0](LICENSE) · Third-party credits in [NOTICE](NOTICE).
