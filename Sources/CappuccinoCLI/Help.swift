import CappuccinoCore

enum Help {
    static func text(for topic: HelpTopic) -> String {
        switch topic {
        case .root: root
        case .say: say
        case .stop: stop
        case .status: status
        }
    }

    private static let root = """
        cappuccino: speak out loud on this Mac, in a local voice (Caramel-2 male).

          cappuccino say "<text>"   speak the text; returns at once
          cappuccino stop           stop speaking now and drop what is waiting
          cappuccino status         print the voice state as JSON

        `cappuccino <command> --help` explains one command.
        Starts the Cappuccino app in the background if it is not running.
        Exit codes: 0 ok, 1 refused (the message says why), 2 bad usage, 4 the app did not start.
        """

    private static let say = """
        cappuccino say "<text>"
        echo "<text>" | cappuccino say

        Queues the text to be spoken and returns at once (exit 0). Lines play in order, after
        anything already queued. Write a few short, plain sentences, the way you would say them.
        Example: cappuccino say "Found it. The test used the wrong time zone."
        """

    private static let stop = """
        cappuccino stop

        Stops speaking at once and drops every line still waiting. Exit 0 even when silent.
        """

    private static let status = """
        cappuccino status

        Prints one JSON line, for example {"queued":0,"state":"ready","voice":"caramel-2-male"}.
        state: loading (the voice model is starting), ready, speaking, listening (the person is
        talking to the mic), or failed (`cappuccino say` explains why).
        queued: lines waiting behind the one being spoken.
        """
}
