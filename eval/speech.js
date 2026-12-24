// One parser for a logged `vocodr say` call, shared by the stub, the oracles and the reports, so
// flags are never counted as spoken words.
const TONES = ["normal", "serious", "thinking", "happy"];

function parseSay(args, stdin) {
  const rest = args.slice(1);
  let tone = "normal";
  let from = null;
  let color = null;
  let voice = null;
  const words = [];
  for (let i = 0; i < rest.length; i++) {
    const arg = rest[i];
    if (arg === "--tone") tone = rest[++i];
    else if (arg === "--from") from = rest[++i] ?? null;
    else if (arg === "--color") color = rest[++i] ?? null;
    else if (arg === "--voice") voice = rest[++i] ?? null;
    else words.push(arg);
  }
  const text = (words.length ? words.join(" ") : stdin || "").trim();
  return { tone, known: TONES.includes(tone), text, from, color, voice };
}

module.exports = { TONES, parseSay };
