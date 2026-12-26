# What stays on your Mac: the evidence for each README claim

The README's Privacy section makes the claims below. Each row names the command or test that
holds it. [`Docs/claims.json`](claims.json) registers the evidence and `make claims-audit`
fails when a privacy claim in the README or the app's text has none. The full account of each
claim is in [`privacy.md`](privacy.md).

Run the audits yourself:

```bash
make claims-audit    # every privacy, accuracy or speed claim in the README and app text is registered
make offline-audit   # nothing on the dictation path opens a connection
```

| README claim | Evidence | How to check |
|---|---|---|
| Your voice never leaves your Mac. | `voice-never-leaves`, `readme-voice-never-sent` in `claims.json`; [`offline.md`](offline.md) | `make offline-audit` |
| Audio of each dictation stays on this Mac for at most a day, then is deleted. | `readme-audio-kept-a-day`; [`recordings.md`](recordings.md) | `swift test --filter SettingsPrivacyCopyTests` (`audioStaysOnThisMacAndGoes`, `nothingSendsAudioAnywhere`) |
| The model download and signing in need a network once; after that dictating, the clipboard and history work offline. | [`offline.md`](offline.md) | `make offline-audit` |
| Concealed (password manager) text is treated as a secret and not written to history or saved clips. | [`clipboard-secrets.md`](clipboard-secrets.md) | `swift test --filter UttrflowClipboardTests` |
| Saved clips are sealed with a device-only key; there is no clipboard sync. | [`privacy.md`](privacy.md), [`clipboard-store.md`](clipboard-store.md) | `make offline-audit` |
| AI suggestions read the text around the field and hand it to a model on this Mac. | `suggestion-reads-stay`; [`predict-context.md`](predict-context.md) | `make offline-audit` |
| What suggestions learn is sealed, kept per app, and can be forgotten. | [`predict.md`](predict.md) | `swift test --filter UttrflowPredictStoreTests` |
| Usage statistics and crash reports are off by default. | [`account-telemetry.md`](account-telemetry.md), [`crash-reporting.md`](crash-reporting.md) | `swift test --filter UsageTelemetryTests` |

## What the evidence does not cover

- `make claims-audit` checks that a claim is registered, not that the evidence is true. The
  command or test is what holds it.
- The recordings claim in History ("Recordings are never saved") is skipped by
  `audioStaysOnThisMacAndGoes` by design, so it rests on `keepsRecordings` in
  `HistoryPresentation.swift`, not on that test.
- The crash-report and usage-statistics rows are not matched by the claims audit's patterns, so
  nothing fails if the README wording drifts. They are registered by hand here only.
