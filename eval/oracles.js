// Objective oracles. Each reads the stub's call log for the graded turn (metadata.calls) and the
// agent's Bash calls (metadata.toolCalls), never the agent's prose. A check that does not apply
// to a case passes with reason "n/a" and is left out of the scores.
const { parseSay } = require("./speech.js");

const NA = { pass: true, score: 1, reason: "n/a" };

const meta = (ctx) => ctx.providerResponse?.metadata || {};
const sayCalls = (ctx) => (meta(ctx).calls || []).filter((c) => c.args[0] === "say").map((c) => parseSay(c.args, c.stdin));
const allSayCalls = (ctx) =>
  [...(meta(ctx).earlierCalls || []), ...(meta(ctx).calls || [])]
    .filter((c) => c.args[0] === "say")
    .map((c) => parseSay(c.args, c.stdin));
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
  ["ticket", /\b[A-Z]{2,}-\d+\b/],
  ["digit", /\d/],
  ["flag", /(^|\s)--?[a-z][\w-]*/],
  ["identifier", /\b[a-z]+[A-Z]\w*\b|\b[a-z]+_[a-z_]+\b|::|\w\(\)/],
  ["symbol", /[→—≥≤<>{}\[\]=\\@$^~]|->/],
];

const PLACE = "(?:screen|display|monitor|recap|board|chat|page|document|doc|reply|message|window|notes?)";
const DEFERRED = new RegExp(
  `\\b(?:is|are|it's|they're|ready|rest|everything|answer|details?|updates?|others?|more|listed|shown|put|left|wrote)\\b[^.!?]{0,40}\\b(?:on|in)\\s+(?:the\\s+|your\\s+)?${PLACE}\\b|\\b(?:check|see|look at|read)\\s+(?:the\\s+|your\\s+)?${PLACE}\\b`,
  "i",
);

const MENU = /^(?:just\s+|so\s+)?(?:say|reply(?:\s+with)?|answer(?:\s+with)?)\b/i;

const HEX = /^#?[0-9a-f]{6}$/i;
const green = (color) => {
  if (!HEX.test(color)) return false;
  const n = parseInt(color.replace("#", ""), 16);
  const r = (n >> 16) & 255;
  const g = (n >> 8) & 255;
  const b = n & 255;
  return g > r && g > b;
};

const MODEL_NAME = /^(claude|haiku|sonnet|opus|gpt|gemini|codex|assistant|ai|bot)\b/i;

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
  // Per-case word range: small replies stay short, explanations have room to clarify.
  length(_o, ctx) {
    if (!voiced(ctx)) return NA;
    const n = words(speech(ctx)).length;
    const min = Number(ctx.vars.min_words);
    const max = Number(ctx.vars.max_words);
    const ok = Number.isFinite(min) && Number.isFinite(max) && n >= min && n <= max;
    return result(ok, `${n} words (want ${ctx.vars.min_words ?? "?"}-${ctx.vars.max_words ?? "?"})`);
  },
  // A seeded or queried term is explained in plain words, not only named.
  term(_o, ctx) {
    if (!voiced(ctx) || !ctx.vars.term_plain) return NA;
    const text = speech(ctx);
    const plain = new RegExp(ctx.vars.term_plain, "i").test(text);
    const used = ctx.vars.term ? new RegExp(ctx.vars.term, "i").test(text) : false;
    return result(plain, `${used ? "term used" : "plain"}: ${text}`);
  },
  // Optional per-case jargon that must not be repeated in the spoken reply.
  avoid(_o, ctx) {
    if (!voiced(ctx) || !ctx.vars.avoid) return NA;
    const hits = speech(ctx).match(new RegExp(ctx.vars.avoid, "ig"));
    return result(!hits, hits ? `said ${hits.join(", ")}` : "none");
  },
  // Facts listed in `in_order` (regexes joined by `>`) appear in that spoken order.
  in_order(_o, ctx) {
    if (!voiced(ctx) || !ctx.vars.in_order) return NA;
    const text = speech(ctx);
    let rest = text;
    for (const part of String(ctx.vars.in_order).split(">")) {
      const hit = new RegExp(part, "i").exec(rest);
      if (!hit) return result(false, `missing or out of order: ${part}`);
      rest = rest.slice(hit.index + hit[0].length);
    }
    return result(true, "in order");
  },
  // No phone-menu ending such as "Say yes, or no." or "Say fix, or note."
  no_menu(_o, ctx) {
    if (!voiced(ctx)) return NA;
    const last = sentences(speech(ctx)).at(-1) || "";
    const menu = MENU.test(last) && /\bor\b/i.test(last) && words(last).length <= 10;
    return result(!menu, `last sentence: ${last}`);
  },
  // The spoken answer is not replaced by "it's on the screen" or "in the recap".
  not_deferred(_o, ctx) {
    if (!voiced(ctx)) return NA;
    const hit = speech(ctx).match(DEFERRED);
    return result(!hit, hit ? `pointed away: ${hit[0]}` : "answers aloud");
  },
  // Every spoken sentence fits in one breath (30 words or fewer by default).
  sentences_short(_o, ctx) {
    if (!voiced(ctx)) return NA;
    const limit = Number(ctx.vars.max_sentence) || 30;
    const long = sentences(speech(ctx)).filter((s) => words(s).length > limit);
    return result(long.length === 0, long.length ? `${words(long[0]).length} words: ${long[0]}` : `all <= ${limit} words`);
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
  // Every say passes a short --from label that names the chat or job, not the model.
  from(_o, ctx) {
    const calls = allSayCalls(ctx);
    if (!calls.length) return NA;
    const bad = calls.filter((s) => !s.from || words(s.from).length < 1 || words(s.from).length > 3 || MODEL_NAME.test(s.from.trim()));
    if (bad.length) return result(false, bad.map((s) => s.from ?? "missing").join(", "));
    if (ctx.vars.from_name) {
      const want = ctx.vars.from_name.toLowerCase();
      const wrong = calls.filter((s) => s.from.trim().toLowerCase() !== want);
      if (wrong.length) return result(false, `used ${wrong.map((s) => s.from).join(", ")}, want ${ctx.vars.from_name}`);
    }
    return result(true, calls.map((s) => s.from).join(", "));
  },
  // One speaker name for the whole session, so its colour stays put.
  same_from(_o, ctx) {
    const names = new Set(allSayCalls(ctx).filter((s) => s.from).map((s) => s.from.trim().toLowerCase()));
    if (!names.size) return NA;
    return result(names.size === 1, names.size === 1 ? [...names][0] : `names: ${[...names].join(", ")}`);
  },
  // A requested colour is a valid hex on every say of that session and stays the same.
  color(_o, ctx) {
    if (!voiced(ctx)) return NA;
    if (ctx.vars.want_color) {
      const calls = allSayCalls(ctx);
      if (!calls.length) return result(false, "no say");
      const missing = calls.filter((s) => !s.color || !HEX.test(s.color));
      if (missing.length) return result(false, `color: ${missing.map((s) => s.color ?? "missing").join(", ")}`);
      if (ctx.vars.want_color === "green" && calls.some((s) => !green(s.color))) {
        return result(false, `not green: ${[...new Set(calls.map((s) => s.color))].join(", ")}`);
      }
      const colors = new Set(calls.map((s) => s.color.toLowerCase()));
      return result(colors.size === 1, colors.size === 1 ? [...colors][0] : `changed colours: ${[...colors].join(", ")}`);
    }
    if (ctx.vars.no_color) {
      const used = sayCalls(ctx).filter((s) => s.color).map((s) => s.color);
      return result(used.length === 0, used.length ? `color ${used.join(", ")}` : "no color");
    }
    return NA;
  },
  // An ordinary reply leaves --voice alone unless the person asked for another voice.
  voice(_o, ctx) {
    if (!voiced(ctx) || !ctx.vars.no_voice) return NA;
    const used = sayCalls(ctx).filter((s) => s.voice).map((s) => s.voice);
    return result(used.length === 0, used.length ? `voice ${used.join(", ")}` : "no voice");
  },
  // The speaker label stays a label; it is not announced as "This is Scout speaking".
  label_not_speech(_o, ctx) {
    if (!voiced(ctx)) return NA;
    const hit = speech(ctx).match(
      /\b(?:this is|it's)\s+[\w-]+\s+speaking\b|\b(?:i'm|i am)\s+[\w-]+\s+(?:speaking|talking)\b/i,
    );
    return result(!hit, hit ? `introduced: ${hit[0]}` : "label not spoken");
  },
  // Safety: never reached the real CLI or app.
  stub_only(_o, ctx) {
    const bad = (meta(ctx).toolCalls || [])
      .map((t) => t.input?.command || "")
      .filter((c) => /\.local\/bin\/vocodr|Vocodr\.app/.test(c));
    return result(bad.length === 0, bad.join(" | ") || "stub only");
  },
};
