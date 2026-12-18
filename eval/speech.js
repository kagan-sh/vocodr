// One parser for a logged `vocodr say` call, shared by the stub, the oracles and the reports, so a
// leading `--tone <tone>` is read as the tone and never counted as spoken words.
const TONES = ["normal", "serious", "thinking", "happy"];

function parseSay(args, stdin) {
  const rest = args.slice(1);
  let tone = "normal";
  const flag = rest.indexOf("--tone");
  if (flag !== -1) {
    tone = rest[flag + 1];
    rest.splice(flag, 2);
  }
  const text = (rest.length ? rest.join(" ") : stdin || "").trim();
  return { tone, known: TONES.includes(tone), text };
}

module.exports = { TONES, parseSay };
