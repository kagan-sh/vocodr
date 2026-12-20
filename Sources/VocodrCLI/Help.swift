import VocodrCore

enum Help {
    static func text(for topic: HelpTopic) -> String {
        switch topic {
        case .root: root
        case .skill: skill
        case .say: say
        case .export: export
        case .stop: stop
        case .status: status
        case .dict: dict
        }
    }

    private static let root = """
        vocodr: speak out loud on this Mac, in your picked local voice.

          vocodr skill          print how to speak in voice mode (read it once)
          vocodr say "<text>"   speak the text; returns at once (--from, --color, --voice, --tone)
          vocodr export -o <f>  save synthesized speech to an audio file (.m4a or .wav)
          vocodr stop           stop speaking now and drop what is waiting
          vocodr status         print the voice state as JSON
          vocodr dict           manage custom word replacements for dictation

        `vocodr <command> --help` explains one command.
        say, export, stop, status and dict start the Vocodr app in the background if it is not running.
        Exit codes: 0 ok, 1 refused (the message says why), 2 bad usage, 4 the app did not start.
        """

    private static let skill = """
        vocodr skill

        Prints the voice mode rules for agents: when to speak, what to say, and how. Needs no
        running app. The output is also a SKILL.md:
        \(VoiceSkill.installCommand())
        """

    private static let say = """
        vocodr say [--from <name>] [--color <#hex>] [--voice <id>] [--tone <tone>] "<text>"
        echo "<text>" | vocodr say [--from <name>] [--color <#hex>] [--voice <id>] [--tone <tone>]

        Queues the text to be spoken and returns at once (exit 0). Utterances play in order, never
        interleaved. Single Esc skips the current speaker; double Esc or `vocodr stop` clears all.
        --from: speaker badge shown on the pill; gets a deterministic accent if --color is omitted.
        --color: 6-digit hex accent for the pill, e.g. #E57D3E.
        --voice: installed voice catalog id; switches speaker only within the same engine (Caramel, Qwen).
        Falls back to the active voice with a notice when the voice is unknown, missing, or on another engine.
        --tone: normal (the default), serious, thinking or happy. Only Caramel changes its delivery.
        Example: vocodr say --from "Scout" --tone serious "Found it. The test used the wrong time zone."
        """

    private static let export = """
        vocodr export --out <path> [--tone <tone>] "<text>"
        echo "<text>" | vocodr export -o <path> [--tone <tone>]

        Synthesizes the text with the active local voice and writes it to <path> (.m4a or .wav)
        instead of playing it out loud. Prints the written path on stdout (exit 0).
        --tone: normal (the default), serious, thinking or happy.
        Example: vocodr export --out reply.m4a "Meet me in ten minutes."
        """

    private static let stop = """
        vocodr stop

        Stops speaking at once and drops every line still waiting. Exit 0 even when silent.
        """

    private static let status = """
        vocodr status

        Prints one JSON line, for example {"queued":0,"state":"ready","voice":"caramel-2-male"}.
        state: loading (the voice model is starting), ready, speaking, listening (the person is
        talking to the mic), or failed (`vocodr say` explains why).
        queued: lines waiting behind the one being spoken.
        """

    private static let dict = """
        vocodr dict list
        vocodr dict add "<from>" "<to>"
        vocodr dict remove "<term>"

        Manages exact, case-insensitive whole-word replacements applied to dictated text.
        <from> may contain comma-separated aliases, e.g. vocodr dict add "vocoder, vocal" "Vocodr".
        remove matches either a replacement (removing the whole entry) or a single alias.
        """
}
