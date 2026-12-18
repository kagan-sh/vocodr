# Vocodr: rules for every change

PLAN.md is the spec. When a skill or template disagrees with PLAN.md, PLAN.md wins.

## Skills to load before you write code (in `.claude/skills/` and `~/.claude/skills/`)

| When | Skill |
|---|---|
| Hotkey, menu bar, pill, paste, permissions | `os-integrations` (read `recipes.md`) |
| Package layout, .app bundle, signing, run script | `macos-spm-app-packaging`, `swiftpm-macos` |
| Overlay panel, pasteboard, AppKit in SwiftUI | `appkit-interop` (`references/window-panels.md`, `drag-drop-pasteboard.md`) |
| The `vocodr` CLI and its socket (slice 2) | `agent-cli` |
| SwiftUI views and state | `swiftui-expert-skill` |
| Any async, actor, audio thread or C callback | `guide-swift-concurrency` |
| Tests | `swift-testing-expert` |

Templates in skills are references. Take what fits; do not copy a whole scaffold you do not need.

## Apple rules this app follows

- **macOS 26 or newer only.** Use the macOS 26 APIs (Liquid Glass) directly; no `#available` checks or code for older systems.
- **Swift 6 language mode, complete strict concurrency.** UI and app state on `@MainActor`. Audio and model work off the main actor. No `DispatchQueue` except to bridge a C or AppKit callback. ([migration guide](https://www.swift.org/migration/documentation/migrationguide/))
- **Names follow the [Swift API Design Guidelines](https://www.swift.org/documentation/api-design-guidelines/).**
- **Menu bar only:** `LSUIElement = YES`, `MenuBarExtra`, a template (monochrome) icon. Short menu, no Dock icon. ([HIG: the menu bar](https://developer.apple.com/design/human-interface-guidelines/the-menu-bar), [Designing for macOS](https://developer.apple.com/design/human-interface-guidelines/designing-for-macos))
- **No Shortcuts support:** no App Intents, App Shortcuts or Spotlight actions (the person decided this, 2026-12-17).
- **The pill never takes focus.** `NSPanel` with `.nonactivatingPanel`, so the target app stays in front and Cmd-V lands there.
- **Hotkey:** Carbon `RegisterEventHotKey` (press and release events, no permission). Use an event tap only if that cannot do the job, because a tap needs Accessibility or Input Monitoring.
- **Paste:** `NSPasteboard` plus a `CGEvent` Cmd-V, which needs Accessibility. Check with [`AXIsProcessTrustedWithOptions`](https://developer.apple.com/documentation/applicationservices/1459186-axisprocesstrustedwithoptions). Refuse while `IsSecureEventInputEnabled()` is true. Restore the old clipboard.
- **Microphone:** `NSMicrophoneUsageDescription` in Info.plist, [ask at the moment of need](https://developer.apple.com/documentation/avfoundation/requesting-authorization-to-capture-and-save-media), with a one-line reason. Each permission is asked when first needed, never all at launch. ([HIG: privacy](https://developer.apple.com/design/human-interface-guidelines/privacy))
- **Signing:** [hardened runtime](https://developer.apple.com/documentation/security/hardened-runtime) on, with the `com.apple.security.device.audio-input` entitlement. No App Sandbox (posting keys to other apps needs it off). Sign with a **stable local identity** (`setup_dev_signing.sh` in `macos-spm-app-packaging`), not plain ad-hoc. An ad-hoc signature changes every build, so macOS forgets the Accessibility and Microphone grants each time.
- **Install to one fixed path** (`/Applications/Vocodr.app`, the only copy) so permission grants stick.
- **Accessibility:** the pill and menu have VoiceOver labels and respect Reduce Motion. ([HIG: accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility))
- **Launch at login (slice 4):** [`SMAppService.mainApp`](https://developer.apple.com/documentation/servicemanagement/smappservice).
- **Tests:** [Swift Testing](https://developer.apple.com/documentation/testing) (`@Test`, `#expect`), not XCTest.
- **App icon (slice 4):** [HIG: app icons](https://developer.apple.com/design/human-interface-guidelines/app-icons).

## Code

- Small, modular, one job per type. No dead code, no speculative options, no protocol with one implementor.
- No comments unless the code would surprise a reader.
- Commit each working step on `main`. No remote yet; do not push.
- Commit messages are Conventional Commits: `type(scope)!: subject` under 72 characters, types
  feat, fix, perf, refactor, docs, test, build, ci, chore, style, revert. No AI attribution lines.
  `.githooks/commit-msg` enforces it; a fresh clone turns it on with `git config core.hooksPath .githooks`.
