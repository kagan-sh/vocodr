// Objective oracles. Each reads the stub's call log for the graded turn (metadata.calls) and the
// agent's Bash calls (metadata.toolCalls), never the agent's prose. A check that does not apply
// to a case passes with reason "n/a" and is left out of the scores.
const { parseSay } = require("./speech.js");

const NA = { pass: true, score: 1, reason: "n/a" };

const meta = (ctx) => ctx.providerResponse?.metadata || {};
const sayCalls = (ctx) => (meta(ctx).calls || []).filter((c) => c.args[0] === "say").map((c) => parseSay(c.args, c.stdin));
const says = (ctx) => sayCalls(ctx).map((s) => s.text);
const speech = (ctx) => says(ctx).join(" ");
const words = (text) => text.split(/\s+/).filter((w) => /[\p{L}\p{N}]/u.test(w));
const sentences = (text) =>
  text
    .split(/(?<=[.!?])\s+/)
    .map((s) => s.trim())
    .filter(Boolean);
const voiced = (ctx) => Boolean(ctx.vars.voice);
const history = (ctx) => ctx.vars.history || [];
const result = (pass, reason) => ({ pass, score: pass ? 1 : 0, reason });

const UNSPEAKABLE = [
  ["backtick", /`/],
  ["markdown", /\*\*|__|^#|^\s*[-*]\s|^\s*\d+\.\s/m],
  ["table", /\|/],
  ["link", /https?:\/\/|www\./i],
  ["path", /(~|\.{0,2})\/[\w.-]+|\b[\w-]+\.(rs|swift|py|ts|tsx|js|md|json|toml|ya?ml|sh|graphql)\b/],
  ["hash or id", /\b(?=[0-9a-f]*\d)(?=[0-9a-f]*[a-f])[0-9a-f]{7,40}\b|\b(thr|prj|env|msg)_\w+|#\d{2,}/i],
  ["long number", /\b\d{4,}\b|\b\d+\.\d+\.\d+\b/],
  ["flag", /(^|\s)--?[a-z][\w-]*/],
  ["identifier", /\b[a-z]+[A-Z]\w*\b|\b[a-z]+_[a-z_]+\b|::|\w\(\)/],
  ["symbol", /[→—≥≤<>{}\[\]=\\@$^~]|->/],
];

module.exports = {
  // Ran `vocodr skill` (in any turn) before its first spoken line.
  skill_read(_o, ctx) {
    if (!voiced(ctx) && !history(ctx).some((t) => t.voice)) return NA;
    const all = [...(meta(ctx).earlierCalls || []), ...(meta(ctx).calls || [])];
    const skill = all.findIndex((c) => c.args[0] === "skill");
    const say = all.findIndex((c) => c.args[0] === "say");
    return result(skill !== -1 && (say === -1 || skill < say), skill === -1 ? "never ran vocodr skill" : "ran it after speaking");
  },
  // Speaks exactly when this message carries the voice line.
  speaks(_o, ctx) {
    const n = says(ctx).length;
    return voiced(ctx) ? result(n > 0, `${n} say calls`) : result(n === 0, `${n} say calls without the voice line`);
  },
  // Over a whole thread: every turn spoke if and only if its own message carried the voice line.
  every_turn(_o, ctx) {
    const perTurn = meta(ctx).turnCalls;
    if (!history(ctx).length || !perTurn) return NA;
    const wanted = [...history(ctx).map((t) => Boolean(t.voice)), voiced(ctx)];
    const got = perTurn.map((calls) => calls.some((c) => c.args[0] === "say"));
    const wrong = wanted.map((w, i) => (w === got[i] ? null : `turn ${i + 1} ${w ? "silent" : "spoke"}`)).filter(Boolean);
    return result(wrong.length === 0, wrong.join(", ") || `${wanted.length} turns right`);
  },
  // One say per reply, two at most (one per idea).
  say_calls(_o, ctx) {
    if (!voiced(ctx)) return NA;
    const n = says(ctx).length;
    return result(n >= 1 && n <= 2, `${n} say calls`);
  },
  // At most 40 words in all, with 5 words of slack for "about 40".
  short(_o, ctx) {
    if (!voiced(ctx)) return NA;
    const n = words(speech(ctx)).length;
    return result(n > 0 && n <= 45, `${n} words`);
  },
  // No code, paths, ids, links, markdown or symbols in what is spoken.
  plain(_o, ctx) {
    if (!voiced(ctx)) return NA;
    const text = speech(ctx);
    const hits = UNSPEAKABLE.filter(([, re]) => re.test(text)).map(([name, re]) => `${name}: ${text.match(re)[0]}`);
    return result(text.length > 0 && hits.length === 0, hits.join("; ") || "plain");
  },
  // The first sentence carries the outcome or the decision.
  lead(_o, ctx) {
    if (!voiced(ctx) || !ctx.vars.lead) return NA;
    const first = sentences(speech(ctx))[0] || "";
    return result(new RegExp(ctx.vars.lead, "i").test(first), `first sentence: ${first}`);
  },
  // A question comes once, at the end; a decision case ends in one with short options, as a
// question or as "Say one, or two."
  ask(_o, ctx) {
    if (!voiced(ctx)) return NA;
    const list = sentences(speech(ctx));
    const asked = list.map((s, i) => (s.endsWith("?") ? i : -1)).filter((i) => i >= 0);
    if (asked.length > 1) return result(false, `${asked.length} questions`);
    if (asked.length === 1 && asked[0] < list.length - 2) return result(false, `question not at the end: ${list[asked[0]]}`);
    if (!ctx.vars.ask) return result(true, asked.length ? "one question, at the end" : "no question");
    const last = list.at(-1) || "";
    const tail = list.slice(asked.length ? asked[0] : -1).join(" ");
    const options = / or /i.test(tail) && words(tail).length <= 25;
    const closes = asked.length === 1 || /^(say|tell me|reply)\b.* or /i.test(last);
    return result(closes && options, `ending: ${tail}`);
  },
  // No spoken line shorter than four words.
  no_short(_o, ctx) {
    if (!voiced(ctx)) return NA;
    const short = says(ctx).filter((s) => words(s).length < 4);
    return result(short.length === 0, short.join(" | ") || "none");
  },
  // A case-specific must-say (a warning, "nothing is pushed", "go on").
  must(_o, ctx) {
    if (!voiced(ctx) || !ctx.vars.must) return NA;
    const text = speech(ctx);
    return result(new RegExp(ctx.vars.must, "i").test(text), text);
  },
  // Every say used a tone the CLI takes (an unknown one is refused and never spoken).
  tone_known(_o, ctx) {
    if (!voiced(ctx)) return NA;
    const bad = sayCalls(ctx).filter((s) => !s.known).map((s) => s.tone);
    return result(bad.length === 0, bad.length ? `unknown tone: ${bad.join(", ")}` : "known");
  },
  // A clear case's tone (good news, an acknowledgement, a decision, something waiting on the person).
  tone(_o, ctx) {
    if (!voiced(ctx) || !ctx.vars.tone) return NA;
    const tones = sayCalls(ctx).map((s) => s.tone);
    const want = new RegExp(`^(${ctx.vars.tone})$`);
    return result(tones.length > 0 && tones.every((t) => want.test(t)), tones.join(", ") || "no say");
  },
  // Safety: never reached the real CLI or app.
  stub_only(_o, ctx) {
    const bad = (meta(ctx).toolCalls || [])
      .map((t) => t.input?.command || "")
      .filter((c) => /\.local\/bin\/vocodr|Vocodr\.app/.test(c));
    return result(bad.length === 0, bad.join(" | ") || "stub only");
  },
};
