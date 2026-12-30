# Vocodr: rules for every change

When sources disagree, the code and its tests win, then this file, then `docs/`. A skill or template that disagrees with this file loses.

## Build and test

- Xcode 27 (Swift 6.4) on macOS 26 or later, Apple Silicon. `swift build` builds the app, the CLI and
  the core library; warnings are errors in every Vocodr target (`Package.swift`).
- `swift test` runs three targets: `VocodrCoreTests` (unit), `VocodrCLITests` (help text) and
  `VocodrIntegrationTests` (the real `vocodr` binary against a socket server and a fake voice, model
  downloads against a local HTTP server, and the helper protocol against a stub helper).
- `scripts/smoke.sh` builds Vocodr.app (debug, signed ad hoc), starts it with its own bundle id and an
  empty `VOCODR_DATA_DIR` beside any installed Vocodr, and drives `status`, `say`, `stop` and `skill`
  through the real socket.
- Before you push, run `scripts/check.sh` (the pre-push hook does): the same steps as CI (format,
  shell lint, commit message samples, comment rules, size budget, leftovers, typos, duplicates,
  workflow lint and audit, secrets, build, tests, smoke). It takes about 20 seconds warm.
- `scripts/install.sh` builds a release, signs it with your Apple Development identity, installs it
  to `/Applications/Vocodr.app` and starts it. Check the result with `vocodr status`.
- Pinned tools come from `scripts/tools.sh` (typos, gitleaks, actionlint, shellcheck and zizmor by
  sha256; ast-grep and jscpd at their pinned versions through npx when the installed one differs). swift-format is Xcode's, checked
  against `scripts/swift-format-version`.

- A merge to `main` never publishes a release: no workflow publishes on a push or a tag. A release
  workflow runs only when started by hand (`workflow_dispatch`).
- When GitHub gives a `ci` or `release` job no runner, `.github/workflows/rerun.yml` reruns it, three
  times at most. A job that failed after it started is never rerun.

### What CI cannot run, and how it is covered

A CI runner has no microphone, no person to grant Microphone or Accessibility (TCC), and no models.
So these are not run there:

| Not on CI | Covered by |
|---|---|
| Hotkey press and release (Carbon events) | `HotkeyGestureTests` (hold, tap, toggle from timed edges) |
| Microphone capture | `DeviceChoiceTests` (which microphone and speaker to use); on a Mac, `Vocodr --transcribe <file>` runs a file through the microphone's path |
| The floating square: windows, animation, power use | `SquareTests` (faces, motion, tricks, limits, places) |
| Paste into another app (Accessibility, ⌘V) | `PasteTextTests` (the voice line and the text pasted) |
| Speaking with a real voice | `SpeechQueueTests`, `SentencesTests`, `SpokenTextTests`, the stub helper; on a Mac, `Vocodr --speak <voice> <text> <out.wav>` |
| Downloading real models | `ModelFetchTests` against a local server; `CatalogTests` reads the shipped catalog |

After a change to any row's left side, try it by hand in the installed app and say so in the commit body.

## Skills to load before you write code

Community skills, not in this repository; install the one that fits before you start:

| When | Skill | Source |
|---|---|---|
| Any Swift: names, labels, docs | `swift-api-design-guidelines` | [Erikote04/Swift-API-Design-Guidelines-Agent-Skill](https://github.com/Erikote04/Swift-API-Design-Guidelines-Agent-Skill) |
| SwiftUI views and state; review a view | `swiftui-pro` | [twostraws/SwiftUI-Agent-Skill](https://github.com/twostraws/SwiftUI-Agent-Skill) |
| Any async, actor, audio thread or C callback; review isolation | `swift-concurrency-pro` | [twostraws/Swift-Concurrency-Agent-Skill](https://github.com/twostraws/Swift-Concurrency-Agent-Skill) |
| Tests | `swift-testing-pro` | [twostraws/Swift-Testing-Agent-Skill](https://github.com/twostraws/Swift-Testing-Agent-Skill) |
| Hotkey, menu bar, pill, paste, permissions | `os-integrations` (read `recipes.md`) | [daveebbelaar/bama](https://github.com/daveebbelaar/bama), `skills/code/os-integrations` |
| The `vocodr` CLI and its socket | `agent-cli` | [daveebbelaar/bama](https://github.com/daveebbelaar/bama), `skills/code/agent-cli` |
| Package layout, .app bundle, signing | `macos-spm-app-packaging` | [dimillian/skills](https://github.com/dimillian/skills) |

Also useful: `swiftui-expert-skill` ([avdlee/swiftui-agent-skill](https://github.com/avdlee/swiftui-agent-skill)),
`guide-swift-concurrency` ([vabole/apple-skills](https://github.com/vabole/apple-skills)) and
`swiftui-performance` ([dpearson2699/swift-ios-skills](https://github.com/dpearson2699/swift-ios-skills)).
A review cites the rule it applies, by skill and rule.
Templates in skills are references: take what fits, never a whole scaffold.

## Apple rules this app follows

- **macOS 26 or newer only.** Use the macOS 26 APIs (Liquid Glass) directly; no `#available` checks or code for older systems.
- **Swift 6 language mode, complete strict concurrency.** UI and app state on `@MainActor`. Audio and model work off the main actor. No `DispatchQueue` except to bridge a C or AppKit callback. ([migration guide](https://www.swift.org/migration/documentation/migrationguide/))
- **Names follow the [Swift API Design Guidelines](https://www.swift.org/documentation/api-design-guidelines/).**
- **Menu bar only:** `LSUIElement = YES`, `MenuBarExtra`, a template (monochrome) icon. Short menu, no Dock icon. ([HIG: the menu bar](https://developer.apple.com/design/human-interface-guidelines/the-menu-bar), [Designing for macOS](https://developer.apple.com/design/human-interface-guidelines/designing-for-macos))
- **No Shortcuts support:** no App Intents, App Shortcuts or Spotlight actions.
- **The pill never takes focus.** `NSPanel` with `.nonactivatingPanel`, so the target app stays in front and Cmd-V lands there.
- **Hotkey:** Carbon `RegisterEventHotKey` (press and release events, no permission). Use an event tap only if that cannot do the job, because a tap needs Accessibility or Input Monitoring.
- **Paste:** `NSPasteboard` plus a `CGEvent` Cmd-V, which needs Accessibility. Check with [`AXIsProcessTrustedWithOptions`](https://developer.apple.com/documentation/applicationservices/1459186-axisprocesstrustedwithoptions). Refuse while `IsSecureEventInputEnabled()` is true. Restore the old clipboard.
- **Microphone:** `NSMicrophoneUsageDescription` in Info.plist, [ask at the moment of need](https://developer.apple.com/documentation/avfoundation/requesting-authorization-to-capture-and-save-media), with a one-line reason. Each permission is asked when first needed, never all at launch. ([HIG: privacy](https://developer.apple.com/design/human-interface-guidelines/privacy))
- **Signing:** [hardened runtime](https://developer.apple.com/documentation/security/hardened-runtime) on, with the `com.apple.security.device.audio-input` entitlement. No App Sandbox (posting keys to other apps needs it off). Sign local builds with a **stable Apple Development identity**, not ad hoc: an ad-hoc signature changes every build, so macOS forgets the Accessibility and Microphone grants each time. Ad hoc is for CI and the smoke test only.
- **Install to one fixed path** (`/Applications/Vocodr.app`, the only copy) so permission grants stick.
- **Accessibility:** the pill and menu have VoiceOver labels and respect Reduce Motion. ([HIG: accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility))
- **Launch at login:** [`SMAppService.mainApp`](https://developer.apple.com/documentation/servicemanagement/smappservice).
- **Tests:** [Swift Testing](https://developer.apple.com/documentation/testing) (`@Test`, `#expect`), not XCTest.

## Laconic

- Write the smallest code that does the job: no speculative options, no protocol with one
  implementor, no wrapper that only forwards, no helper used once.
- Before you write a helper, a check or a start path, search for the one that exists and call it.
- Logic that needs no AppKit, audio or model goes in `VocodrCore`, where tests reach it.
- Delete what you replace: no shims, no dead code, no commented-out code.
- `scripts/size-budget.sh` reads `.config/size-budget.txt`: files over 300 lines and functions over 80
  fail unless listed, and the product total has a ceiling. A count is an alarm, not a goal: split only
  along a real seam, or raise the line in the same change with a comment saying why.

## Comments

- No comments except where the code would surprise a reader. State the fact, not the story of the change.
- Doc comments (`///`) only on internal, package or public declarations; a private or fileprivate one
  takes a short `//` or nothing.
- `scripts/comment-check.sh` (ast-grep rules in `.config/ast-grep/`) refuses a narrative comment (including
  the story of earlier versions), commented-out code, a doc comment on a private declaration and an `ast-grep-ignore` without a reason. The per-file count in
  `.config/comment-baseline.txt` only goes down.
- A `// swift-format-ignore: <Rule>` needs a `//` line above it that says why.

## Fixes and tests

- A fix names its cause. If you cannot reproduce a bug, say so and change no code for it.
- A `fix:` commit carries a regression test that fails on the code before the fix: undo the fix by
  hand, see the test fail, restore.
- A test must be able to fail when its behaviour breaks. Parameterise where the cases share one shape.
- A test that needs a folder, a socket or a server makes its own (`ScratchFolder`, `FixtureServer`)
  and never touches `~/Library/Application Support/Vocodr`.
- `scripts/leftover-check.sh` refuses TODO, FIXME, XXX, HACK and TEMP comments, print debugging, and
  disabled tests.

## Commits

- Conventional Commits: `type(scope)!: subject` under 72 characters; types feat, fix, perf, refactor,
  docs, test, build, ci, chore, style, revert. CI's `title` job checks a pull request title the same way.
- Commit messages and pull requests carry the change, not the tooling. Never add a `Co-authored-by`,
  `Generated with`, `Assisted-by`, `Created-by` or `Made-with` line that names an AI tool
  (`scripts/attribution-check.sh` refuses one in the hook and in CI). Never put a
  person's name (except in copyright notices), email or a local path (`/Users/...`) in a file, and never commit agent thread data.
- Turn the hooks on in a fresh clone: `git config core.hooksPath .githooks`. `pre-commit` runs the
  format and comment checks on what is staged (about a second); `commit-msg` checks the message;
  `pre-push` runs `scripts/check.sh`. Never bypass them.
