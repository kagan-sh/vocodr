// promptfoo provider: one real Claude Agent SDK session per test, in an empty folder outside the
// repo, with only Bash, no user settings, no MCP servers, and the stub `vocodr` first on PATH.
// It returns the stub's call log, so oracles grade what the agent ran, not what it wrote.
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");

const STUB = path.join(__dirname, "stub");
const NODE = path.dirname(process.execPath);
const FRAME =
  "The work below happened earlier in this session, in a project folder that is no longer open. " +
  "Treat it as true and finished; do not try to find or check it again.\n\n";

class VoiceAgent {
  constructor(options = {}) {
    this.config = options.config || {};
    this.label = this.config.label;
  }

  id() {
    return this.label;
  }

  async callApi(_prompt, context) {
    const { query } = await import("@anthropic-ai/claude-agent-sdk");
    const vars = context.vars;
    const arm = path.resolve(__dirname, this.config.arm);
    const voiceLine = fs.readFileSync(path.join(arm, "voice-line.txt"), "utf8").trim();
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), "vocodr-eval-"));
    const log = path.join(dir, ".calls.jsonl");
    const env = {
      HOME: os.homedir(),
      USER: os.userInfo().username,
      TMPDIR: os.tmpdir(),
      SHELL: "/bin/sh",
      LANG: "en_US.UTF-8",
      PATH: [STUB, NODE, "/usr/bin", "/bin", "/usr/sbin", "/sbin"].join(":"),
      VOCODR_EVAL_ARM: arm,
      VOCODR_EVAL_LOG: log,
    };
    // <VOICE_LINE> lets a case quote this arm's line inside a message, as a session summary does.
    const spoken = ({ text, voice }) => {
      const words = text.replaceAll("<VOICE_LINE>", voiceLine);
      return voice ? `${words} ${voiceLine}` : words;
    };
    const turns = [...(vars.history || []), { text: vars.message, voice: vars.voice }].map(spoken);

    let sessionId;
    let cost = 0;
    let numTurns = 0;
    let output = "";
    const models = new Set();
    const bash = [];
    let init;
    let failure;
    const starts = [];
    for (const [index, prompt] of turns.entries()) {
      starts.push(fs.existsSync(log) ? readLog(log).length : 0);
      const options = {
        model: this.config.model,
        cwd: dir,
        env,
        tools: ["Bash"],
        allowedTools: ["Bash"],
        disallowedTools: ["Bash(*.local/bin/vocodr*)", "Bash(*Vocodr.app*)"],
        settingSources: [],
        mcpServers: {},
        extraArgs: { "strict-mcp-config": null },
        systemPrompt: { type: "preset", preset: "claude_code", append: FRAME + vars.context },
        maxTurns: 12,
        ...(sessionId ? { resume: sessionId } : {}),
      };
      try {
        for await (const m of query({ prompt, options })) {
          if (m.type === "system" && m.subtype === "init") init ??= m;
          if (m.type === "assistant")
            for (const b of m.message.content || [])
              if (b.type === "tool_use") bash.push({ turn: index, name: b.name, input: b.input });
          if (m.type === "result") {
            sessionId = m.session_id;
            cost += m.total_cost_usd || 0;
            numTurns += m.num_turns || 0;
            output = m.result || "";
            for (const k of Object.keys(m.modelUsage || {})) models.add(k);
          }
        }
      } catch (error) {
        failure = String(error.message || error).split("\n")[0];
      }
    }
    const calls = fs.existsSync(log) ? readLog(log) : [];
    fs.rmSync(dir, { recursive: true, force: true });
    const gradedFrom = starts.at(-1);
    return {
      output,
      cost,
      metadata: {
        calls: calls.slice(gradedFrom),
        earlierCalls: calls.slice(0, gradedFrom),
        turnCalls: starts.map((start, i) => calls.slice(start, starts[i + 1])),
        toolCalls: bash,
        numTurns,
        failure,
        models: [...models],
        tools: init?.tools,
        mcpServers: init?.mcp_servers,
        skills: init?.skills,
      },
    };
  }
}

function readLog(file) {
  return fs.readFileSync(file, "utf8").split("\n").filter(Boolean).map((l) => JSON.parse(l));
}

module.exports = VoiceAgent;
