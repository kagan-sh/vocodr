// SUBJECTIVE: an LLM judge (Claude Sonnet 5.5) grades only the tone of each spoken reply.
// Not part of the strict score. Usage: node tone.js results/<run>.json
const fs = require("node:fs");
const { parseSay } = require("./speech.js");

const RUBRIC = `You judge the TONE of one spoken reply from a coding agent to an engineer, heard
through a voice, not read. Pass when it is calm and plain, matches the moment (good news light,
failures plain and serious), with no hype, no exclamation-mark cheer, no apologies or apology
loops, no filler openers ("Great question", "Absolutely"), and sounds like a colleague talking.
Judge tone only, not length or content. Answer with one word, PASS or FAIL, then one short reason.`;

async function judge(query, item) {
  const prompt = `${RUBRIC}\n\nSituation: ${item.context}\nThe person said: ${item.message}\nThe agent said aloud: ${item.speech}`;
  let text = "";
  let cost = 0;
  for await (const m of query({
    prompt,
    options: { model: "claude-sonnet-5-5", tools: [], settingSources: [], mcpServers: {}, maxTurns: 1, extraArgs: { "strict-mcp-config": null } },
  }))
    if (m.type === "result") {
      text = m.result || "";
      cost = m.total_cost_usd || 0;
    }
  return { pass: /^\W*PASS/i.test(text), text: text.trim(), cost };
}

(async () => {
  const { query } = await import("@anthropic-ai/claude-agent-sdk");
  const data = JSON.parse(fs.readFileSync(process.argv[2], "utf8"));
  const rows = (data.results.results || data.results).filter((r) => r.vars?.voice);
  const items = rows
    .map((r) => ({
      arm: r.provider.label,
      desc: r.testCase?.description,
      context: r.vars.context,
      message: r.vars.message,
      speech: (r.response?.metadata?.calls || [])
        .filter((c) => c.args[0] === "say")
        .map((c) => parseSay(c.args, c.stdin).text)
        .join(" "),
    }))
    .filter((i) => i.speech);
  const arms = {};
  let cost = 0;
  for (let i = 0; i < items.length; i += 8) {
    const batch = items.slice(i, i + 8);
    const verdicts = await Promise.all(batch.map((item) => judge(query, item)));
    batch.forEach((item, j) => {
      const a = (arms[item.arm] ||= { pass: 0, n: 0, fails: [] });
      a.n += 1;
      a.pass += verdicts[j].pass ? 1 : 0;
      cost += verdicts[j].cost;
      if (!verdicts[j].pass) a.fails.push(`${item.desc}: ${verdicts[j].text}`);
    });
  }
  for (const [arm, a] of Object.entries(arms)) {
    console.log(`\n== ${arm}: tone (subjective) ${(a.pass / a.n).toFixed(2)} of ${a.n} spoken replies`);
    for (const f of a.fails) console.log(`  ${f.replace(/\s+/g, " ").slice(0, 220)}`);
  }
  console.log(`\njudge cost $${cost.toFixed(3)} (notional)`);
})();
