# What stays on your Mac

A plain list of what Uttrflow keeps, what it sends, and the check behind each statement. If a
line here is wrong, that is a bug; report it as [SECURITY.md](../SECURITY.md) describes.

## Stays on this Mac

| Statement | Evidence |
|---|---|
| Dictation (hold key, capture, transcribe, tidy, insert) makes no network call once the speech model is on disk. | `make offline-audit` ([offline.md](offline.md)) |
| The words you dictate are never sent anywhere. | [offline.md](offline.md); `OfflineGuaranteeTests` in `Tests/UttrflowAITests/` |
| Recognition and tidying run on-device. No hosted clean-up engine exists. | [offline.md](offline.md#every-network-call-site) |
| Audio is written encrypted to this Mac, kept for at most a day so a lost dictation can be retried, then deleted. Audio from a password field is deleted at once. | [recordings.md](recordings.md); test `audioStaysOnThisMacAndGoes` |
| History, clipboard, dictionary and snippets are stored on this Mac and never sent. | [history-store-file.md](history-store-file.md), [clipboard-store.md](clipboard-store.md), [app-dictionary-store.md](app-dictionary-store.md) |
| What AI suggestions read stays on this Mac. | [predict.md](predict.md), [predict-context.md](predict-context.md) |
| A copied credential is masked in the clipboard panel, and a credential-shaped dictation is not added to History. | [clipboard-secrets.md](clipboard-secrets.md) |

## Leaves this Mac, and only when you act or opt in

| What | When | Evidence |
|---|---|---|
| The speech model download | Once, at install | [offline.md](offline.md#the-speech-model-download) |
| Sign-in and account data | When you sign in | [account-server-data.md](account-server-data.md) |
| Update checks | Automatically unless turned off in General; **Check Now** on request | [app-updates.md](app-updates.md) |
| Usage statistics: counts and timings, never text | Off by default; only if you turn on Share usage statistics | [account-telemetry.md](account-telemetry.md) |
| Crash and hang reports, scrubbed | Off by default; only if you turn on Send crash reports. Source builds have no reporter. | [crash-reporting.md](crash-reporting.md) |

## What this does not prove

The audit shows structure and the paths that were run. [offline.md](offline.md#what-this-does-not-prove)
lists what it cannot show. The account service is a separate codebase and is not covered here.
