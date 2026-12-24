# Vocodr Guide

Vocodr is a menu-bar app that adds local voice-in and voice-out to any coding agent on macOS 26+ (Apple Silicon). Everything — speech recognition and voice synthesis — runs on your Mac.

## How it works

1. Click into any agent's chat box (Claude Code, Codex, Cursor, OpenCode, kagan, or any terminal/IDE input).
2. Hold **⌥Space** (or tap to start, tap again to stop) and speak.
3. Vocodr transcribes your speech and pastes it with a short one-message voice cue asking the agent to reply out loud using `vocodr say`.
4. Press **Return** to send (or enable **Send after pasting** in Settings).
5. Your agent runs `vocodr say` and answers out loud. Any message you type normally stays silent.

Press **Esc** anytime to cancel while listening, cancel a pending auto-send, or stop speech immediately. Pressing **⌥Space** while Vocodr is speaking interrupts the voice and starts a new take.

## Controls & menu bar

Vocodr runs in the menu bar with no Dock icon (a Dock icon appears only while Settings or Setup is open).

- **Menu bar icon:** Shows when Vocodr is ready, loading, listening, or speaking.
- **Dub mode (`Tab`):** Tap **Tab** while listening to switch between `Text` and `Dub` (`⌘Tab` stays reserved for app switching if your talk shortcut uses `⌘`). Vocodr re-voices your speech in your local voice and pastes an `.m4a` voice clip into apps like Telegram or Slack (without the agent voice cue). Resets to `Text` on the next take.
- **Call Mode lock:** Call Mode locks to the field (or, when the app names no field, the window) that has focus when it starts, and the pill shows that app's icon with a small lock. Move to another field, tab or app and each turn still goes to the locked one: Vocodr brings it forward, opens its tab again, pastes, presses Return, and takes you back. This needs an app that tells macOS which tab is selected; in one that does not, stay on the locked tab. In kagan, each turn goes straight to the locked thread's agent and nothing moves on screen. Click the pill or the square, or use the menu bar, to unlock and follow focus; click again to lock to the field you are in. If the locked field closes or cannot be reached, the turn is kept for **Paste Last Dictation**.
- **Floating square:** Choose **Pill** or **Floating square** during Setup, or later in **Settings › General** under **Show Vocodr as**. The square, a small living face, is what a new install starts with; if you used Vocodr before it, you keep the pill until you change it. When you dictate, it flies to the text field you talk into, and a little screen slides out of its side to say what happens: listening, sending in 3, who speaks, Call Mode or an error. When a reply is spoken by a named agent, its sign and face take that agent's colour and go back when the agent finishes. When a reply is spoken and that chat is still in front, it flies back there. After 8 seconds with nothing to do it hops off the edge of the screen; after you send a turn it waits in a quiet corner for up to two and a half minutes for the answer. Turn on **Keep it on screen** to have it rest in its corner instead, and **Show your words** to see your words while you talk. Pick one of six enamel **Colour**s and a **Size** (**Small**, **Regular** or **Large**). In an app that does not share its text field with Accessibility, it flies to the lower part of the window. Lit marks round its dial always mean the microphone is on. Drag it anywhere, or double-click to send it back to its corner. Choose **Calm** for fewer tricks. It does not move while you type, and does not fly with Reduce Motion or Low Power Mode on. It shows in screen recordings and shared screens.
- **Call Mode mute (`⌥⇧M`):** During Call Mode, press **⌥⇧M** or choose **Mute Microphone** in the menu bar to turn the microphone off; do it again to turn it back on. Agents can still speak while you are muted. Words you had not sent yet are dropped. Each call starts unmuted.
- **Talk and draw (`⌥⇧D`):** Turn on **Talk and draw** in Setup or in **Settings › General**. Press **⌥⇧D** to start a take with drawing on, or to turn drawing on or off during a take or Call Mode. Drag to circle something; the ink stays a moment, then becomes a numbered photo in your words. A single click makes no photo. In Call Mode your words wait while drawing is on; **Esc** turns drawing off, and they are sent with the photos after the usual pause. In a take, **Esc** turns drawing off and keeps the photos. **Esc** again cancels the take or ends the call. **⌫** removes the last stroke. It needs **Screen Recording** in **Privacy & Security > Screen & System Audio Recording**. Photos go to the agent and may reach its model provider; Vocodr keeps them for 24 hours. One stroke makes one photo, there is no video or editing, and the crop stays on the stroke's screen.
- **Voice Cue for Agents:** Turn off **Add the voice line to every paste** in **Settings › General** when dictating into non-agent apps (Slack, Mail, Notes) so only your plain words are pasted.
- **Paste Last Dictation:** Pick one of your last three takes to paste it again (if transcription failed, Vocodr keeps the audio so you can retry). They are gone when Vocodr quits.
- **Read Aloud service:** Select text in any macOS app and choose **Services › Read Aloud with Vocodr**.
- **Privacy safeguards:** Vocodr refuses to paste into password fields (secure input), marks pasted text transient so clipboard history managers ignore it, and restores your previous clipboard afterward.
- **Accessibility:** Full VoiceOver announcements and Reduce Motion support.

## Settings

Open **Settings…** (`⌘,`) from the menu bar:

- **General:** Customize the talk shortcut (supports `⌘`, `⌥`, `⌃`, or standalone `F13`–`F20`), haptic feedback, open at login, voice cue toggle, auto-send countdown, live microphone meter, whether Vocodr shows as the pill or the floating square (with its **Colour**, **Size**, mood and options when the square is chosen), and the Call Mode **End-of-turn pause** (`Quick`, `Balanced`, or `Patient`). Call Mode reads your last words: a finished sentence is sent soon, one that stops on a word such as "and" or "uh" waits several seconds more, and pauses you talk on after make it wait longer for the rest of the call. After moving the pill, **Reset Pill Position** appears there (double-clicking the pill recenters it too).
- **Help:** The menu bar **Help** submenu holds **Quick Guide…**, **Setup…**, and **Check for Updates…**.
- **Voice:** Pick your voice, quality steps (for Caramel-2), and speaking pace (`0.85×` to `1.2×`), and play a sample.
- **Sound:** Choose your microphone and speaker, or follow **System Default** automatically. Unplugging a picked device falls back to System Default and switches back when reconnected. **Play sounds** gives a wooden tap when you press the talk shortcut, a rising pair when Call Mode starts (talk after it), and a falling pair when a reply is on its way.
- **Models:** Download or delete hearing and voice models.

## Models

Every model is downloaded on demand from a pinned Hugging Face commit and verified by SHA-256 checksum (`Resources/catalog.json`). Downloads run in the background and resume cleanly if interrupted.

| Model | Role | Size | Notes |
| --- | --- | --- | --- |
| Parakeet TDT v3 | Hearing (25 languages, default) | 484 MB | Includes Silero VAD |
| Parakeet TDT v2 | Hearing (English) | 465 MB | Includes Silero VAD |
| Parakeet Ultra | Hearing (25 languages) | 633 MB | Higher accuracy |
| Parakeet Redux | Hearing (25 languages) | 221 MB | Smaller, faster |
| Caramel-2 (male / female) | Voice (default) | 2.39 GB + 505 MB helper | Shares weights across speakers |
| Qwen3-TTS (Ryan / Aiden) | Voice | 2.70 GB + 505 MB helper | Shares weights across speakers |
| Kokoro (Heart / Bella) | Voice (native) | 144 MB | Fast start, no Python helper |

Caramel-2 and Qwen3-TTS run in an isolated local Python environment managed by `uv`. Vocodr installs its own pinned `uv` binary in one click during Setup (or uses Homebrew's `uv` if installed). If your selected voice is unavailable, Vocodr automatically falls back to any installed native voice.

## Agent skills & CLI

The `vocodr` CLI lives inside `Vocodr.app/Contents/Helpers/vocodr` (linked into your `PATH` automatically by Homebrew, or via **Install CLI** in Setup).

```sh
vocodr say "Found it. The tests pass now."
echo "Done." | vocodr say
vocodr say --tone happy "All checks are green."   # normal, serious, thinking, or happy
vocodr export --out reply.m4a "Meet me in ten."   # render .m4a or .wav with the active voice
echo "Done." | vocodr export -o reply.wav
vocodr stop                                       # stop speaking and clear the queue
vocodr status                                     # {"queued":0,"state":"ready","voice":"caramel-2-male"}
vocodr skill                                      # print the voice rules (works without the app)
```

If Vocodr isn't running, `vocodr say`, `export`, `stop`, and `status` launch it in the background automatically over a user-only Unix socket (`~/Library/Application Support/Vocodr/vocodr.sock`, mode `0600`).

To give Claude Code the voice rules up front:

```sh
mkdir -p ~/.claude/skills/vocodr && vocodr skill > ~/.claude/skills/vocodr/SKILL.md
```

Other shell-capable agents (Codex, Cursor, OpenCode, kagan) read the rules automatically the first time you speak via the pasted voice cue.

## Troubleshooting

- **Permissions keep resetting:** Keep `Vocodr.app` in `/Applications/Vocodr.app`. macOS ties Microphone and Accessibility permissions to the app's path and signature.
- **Agent says `command not found: vocodr`:** Open **Vocodr › Setup… › Agents** and click **Install CLI**, or symlink it manually: `ln -sf /Applications/Vocodr.app/Contents/Helpers/vocodr ~/.local/bin/vocodr`.
- **Voice helper logs:** `~/Library/Application Support/Vocodr/helper.log`.
