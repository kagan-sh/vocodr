# Skill eval

`eval/` checks that agents follow `vocodr skill`, with [promptfoo](https://www.promptfoo.dev/docs/guides/test-agent-skills/)
and real Claude Haiku 5.5 sessions (`claude-haiku-5-5`, the weakest target):

```sh
eval/run.sh mine --repeat 3 --filter-providers '^(today|shipped)$'   # about 3 minutes, results/mine.*
```

It needs Node and a signed-in Claude Code (no API key). Each case is one session through the
Claude Agent SDK (`eval/provider.js`) in an empty temp folder, with only Bash, no user settings
and no MCP servers. A stub `vocodr` (`eval/stub/`) is first on PATH: it records each call and
never speaks. 32 made-up cases (`eval/cases.yaml`): reports, decisions,
errors, status, cut-off dictation, code-heavy results, and threads where only some messages carry
the voice line (a case's `history` turns each run as a real turn of the same session).
`eval/oracles.js` grades the stub's log, not the agent's prose: ran `skill` before `say`, spoke
exactly when the voice line was there, one or two `say` calls, at most 45 words, nothing
unspeakable, the outcome first, one question last with short options, and in a thread, that each
turn spoke if and only if its own message carried the line (`every_turn`), every `--tone` is one the
CLI takes, and on clear cases, the right tone. `node eval/tone.js
results/<run>.json` adds an LLM judge for tone only (subjective, kept out of the score).

`node eval/report.js results/<run>.json --cases --fails` re-scores a saved run. Results stay local.

Where this differs from promptfoo's guide: the skill reaches the agent through `vocodr skill`,
not `.claude/skills`, so `skill-used` does not apply, and `eval/provider.js` calls the SDK itself
to give each session its own stub log and a second turn. Sessions use the real home folder and
see the CLI's built-in skills; every arm has the same, so the differences hold. Sources:
promptfoo [Test agent skills](https://www.promptfoo.dev/docs/guides/test-agent-skills/),
[Evaluate coding agents](https://www.promptfoo.dev/docs/guides/evaluate-coding-agents/),
[Claude Agent SDK provider](https://www.promptfoo.dev/docs/providers/claude-agent-sdk/).
