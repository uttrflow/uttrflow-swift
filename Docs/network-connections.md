# Every connection the app can make

Uttrflow makes a network connection for five reasons and no others. Dictation is not one of
them: hold the key, speak, see the words runs with the network off once the speech model is on
disk ([offline.md](offline.md) has the evidence and its limits).

The five reasons are the closed set `NetworkPurpose` in
`Sources/UttrflowCore/Support/NetworkActivity.swift`. Each request is counted under one of them,
and the counts (numbers and dates, never URLs or content) stay on the Mac.

| Connection | Purpose | Host | When | Off switch |
|---|---|---|---|---|
| Sign-in and account | `account` | the account API in `UttrflowBackendURL` (`Resources/Uttrflow-Info.plist`) | signing in, refreshing a session, reading the profile | do not sign in |
| Model download | `modelDownload` | the model hub, `huggingface.co` | installing the speech model and its tokenizer, and fetching the suggestion model when it is not yet cached | none needed once installed; nothing is fetched when the files exist |
| Update check | `updateCheck` | the appcast at `SUFeedURL` (same plist), then the signed archive | every 6 hours while automatic checks are on, and on **Check Now** | Settings → General |
| Crash report | `crashReport` | Sentry, only in release builds that carry a DSN | a crash or hang, only while the switch is on | off by default; Settings → Privacy |
| Usage statistics | `usageStatistics` | the account API | counts and timings, only while the switch is on | off by default; Settings → Privacy |

Details: [account-session.md](account-session.md), [app-updates.md](app-updates.md),
[crash-reporting.md](crash-reporting.md), [account-telemetry.md](account-telemetry.md).

## Where the code is

`make offline-audit` (`Scripts/offline_audit.sh`) fails the build if network capability appears
anywhere else. Its first check lists every module under `Sources/` and allows a network call
site only in `UttrflowAccount` and these files:

| File | Connection |
|---|---|
| `Sources/UttrflowAccount/` (whole module) | account, usage statistics |
| `Sources/Uttrflow/Onboarding/OnboardingAccountLayer.swift`, `OnboardingWindowController.swift`, `NetworkReachability+System.swift` | first-run sign-in and the banner that says why it failed |
| `Sources/UttrflowSpeech/TokenizerDownload.swift` | speech model download |
| `Sources/UttrflowLocalModel/AnonymousHub.swift` | suggestion model download; sends no token and ignores `HF_ENDPOINT` |
| `Sources/Uttrflow/Updates/UpdateController.swift` | update check (Sparkle) |
| `Sources/UttrflowDiagnostics/CrashReporter.swift` | crash report (Sentry) |
| `Sources/uttrflow-dev/SignIn.swift`, `Sources/uttrflow-eval/CorpusConnection.swift`, `Sources/UttrflowEval/EvaluationCorpus.swift` | developer tools and the corpus; none ships in the app |

Run against the current tree, the audit reports:

```
✓ no network call site in 27 modules outside UttrflowAccount and 10 named files
✓ loading a speech model still refuses to download one
✓ the suggestion model's cache is checked before the hub is asked
✓ the only network-capable dependencies are Hub ArgmaxCore HuggingFace EventSource Cmlx
✓ no Uttrflow object outside the allowed files can reach the network
✓ every network transport has its request counter, and every purpose is recorded
```

The sign-in callback listens on the loopback interface only
(`Sources/UttrflowAccount/LoopbackListener+System.swift`); it accepts no connection from another
machine.

## None of them is on the dictation path

- Speech, clean-up and text insertion live in modules the audit's first check allows no network
  call site in.
- Loading a speech model never downloads one, and its tokenizer folder is pinned so loading
  cannot fall back to the hub.
- No clean-up engine is hosted: `Tests/UttrflowAITests/OfflineGuaranteeTests.swift` asserts every
  selectable engine runs without the network.
- The Sentry SDK is linked by `UttrflowDiagnostics` alone, and only the app target depends on it.
- The binary audit checks the linked app, so a dependency that opens a connection on load shows
  up there even when no source names it.

What the audit cannot prove (code that runs but was never exercised, and what a third-party
dependency does at run time) is listed in [offline.md](offline.md).

## Changing this list

A new connection needs a new `NetworkPurpose`, a request counter, an entry in the audit's allowed
files and a row above, in the same pull request. `make offline-audit` fails until all four agree.
