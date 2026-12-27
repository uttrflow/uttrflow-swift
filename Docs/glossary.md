# Glossary

The terms a newcomer meets while reading the code. Each entry says what the word means here and
links to the page that goes deeper. Where the app and the code use different names, the map is
in [Names](README.md#names).

**Dictation pipeline.** The path one held key takes, from the microphone opening to the words
landing in the focused field: capture, transcribe, correct, tidy, join, expand, insert, then
count and learn. It is one actor, `DictationPipeline`, that talks to every other part through
protocols. See [pipeline.md](pipeline.md).

**Stage.** One step of the pipeline. Each stage is timed and has its own time limit. If tidying
fails, the transcript as spoken is inserted instead, so a failed stage does not lose them. See
[pipeline.md](pipeline.md).

**Recogniser (speech engine).** The part that turns audio into words. Uttrflow has one,
WhisperKit, behind the `TranscriptionBackend` protocol, and no setting that chooses another. See
[speech-engines.md](speech-engines.md).

**Clean-up (tidying).** What turns the transcript into the text the speaker would have typed,
with the noise of speaking removed, misheard words put right from context, and grammar, punctuation
and layout added. It never adds or drops an idea.
See [cleanup.md](cleanup.md) for what it may do and
[cleanup-design.md](cleanup-design.md) for how it is built.

**Pass.** One deterministic cleaning step, a `CleaningPass` in a list. A new cleaning is a new
pass, never a new branch in the pipeline. See [adding-a-pass.md](adding-a-pass.md).

**Meaning guard.** `MeaningPreservationGuard`, the check on the clean-up model's output. A
rewrite that drops most of the words, doubles them, opens with a preamble or invents a number is
refused, and the rules' answer is used instead. See [cleanup.md](cleanup.md) and
[mutation-guard.md](mutation-guard.md).

**Destination.** The kind of place the words are going, such as a spreadsheet. It decides the
formatting. See [adding-a-destination.md](adding-a-destination.md).

**Insertion.** Putting finished text into the field another application has focused. Dictation
tries an Accessibility write, then typed keystrokes, then a paste, and writes the clipboard only
as a last resort. See [insertion.md](insertion.md).

**AI suggestions (tab-to-complete).** Grey text ahead of the caret that finishes the line the
user is typing in another application. The accept key takes it and typing on ignores it. A
candidate comes from the corpus, from what is on this Mac right now, or from the local model, in
that order. See [predict.md](predict.md).

**Corpus.** Two things share the word. In AI suggestions it is what this Mac has entered in a
field before. In testing it is the set of evaluation cases that score clean-up. See
[predict.md](predict.md) and [adding-a-corpus-case.md](adding-a-corpus-case.md).

**Personal dictionary.** The names and terms a user says that a general recogniser would not
spell right, with a phonetic index and what it learns on its own. See
[app-dictionary.md](app-dictionary.md).
