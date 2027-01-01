# Which transformer kinds a build contains

A transformer is a clean-up engine: it turns a raw transcript into the text that is inserted.
`TransformerKind` in `Sources/UttrflowCore/Models/EngineKinds.swift` names every kind a
configuration can mention, `TransformerKind.selectable` lists the ones compiled into this
binary, and `EngineConfiguration.resolvedTransformerPreference`
(`Sources/UttrflowCore/Models/EngineConfiguration.swift`) filters the stored preference through
it. `TextTransformers.all()` in `Sources/UttrflowAI/TextTransformers.swift` is the one place that
builds the concrete engines.

## Why the preference is filtered

A stored preference can name an engine this binary does not contain: a configuration written
by another build, or the shipped default itself. Unfiltered, the router drops such an entry
silently, so the configuration says one thing and the product does another. The router,
the Settings choices and Diagnostics all read `resolvedTransformerPreference`, so all three
show the order that actually runs.

## The kinds

| Kind | Selectable | Why |
|---|---|---|
| `.localModel` | always | The open-weight model through MLX, with or without AI suggestions; a dictation loads weights already on disk, never waits for them and never downloads. |
| `.foundationModels` | always | Apple's on-device model. |
| `.rules` | always | Deterministic punctuation, capitalisation and filler removal; the floor every preference ends in. |
| `.cloud` | never | No build contains a hosted engine; the case remains only so a stored record or preference naming it still decodes, and the preference drops it. See [`offline.md`](offline.md). |
| `.untidied` | never | Not an engine: it is what a record says when every engine was starved or refused and the transcript went in as heard. |

`EngineConfiguration.default` is `[.localModel, .foundationModels, .rules]` with WhisperKit for
speech: the local model once its weights are loaded, Apple's model when they are not or it
declines, rules as the floor.

## When a dictation loads the local model

`DictationTidyModel` (`Sources/UttrflowLocalModel/DictationTidyModel.swift`) is what clean-up asks.
It shares one `IdleReleasingModel`, and so one copy of the weights, with AI suggestions, and works
whether or not suggestions are on:

- **Start.** The pipeline warms clean-up as a dictation starts, and that begins the load, so it
  runs while the person speaks.
- **No wait.** When the weights are not loaded by the time the words are ready, the next engine takes
  the dictation. The load carries on for the next one, so the first short dictation after a release
  is the one that misses the model.
- **No download.** It only loads a copy that `CachedSnapshot` finds whole on disk. The one step
  that installs the model is still turning AI suggestions on.
- **Memory.** A Mac with 16 GB or more loads the weights for dictation and releases them after
  `IdleRelease.roomy` (10 minutes) without a use. A smaller Mac never loads them for dictation, and
  uses them only while suggestions already holds them. Under memory pressure the weights go, and no
  dictation loads them until `ModelMemoryPressure` has seen calm for its wait.
- **Hindi.** It is withheld from the local model (`DictationTidyModel.withheld`), because rules beat
  it by 32 points on the multilingual cases ([`bakeoff.md`](bakeoff.md), "When the tidier needs the
  model"). Apple's model declines Hindi too, so rules tidy it.

Settings and Diagnostics ask `DictationTidyModel.status`, which answers from the disk and never
loads or waits.

## The local model is one protocol and one setting

`UttrflowAI` cannot import `UttrflowLocalModel`, where MLX is quarantined, so the app target
builds the model and hands it to `TextTransformers.local` as an `any CleanupModel`. The one
implementation is `MLXCandidateScorer`, which also serves suggestions, so the app holds one copy
of the weights. Which weights it loads is configuration, not code: `LocalModel.configured` reads
the `LocalModel` defaults key, matched by repository path or short name against
`LocalModel.candidates`, and falls back to `LocalModel.standard`. A model of similar memory and
compute cost is swapped in by naming it there; a new candidate is one catalogue entry.

`TextTransformers.local` returns a `LocalTidyTransformer`. When the model says it was measured
(`CleanupModel.tuning`, set per model by `LocalModel.soundAlikeLead`), that settles sound-alikes first
and keeps the rules' answer in the places [`cleanup.md`](cleanup.md#where-the-rules-answer-for-the-local-model)
lists; any other model answers alone.

Hindi does not need it. Apple's model handles Hindi although Apple's own language list omits
it, so `AppleFoundationCleanupModel.verifiedBeyondApplesList` adds it. The measurement is in
[`bakeoff.md`](bakeoff.md), "Apple's model can do Hindi, and Apple does not say so".
