# Measuring speech accuracy

Speech accuracy is measured by reading a fixed set of passages aloud once, then running every
speech-engine change over the same recordings and comparing word error rates against a stored
baseline. The passages are `TranscriptionCorpus` (`Sources/UttrflowEval/TranscriptionCorpus.swift`),
the scorer is `TranscriptionScorer` and the gate is `AccuracyBaseline` and `PairedBootstrap`
(`Sources/UttrflowEval/`), and the command is `uttrflow-eval` (`Sources/uttrflow-eval/`). How each
measurement decision is made is in [`eval-methodology.md`](eval-methodology.md); the edit distance
itself is in [`core-word-error-rate.md`](core-word-error-rate.md). To pick the command a given
change needs, start at [measure-a-change.md](measure-a-change.md); the targets a measurement is
held to are in [accuracy-targets.md](accuracy-targets.md).

## What exists

| Piece | Where |
|---|---|
| The passages to read | 18, in `TranscriptionCorpus.swift` |
| A scorer that enforces `mustKeep` | `TranscriptionScorer` |
| Recording, offline | `uttrflow-eval record` |
| Scoring, offline | `uttrflow-eval transcribe` |
| A regression gate | `transcribe --baseline … --fail-on-regression` |
| Long technical dictations, scored on the inserted text | `uttrflow-eval long-dictation` ([below](#long-technical-dictation)) |

No recordings are committed. Each contributor records their own (below).

## The corpus

| Language | Passages | Words |
|---|---|---|
| English | 6 | 302 |
| Hindi | 6 | 201 |
| Hinglish | 6 | 183 |

Five stressors are spread across them: everyday speech, proper nouns, digits, technical terms and
false starts. Recognisers usually regress on names and numbers first, and both are isolated.

`TranscriptionCorpus.estimatedReadingTime` allows 120 words a minute plus thirty seconds a passage
for settling and retakes: 686 words over 18 passages is about 14.7 minutes of reading.
`uttrflow-eval record --list-passages` prints the passages to read through first.

## Why one reader is enough for a regression check

A claim about the product — how well it hears Indian-accented English, say — needs many speakers
in many settings. Deciding whether an engine change made things worse needs much less: the same
voice, passages and room before and after. Every source of variance except the engine is held
constant, so a difference is attributable to the engine. The larger multi-speaker corpus in
[`operator-runbook.md`](operator-runbook.md) is for claiming an accuracy number, not for catching
a regression.

## Running it

Both defaults are local; nobody needs `CORPUS_BUCKET` or an operator token to measure a change.

```bash
# once, about 15 minutes
uttrflow-eval record --corpus-path ./corpus --cohort <reader>-quiet \
                     --speaker <label> --setting "quiet room, built-in mic"

# once, to record the baseline
uttrflow-eval transcribe --corpus-path ./corpus \
                         --baseline ./baseline.json --save-baseline

# after a change, to compare
uttrflow-eval transcribe --corpus-path ./corpus \
                         --baseline ./baseline.json --fail-on-regression
```

- **`record` writes to disk first.** `--upload` offers each take to the corpus service as it is
  accepted, and `--sync` later sends whatever `--upload` could not, recording nothing itself. The
  local write is the commit, so a dead connection costs an upload and never a take.
- **`transcribe` reads local recordings by default.** `--from-catalogue` reads the backend's
  catalogue instead.

## What the gate says

`--fail-on-regression` exits non-zero when any slice's 95% paired-bootstrap interval for the change
in rate lies wholly above zero. Every slice prints its interval and the smallest change its sample
can detect; a slice whose interval holds zero reports "no change detectable". Results are reported by language, by stressor and by cohort and
never pooled: an engine that improves on English and regresses on Hinglish has not improved.

A run the gate cannot judge also exits non-zero, because no verdict is not "no regression": a
different label, no shared samples, a changed recording, or a baseline or run whose normalisation
rules are not recorded. The printed reason names which side needs re-measuring.

The gate checks the exact recording set, not only the case IDs. Every score carries a
`recordingIdentity` — a digest of the WAV bytes for a local take, the catalogue's own key for a
backend sample — and `--save-baseline` stores it per passage. When a shared case ID's identity
has changed, the passage was read again since the baseline, and the gate reports the comparison
as unverifiable rather than as a pass or a regression. A baseline with no identities is reported
the same way against a run that has them.

## The committed baseline

`make accuracy-gate` synthesises the English passages with the `say` voice Samantha and the twelve
code-mixed Hinglish passages with the Indian-English voice Rishi, transcribes them with the installed
shipping model and compares with `Scripts/accuracy_baseline.json`. It needs no recordings, so every
Mac with the model and both voices can run it; a Mac without the model stops at "is not installed", and one
without a voice stops at the voice's name. The baseline's label names the model variant and its `recogniser`
field pins the weights and tokenizer, so a run with other weights reports a different model, not a pass.
Each passage's `recordingIdentity` pins the synthesised audio, so a macOS release that changes a voice reports
"unverifiable", not a pass. Each slice with at least two shared passages gets an interval; a slice of one
passage reports as too few utterances to judge. Recorded speech is not in this baseline.

Measured on an Apple M5 Pro, 48 GB, macOS 26.5.1, with
`openai_whisper-large-v3-v20240930_turbo_632MB`: 3.6% word error rate over the 6 English passages and
22.3% over the 12 Hinglish passages, two runs identical. A baseline is replaced only through
`--save-baseline` in the change that moves it.

## Long technical dictation

The rates above score the recogniser's words over short passages. `uttrflow-eval long-dictation`
scores what a person ends up with: the final text the app would insert after 500 to 2,000 words of
software-engineering speech, with tool names, identifiers, fillers, self-corrections, second-language
grammar and pauses in the middle of sentences. Every dictation is invented and lives in
`Sources/UttrflowEval/Resources/Corpus/Long/long.json`.

Five measures, counted by `FinalTextScore` against the text the speaker meant:

| Measure | What counts |
|---|---|
| Word error rate | substitutions, deletions and insertions over the reference words, normalised as every other rate here |
| Wrong technical terms | each time a listed term stands in the reference and the final text lacks it, splits it or changes its capitals; a term listed in lower case may be capitalised |
| Words that do not belong, per 100 words | an output word that is not in the reference sentence it lands in, nor another form of a word there, nor two of them joined or one of them split |
| False sentence stops, per 100 words | an output word that ends a sentence where the reference runs on |
| Sentences needing no edit | reference sentences written with the same words, capitals and final mark; commas, colons, quotes and dashes at a word's edge are not judged |

A mishearing is usually a word error, a wrong term and a word that does not belong at once, so the
measures are read side by side and never added together.

**One source, three texts.** A run written `{meant|read|heard}` gives the text the app should insert,
the text the reader sees and the transcript a recogniser would hand over; `{meant|read}` is heard as it
is read, and `{/}` is a pause to think. In the heard text a pause is a stop and a capital, which is what
the recogniser tends to write there, with 1.5 s of silence. Every word is timed at an even pace and the
text is cut into windows by the rule that cuts a recording ([early-transcription.md](early-transcription.md)):
at most 30 s each, at the longest silence.

### From the written transcripts

`make long-dictation-scorecard`, part of `make eval`, cleans the heard text of all four dictations with
the rules alone and fails when any measure's total is worse than `Scripts/long_dictation_baseline.json`.
It needs no audio and no model, so it says nothing about recognition. The mishearings, fillers and cuts in
it are written by hand and denser than real speech, so its rates compare one build with another and are not
an accuracy figure for the app.

It also runs the context-dependent mishearings, `Sources/UttrflowEval/Resources/Corpus/homophone.context.json`: each is a few
sentences holding one plausible sound-alike that only the sentences around it rule out, or the same
sound-alike where it is right and must stay. A case passes when the meant word stands, the other does not, and
the rest of the text is still what was said; exact wording is not compared.

The recorded run, rules alone, over 3,024 reference words:

| Measure | Recorded |
|---|---:|
| Word error rate | 4.9% |
| Wrong technical terms | 32 of 134 (23.9%) |
| Words that do not belong, per 100 words | 2.3 |
| False sentence stops, per 100 words | 0.7 overall; 2.9 in the dictation that pauses in mid-sentence |
| Sentences needing no edit | 88 of 207 (42.5%) |
| Context-dependent mishearings | 6 of 24, the six where the word as heard is right |

A change that moves a measure on purpose records the run again and says in the pull request which measure
moved and why:

```bash
uttrflow-eval long-dictation --cleaner rules --baseline Scripts/long_dictation_baseline.json --save-baseline
```

### From recordings

Three of the dictations are for reading aloud, about sixteen minutes in all; one of them pauses in the
middle of its sentences. Recordings stay outside the repository.

```bash
# read them through first
uttrflow-eval record --passages long --list-passages

# once: return starts and stops each passage, r reads it again, and a stopped session resumes
uttrflow-eval record --passages long --corpus-path <folder> --cohort <reader>-long \
                     --speaker <label> --setting "quiet room, built-in mic"

# the five measures for the folder
uttrflow-eval long-dictation --corpus-path <folder>
```

Each recording is handed to the whole pipeline at once. Its windows and words are those of
a live dictation, because what is recognised while a key is held matches the work after release. With
`--cleaner rules` the final text matches too. With a language model it may not: a replay gives the model
only the time after release, where a live dictation also gives it the time the key was held. The dictionary is empty and nothing is on screen. `--cleaner rules`
scores the rules alone, and `--list` prints the final text with its wrong terms, words that do not belong
and false stops. To compare two builds over one folder, run the first with `--baseline <file>
--save-baseline`, which overwrites the file, and the second with `--baseline <file>`; adding
`--fail-on-regression` makes a worse measure an error.

Real voices and synthetic ones are reported under separate headings and never added together. A folder
without a person's voice prints "Real voices: not measured". The command reads any folder `record` made, leaving out by name the Hindi and
Hinglish passages and any read with false starts whose meant text is not written down.

## The release report

`make accuracy-report VERSION=<version>` renders `Scripts/accuracy_baseline.json` as
`Docs/accuracy-reports/<version>.md` and records the baseline as one line of
`Docs/accuracy-history.json`, so the next release's report compares with it. The report gives the
rate per language, stressor and cohort, never pooled, each with its case count, reference words and
95% interval; a slice under 100 reference words, or of one case, prints as "too small to judge".
It names the recogniser, the normalisation rules, a digest of the exact recordings, the cases
scored on the romanised output rather than the recogniser's words, how many cases a person read, printed as
"not measured" when none did, and its own limits. It ends with the user's-words accuracy on each fallback rung, copied from the generated
[degraded-path matrix](degraded-path-matrix.md); the command fails if that page has no such table.
`Scripts/release_notes.sh` links the report for the version it renders. The renderer is
`AccuracyReport` in `Sources/UttrflowEval/AccuracyReport.swift`, which compares releases with the
same paired bootstrap as the gate.

## The recogniser's version is pinned

`Package.swift` pins WhisperKit with `exact:`, as it pins Sparkle, so no dependency update changes
how dictation is decoded without somebody deciding it. `WhisperKitContractTests`
(`Tests/UttrflowSpeechTests/`) asserts what the product relies on from it: the 224-token context
window, the prompt cap `VocabularyPrompt` sizes itself to, the prefill `DecoderPrefill` counts,
the fallback and acceptance thresholds, and every decoding option the product names. Those fail a
build when upstream moves them; whether the words still come out right needs the corpus.

## Public datasets are not the baseline

Permissively licensed speech datasets are not used for the regression check:

- None contains Hinglish, a third of this corpus and the part most likely to regress.
- Their reference text carries no `mustKeep` requirements — the names, versions and terms these
  passages are written around — so they would measure a different thing.
- They answer how an engine does across many voices, not whether a change broke anything.

They fit the accent axis of the larger corpus, not the before-and-after check.

## Why the audio is not committed

Size is not the obstacle — 686 words is about 5.7 minutes of speech, about 11 MB as 16 kHz mono
WAV. **A voice recording is personal data**: biometric, identifiable, and impossible to withdraw
once published, and `Scripts/pii_audit.sh` reads text, so `make audio-audit` refuses one instead. A regression
check compares one voice before and after, so each contributor's own fifteen-minute recording is
all it needs.
