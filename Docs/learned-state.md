# Learned state: one evidence ledger

Everything the app infers about this user is a fact with a reason behind it. Today each feature
keeps its own counter in its own file, so "used" means a different thing in each, and nothing
can decay because a counter has no dates. This page fixes the shape every inferred fact takes
from here on, maps each existing store onto it, and records what the prototype projection
measured. Rule: no new stored counter is added anywhere; a new fact is a new evidence kind.

## Two kinds of state

**Declarations** are what the user stated outright: a word typed into the dictionary, a snippet,
a refusal, a setting. They are exact, never decay, and are edited in place.

**Evidence** is what the app observed. It is a list of rows, never a counter:

| Field | Meaning |
|---|---|
| `kind` | `use`, `revert`, `restore`, `sighting`, … (closed enum) |
| `subject` | The key the row is about: a dictionary entry id, a snippet id, a spelling key |
| `weight` | Signed integer; `+1` for an ordinary observation |
| `day` | Day number, not a timestamp, so rows carry no time of day |
| `provenance` | Which path produced it: `dictation`, `undo`, `user`, `migration` |

Rows are appended and periodically compacted: rows of one `(kind, subject)` older than the
compaction horizon fold into one row whose weight is their sum and whose day is the newest
folded day. Compaction never changes a projection that ignores days, which is what lets the
migration below start from one folded row.

**Projections** are pure functions of declarations and evidence, computed on read:
`used`, `confirmed`, `vetoed`, `stale`, domain mix and pair features. Only a projection is
shown or acted on; nothing stores its result.

## The guided read is one replaceable set of `calibration` rows

`CalibrationProfile` records the aggregates of one guided reading at setup as `calibration` rows,
subject to subject: words a minute, median and long pause in milliseconds, median confidence in
percent, the number of technical terms asked for, and `missed:<term>` for each term that came out
wrong. It holds no audio and no passage text. A new reading replaces the whole set in one write
(`EvidenceLedgerStore.replace`), so running it twice never adds, and `clearCalibration` removes it.

## `restore` is a marker, not a subtraction

`PersonalDictionaryStore.restore` sets `timesReverted` to 0 and keeps uses. A ledger cannot
delete rows to do that without losing history, so a `restore` row means "ignore `revert` rows
for this subject on or before me". The projection honours it; the prototype test pins it.

## Inventory: a decision per file

| Store | Holds | Decision |
|---|---|---|
| `dictionary.v1.json` | Entries (declaration) plus `timesUsed`, `timesReverted` (evidence) | **Move** the counters to the ledger; the entry keeps word, pronunciation, origin, `firstSeen`. `timesUsed`/`timesReverted` stop being stored fields once the ledger ships; `netUses` and `isTrustworthy` become projections |
| `dictionary.seeded.json` | Spellings already offered from the shipped list | **Keep** as a declaration: it is a fact about this install, not evidence, and never decays |
| `dictionary.refused.json` | Words the user deleted | **Keep** as a declaration (a veto the user made); the pending sighting days in `SightingLedger` are `sighting` rows keyed by a keyed hash of the term |
| `snippets.v1.json` | Snippets plus `timesUsed`, `lastUsed` | **Move** both to `use` rows; `lastUsed` is the newest `use` day, so it stops being stored |
| `history.v1.json` | What was dictated | **Keep** separate: it is content, not inferred fact, and has its own retention clock |
| `predict.v1.sqlite` | Prediction corpus | **Keep** separate (volume and query shape differ); it shares consent and reset with the ledger |
| Planned `PersonaProfile` | Inferred preferences | **Do not create** as its own store: it is a set of projections over this ledger |

## Migration of `dictionary.v1.json` counters

Each entry with `timesUsed = u`, `timesReverted = r` becomes at most two rows on the day of
migration, provenance `migration`: `(use, id, +u)` and `(revert, id, +r)`, a zero weight
writing no row. Because the fold is a sum, every day-independent projection is identical
before and after. Day-dependent projections (`stale`, decay) treat migrated rows as dated on
the migration day, which is the honest answer: the file never recorded when.

## Measured

`Tests/UttrflowDictionaryTests/EvidenceProjectionTests.swift` holds the prototype ledger,
the migration and two projections, and checks them against `DictionaryEntry` itself:

- for every `(timesUsed, timesReverted)` pair from 0 to 12 each, migrated rows project the same
  `netUses` and `isTrustworthy` as the entry;
- replaying a sequence of uses, undos and a restore through `PersonalDictionaryStore` and
  through the ledger gives the same `netUses` and `isTrustworthy` after every step;
- compacting the ledger changes neither projection.

## Where the ledger lives

`EvidenceLedgerStore` keeps every row in one `EncryptedStore` file, `evidence.v1.json`
(`LocalStoreEntry.evidenceLedger`), with `schemaVersion` 1; a newer file is left unread and
unwritten. It exists only when the app has encryption, so it is never written in plain text.
It sends nothing anywhere and logs nothing about its rows.

- **Retention**: rows stay until they are forgotten, and outlast the dictations they came from,
  because a row holds counts and keyed names, never dictated text. Every read and append takes a
  `RetentionWindow` of `Settings.learnedRetentionDays`, which is `keepAlwaysDays`; only a period chosen
  in an earlier build and not yet answered for makes it shorter. A row is measured from the first
  instant of its day, and a clock too far ahead to be believed only hides a row.
- **Reset**: "Reset everything" deletes the file. "Forget what was learned" removes
  the style rows (`PersonaFact.styleKinds`) and keeps the rest, because rows also count uses of words the
  user added.

## Style signals

`StyleSignals` writes five style kinds per inserted, non-secure dictation, with the
`Destination` as the subject and no word of the text: `styleMessage` (+1), `styleWords`
(word count), `styleSentences` (runs closed by `.`, `?` or `!` before a space or the end, plus
an unclosed tail), and, for a dictation of at most 12 words, `styleShortMessage` (+1) and
`styleClosingStop` (+1 when it ends with `.`). The projection per destination is
`meanSentenceLength` = words / sentences and `closingStopRate` = closing stops / short
dictations. No contraction rate is kept: acting on one would rewrite the user's words.

## Per-application use

A dictation into an application also writes one `useInApp` row per dictionary entry it used,
subject `<entry id>|<bundle identifier>`. `WorkingSet` adds `applicationWeight` (1.0) times the
saturating recent use in the frontmost application, so the working set there prefers that
application's words. Only the newest 5,000 such rows are read, which bounds the map. Bundle
identifiers stay in the local ledger and are never reported.
## Language tally

`LanguageSignals` writes one `language` row (+1) per inserted, non-secure dictation, with the
detected language code as the subject and no word of the text. A dictation of fewer than 8 words,
or whose verdict has a confidence below 0.8, writes nothing, and a verdict with no confidence (the speech engine reports none) counts only from 15 words, because detection on a short
piece is unreliable and a tally of wrong verdicts would teach the wrong language. The projection
is a count per code.

## Domain mix

`DomainMix` projects each destination's share of the dictated words from the `styleWords` rows, so it
writes nothing of its own. Below 200 words in all it claims no mix. Each destination is classified by
`DestinationClassifier`, so a misclassified application shows up in the mix as the wrong destination.

## Spelling preferences

`SpellingPreferences` writes one `spellingPreference` row per word of an edit inside dictated
text whose two sides are spellings of one listed Hindi word (`thik` to `theek`), with the
subject `heard>meant` in lower case; a pair that is not two spellings of one word, or an edit
that changes the word count, writes nothing. The projection prefers `meant` once its rows fall
on at least 3 separate days and outweigh edits the other way, so a lone edit is inert. The listed
words allow fewer preferences at once than `ConfusionPairs.maximumNewPairsPerDay`, so a field
rewritten in bulk teaches no more than the daily cap for pairs, and a test fails if the list
outgrows it. Deleting
the preference writes `spellingPreferenceCleared`, which hides every earlier row for the pair in
both directions. `PreferredSpelling` applies the projection in the pipeline's join, right after the
text is made Latin, as one whole-word step; a stored pair whose sides are not two spellings of one
listed word is refused on projection as well as on recording.

A dictionary entry that is a listed Hindi word (`theek`) is a spelling preference too, applied by
the same step with no confidence gate: `SpellingPreferences.preferred` writes every other listed
spelling of the word as the entry does, except a spelling that is also English (`main`). The entry
decides every spelling of its word, so a learnt pair for that word is dropped; of two entries for
one word, one the user typed outranks one learnt, then the newer wins. Deleting the entry restores
the default at the next dictation, and the entry is counted in `timesUsed` whenever its spelling
lands.

## Heard-to-meant pairs

`ConfusionPairs` (`Sources/UttrflowDictionary/ConfusionPairs.swift`) is the one record of what
the recogniser heard paired with what the user meant, which veto, alias and preference read. A
kept correction writes a `pairConfirmed` row and an undo writes a `pairVetoed` row, with the
subject `heard>meant`, `heard` closed up by `ReadingRestraint.closedUp`. The projection counts
separate days on each side: more undone days than kept is `vetoed`, so one undo vetoes the pair;
kept on at least 3 separate days and more than undone is `confirmed`; anything else is inert. At most
`ConfusionPairs.maximumNewPairsPerDay` (10) new pairs start counting on one day, the first written;
a pair past that starts on the next day with room, so a field rewritten in bulk teaches no more than
the cap a day. A kept replacement that is not Latin script writes no row. A
pair is a feature to the correction gate, never a rewrite on its own. An undone row on the
Corrections page whose pair is vetoed says so, with an Allow action that writes `pairAllowed`; the
projection then ignores every `pairVetoed` row for the pair on or before that day. The rows are ordinary
ledger rows, so History retention, reset and the ledger's encryption cover them.

A re-dictation is a weaker undo. When a dictation lands in the same application within
`InsertionLedger.respeakWindow` (30 seconds) of the one before, and its heard words match that
dictation's by a Dice coefficient of at least `ConfusionPairs.respeakSimilarity` (0.6), each
correction of the earlier dictation whose written word the retry no longer writes gets a
`pairRetried` row, at most `retriedPairsPerDictation` (3) per re-dictation. In the projection,
re-dictations count only once a pair has them on `daysBeforeRetryCounts` (2) separate days, and then
add at most `retriedDaysCap` (1) undone day, so one retry changes nothing and retries alone never
outweigh a single kept day. Allow lifts them as it lifts undos.

Three paths write them, all through `EvidenceSources`: a re-dictation writes `retried`, undoing a
correction on the Corrections page writes `undone` (a `revert` for the entry plus the pair's
veto), and an edit of inserted words that the suggestion capture hears (`EditedSpan`, one to
three words on each side, punctuation aside) writes `pair(kept:)`. The capture runs only while
suggestions are on, so with them off only undo and re-dictation feed the record. `DictionaryCorrections` reads the projection once per
dictation and hands it to `WordCorrectionEngine`: a vetoed pair's candidate is skipped, so the
run is held as heard when no other candidate earns its place, and a confirmed pair's candidate
is weighed first, still needing the gate's own evidence.

## The persona projection

`PersonaProjection.standing` (`Sources/UttrflowDictionary/PersonaProjection.swift`) is the
persona: kept recent use per dictionary entry, `use` rows minus `revert` rows not covered by a
`restore`, each weighted on the `WorkingSet` recency curve. It is computed on read and stored
nowhere. `WorkingSet` adds it to an entry's value as `p / (1 + p)`, at most one, the same ceiling
as frequency. `PersonaProjection.lastUse` is the day of an entry's newest `use` row, so an undo
never moves it; `WorkingSet` measures recency from that day when it is later than `firstSeen`, so
a word said yesterday outranks one last said months ago whatever day either was added.
`DictionaryVocabulary` reads the ledger for it only while the `persona-vocabulary`
quality layer is on, which it is not by default: the layer turns on only after the
developer-vocabulary corpus measures `wer-biased` with it on and off.

## Where the rows come from

`EvidenceSources` (`Sources/Uttrflow/EvidenceSources.swift`) is the one place the app builds
ledger rows outside `StyleSignals` and `SpellingPreferences`. A landed dictation writes one `use`
row per dictionary entry `DictionaryAppearances.used` returns, after the dictionary counts the
same set. Undoing a correction writes one `revert` row for its entry. The retention sweep
backfills History's dictations from days before the ledger's first row, as `use` and style rows
with provenance `migration`, once: a ledger holding any `migration` row is not backfilled again.
The backfill asks the same consent as every live write (`LearntEvidence.consent`): a dictation
into a declined application adds no row, and nothing is backfilled while
an earlier refusal to learn stands, nor from before the moment it ended (`Settings.learnsSince`).
No row carries a word of the text, and nothing leaves this Mac.

## Still open

The downgrade rule for the ledger's own file belongs to the store compatibility contract. The
decay curve and compaction horizon need measurement on real use before a number is written here.

## What the user sees

Settings, Privacy, "What Uttrflow noticed about you" lists `PersonaProfile.items`: each dictionary
word with its recorded uses and undos, each kind of place with its style counts, and a count of
words still being watched, each heard-to-meant pair with the days it was kept and undone, and each
respelling the user's edits taught. Each item's Remove deletes only that fact's rows
(`EvidenceLedgerStore.forget`); Reset deletes the ledger and leaves declarations alone.
