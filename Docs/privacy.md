# Privacy: what stays on the Mac, and the few things that do not

The short version is in the [README](../README.md). This page is the full account, one claim
per paragraph, each with the page that holds the evidence.

## The short answer

Uttrflow is open source under the MIT licence, free, with no subscriptions or paid plans. Dictation runs on your Mac: your voice is never sent anywhere,
and the audio of each dictation stays on this Mac for at most a day, only so a lost dictation can be retried, then is deleted. The one-time speech model download (about 646 MB) and signing in need a network once; after that dictating, the clipboard and history work with Wi-Fi off.

Usage statistics are off by default. When you turn them on they are linked to your account and carry only counts and timings, never anything you dictated or copied. Details: [`account-telemetry.md`](account-telemetry.md).

## What is kept, and for how long

Dictation happens entirely on your Mac. **Audio is kept on this Mac for a day, and only so a
dictation can be retried**: every recording is written beside the buffer the recogniser
reads. If the words are lost — the recogniser fails, or the app dies mid-dictation — the
recording is listed on the History page, at the time it was made, with a Retry. If they land, it stays so a word
fixed from History can be retried. Either way it is deleted after a day, and a password
field's audio at once. The recording is encrypted in authenticated
chunks with a device-only Keychain key; nothing about it leaves the Mac. See
[`recordings.md`](recordings.md). The text is kept locally so you can copy or
re-insert it, until you delete it, or for 7 days if **Delete dictations after 7 days** is on in Settings.
That switch deletes the text everywhere Uttrflow stored it, except in clips you pinned, named or
filed; words it learned stay. Your dictionary, your history and
your settings are files on this Mac; signing out does not remove them, and only Reset does.

When you are signed in and Clipboard is enabled, Uttrflow records copies it can keep in
`~/Library/Application Support/Uttrflow` — encrypted JSON indexes and encrypted copied
picture files beside them. Files use a device-only key held in Keychain; the clipboard
panel decrypts its in-memory copy as needed. Clips age out after the retention window
(seven days by default, five hundred clips) unless you pin them. None of it leaves this
Mac: there is no clipboard sync.

- **Password managers' concealed mark is honoured.** Concealed text is treated as a secret
  and follows the storage rule below. A clip you pinned, named, tagged or filed keeps
  whether it is a secret when the same text is copied again, whichever way the new copy is
  judged. See
  [`clipboard-secrets.md`](clipboard-secrets.md) for what the marker and secret
  handling cover.
- **Clipboard capture can be excluded per app or paused for an hour.** Settings keeps a
  private list of excluded apps and offers a one-hour pause. Exclusions use the declared
  clipboard writer when available, with the frontmost app as a fallback. Remote clipboard
  copies are attributed to another device. No apps are excluded by default. These controls do
  not replace the concealed marker or secret detection. See
  [`clipboard-secrets.md`](clipboard-secrets.md).

Clips that look like secrets are masked in the panel until you ask to see them, at a
fixed width that does not reveal how long the token is, and they get no tooltip. A secret
nobody kept can appear in the running panel, but is
not written to clipboard history or saved clips, so it is gone at the next launch. One you
name, tag, file or pin is written to the saved-clips file, sealed with the device-only key,
and stays masked. See
[`clipboard-secrets.md`](clipboard-secrets.md).

**Tab-to-complete reads the text in and around the field you are typing in**, such as the
thread above a reply box, and hands it to a model that runs on this Mac. None of it is
uploaded.

**Tab-to-complete learns from what you type, and that corpus is the most sensitive thing
the app keeps.** It is `predict.v1.sqlite` in the same Application Support folder, sealed
with the device's local Keychain key and protected by owner-only file permissions; it is
never uploaded. Nothing is written
until you have been asked: the first time you finish a value in an application Uttrflow
asks once whether it may learn there, keeps the answer in `predict-consent.v1.json`, and
records nothing in the meantime — so the choice is per application, and an application you
said no to stays refused silently. A field that hides what is typed into it is refused
before anything else is considered, because a password field a completion has seen is a
password in a database; so are values shaped like a credential, values that would destroy
data if they were ever completed and run, and anything shorter than two characters
(`CaptureGate` in `Sources/UttrflowPredictCapture`). A field keeps at most 2,000 entries.
You can forget one line, everything one application taught, or all of it.

**There is an account, and nothing opens until you sign in.** Signing in needs a network
exactly once; every launch after that works without one, and an entitlement that has aged
out still lets you dictate rather than locking you out. Signing out, or a session the
server has ended, closes every window and stops dictation until you sign in again.

**Usage statistics are off by default. When enabled, they are sent linked to your account while signed in; they can only
carry numbers, and one switch turns them off.** Once an hour, and when the app quits, Uttrflow sends a report of counts and
timings: how many dictations started, were cancelled or failed, total recording and waiting
time, how many characters were inserted, latency percentiles, language mix, which stage
failed, and the app and macOS versions. It is not that we choose not to send your words: the
type that gets encoded has no field capable of holding text at any depth, and a test walks
it and fails on anything `String`-shaped. Audio, transcripts, dictionary contents, window
titles and application names have nowhere to go. Settings → Privacy →
"Share usage statistics" turns it on, and turning it off drops anything not yet sent.
[`account-telemetry.md`](account-telemetry.md) has the detail.

**Crash reports are off unless you turn them on.** Settings → Privacy → *Send crash
reports* is the one exception to the paragraph above, and it starts off. When it is on, a
crash or a freeze is reported to Sentry, the error tracker the project uses: the app and
macOS versions, the Mac model and architecture, the exception, and the stack as binary
names and addresses. No user or host name, no file paths (each is cut to its file name), no
breadcrumbs, and nothing you dictated or copied. Builds made from source carry no reporting
key and never send anything. [`crash-reporting.md`](crash-reporting.md) has the details.

The app is not hermetic and does not claim to be: it downloads a speech model on first run,
roughly 646 MB, and signs you in once. After that it dictates with no network at all. No
clean-up engine is hosted, and the evaluation corpus is not a library product so it cannot
be imported into the app.

## A clone runs without anything of ours

Worth saying early, because it is the question every reader of a client repository has:
**you do not need an API key or access to any server we run.**

Dictation is on-device. The clipboard, history, dictionary and snippets live in Application
Support and are never sent anywhere. The released app asks you to sign in before anything
else opens; a development build signs in against an in-process stand-in, so its sign-in
needs no network and no account of ours. An account carries the things that genuinely need
one: a dictionary between Macs. Uttrflow is free and open source: there are no
subscriptions, paid plans or billing.

So a clone builds, tests and runs, complete. See [`CONTRIBUTING.md`](../CONTRIBUTING.md).
