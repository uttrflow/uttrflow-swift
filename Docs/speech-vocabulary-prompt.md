# Conditioning Whisper on the user's own words

`VocabularyPrompt` in `Sources/UttrflowSpeech/VocabularyPrompt.swift` turns the personal
dictionary into the prompt Whisper is conditioned on *before* it decodes anything, and builds
every `DecodingOptions` the WhisperKit backend decodes with. `WorkingSet`
(`Sources/UttrflowDictionary/WorkingSet.swift`) chooses the words and `DictionaryVocabulary`
(`Sources/UttrflowSpeech/VocabularySource.swift`) bridges the two. The pipeline ranks the words
once per dictation, against the screen it began on, and gives the same list to every piece.
[`speech-engines.md`](speech-engines.md) covers what the prompt costs the decoder's own rules.

This is where a personal dictionary is worth the most. Rewriting "utter flow" to "Uttrflow"
afterwards is a repair, and one that only fires when the recogniser happened to produce
something close enough to match; putting the word in front of the decoder makes it hear the
word.

## The budget is 111 tokens, not 448 and not 224

Not the model's 448-token context, and not half of it either. WhisperKit trims the prompt to
`(Constants.maxTokenContext / 2) - 1`, and `maxTokenContext` is itself `Int(448 / 2)` — 224 —
so the real ceiling is 111.

> WhisperKit 1.1.1: `Core/TextDecoder.swift:199` for the expression, `Core/Models.swift:1340`
> for the constant. Both numbers are asserted against the linked package by
> `WhisperKitContractTests`, so a bump that moves them fails the build rather than this page.

Truncating here rather than leaving it to the decoder is the whole point. WhisperKit keeps
the *last* 111 tokens and drops the rest without a word, so a vocabulary ranked best-first
would lose precisely the words worth having.

| Constant | Value | Meaning |
|---|---|---|
| `VocabularyPrompt.maximumTokens` | 111 | the prompt budget |
| `VocabularyPrompt.maximumLeadTokens` | 48 | the most of it the text before the caret may take |
| `WorkingSet.defaultLimit` | 28 words | how many dictionary words usually fit beside the rest |
| `WorkingSet.newAdditionPriorityDays` | 7 days | a word added by hand ranks ahead of older entries for this long |
| `WorkingSet.recencyHalfLifeInDays` | 30 days | the age at which a word's value halves |
| `WorkingSet.unusedInferredLifetimeDays` | 30 days | an unused inferred word stops taking a slot after this |

Long technical words can make the token budget bind before the word limit. Words added by hand
in the last seven days rank ahead of older entries, newest first, which keeps a just-corrected
name in front of entries that have accumulated a few uses. Otherwise words are scored on
frequency, recency and whether the frontmost app agrees with the entry. The Diagnostics page
shows the dictionary words kept by the latest prompt ("Words in recogniser prompt"); that personal
list stays on screen and is left out of Copy Diagnostics.

Packing is word by word rather than a truncation mid-sequence: half of `PaymentSheet` in the
prompt biases the decoder towards something the user has never said. A word too long for what
is left is skipped rather than ending the packing, so one forty-token monster cannot cost the
fifty ordinary words ranked behind it. The separator belongs to the word rather than sitting
between words, because dropping a word that will not fit must not leave its separator behind.

Special tokens are filtered out of every piece. WhisperKit discards them itself, so filtering
here as well is what keeps the count being budgeted equal to the count that survives.

## The text before the caret comes last

The sentence or two before the caret (`TranscriptionOptions.precedingText`, read once per
dictation and `nil` in a secure field; see [`context-budget.md`](context-budget.md)) follows the
vocabulary sentence, so the decoder continues from the user's own words. That is the first piece's
lead-in; every later piece of the dictation leads with the previous piece as corrected, its rolling
context ([`early-transcription.md`](early-transcription.md#how-the-windows-become-one-text)). It keeps its last whole
words within `maximumLeadTokens`, and the vocabulary packs into what is left. A decode that comes
back empty is retried with no prompt at all. The dictation bench's developer-vocabulary
categories measure what a lead-in sentence is worth to recognition.

### What text is fit to lead the prompt

`Situation.recognitionContext` is the only producer of the caret lead-in. It takes the sentence or two
`AppContext.recognitionContext` keeps and applies an eligibility rule, so a prompt carries prose
or nothing:

- Terminal, spreadsheet and SQL destinations give nothing. A terminal's input line is not told
  apart from a command, so the conservative default is none.
- A caret in executable source or a string literal gives nothing; in a code editor only a comment
  gives text, and an unrecognised document gives none.
- List, quotation, heading and comment marks are stripped. Shell prompts, formulas, lines with call
  syntax or code operators, and lines that are mostly symbols are dropped line by line.
- Secret-shaped runs and secure fields were already out; the hard cap is unchanged.

Correction evidence keeps reading the unfiltered slice, since an identifier near the caret is
evidence there. A bakeoff of framings is still owed; the rule above is the default until it runs.

## The sentence around the words is the surprise

The words are offered inside `" The words used here are …"` (`VocabularyPrompt.opening`), closed
with `". and the rest of what was said is in the usual lower case."` (`closing`), and that framing is not decoration: it is the single most surprising thing
measured here.

| Prompt                                 | What the decoder heard |
|----------------------------------------|------------------------|
| `Uttrflow Nikhil PaymentSheet`          | "KidPit"               |
| the same words inside the sentence      | "Uttrflow"             |

The sentence worked with three words in the list and again with fourteen. Whisper's prompt is
trained as the *transcript that came before*, so text shaped like a transcript is what it
knows how to condition on; a glossary is not. It is closed with a full stop for the same
reason it is opened like a sentence.

The closing sentence is in lower case on purpose. A prompt that ends on a run of capitalised
names is continued as one: with about thirty listed names the decoder wrote "The KPLR Report"
where the same clip unprompted gave "The KPLR report" (23 capitalised common words against 3
over the 60 term clips). Ending the prompt on ordinary lower-case prose cut that to 8 with the
term hit rate unchanged (42/60 against 43/60); no closing tried reached the unprompted 3. The
closing sentence takes a few tokens of the 111 from the words.

## The words are spaced, not punctuated

The words are separated by a space alone. A comma between them is copied into the transcript:
Whisper's prompt is read as the transcript that came before, so the mark between two listed
words is the style the decoder continues when the audio says those two words next to each
other — which a first and last name does.

Measured with `uttrflow-dev bench` and `Scripts/dictation_bench.py` on the bench's
`nouns-vocabulary` clips, `nouns0` and `nouns1` in all three English voices, against the shipping
turbo model:

| Separator | Clips with an adjacent pair that gained a comma | `nouns-vocabulary` raw WER |
|---|---|---|
| `", "`    | 6 of 6 — "Zorvane, Kelthmar", "Ask Mirvella, Ostrander," | 0.0% |
| `" "`     | 0 of 6 | 0.0% |

Every dictionary word is heard either way: the sentence around the words is what conditions the
decoder, not the punctuation inside it. The word error rate cannot show the difference, since it
drops punctuation.

A space also costs less than a comma: no token in the model's vocabulary begins with a comma
followed by a space or a letter, so `", " + word` encodes the comma on its own, and every word
past the first costs one token more with commas than with spaces.

## The forced prefill, and why a prompt otherwise returns nothing

WhisperKit forces a fixed run of tokens through the decoder before the transcript begins:

```
[<|startofprev|>] + prompt + [<|startoftranscript|>, language, task, timestamps]
```

The language and task tokens are absent when the model only knows English.

> WhisperKit 1.1.1, `Core/TextDecoder.swift:163-223`.

WhisperKit 1.1.1 ignores an end token sampled while it is still forcing the prompt, when whatever
the sampler produces is thrown away anyway (`Core/TextDecoder.swift:683-690`), and honours one
sampled at the last prefill token, which is the first real prediction.

`DecoderPrefill` counts that run once, and it is the only place the count is written. A prompt
that survives trimming brings a `<|startofprev|>` token with it; a prompt that does not is
dropped whole and takes that token with it.

## The prompt shares the 223-position decode budget with the transcript

The prefill tokens occupy the left end of the decoder's context, and the transcript's words and
timestamps occupy the rest. WhisperKit sizes the context at `Constants.maxTokenContext = 224`
and lets the decode loop run up to `initialPromptIndex - 1 + sampleLength` steps, where the
`sampleLength` here is also `maxTokenContext`. That is **223 positions shared between the forced
prompt and the transcript** — not added on top of one another.

A full prompt leaves about 108 positions for the words, and Hindi writes roughly 4.7 tokens per
Devanagari word, so a Hindi piece over ~23 words on a full prompt, or ~44 words on a one-word
prompt, runs out of room mid-word. `CappedDecodeRetry` recovers the audio past the cap by
re-decoding the tail ([`speech-engines.md`](speech-engines.md)); the budget itself is fixed by
WhisperKit.

Each retry is a fresh decode with the same prompt, so it advances by the same ~23 or ~44 Hindi
words, and `CappedDecodeRetry.maxRetries` is 10: one dictation recovers at most roughly 230 to
440 Hindi words past the cap. A dictation that is still capped when the retries run out is
marked `DecodeEffort.capUnresolved` rather than returned as if it were complete.

## Two decoding options that cost something

**`wordTimestamps: true`** is the only way to get a per-word probability out of WhisperKit,
and correction's first condition is that the recogniser was unsure. Measured on the shipping
turbo model:

| Clip length | Added time | Share of the transcription |
|-------------|-----------|-----------------------------|
| 3.3 s       | +4.1 ms   | 0.9%                        |
| 24.3 s      | +19.1 ms  | 1.4%                        |

A constant confidence is not used instead, because it makes the condition either vacuous or
unsatisfiable, and the measured cost is small.

**`promptTokens`** is applied once, ahead of the prefill, and re-forced for every 30-second
window: WhisperKit builds the decoder's initial prompt before its seek loop and never
overwrites it, so a two-minute dictation is biased just as strongly at the end as at the
start. It costs the prefill cache and part of each window's decode budget, which is why the
111 tokens are a ceiling rather than a target.

Inside that ceiling the listed words take at most `VocabularyPrompt.maximumWordTokens` (48),
because every prompt token is a forced decoder step before the first word (about 1.3 s for a
102-token prompt on a 10 s dictation, measured in #479). The best-ranked word always gets
its place, so the longest spelling the dictionary keeps still fits. `WorkingSet` offers a
word only when it is worth those steps: kept at least once, on screen, used lately in the
evidence ledger, or added in the last 30 days. Anything else is shown as "Idle".

## A saved prompt cache belongs to the audio it was computed on

Each decoder block runs self-attention and then cross-attention over the encoder output, so
from the second block on, the keys and values of the forced prompt already depend on the
audio. A cache prefilled on one clip is therefore not the cache for another clip, and reuse
is exact only inside one window (a retry or a fork over the same audio).

`Scripts/prefix_cache_probe.py` measures it on the shipping turbo model (4 decoder layers):
20 synthetic clips, greedy decoding without timestamps, each clip decoded with its own
prefill and again with the prefix cache transplanted from the next clip. "Whole prefix" is
every forced token but the last; "prompt only" is `<|startofprev|>` and the prompt, with the
start, language and task tokens recomputed on the clip's own audio; "library prefill" is
WhisperKit's `TextDecoderContextPrefill` model, a lookup table indexed by language and task
that sees no audio. WhisperKit 1.1.1 ships that model but never loads it.

| Prompt tokens | Cache | Max logit difference | Top-1 same | Transcripts same | Largest key or value difference, layers 0 / 1 / 2 / 3 |
|---|---|---|---|---|---|
| 0 | same clip, run twice | 0.00 | 20/20 | 20/20 | |
| 0 | whole prefix from another clip | 1.77 | 20/20 | 19/20 | 0.00 / 0.32 / 0.74 / 1.43 |
| 0 | library prefill | 2.14 | 20/20 | 19/20 | 0.04 / 0.86 / 1.01 / 1.23 |
| 20 | whole prefix from another clip | 3.33 | 20/20 | 20/20 | 0.00 / 0.32 / 2.53 / 2.13 |
| 20 | prompt only from another clip | 3.22 | 20/20 | 20/20 | |
| 111 | whole prefix from another clip | 1.98 | 20/20 | 20/20 | 0.00 / 0.37 / 2.53 / 2.13 |
| 111 | prompt only from another clip | 1.89 | 20/20 | 20/20 | |

Layer 0 is identical across clips and layers 1 to 3 are not. The changed transcript is the
same in both rows: a final full stop the clip's own prefill does not produce. So a transplanted
cache is an approximation that changes logits by up to 3.3 and changed 2 of 120 transcripts
here, not the identical output a cross-audio cache would need. The per-window prefill cost is
reduced by shortening the prompt instead.

> Apple M5 Pro, 48 GB, decoder and encoder on the Neural Engine, load average 170 to 240
> during the 182-second run. Clips are `say` voices reading short sentences; real speech and
> longer windows are not measured.

## Failing open

An empty vocabulary, an absent tokeniser, or one that nothing survives leaves the decoding
options exactly as they would be without any of this. That trade is deliberate: a word missing
from the prompt costs the user a correction, and a dictation refused because a word would not
encode costs them the dictation.

## The `PromptTokenizer` seam

The arithmetic above is checked against a tokeniser a test writes in three lines rather than
against a 646 MB download. Its only real implementation adapts WhisperKit's own and lives in
`WhisperKitBackend.swift`. `firstSpecialToken` is what the special-token filter compares against.

## The prompt is not played back from non-speech

A conditioned decoder given no evidence could continue its prompt, typing the listed words or
the opening sentence from audio that said neither. `uttrflow-eval nonspeech --vocabulary <words>`
conditions every clip of the non-speech corpus on those words and counts a clip as an echo when
the words after the last spoken one are prompt words in prompt order, the opening sentence
included; `--max-echo-rate` gates it.

Measured on Apple M5 Pro with the shipping turbo model, 66 clips (six non-speech kinds, three
seeds each, plus eight `say` sentences in one voice followed by each kind), with 20 invented
names and five words the sentences really say ("bakery", "kettle", "printer", "folder",
"plants"):

| Prompt | Echoed | Inserted | Spoken dictionary words dropped |
|---|---|---|---|
| none | 0 of 66 | 1 of 66 | 0 |
| 20 words | 0 of 66 | 1 of 66 | 0 |

The one insertion is a breath clip in both runs ("The End" with the prompt), so the prompt adds
none. With no echo found, no echo check runs at transcript assembly; the empty-result
retry without the prompt in `CappedDecodeRetry` stays the only prompt-specific recovery.

## Prompt words, decode-time bias or a previous sentence

Three mechanisms can carry the user's words to the decoder: the word list in the prompt (A), the
phrase bias of [speech-phrase-bias.md](speech-phrase-bias.md) without the words in the prompt (B),
a previous sentence that names them (C), and B with C (D). Arm 0 has none of them.

```bash
uttrflow-dev transcribe <clip> --raw --language en --bias "<names>"                                   # A
uttrflow-dev transcribe <clip> --raw --language en --bias "<names>" --no-prompt-words --phrase-bias 4 # B
uttrflow-dev transcribe <clip> --raw --language en --after "<sentence naming them>"                   # C
```

Host: Apple M5 Pro, 48 GB, `openai_whisper-large-v3-v20240930_turbo_632MB`, shared with another
recogniser run, so times are noisy. 32 clips from `say` (Samantha at 175 and Daniel at 260 words a
minute): 16 sentences with six invented names, 16 without them.

| Arm | Persona words missed | Other-word errors / words | Persona words inserted in name-free clips | Median time | p95 time |
|---|---|---|---|---|---|
| 0 | 13 of 34 | 18 / 248 | 0 | 1.13 s | 9.96 s |
| A | 0 of 34 | 4 / 248 | 0 | 2.25 s | 20.99 s |
| B | 7 of 34 | 12 / 248 | 0 | 1.26 s | 6.57 s |
| C | 0 of 34 | 4 / 248 | 0 | 2.50 s | 9.59 s |
| D | 0 of 34 | 4 / 248 | 0 | 2.51 s | 16.44 s |

The phrase bias alone recovers about half of the names the bare decoder misses, because it never
starts a word; the prompt word list recovers all of them with no insertion. The prompt word list
stays the one bias mechanism and the phrase bias stays off. A previous sentence only helps here
because it names the same words, so it adds nothing beside the list. The prompt costs roughly a
second of median time. The full run on recorded speech, with paired intervals, is what retires the
phrase bias code.
