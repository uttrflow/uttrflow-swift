# What Uttrflow never sends

This page lists, in plain words, what leaves your Mac and what does not. Every line names the
check that holds it, so a claim here is a claim a command or a test can fail. The method and
the limits of each check are in [offline.md](offline.md).

Run the main check yourself:

```bash
make offline-audit    # reads every source file and the linked app binary
```

## Never sent

| Never leaves your Mac | Held by |
|---|---|
| Your voice and the audio of any dictation | `make offline-audit`, check 1: no module under `Sources/` can reach the network except the few files it names, and none of them is on the dictation path. Check 7 repeats the test on the linked binary. |
| What you dictate, before or after tidying | The same checks. Tidying runs on the Mac: `assembledEnginesAreAllLocal` and `shippingRouteIsLocal` in `Tests/UttrflowAITests/OfflineGuaranteeTests.swift` fail if any engine needs the network. |
| Your clipboard, History, Dictionary and Snippets | `make offline-audit`, check 1: those modules have no network call, and a new module is covered by default. |
| Which app you dictate into, or what is on your screen | `make offline-audit`, check 1: the context code has no network call. |
| Anything from the dictation path, ever | `make offline-audit`, checks 3 to 5: loading a speech model passes `download: false`, the tokenizer folder is pinned, and the suggestion model reads its local cache before it would ask a server. |

## What can use the network, and when

None of these is dictation. Each is listed in [offline.md](offline.md), and each is counted
in Settings → Privacy, which shows "Dictation: 0 requests" (check 8 keeps the two in step).

| What | When | What it sends | Held by |
|---|---|---|---|
| Speech model download | Once, at setup, and again only if you repair a broken install | A request for the model files from a fixed address, checked against recorded size and SHA-256. Nothing from your Mac is uploaded. | `make offline-audit` check 3; [speech-model-install.md](speech-model-install.md) |
| Suggestion model download | The first time you turn on AI suggestions | A request for the model files. A model already whole on disk is never fetched again. | `make offline-audit` check 5 |
| Sign-in and your account | When you sign in or refresh your session | Your account details, to the account service | `make offline-audit` check 1: only `UttrflowAccount` and onboarding may name the network |
| Update check | Every six hours if "Check for updates automatically" is on, or when you press Check Now | A request for the update feed. It reveals your IP address to the server. | `make offline-audit` check 6; [app-updates.md](app-updates.md) |
| Usage statistics | Only if you turn on "Share usage statistics"; off by default | Counts and timings, never text: a report has no text field. When you are signed in, the report is linked to your account, as Settings says | `TelemetryPrivacyTests` in `Tests/UttrflowAccountTests/`; [account-telemetry.md](account-telemetry.md) |
| Crash reports | Only if you turn on "Send crash reports"; off by default | A scrubbed crash or hang report, never a transcript | `startsOnlyWhenOn` in `Tests/UttrflowDiagnosticsTests/CrashReporterTests.swift`; `make offline-audit` check 6b; [crash-reporting.md](crash-reporting.md) |

## What a passing check does not show

The microphone and text-insertion steps cannot be driven headlessly, so they are argued
network-free from the source audit alone. Apple's own frameworks are taken at their word, and
the audit cannot tell a local file read from a remote one made through Foundation's `Data(contentsOf:)`.
[offline.md](offline.md) lists each limit with the reason.

If you find a path that sends something this page says is never sent, report it privately as
[SECURITY.md](../SECURITY.md) describes.
