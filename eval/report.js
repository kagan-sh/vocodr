// Scores saved promptfoo results offline: node report.js results/<run>.json [--cases] [--fails] [--speech]
// Per arm: strict pass (every check that applies passes) and per-check pass rates, as the mean
// over repeats with the min-max spread across repeats, plus the notional cost per run.
const fs = require("node:fs");
const yaml = require("js-yaml");
const oracles = require("./oracles.js");
const { parseSay } = require("./speech.js");

// Oracle vars come from today's cases.yaml, so a fixed grader regex re-scores old runs too.
const cases = Object.fromEntries(
  yaml.load(fs.readFileSync(`${__dirname}/cases.yaml`, "utf8")).map((c) => [c.description, c.vars]),
);

const data = JSON.parse(fs.readFileSync(process.argv[2], "utf8"));
const rows = data.results.results || data.results;
const checks = Object.keys(oracles).filter((k) => k !== "stub_only");
const arms = {};
const seen = {};
for (const r of rows) {
  const ctx = { vars: { ...r.vars, ...cases[r.testCase?.description] }, providerResponse: r.response || {} };
  const got = Object.fromEntries(Object.keys(oracles).map((k) => [k, oracles[k]("", ctx)]));
  const label = r.provider.label || r.provider.id;
  const desc = r.testCase?.description || "";
  const repeat = (seen[`${label}|${desc}`] = (seen[`${label}|${desc}`] ?? -1) + 1);
  const arm = (arms[label] ||= { runs: [], cost: 0, turns: [], fails: {}, speech: {}, cases: {} });
  arm.turns.push(r.response?.metadata?.numTurns || 0);
  const run = (arm.runs[repeat] ||= { strict: 0, n: 0, checks: {}, groups: {} });
  const applied = checks.filter((k) => got[k].reason !== "n/a");
  const error = r.response?.error;
  const ok = applied.every((k) => got[k].pass) && got.stub_only.pass && !error;
  run.n += 1;
  run.strict += ok ? 1 : 0;
  const group = (run.groups[ctx.vars.group || "old"] ||= { pass: 0, n: 0 });
  group.n += 1;
  group.pass += ok ? 1 : 0;
  const tally = (arm.cases[desc] ||= [0, 0]);
  tally[0] += ok ? 1 : 0;
  tally[1] += 1;
  for (const k of applied) {
    const c = (run.checks[k] ||= [0, 0]);
    c[0] += got[k].pass ? 1 : 0;
    c[1] += 1;
    if (!got[k].pass) (arm.fails[desc] ||= []).push(`${k}: ${got[k].reason}`);
  }
  (arm.speech[desc] ||= []).push(
    (r.response?.metadata?.calls || [])
      .filter((c) => c.args[0] === "say")
      .map((c) => parseSay(c.args, c.stdin))
      .map((s) => `[${s.tone}] ${s.text}`)
      .join(" || "),
  );
  if (!got.stub_only.pass) console.log(`UNSAFE ${label}: ${got.stub_only.reason}`);
  if (error) console.log(`ERROR ${label} ${desc}: ${String(error).slice(0, 200)}`);
  arm.cost += r.response?.cost || r.cost || 0;
}
const mean = (xs) => xs.reduce((a, b) => a + b, 0) / xs.length;
const stat = (xs) => `${mean(xs).toFixed(2)} [${Math.min(...xs).toFixed(2)}-${Math.max(...xs).toFixed(2)}]`;
for (const [label, arm] of Object.entries(arms)) {
  const runs = arm.runs.filter(Boolean);
  console.log(`\n== ${label}: ${runs.length} run(s) of ${runs[0].n} cases, $${(arm.cost / runs.length).toFixed(3)} per run (notional)`);
  console.log(`  strict pass  ${stat(runs.map((r) => r.strict / r.n))}`);
  for (const group of ["old", "new", "holdout"]) {
    const xs = runs.filter((r) => r.groups[group]).map((r) => r.groups[group].pass / r.groups[group].n);
    if (xs.length) console.log(`  ${group.padEnd(11)}  ${stat(xs)}`);
  }
  console.log(`  turns        ${mean(arm.turns).toFixed(1)} per case`);
  for (const k of checks) {
    const xs = runs.filter((r) => r.checks[k]).map((r) => r.checks[k][0] / r.checks[k][1]);
    if (xs.length) console.log(`  ${k.padEnd(11)}  ${stat(xs)}`);
  }
  if (process.argv.includes("--cases"))
    for (const [desc, [won, of]] of Object.entries(arm.cases).sort()) console.log(`  ${won}/${of}  ${desc}`);
  if (process.argv.includes("--fails"))
    for (const [desc, list] of Object.entries(arm.fails).sort()) console.log(`  ${desc}\n    ${list.join("\n    ")}`);
  if (process.argv.includes("--speech"))
    for (const [desc, list] of Object.entries(arm.speech).sort()) console.log(`  ${desc}\n    ${list.join("\n    ")}`);
}
