# From key release to words

When the key is released, `DictationPipeline`
(`Sources/UttrflowPipeline/DictationPipeline.swift`) recognises, corrects and tidies the whole
recording through one path (`process` in `DictationPipeline+Release.swift`), and a retried recording
goes through the same one. While the key is held, that path is given a head start on the parts of
the recording that nothing said later can change. Nothing is shown before the release. [`pipeline.md`](pipeline.md) covers the stages;
[`cleanup-design.md`](cleanup-design.md) covers how the pieces are joined.

## What runs while the key is held

Three things that do not touch the audio's words (`beginKeyDownWork`):

- the screen is read once, for the destination, the vocabulary and the language policy;
- the recogniser is loaded if it was idle, and the dictionary's words are ranked;
- the tidier is given one warm session ([below](#warming-the-tidier)).

A screen read still under way at key-up is stopped, so a stuck app never holds the words.

After the screen read, `DictationPipeline+HeldWork.swift` works on the audio that is finished:

- **A window is recognised once its cut is settled.** `SpeechWindowing.settledWindow` answers a window
  only when 0.8 s of speech (`minimumSpeech`) follows the last place its cut could fall, or when the
  microphone has changed. A cut reads the thirty seconds from its window's start, and the only rule
  that looks past them is the one that keeps a short last word with its neighbours; that much speech
  puts it out of reach. `SettledWindowTests` compares settled windows with the finished recording's
  over random recordings. A full window alone is not enough: with half a second said after a pause,
  the finished cut moves to before that pause.
- **A part of the text is tidied once its end is settled** (`TextParts.finished`). The tidier is asked
  by the request the release would make, and the answer is used only if the release makes exactly
  that request. A correction across a window edge, or words that turn out to be a query or a command,
  make a different one, and that part is tidied after the release.

Until thirty seconds have been said the loop only sleeps, so a short dictation costs nothing more.

**The release decides.** It cuts the finished recording itself and takes the held windows only when
they are its own first windows; otherwise all of them are recognised again. A decode under way at
key-up is waited for. One that failed earlier is tried again. A retry has no held work.

## Where a recording is cut

The recogniser reads thirty seconds at a time. A recording that fits is one window, whatever its
pauses. A longer one is tiled by `SpeechWindowing.windows`
(`Sources/UttrflowCore/Support/SpeechWindowing.swift`), and each cut is placed with the audio on both
sides of it in hand. Quiet is judged with the same threshold as the voice-activity trim,
`VoiceActivity.threshold(forFloor:)` ([`silence.md`](silence.md)).

| `SpeechWindowing` field | Default | Rule |
|---|---|---|
| `comfortableLength` | <!-- value:SpeechWindowing.comfortableLength -->15 s | no cut falls sooner than this after its window began |
| `maximumLength` | <!-- value:SpeechWindowing.maximumLength -->30 s | no window holds more, the recogniser's own window |
| `minimumSpeech` | <!-- value:SpeechWindowing.minimumSpeech -->0.8 s | no cut leaves a last window with some speech but less than this |

**The cut goes to the middle of the longest quiet run between those two lengths**, the later one when
two are equal. A run shorter than 120 ms is a stop closure inside a word, not a gap, and is never
chosen. With no run that long, the cut falls on the quietest 120 ms stretch, which is between two
words far more often than inside one. A cut at the sample thirty seconds in splits words: "Terraform"
came back as "Tara. Form", and one "seconds" was heard by both pieces.

**A word or two is never decoded alone.** Given one function word in seconds of silence, the
recogniser writes "the" as "Duh!", "a" as "Ah." and "and" as nothing, so a cut that would leave only
that is passed over. A microphone change always ends a window ([`microphone.md`](microphone.md)), and
is the one place a fragment can stand alone.

The "Pauses while you speak" setting (`PauseLength`) does not move a cut. It sets how
long a pause must be before a list or a paragraph can open there, and before a mark's name said
apart ("full stop") is read as the mark. No pause ends a sentence by itself.

## What happens to the windows

The windows are processed in order. Each is recognised and corrected before the next is recognised,
because its corrected words are what the next is decoded after. The text is put together once the last
window is recognised; the wait is recognition and then tidying of what the held key left, one after
the other. Stage timings are added up into one measurement per stage, and count only the time after
release.

**A piece that holds speech but decodes to no words** is decoded once more without the vocabulary
or the lead-in text, by `DecodeBias.none`. If the second decode is blank too, that piece is left out,
every other piece is inserted, and the gap is counted in the outcome's `missedPieces`. Only when no
piece has words does the dictation fail as untranscribed; a kept recording can then be retried. A
window holding genuine silence is skipped.

**The optional stages share a budget that grows with the recording.** `StageTimeout.tail(of:)` gives
correction, tidying, the message pass and snippets 30 s together, plus 0.2 s for each second past
the first window, so a fifteen-minute dictation is tidied to its end rather than for its first
minutes. A retried copy has no such budget, since nobody is waiting at a caret.

After release the interface shows the working state it already has: "Cleaning up…", then the stage's
name after ten seconds and the seconds waited after twenty.

## How the windows become one text

`PieceJoiner.whole` joins the corrected windows into one transcript, and the dictionary reads the
whole again for a word a window edge split. That text is tidied as one, in parts where it is long,
then laid out and finished ([`cleanup-design.md`](cleanup-design.md) §7). If any part fell back to
the rules, the whole dictation is reported as tidied by the rules, because "tidied by Apple's model"
would be untrue of some of the words.

**Rolling context.** Every window after the first is decoded after one value, its rolling context: the
previous window's words as the dictionary corrected them. `RollingContext.carried(after:heard:following:)` is the only producer, and it withholds a piece
that cannot condition the next one: a segment the decoder scored as a repetition loop or as no
speech, or a piece that repeats six words in a row of the context it was decoded after. The next
piece then reads the caret alone.

The recogniser takes the rolling context as its lead-in (`TranscriptionOptions.precedingText`) in
place of the text before the caret, which only the first piece reads; see
[`speech-vocabulary-prompt.md`](speech-vocabulary-prompt.md#the-text-before-the-caret-comes-last).
Each part of a long text is tidied after the words of the part before it, whose last sentence the model
is shown behind a "Said just before:" line. It is context only: the model copies none of it, and an
answer that did adds words the meaning guard refuses.

Snippets and the blank check run over the finished text, so a trigger is matched whatever window its
words were heard in.

## Which language each piece is heard in

`ListeningLanguages` follows the Languages setting:

- **English and Hindi ticked, or the default English profile**: every piece detects its own
  language among the product's supported languages. A speaker who ticks both switches between
  sentences, and holding a Hindi sentence to the English of the first piece has Whisper translate
  it or drop it.
- **Hindi alone ticked**: every piece is decoded as Hindi, so a short reply cannot be heard as
  English syllables.

Whatever is ticked, dictation is written in Latin letters: the setting steers what recognition
listens for, never the script ([`latin-output.md`](latin-output.md)).

## What cancelling means

Cancelling leaves no trace: no piece is inserted, and a piece that finishes after the cancel is
dropped, because every piece checks its dictation's generation before it is kept. What was recognised
and tidied while the key was held is in memory only, and is dropped with it (`HeldWork.cancel`).

## Warming the tidier

Apple's model pays for its instructions before it reads the utterance. A session made at the start
of the recording and pre-warmed brings a ten-second utterance's tidying from 1.25 s to 0.92 s, so
the pipeline calls `TranscriptCleaning.warm(for:)` as the dictation's destination is resolved.

A warm session older than a minute (`WarmSupply.staleAfterSeconds`, 60 s) is treated as one made
for other instructions: key-down makes a fresh one, and a stale one is never handed out.

It is a fresh session per utterance, since one sentence's context must not bleed into the next.
`WarmSupply` hands its session out once, to the first piece tidied. A part tidied while the key is held
spends it, so another is made straight after, for the part the release will ask for. Nothing is
warmed that way after the release: the model serialises its work, so prewarming during a rewrite
would add to the wait.

The warm also counts the tokens of the instructions and of the answer shape (`TokenCountMemo`), the
two parts of the request budget that do not depend on the words, and counts them **before** the
prewarm. Any tokenizer call between `prewarm()` and `respond` discards the warm session: the request
then costs what an unwarmed one does. So after key-up the words are not counted at all while
`FoundationModelRequestBudget.estimatedTokens`, which counts high, already fits the context; only a
dictation near the context limit is counted exactly.

Measured on an Apple M5 Pro, macOS 26.5, one short English request with the shipping instructions
(4,397 characters), 8 runs each, seconds to the answer (median):

| Before `respond` | Median |
|---|---|
| `prewarm()` only | 0.55 |
| `prewarm()`, then count the words | 1.37 |
| no prewarm | 1.71 |

### Priming with the situation lines does not help

The "Typed into:" and caret lines are known at key-down, so the warm session could take them as
`prewarm(promptPrefix:)`. It buys nothing measurable, so the warm path keeps the instructions only.
Measured on an Apple M5 Pro under heavy parallel build load, 40 warm runs per configuration,
interleaved, with milliseconds to the first token (p50 / p95):

| Words | No prewarm | Instructions only | Instructions and situation prefix |
|---|---|---|---|
| 10 | 1074 / 1146 | 473 / 488 | 472 / 503 |
| 40 | 1166 / 1907 | 1145 / 1423 | 1256 / 1444 |

After a minute idle (2 runs each, indicative only) the prefix was no faster either. Output text was
identical across all three. Reproduce with
`UTTRFLOW_PREFIX_PROBE=1 swift test --filter SituationPrefixPrewarmProbeTests`.

## The wait after release

The wait is for the audio whose cut had not settled, up to about thirty-two seconds in one or two
decodes, and for the words no part tidied early holds. It does not grow with the recording past that, as long as
recognition keeps pace with the speech and no window fails while the key is held; after a failure the
rest is recognised on release.
Measured with `uttrflow-dev bench` from key-up to the words, rules only, one real-time run each of
synthesised speech, in a virtual machine whose recogniser takes 5 to 10 s for a window:

| speech | clips | median wait | slowest | median wait with nothing done while held |
|---|---|---|---|---|
| 10 s | 10 | 4.9 s | 7.1 s | the same path |
| 30 s | 10 | 12.9 s | 16.5 s | not run |
| 42 to 59 s | 10 | 10.4 s | 26.9 s | 18.8 s |
| 120 s | 5 | 10.7 s | 16.1 s | not run |
| 277 s | 1 | 9.7 s | | 107.7 s |
| 801 s | 1 | 18.6 s | | 332.3 s |

The virtual machine is slower than any Mac the app runs on, so only the shape carries over. A decode
still running at key-up is waited for, which is most of the 801 s clip's wait. Windows, recognised
words and final text were identical with and without the head start on 14 clips of 8.5 to 801 s. The
processor time was 7% higher with it, over the same clips; the energy was not measured.

**A model rarely gets to tidy 30 to 60 s of speech in time.** The models stop at 1.8 s after key-up
(`StageTimeout.modelsAfterRelease`) and the rules finish the rest. From the stage timings below, an
estimate and not a measurement: 10 s of speech is recognised and tidied by a model in about 1.9 s; at
30 s recognition alone takes about 2.3 s; at 60 s there are too few words for a part to be tidied
early and too many to tidy after release. At both, the rules are expected to write nearly every word.

For the shape of it on a real Mac, each stage timed alone on an M5 Pro with the shipping turbo model
loaded, Apple's on-device model tidying, synthesised speech cut to exact lengths, median of two runs:

| speech | transcription | tidying | one after the other |
|---|---|---|---|
| 10 s | 0.9 s | 1.05 s | 2.0 s |
| 30 s | 2.3 s | 2.0 s | 4.3 s |
| 60 s | 4.0 s | 3.7 s | 7.7 s |
| 120 s | 7.5 s | 6.7 s | 14.2 s |
| 180 s | 11.2 s | 9.7 s | 20.9 s |
| 240 s | 14.5 s | 13.8 s | 28.3 s |
| 300 s | 18.2 s | 6.0 s, then the raw words | 24.2 s |

Both stages grow with the speech, at about 0.06 s and 0.055 s per spoken second, on top of roughly
0.3 s and 0.5 s that every dictation pays.

**Past about four minutes the tidier loses words** when it is given everything at once. Given 943
spoken words Apple's model returned 253; given 755 it returned 747. The meaning guard rejects the
short answer and the user gets the raw words: the last row of the table. Pieces never get near that
length.

**WhisperKit's own voice-activity chunking does not help.** Four concurrent workers change nothing at
any length (300 s: 18.5 s against 18.6 s), because the Neural Engine is one serial resource, so
`chunkingStrategy` is left unset. Four tidying sessions started at once take exactly as long as four
in a row (16.1 s against 16.6 s); the model serialises them.

## Why only settled windows are worked ahead

Recognising and tidying each phrase as it is said keeps the wait near two seconds at any length. It
is not done, because it decides words too early:

- a cut had to be taken at the first pause that looked long enough, before the audio after it
  existed, so a thinking pause became a piece boundary and the boundary became a full stop;
- each short piece was decoded and tidied with none of the words that followed it;
- the held path, the release path and the retry each cut the same recording differently.

Committing the words that two consecutive decodes of an open piece agree on was measured as well, on
30 s and 120 s of synthetic speech: the wait after release fell to 1 to 2.5 s, but the word error
rate of the joined text doubled against the whole decode, from repeated words and capitals at cuts
inside a clause, for three to twelve times the decode work.

## Trimming the prompt does not pay

The tidier's fixed cost is mostly its instructions, so a shorter prompt is the obvious candidate.
Measured with `make bakeoff ARGS="--baselines-only"` as the judge:

| prompt | pass | close | typical | slowest |
|---|---|---|---|---|
| shipping | 83% | 91% | 0.78 s | 1.50 s |
| rules compressed to one paragraph, every example kept | 81% | 91% | 0.73 s | 1.36 s |
| the three context examples removed | 75% | 88% | 0.66 s | 1.21 s |
| no examples at all (probe, not the corpus) | fillers survive | | 0.67 s | |

Every trim costs corpus cases, and the largest saving is a tenth of a second a call. The prompt stays
as it is.

## Whether the model throttles a burst of pieces

A long dictation sends one tidying request per piece in quick succession, and the app is an agent
application that is rarely in front. Apple's model has a rate-limit failure, which the router records
as `rateLimited` and answers with the rules. `uttrflow-dev burst` sends dictations of several pieces,
one after another or all at once with `--concurrent`, and prints the rate-limited requests per 1,000
sent and the first piece in a burst that was throttled.

From a command-line process on an Apple M5 Pro under heavy load, no request was throttled: 0 of 50
sent five to a dictation one after another (typical 3.39 s, slowest 4.17 s), and 0 of 30 sent five
at once (typical 3.82 s, slowest 5.44 s). Started together, the five wait on one another rather
than fail, so a burst of pieces costs time, not the model's answer.

The menu-bar app with another application in front has not been measured: that needs the app
itself sending the bursts, and it is the condition the limit is most likely to apply to.

## Reproducing the numbers

`uttrflow-dev transcribe <file>` prints transcription and tidying separately for one file,
recognised whole. The sweep above used `say -v Samantha` at 16 kHz cut to exact lengths, and
`uttrflow-dev clean` for the tidying-only measurements.

`uttrflow-dev dictate <file>` plays a file into the real pipeline at real time, as if it were being
spoken, and prints the wait between the key coming up and the words being ready. `uttrflow-dev bench`
runs a list of clips through the whole pipeline with the recogniser loaded once, and
`Scripts/dictation_bench.py score` scores its output.
