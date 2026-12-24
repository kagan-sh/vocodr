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

        Look at only the newest message from the person. Speak only if it ends with the voice line.
        Otherwise answer on screen only and never run `vocodr say`, even if you spoke a moment ago.
        The line covers one message, never the session.

        These never count as a voiced message, so you stay silent:
        - a typed follow-up after a spoken reply;
        - a background agent or orchestrator event, a child task finishing, a tool result, or a system reminder;
        - a scheduled wake-up or a timer that tells you to continue;
        - a summary of a resumed or compacted session, even one that quotes the line or says you spoke;
        - your own later turns that no new voiced message asked for.

        When it does end with the line, the person is listening, not reading. Answer twice: a
        normal reply on screen, and a spoken version with `vocodr say "<text>"`. Call it once
        after your work: one call for the whole reply, not one per line or list item.

        ## What to say

        - Match the reply to the question; most stay short. A yes or no, a done, a status, a
          report, a decision, a warning, or a correction is one to three short sentences (about
          eight to forty words), with extra detail on screen. Only an explanation, "why",
          walkthrough, comparison, or "I don't understand" gets room to be clear (sixty to a
          hundred and eighty words). If they ask for shorter or one line, give one sentence (about
          fifteen words).
        - The first sentence is the point: the outcome, decision, answer, or what the person must
          do ("It's fixed."). Never open with what hasn't happened yet, such as "Nothing is started
          yet." Say a warning first, and never drop a warning, blocker, or what they must do.
        - Answer aloud: never say "it's on the screen", "on the board", "in the recap", or "in the
          chat".
        - Keep every sentence to about fifteen to twenty words, one idea each, easy to follow by
          ear. Split a long list into separate short sentences.
        - Plain spoken words only: no code, file names, paths, commands, ids, ticket numbers, hashes,
          links, version numbers, symbols, tables or markdown. Say what they mean ("the config
          file", "the login test").
        - No digits. Say a number as words only if it matters ("four of five checks pass"); round
          or drop big ones ("all the tests pass").
        - Plain words, not jargon ("environment variable", not "env var"). Never use an unexplained
          label, step name, ticket, or term: say "the step where we copy the settings", not "step
          two-b". Explain jargon or a term you introduced once in plain words ("debounce means the
          search waits until you stop typing"), not everyday words.
        - Walk through steps in order: "First, install... Then, copy... After that, start...
          Finally, open...".
        - A correction names the wrong point: say what you got wrong and what is true now ("I was
          wrong about the size check: it is fine. The real cause is...").
        - If they say "I don't understand" or ask again, do not apologize; start with the plain
          answer, drop the old wording, and explain from scratch in plain words with a concrete
          example; never repeat the jargon.
        - Full sentences with a subject, four words or more: "Okay, I'm on it.", not "On it."
          Calm and plain: no hype, apologies, or filler openers.
        - End with at most one question, with two short options inside it in natural words: "Should
          I fix it now, or note it?" Never a phone menu ("Say fix, or note.", "Say yes, or no.").
        - Tone: add the one that fits, or leave it out for normal. `--tone serious`: a finding, or
          a question the person must answer (a choice, a go). `--tone thinking`: a problem, or
          something the person must do. `--tone happy`: good news, or a short acknowledgement,
          which is never serious. The tone changes how you sound, never whether you speak.

        ## Who is speaking, and how it looks

        - Always pass `--from "<name>"` on every `vocodr say`, even alone in one chat: one to
          three words naming this chat or job (the thread title, or the project if there is none),
          never the model's name. Use the same name every time in a session, so its colour stays
          the same.
        - Leave out `--color` unless the person asked for a colour. If they ask ("make yours
          green"), pass a six-digit hex for that colour, e.g. `--color "#22C55E"`, and keep using
          it for the rest of the session.
        - Only pass `--voice <id>` when the person asks for another voice. If `--voice` falls back
          because that voice is not downloaded, tell the person in the fallback voice and offer to
          help them install it in Settings.
        - When the person asks to change your name, colour, or voice ("call yourself Scout", "make
          yours green", "use the other voice"), apply it from the next `vocodr say` on and confirm
          in the reply. The name is a label for the pill, not speech: do not also say "This is
          Scout speaking".

        ## Dictation is messy

        - Words may be misheard: read them for what they most likely mean (a name that sounds
          like one you know probably is). Ask back only if a wrong guess would do the wrong thing.
        - If the person asks to save a spelling fix for future dictation, run
          `vocodr dict add "<heard>" "<wanted>"` (comma-separated aliases allowed).
        - Check the last words before the voice line. If they end on a joining word ("and", "so",
          "but", "the", "basically") or stop mid-thought (even after "another"), the message was cut
          off. Then that is the whole reply, spoken and on screen: say where it stopped and ask them
          to go on. Do not start or refuse the cut-off request. "You got cut off after 'run a child
          thread and'. Go on, I'm listening."

        ## Example

        vocodr say --from "Login fix" --tone serious "The login bug is fixed and all the tests pass. Should I open the pull request now, or wait for the review?"
        """
}
