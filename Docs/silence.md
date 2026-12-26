# Silence, and why it has to be caught before the recogniser

Uttrflow judges a recording for speech before any recogniser sees it, and strips the
non-speech markers a recogniser writes into its text. `VoiceActivity`
(`Sources/UttrflowCore/Support/VoiceActivity.swift`) finds the speech, `BackedSpeechEngine`
(`Sources/UttrflowSpeech/BackedSpeechEngine.swift`) refuses audio with none, and
`RawTranscript.cleaned` (`Sources/UttrflowSpeech/RawTranscript+Mapping.swift`) removes the
markers. The same loudness rule cuts a long recording into pieces
([`early-transcription.md`](early-transcription.md)).

## What silence becomes without it

Hold the shortcut, say nothing, let go, and "Thank you." is typed into the document. Hold it in a
quiet room and get "..." instead. Speak normally with a pause before and after, and a stray word
is appended to the end of a good sentence.

Whisper does not return nothing for audio with no speech in it. It was trained on captioned video,
and the captions over the silent parts are sign-offs and filler, so silence decodes to the most
likely caption for silence. Measured by decoding 20-second files directly with the shipping model,
`openai_whisper-large-v3-v20240930_turbo_632MB`, with no voice-activity check in front of it:

| Input, 20 seconds            | Transcript  |
|------------------------------|-------------|
| digital silence              | `Thank you.` |
| room tone at about −60 dBFS  | `...`        |
| room tone at about −34 dBFS  | `...`        |
| broadband hiss at −30 dBFS   | `...`        |
| two keyboard clicks          | `...`        |
| a breath on the microphone   | `...`        |

`...` matters as much as `Thank you.` does: it is not whitespace, so `Transcription.isBlank` is
false, and it would be inserted. Insertion through the Accessibility route writes to the
*selected* text, so a stray transcript can replace whatever the user had highlighted.

## Why WhisperKit's own guard does not fire

`DecodingOptions.noSpeechThreshold` (0.6, set in `VocabularyPrompt.decodingOptions`) is consulted
in two places, `DecodingFallback.init` and `SegmentSeeker`, but in WhisperKit 1.1.1 the value it
is compared against is a constant:

```swift
// WhisperKit 1.1.1, Core/TextDecoder.swift:821
let noSpeechProb: Float = 0 // TODO: implement no speech prob
```

`0 > 0.6` is never true, so in the library loop the gate is dead in both places. The shipping
path decodes through `DecodeSession`, which computes the probability for real (see
[decode-session.md](decode-session.md)), so the gate is live there; the loudness test below still
runs first.

## How speech is found

`VoiceActivity.speechRange(in:sampleRate:)` measures loudness as the root mean square of each
20 ms frame. A recording holds speech only if both tests pass:

- its 95th-percentile frame reaches the absolute floor (about −90 dBFS), excluding digital
  silence and values below the recording's usable range;
- and that frame either reaches the speaking level, or stands at least `signalToNoise` times above
  the recording's own 10th-percentile frame: noise sits at one level where speech rises and
  falls.

| Constant | Value | Meaning |
|---|---|---|
| `VoiceActivity.frameDuration` | 20 ms | one loudness frame |
| `VoiceActivity.absoluteFloor` | 0.0000316 RMS, about −90 dBFS | rejects digital silence and values below the recording's usable range |
| `VoiceActivity.assumedSpeechLevel` | 0.05 RMS, about −26 dBFS | louder than this is speech whatever its shape |
| `VoiceActivity.signalToNoise` | 3 | how far speech stands above the room |
| `VoiceActivity.minimumSpeech` | 120 ms | a shorter burst is a click or a bump |
| `VoiceActivity.margin` | 200 ms | quiet counted as part of the speech, either side |
| `VoiceActivity.quietEdge` | 1.8 s | further quiet the recogniser is given, either side |

The second test is bounded by the speaking level on purpose. It cannot tell a steady tone from a
steady hiss, and getting that wrong in one direction costs a dictation while the other costs a
stray line, so anything at a speaking level is kept whatever its shape.

The same pass returns *where* the speech is: from the first to the last stretch of speech
above the threshold, with `margin` either side so no onset is clipped. Only that
span is transcribed, and segment timings are shifted back by the trimmed lead-in so they still
describe the recording the user made. A loud, modulated recording with no run long enough to
point at is kept whole.

A word is not always `minimumSpeech` long: "put", "set", "book" and "a" are shorter, and a run that
short is a click on its own. So the trim joins runs that are no more than `margin` of quiet apart
into one stretch of speech, and the stretch counts when any run in it is a word. A short first or
last word within `margin` of the next one is kept; one with more quiet than that around it is still
a click. Before the join, the first word of a phrase of short words ("put the keys back") sat more than
`margin` from the first long run and was cut off, and the recogniser wrote "the keys back".
[speech-engines.md](speech-engines.md#short-words-at-the-head-of-a-phrase) has the measurement.

The loudness a frame must reach is one expression, `VoiceActivity.threshold(forFloor:)`, and both
readers of it (the trim here and the pause `SpeechWindowing` cuts a piece at) ask it rather than
writing it out. It is `signalToNoise` times the 10th-percentile frame, floored at the absolute
floor and **capped at the speaking level**. The cap matters for a piece of a long dictation, which
is mostly speech, so its 10th percentile is not the room: uncapped, the bar would sit above
ordinary speech and trim real words off the piece's head, and nothing downstream could tell,
because the boundary falls at a pause and what is left still reads as a whole sentence.

The focused fixtures accept clean speech at −55 dBFS active-speech RMS over −65 dBFS room noise;
the absolute floor leaves headroom for low input gain while the three-to-one comparison continues
to reject steady room tone and hiss.

A recording that holds no speech is refused with `SpeechEngineError.nothingHeard` ("Didn't catch
that."), whose severity is informational.

## The quiet kept either side

A voice that trails off reaches the threshold only in bursts shorter than `minimumSpeech` with more
than `margin` between them, which is also what a click looks like, so `speechRange` ends before the
last words. No level separates the two: in the recordings below, the lost words and the room's own
bumps both stood 10 to 16 dB above the floor. So `AudioSamples.speechOnly()` hands the recogniser
`quietEdge` more on each side, and only silence longer than that is cut. `IsolatedSpeech.spoken` is
the length of the speech without it, which is what the loop repair counts words against.

Measured on one reader: six English passages in three conditions (915 words), shipping model, decoded
with WhisperKit's own command-line tool, so without the app's decode session or fallback settings:

| Kept beyond the speech found | word errors | words missing at the end |
|---|---|---|
| 0 | 171 (18.7%) | 9 |
| 0, joining bursts up to 0.5 s apart | 158 | 3 |
| 0, joining bursts up to 1 s apart | 159 | 6 |
| 0.8 s, end only | 158 | 0 |
| 1.8 s, end only | 155 | 0 |
| **1.8 s, both sides** | **144 (15.7%)** | **0** |
| the whole recording | 144 (15.7%) | 0 |

These recordings hold little silence, so the chosen rule keeps nearly all of each. The same reader's
12 Hindi and mixed passages (385 words) scored 140 errors before and 143 after, with no ending lost
either way, and 4 of the 12 took a second encoder pass. Eight sentences read by `say`, each followed
by 5 s of room tone, hiss or breath, gained no word in 24 clips.

## What the trim is worth

Measured on a 13-second sentence with 2.5 s of lead-in and 3 s of tail, an ordinary hold-to-talk
recording, decoded whole and decoded trimmed:

| | transcript | time |
|---|---|---|
| untrimmed | correct sentence, plus a hallucinated word from the tail | 1.70 s |
| trimmed   | correct sentence | 1.01 s |

The silence was 30% of the recording and 41% of the transcription time. A trimmed recording costs
what the same speech costs with no padding at all. This was measured keeping 0.2 s either side.

## Recording conditions the loudness measure does not separate

The measure is each frame's RMS about its own mean, over the whole spectrum, and the floor is one
10th percentile for the whole recording. Probed with `VoiceActivityConditionTests` (`swift test --filter
VoiceActivityConditionTests`, which prints one `TRIMGRID` line per cell): ten seconds of room noise
at −65 dBFS, two 2-second phrases (a 180 Hz tone with a 3 Hz swell) at 2–4 s and 6–8 s, and one
added condition each. "Clip" is speech cut off; "over" is audio kept beyond speech plus `margin`.

| Speech level | clean | DC offset 0.01 | 60 Hz rumble at −30 dBFS | noise up 15 dB at 5 s |
|---|---|---|---|---|
| −25 dBFS | 0 / 0 ms | 0 / 0 ms | 0 / 0 ms | over 1800 ms |
| −40 dBFS | 0 / 0 ms | 0 / 0 ms | **rejected** | over 1800 ms |
| −55 dBFS | 0 / 0 ms | 0 / 0 ms | **rejected** | over 1800 ms |

Taking each frame's mean out before its RMS removes a DC offset without touching anything that
moves: before it, the DC cells at −40 and −55 dBFS were rejected, and no other cell changed.
Rumble still lifts every frame, so the 95th percentile no longer stands three times above the 10th
and the whole dictation is refused as nothing heard. A floor that steps up mid-recording
keeps the louder second half's noise as speech to the end of the recording.

The same grid run through a first- or second-order high-pass at 100 Hz before the measure fixes
DC offset at −40 dBFS but not rumble at either level, and loses −55 dBFS speech that passes
unfiltered (660 ms clipped at first order, rejected at second), because the probe's voice sits at
180 Hz, inside the filter's skirt. Neither filter touches the stepped floor, so neither is used.

The two remaining candidates were then run on real speech: one sentence read by three `say`
voices, one of them a low male voice, placed in the same room noise at the same three levels with
the same three conditions. Neither is used, because each trades the cell it fixes for clipped
speech, and clipped speech loses words without saying so, where a refusal is shown and the extra
noise only costs decoding time:

| Candidate | Fixes | Costs |
|---|---|---|
| Eighth-order high-pass at 120 Hz before the measure | rumble at every level, every voice | the low voice at −55 dBFS clean clipped by 2069 ms; the measured quiet after the last phrase moves by 40 ms, past its one-frame tolerance, and the test for a pause cut before the early window is ready fails |
| Floor taken over the trailing 3 s, never below the whole recording's | stepped floor: 1800 ms over-included becomes 0 | speech that continues after the step clipped by 314–749 ms at −40 and −55 dBFS; rumble still rejected |

The 60 Hz hum and a low voice's fundamental sit too close for the filter to separate at −55 dBFS, and a floor that follows a louder room also follows speech that is quieter than
the new room. So the measure stays each frame's RMS about its own mean over the whole spectrum,
with one floor per recording: a recording under steady hum louder than its speech is refused as
nothing heard, and a room that gets louder mid-recording keeps its noise to the end.

## The bracketed markers

Recognisers also write what they heard instead of speech, in brackets: `[BLANK_AUDIO]`,
`(silence)`, `[ Music ]`, `(upbeat music)`. `RawTranscript.cleaned` takes those out before anything
else sees the text. That is a separate defence from the one above: a recording that *does* hold
speech can carry a marker in the middle of it.

A bracket is also a parenthesis the speaker dictated, at least as often as it is a marker, so the
test is positive. A shape rule alone (a bracket standing on its own, holding at most three words,
all of them letters) is not used, because it deletes a dictated aside: "the API (version two) is
ready" would arrive as "the API is ready", upstream of every guard the cleaning passes have.

A `[…]`, `(…)` or `*…*` is removed only when it stands alone (whitespace or the transcript's edge
before it; whitespace, punctuation or the edge after it) **and** its contents are one of:

| Contents | Rule | Examples removed |
|---|---|---|
| up to three words, every one in `markerWords` | the closed vocabulary a recogniser writes for non-speech | `[Music]`, `(applause)`, `[SOUND]`, `(upbeat music)`, `*thud*` |
| an exact phrase in `markerPhrases` | after case and whitespace are normalised | `[door slams]`, `(phone ringing)`, `[clears throat]`, `(sneezes)`, `(speaking in foreign language)`, `[ Background Conversations ]` |
| `inaudible` and a two-digit `MM:SS` timestamp | `isInaudibleTimestamp` | `[inaudible 00:02]` |
| two or more musical notes, first and last, around letters and whitespace only | `isMusicMarker` | `[♪♪♪]` |

Words are split at whitespace, `_` and `-`. "version two" is not in the vocabulary, so it stays;
`get_user(id)` keeps its argument because the bracket does not stand alone; `[1, 2, 3]`,
`(see the attached file)`, `[TODO]` and `*really*` stay because their words are not markers. A
marker whose wording is not on the list stays too, which is the side of the line this product
errs on: an unfamiliar `[whirring]` in the text is visible and fixable, and a deleted clause is
neither.

Three more forms are removed outside brackets:

- a run of notes enclosing only letters and whitespace, standing alone (the transcript's edge,
  whitespace or punctuation either side), such as `♪♪` or `♪ la la la ♪`; a note inside a word
  stays;
- a standalone run of three or more asterisks, such as `*******`, which is an unlabelled
  non-speech span; speech around it, as in `review the ******* Kubernetes`, remains;
- a `>>` speaker mark at the start of the transcript.

A marker is removed from the recogniser's **words** as well as from its text, and where the words
were reported the text is derived from them (`RawTranscript.cleaned(_ words:)`). Edited separately,
a transcript holding one marker would no longer spell its own word list, `Draft` could not line the
confidences up with it, and it would treat every word as certain, which switches off the
doubtful-word repair for that piece. One representation cannot disagree with itself.

With only markers left, the mapped transcript is blank, so the pipeline treats it as nothing heard
and refuses insertion ([`pipeline.md`](pipeline.md)).

## Measuring what still gets through

`uttrflow-eval nonspeech` (`Sources/uttrflow-eval/NonSpeechProbe.swift`) runs a generated
non-speech corpus through `BackedSpeechEngine`, the same voice-activity check, trim and loop repair
a dictation goes through, so it reports the residual rather than raw decoder behaviour. Every clip
is synthetic and repeatable from its seed (`NonSpeechKind`, `Sources/UttrflowEval/NonSpeech.swift`):

| Kind | Signal, 5 s |
|---|---|
| `silence` | digital zero |
| `roomTone` | low-passed noise at −60 dBFS RMS |
| `hiss` | white noise at −30 dBFS RMS |
| `keyboard` | 15 ms decaying bursts, jittered round one every 0.18 s |
| `breath` | low-passed noise near −40 dBFS rising and falling every 2.5 s |
| `music` | a three-note chord changing every 0.5 s, at −20 dBFS RMS |

Each kind is also appended, `--tail-seconds` long (default 4), after each `SpokenClips` sentence
read by `say`, which is the trailing pause after real speech.

| Rate | Counted per clip | Rule |
|---|---|---|
| insertion rate | the transcript holds words after the last spoken word that were not said; for a clip with no speech, any word | `NonSpeechScore.insertedWords` |
| repetition-loop rate | one phrase of at least 3 words follows itself at least 3 times | `NonSpeechScore.looped` |

Both are gated: the command exits non-zero when either rate is above `--max-insertion-rate` or
`--max-loop-rate`, both 0 by default. `nothingHeard` counts as nothing typed.

Measured with the defaults (3 seeds, 4 s tails, no vocabulary) and the shipping model, release
build, twice, with fallback windows drawn from a fixed seed
([decode-session.md](decode-session.md#fallback-windows-draw-from-a-fixed-seed)):

| Clips per run | Inserted, each run | Looped, each run |
|---|---|---|
| each kind alone, 18 | 0, 0 | 0, 0 |
| each kind after a sentence, 48 | 0, 0 | 0, 0 |

Both runs gave the same count for every kind, so both ceilings are set at the measured rate, 0,
which is the default. The release gate in
[accuracy-targets.md](accuracy-targets.md#the-release-gate) runs the command with its defaults.

0 insertions in 18 silent inputs bounds the silence-insertion rate below about 15% at one-sided
95% (`1 - 0.05^(1/18)`); certifying the target of 0 at 1 in 1,000 needs 2,995 silent inputs. The
gate is therefore a regression check against the last release, not a measurement of the target.

## Trim error against known speech boundaries

Probed with `VoiceActivityOnsetGridTests` (`swift test --filter VoiceActivityOnsetGridTests`, one
`ONSETGRID` line per cell). Each clip is one second of white room noise, two synthetic words
150 ms apart, and one second of room, so the speech boundaries are exact. A word is an onset, a
300 ms vowel (a 150 Hz tone) at the speech level, and the onset reversed as its coda. Onsets: a
vowel (none), a plosive (10 ms burst 6 dB down, then a 40 ms gap), a nasal (80 ms of 220 Hz,
12 dB down) and a fricative (100 ms of noise, 20 dB down).

Each cell is the signed error of the start and end of `speechRange`, in milliseconds: a negative
start and a positive end keep audio outside the speech; the reverse would clip it.

| Speech | Floor | vowel | plosive | nasal | fricative |
|---|---|---|---|---|---|
| −45 dBFS | −70 / −60 | −200 / +210 | −160 / +150 | −200…−120 / +210…+130 | −100 / +110 |
| −45 dBFS | −50 to −35 | **rejected** | **rejected** | **rejected** | **rejected** |
| −35 dBFS | −70 to −50 | −200 / +210 | −160 / +150 | −200…−120 / +210…+130 | −200…−100 / +210…+110 |
| −35 dBFS | −40 / −35 | **rejected** | **rejected** | **rejected** | **rejected** |
| −25 dBFS | −70 to −35 | −200 / +210…+190 | −160…−140 / +150 | −200…−120 / +210…+110 | −200…−100 / +210…+90 |
| −15 dBFS | −70 to −35 | −200 / +210 | −160 / +150 | −200…−120 / +210…+130 | −200…−100 / +210…+110 |

No cell clips a speech sample. A quiet onset or coda that stays under the threshold is
covered by `margin`, and what is left of the margin is 200 ms minus the length of the part the
threshold missed: 100 ms for a fricative at its worst, 40 ms of plosive gap and burst. An onset
longer than `margin` and more than `signalToNoise` below its vowel would be clipped; none here is.

Every refused cell has speech 5 dB or less above the floor, under the three-to-one
(about 9.5 dB) comparison, so the whole dictation is refused as nothing heard. The constant
that decides those cells is `signalToNoise`; it stays as it is until a real-speech grid shows
what lowering it admits from steady room tone.

## Telling the person while they speak

`InputSilence` (`Sources/UttrflowCore/Support/InputSilence.swift`) reads the dock's 20 Hz level
during a recording and compares it with `VoiceActivity.absoluteFloor`, the same constant the
refusal applies afterwards. Once every reading has stayed below it for `patience` (2 s), the dock
shows a second line, "Can't hear you. Check the microphone.", and VoiceOver says it once; the
recording carries on, and the line clears on the first reading that reaches the floor. A quiet
room sits near −55 dBFS, far above the −90 dBFS floor, so a natural pause never trips it, and
neither does quiet speech. Only a muted, zeroed or dead input does. Too-loud input is not its job.

## The quiet after the last word

`VoiceActivity.trailingSilence(in:sampleRate:)` says how long a stretch of audio has been quiet
since its last voiced run, with the same 20 ms frames, room floor (the 10th-percentile frame),
`signalToNoise` margin and `minimumSpeech` burst as the trim. A burst shorter than a word does not
end the quiet, and audio with no voiced run has no quiet to measure: `nil`, never a length.

`SilenceStop` turns that into "the person has finished": quiet at least as long as a chosen wait
(`SilenceStop.choices`: 2, 4 or 8 s), checked every `SilenceStop.poll` (500 ms) on the wait plus
five seconds of the newest audio, so the last word is inside every window that could stop it.

`uttrflow-eval silence-stop` speaks the six long-form cases with `say` (their written pauses are
one second), mixes seeded room noise under them and a quiet tail after them, and checks each clip
every poll exactly as a live recording is read:

| Room | Wait | False stops | Longest quiet mid-speech | Stop after the end of the clip |
|---|---|---|---|---|
| −60 dBFS | 2, 4, 8 s | 0 of 6 | 1.34 s | wait +0.1 to +0.3 s |
| −45 dBFS | 2, 4, 8 s | 0 of 6 | 1.46 s | wait −0.2 to +0.3 s |
| −35 dBFS | 2, 4, 8 s | 0 of 6 | 1.48 s | wait −0.2 to +0.3 s |

The clip ends a little after the last word, so a stop can land slightly before the wait measured
from there. Synthesised pauses are shorter than a person thinking mid-sentence, so the margin at
2 s (0.5 s over the longest quiet here) is the one most likely to be crossed by real speech.

## A second voice after the last word is not trimmed

Everything the microphone hears while the key is held is transcribed, so a short reply from
someone nearby after the user's last word ("yeah okay") is typed as the user's own words. A trim
of that reply was probed with level and spectrum signals only (no speaker-embedding model, no new
dependency) and rejected: no rule found tells a different voice from the user's own quieter
afterthought without cutting the user's words.

**The set.** Eight `say` voices (five female, three male) read the eight `SpokenClips` sentences,
then a pause of 0.3, 0.6 or 1.0 s, then one of four short replies at 0, −6, −10 or −20 dB relative
to the sentence, over low-passed room noise at −60 dBFS: 1536 clips per half with the reply in a
different voice, 1536 with it in the **same** voice, plus each sentence alone and two of a voice's
sentences joined by a pause. Thresholds were fitted on sentences 0–3 and scored on sentences 4–7.

**The rule.** The recording is framed as `VoiceActivity` frames it; voiced runs closer than
0.25 s are one stretch, and only the last stretch after a pause may go, cut at most 0.2 s after
the speech before it. It goes when it differs from everything before it in median pitch
(autocorrelation, in semitones), in the shape of its average spectrum (24 log bands from 100 Hz
to 7 kHz, level removed) or in spectral centroid by more than a threshold. The thresholds were
the ones that cut no user speech on the fitted half while removing the most replies.

**The bar**, set before measuring: no clip with any audio before the end of the user's speech cut,
and the foreign reply removed in more than half of the foreign-reply clips.

| Held-out half | Result |
|---|---|
| foreign reply removed | 453 of 1536 (29.5%): 426 of 888 across sexes, 27 of 648 within one sex |
| user's own reply cut | 4 of 1536, all one male voice at −20 dB, 8 semitones from its own sentence |
| joined sentences or sentence alone cut | 0 of 224 |

Both halves of the bar fail. The reply's level carries nothing: the user's own afterthought drops
just as far, and removal was flat from 0 to −20 dB. Even a linear score over all four signals,
fitted on the held-out half itself, removes only 34.6% before its first cut into the user's own
reply. A voice reads a two-word reply at a pitch and spectrum of its own, as far from its
sentence as another voice of the same sex is. Synthetic voices vary less than people, so real
speech would separate worse, not better.

The measurement is a one-off script outside the repository, since it needs `numpy`, which
`Scripts/` does not allow ([python-scripts.md](python-scripts.md)); its row is in
[probe-log.md](probe-log.md).
