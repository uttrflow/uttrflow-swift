// When a person waiting for their words stops waiting for a language model, handed to the router without changing the request.
package import UttrflowCore

/// The end of the time a dictation gives its language models, after which the rules write what is left.
package enum ModelDeadline {
    /// The deadline of the tidying under way, or `nil` where nobody is waiting.
    @TaskLocal package static var current: Deadline?
}
