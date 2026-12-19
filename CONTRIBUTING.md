# Contributing

## Setup

You need macOS 26 or later on Apple Silicon and Xcode 27 (Swift 6.4). For the Caramel-2 and
Qwen3-TTS voices, Vocodr downloads its own pinned [uv](https://docs.astral.sh/uv/) binary (or uses
Homebrew's `uv` if installed).

```bash
git clone https://github.com/kagan-sh/vocodr.git
cd vocodr
git config core.hooksPath .githooks   # turns on the hooks, once per clone
```

## Checks

`scripts/check.sh` runs every check CI runs: format, shell lint, commit message samples, comment
rules, size budget, leftovers, typos, duplicates, workflow lint, secrets, build, tests and an
end-to-end smoke run. It fetches its pinned tools on first use (`scripts/tools.sh`).

The hooks run the same scripts:

- `pre-commit`: format and comment rules on the staged files, about a second.
- `commit-msg`: the Conventional Commit subject and no AI attribution.
- `pre-push`: `scripts/check.sh`, about 20 seconds warm.

Never bypass a hook. CI runs `scripts/check.sh` again, and checks each pull request's title, commit
messages and description.

## Commits and pull requests

[Conventional Commits](https://www.conventionalcommits.org/): `type(scope)!: subject`, under 72
characters; types feat, fix, perf, refactor, docs, test, build, ci, chore, style, revert. The PR title
follows the same rule. A `fix:` carries a test that fails without the fix. No `Co-authored-by` or
similar line that names an AI tool.

[AGENTS.md](AGENTS.md) holds the rules for every change, for a person or an agent. Where sources
disagree, the code and its tests win, then AGENTS.md, then the docs.

## Run the app

macOS ties the Microphone and Accessibility grants to the app's signature and path, so sign with a
stable identity: an "Apple Development" certificate from Xcode (Settings › Accounts) is enough.

```bash
scripts/install.sh                                # first Apple Development identity
VOCODR_SIGN_ID="<identity or SHA-1>" scripts/install.sh   # or pick one
vocodr status
```

`install.sh` builds a release, signs it, installs it to `/Applications/Vocodr.app` and starts it.
List your identities with `security find-identity -v -p codesigning`.

With no identity, `scripts/bundle.sh debug - /tmp/Vocodr.app` builds an app signed ad hoc. macOS
forgets its Microphone and Accessibility grants on every rebuild, so use it only to look around.
