import Synchronization
import UttrflowCore

/// The grammar policy last used, remembered so the next warm session is the one likely to be asked for.
final class LastGrammar: Sendable {
    private let stored = Mutex<GrammarPolicy?>(nil)

    var policy: GrammarPolicy? {
        get { stored.withLock { $0 } }
        set { stored.withLock { $0 = newValue } }
    }
}
