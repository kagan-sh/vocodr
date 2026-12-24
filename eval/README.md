# Skill eval

`eval/` checks that agents follow `vocodr skill`, with [promptfoo](https://www.promptfoo.dev/docs/guides/test-agent-skills/)
and real Claude Haiku 5.5 sessions (`claude-haiku-5-5`, the weakest target):

```sh
eval/run.sh dev --repeat 3 --filter-providers '^(before|shipped)$' --filter-range 0:44
eval/run.sh final --repeat 3 --filter-providers '^(before|shipped)$'
```

It needs Node and a signed-in Claude Code (no API key). Each case is one session through the
Claude Agent SDK (`eval/provider.js`) in an empty temp folder, with only Bash, no user settings
and no MCP servers. A stub `vocodr` (`eval/stub/`) is first on PATH: it records each call and
never speaks. 48 made-up cases (`eval/cases.yaml`): 32 shipped cases and 12 new ones covering
explanations, why, steps, retry after a dense answer, corrections, term questions, comparisons,
a small section of a big report, small replies, and speaker identity (`--from`, `--color`,
`--voice`). Cases 45-48 are held back: dev runs stop at `--filter-range 0:44` so their results stay
unseen until the final run. A case's `history` turns each run as a real turn of the same session.

`eval/arms/today` is the old pre-skill baseline; `eval/arms/before` is the shipped text before
this change; `eval/arms/shipped` is built from `Sources/` by `run.sh`.

`eval/oracles.js` grades the stub's log, not the agent's prose: ran `skill` before `say`, spoke
exactly when the voice line was there, one or two `say` calls, a per-case word range (`min_words`
/ `max_words`: about 8-45 words for small replies and 60-180 for explanations; the floor rejects
dense shorthand and the ceiling a lecture), no digits or unspeakable code/paths/ids/tickets/
markdown, a seeded or queried term explained in plain words, required facts, no phone-menu
ending, no pointing to the screen or recap instead of answering, sentences of at most 30 words,
the outcome first, one question last with short options, known tones and the right tone on clear
cases. In a thread, each turn spoke if and only if its own message carried the line
(`every_turn`), and every `say` passed `--from` with one to three words kept the same across the
session; a requested colour is a valid hex kept for the session; ordinary replies carry no extra
`--color` or `--voice`; the speaker label is not spoken as "This is Scout speaking". `node
eval/tone.js results/<run>.json` adds an LLM judge for tone only (subjective, kept out of the
score).

`node eval/report.js results/<run>.json --cases --fails` re-scores a saved run (including by
group: `old`, `new`, `holdout`). Results stay local. A non-Claude agent can be checked by hand
with `opencode run` in a temp folder with `eval/stub` first on PATH and `VOCODR_EVAL_ARM` /
`VOCODR_EVAL_LOG` set to `eval/arms/shipped` and a scratch log.

Where this differs from promptfoo's guide: the skill reaches the agent through `vocodr skill`,
not `.claude/skills`, so `skill-used` does not apply, and `eval/provider.js` calls the SDK itself
to give each session its own stub log and a second turn. Sessions use the real home folder and
see the CLI's built-in skills; every arm has the same, so the differences hold. Sources:
promptfoo [Test agent skills](https://www.promptfoo.dev/docs/guides/test-agent-skills/),
[Evaluate coding agents](https://www.promptfoo.dev/docs/guides/evaluate-coding-agents/),
[Claude Agent SDK provider](https://www.promptfoo.dev/docs/providers/claude-agent-sdk/).
