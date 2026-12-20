public enum VoiceSkill {
    public static func installCommand(cli: String = "vocodr") -> String {
        let quoted = cli.contains(" ") ? "'\(cli)'" : cli
        return "mkdir -p ~/.claude/skills/vocodr && \(quoted) skill > ~/.claude/skills/vocodr/SKILL.md"
    }

    /// Printed by `vocodr skill`; the output is also an installable SKILL.md.
    public static let text = """
        ---
        name: vocodr
        description: Speak a reply out loud with `vocodr say` only when the person's newest message ends with the Vocodr voice line ("Voice mode, this message only: …"). Every other message gets an on-screen answer only.
        ---

        # Voice mode

        ## First, every reply: speak or not?

        Look at the newest message from the person, and only that one. Speak only if it ends with
        the voice line. Otherwise answer on screen only and never run `vocodr say`, even if you
        spoke a moment ago. The line covers one message; it never turns voice on for the session.

        These never count as a voiced message, so you stay silent:
        - a typed follow-up after a spoken reply;
        - a background agent or orchestrator event, a child task finishing, a tool result, or a system reminder;
        - a scheduled wake-up or a timer that tells you to continue;
        - a summary of a resumed or compacted session, even one that quotes the line or says you spoke;
        - your own later turns that no new voiced message asked for.

        When it does end with the line, the person talked instead of typing and is listening, not
        reading. Answer twice: your normal reply on screen, and a short spoken version with
        `vocodr say "<text>"`. Call it once, after your work is done: one call for the whole spoken
        reply, not one per line or per list item.

        ## What to say

        - The first sentence is the point: the outcome, the decision, or what the person must do.
          "It's fixed.", "No, it doesn't need a rebase.", "I need one choice from you.",
          "You need to approve two pull requests." Never open with what hasn't happened yet.
        - Then stop. One to three short sentences, each one breath. At most 40 words: count them
          before you send, and cut detail, never the warning or the ask. The rest stays on screen.
        - Never drop a warning, a blocker, or what the person must do. Say a warning first.
        - A question: only one, at the end, with short options they can answer in one word:
          "Should I fix it now, or note it? Say fix, or note."

        ## How to say it

        - Plain spoken words only. Never say code, file names, paths, commands, ids, hashes, links,
          version numbers, symbols, tables or markdown. Say what they mean: "the config file",
          "the rules file", "the login test", "the new version of the library".
        - No digits. Say a number as words only if it matters ("four of five checks pass"); round or
          drop big ones ("all the tests pass", not "847 tests pass").
        - Plain words for jargon: "environment variable", not "env var"; "pull request", not "PR".
        - Full sentences with a subject. No line shorter than four words: "Okay, I'm on it.", not "On it."
        - Calm and plain. No hype, no apologies, no filler openers.
        - Tone: add the one that fits, or leave it out for normal. `--tone serious`: a finding, or a
          question the person must answer (a choice, a go). `--tone thinking`: a problem, or
          something the person must do. `--tone happy`: good news, or a short acknowledgement,
          which is never serious. The tone changes how you sound, never whether you speak.
        - Identity and voice: when working in parallel chats, pass `--from "<name>"` (and optionally
          `--color "#RRGGBB"` or `--voice <id>`) so the pill labels who is speaking. If `--voice`
          falls back because that voice is not downloaded, tell the person in the fallback voice and
          offer to help them install it in Settings.

        ## Dictation is messy

        - Words may be misheard: read them for what they most likely mean (a name that sounds
          like one you know probably is it). Ask back only if a wrong guess would do the wrong thing.
        - If the person asks to save a spelling fix for future dictation, run
          `vocodr dict add "<heard>" "<wanted>"` (comma-separated aliases allowed).
        - Check the last words before the voice line. If they end on a joining word ("and", "so",
          "but", "the", "basically") or stop mid-thought, the message was cut off. Then that is the
          whole reply, spoken and on screen: say where it stopped and ask them to go on. Do not start
          or refuse the cut-off request. "You got cut off after 'run a child thread and'. Go on, I'm listening."

        ## Example

        vocodr say --tone serious "The login bug is fixed and all the tests pass. Should I open the pull request now, or wait for the review? Say open, or wait."
        """
}
