<p align="center">
  <a href="https://uttrflow.com">
    <img src="Docs/media/readme-banner.png" width="880"
         alt="Uttrflow. A glowing U-shaped line carries the words: hold ⌃⌥ (Control and Option) and talk, let go, and the words land at your cursor, in any app.">
  </a>
</p>

<p align="center"><b>Dictation, a smart clipboard and AI suggestions, in one native macOS app.</b></p>

<p align="center">Open source. Your voice never leaves your Mac.</p>

<p align="center">
  <a href="https://uttrflow.com">uttrflow.com</a> ·
  <a href="#install">Install</a> ·
  <a href="#dictation">Dictation</a> ·
  <a href="#clipboard">Clipboard</a> ·
  <a href="#ai-suggestions">AI Suggestions</a> ·
  <a href="#-build-it-with-us">Contribute</a>
</p>

<p align="center">

[![CI](https://github.com/uttrflow/uttrflow-swift/actions/workflows/ci.yml/badge.svg)](https://github.com/uttrflow/uttrflow-swift/actions/workflows/ci.yml)
[![CodeQL](https://github.com/uttrflow/uttrflow-swift/actions/workflows/codeql.yml/badge.svg)](https://github.com/uttrflow/uttrflow-swift/actions/workflows/codeql.yml)
[![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/uttrflow/uttrflow-swift/badge)](https://scorecard.dev/viewer/?uri=github.com/uttrflow/uttrflow-swift)
[![Licence: MIT](https://img.shields.io/badge/licence-MIT-blue.svg)](LICENSE)
[![Download](https://img.shields.io/badge/download-latest-brightgreen.svg)](https://github.com/uttrflow/releases/releases/latest/download/Uttrflow.dmg)
[![Website](https://img.shields.io/badge/website-uttrflow.com-0b7f76.svg)](https://uttrflow.com)
[![Stars](https://img.shields.io/github/stars/uttrflow/uttrflow-swift?style=social)](https://github.com/uttrflow/uttrflow-swift/stargazers)

</p>

## 🎙️ Dictation: talk like you'd explain it, and it lands like you wrote it

<p align="center">
  <img src="Docs/media/readme-dictation.png" width="820"
       alt="A chat composer holding a dictated message, beside a card showing what was said, with um and uh struck out, and the cleaned sentence that landed.">
</p>

**Hold ⌃ ⌥** (Control and Option) in any app and talk. Let go, and the words land at your cursor.

- Recognition runs on your Mac.
- Clean-up removes fillers, adds punctuation and applies your dictionary, matched by sound.
- Works offline once you have signed in.

**In the code:** `UttrflowAudio` → `UttrflowSpeech` → `UttrflowAI` → `UttrflowPipeline` →
`UttrflowInput`, with the dock in `Sources/Uttrflow/Dock`. Read
[`Docs/pipeline.md`](Docs/pipeline.md) and [`Docs/cleanup.md`](Docs/cleanup.md).

## 📋 Smart clipboard (Beta): everything you copied, one shortcut away

<p align="center">
  <img src="Docs/media/readme-clipboard.png" width="720"
       alt="The clipboard panel open over a terminal: a search for pg, kind filters, and clips for SQL, a link, a masked secret with an alias, a shell command, a colour and a file path.">
</p>

**⇧⌘V** opens it · **↑↓** choose · **⌘1** All · **⌘2–⌘9** choose a collection · **⏎** paste · **⌘⏎** paste as plain text · **⌘Z** undo a delete · **esc** close

- It knows code (with a language chip), links, colours, images and paths.
- It re-indents or formats code, and shows you the diff first.
- Secrets are masked. Clips can be pinned, aliased and filed into folders.

**In the code:** `UttrflowClipboard` and `Sources/Uttrflow/Panel`. Read
[`Docs/panel.md`](Docs/panel.md) and [`Docs/clipboard-secrets.md`](Docs/clipboard-secrets.md).

## ⇥ AI suggestions (Beta): Any tool, get suggestions as you type

<p align="center">
  <img src="Docs/media/readme-suggestions.png" width="820"
       alt="An SSH session in a terminal with grey ghost text finishing a journalctl command, and a right-arrow key to accept it.">
</p>

Built for the places with no autocomplete, like a shell on a server or a SQL editor. Grey
ghost text finishes the line you're on.

- **Tab** accepts. In a terminal it is **→**, because Tab is the shell's own completion, and
  in an editor **⌥Tab**. Keep typing to ignore it; **esc** hides it.
- Candidates come from your history in that field, then from what is on the Mac, then from
  a local model.
- It reads the text in and around the field you are typing in, and remembers the lines you
  send, in SQLite. None of it leaves this Mac. It is off until you switch it on, and you
  choose the apps.

**In the code:** `UttrflowPredict`, `UttrflowPredictStore`, `UttrflowPredictCapture` and
`Sources/Uttrflow/Suggestion`. Read [`Docs/predict.md`](Docs/predict.md).

## Install

Apple Silicon Mac, macOS 26 or later.

```bash
brew install --cask uttrflow/tap/uttrflow
```

Or download [`Uttrflow.dmg`](https://github.com/uttrflow/releases/releases/latest/download/Uttrflow.dmg)
and drag it to Applications. Either way the app updates itself from then on.
[uttrflow.com/download](https://uttrflow.com/download) names the current version and its size.

<details>
<summary><b>macOS says Uttrflow "is damaged and can't be opened"</b></summary>

The build is not yet notarised by Apple, so the first launch is refused with *"Uttrflow is
damaged and can't be opened"*. It is not damaged; macOS says that about any download it has
not seen a signature for. Clear the quarantine flag once and it opens:

```bash
xattr -dr com.apple.quarantine /Applications/Uttrflow.app
```

Homebrew quarantines what it downloads too, so the command is needed after either install.

</details>

## Dictation

<p align="center">
  <img src="Docs/media/readme-dictation.png" width="820"
       alt="Uttrflow dictation in action">
</p>

- **Hold ⌃⌥** and talk. Let go, and the words land at the cursor in the app you were
  already in. The floating button at the screen edge shows the microphone level while you
  hold it, and the shortcut can be changed in Settings.
- **Dictionary.** A name the recogniser keeps getting wrong is fixed once; matching is by
  sound, so spellings you have not seen yet are caught too.
- **Works offline.** Signing in needs a network exactly once. After that every launch, every
  dictation and every paste works with Wi-Fi off.

## Clipboard

<p align="center">
  <img src="Docs/media/readme-clipboard.png" width="720"
       alt="Uttrflow clipboard panel">
</p>

- **⇧⌘V** opens the clipboard over whatever you are typing in. Type to filter, or type an
  alias you gave a clip. ↑↓ to choose, **⌘1** for All, **⌘2–⌘9** to choose a collection, ⏎ to
  paste where the caret already was, **⌘⏎** to paste as plain text however it was copied,
  **⌘Z** to undo a delete, Esc to close. The window underneath never loses focus.
- **Password managers' concealed mark is honoured.** Concealed text is treated as a secret
  and is not written to clipboard history or saved clips.
- **Clipboard capture can be excluded per app or paused for an hour.** Settings keeps a
  private list of excluded apps and offers a one-hour pause. Exclusions use the declared
  clipboard writer when available, with the frontmost app as a fallback.

## AI suggestions (Tab-to-complete)

<p align="center">
  <img src="Docs/media/readme-suggestions.png" width="820"
       alt="Uttrflow AI suggestions in a terminal">
</p>

- **Tab** accepts. In a terminal it is **→**, because Tab is the shell's own completion, and
  in an editor **⌥Tab**. Keep typing to ignore it; **esc** hides it.
- Candidates come from your history in that field, then from what is on the Mac, then from
  a local model.
- **Tab-to-complete reads the text in and around the field you are typing in**, such as the
  thread above a reply box, and hands it to a model that runs on this Mac. None of it is
  uploaded.
- **Tab-to-complete learns from what you type, and that corpus is the most sensitive thing
  the app keeps.** It is `predict.v1.sqlite` in the same Application Support folder, sealed
  with the device's local Keychain key and protected by owner-only file permissions; it is
  never uploaded. Nothing is written
  until you have been asked: the first time you finish a value in an application Uttrflow
  asks once whether it may learn there, keeps the answer in `predict-consent.v1.json`, and
  records nothing in the meantime — so the choice is per application, and an application you
  said no to stays refused silently.

## Privacy

Dictation happens entirely on your Mac. **Audio is kept on this Mac for a day, and only so a
failed dictation can be retried**: every recording is written beside the buffer the
recogniser reads and deleted the moment the words land. If the words are lost — the
recogniser fails, or the app dies mid-dictation — the recording stays for a day and sits at
the top of the Dictation page with a Retry. The recording is encrypted in authenticated
chunks with a device-only Keychain key; nothing about it leaves the Mac. See
[`Docs/recordings.md`](Docs/recordings.md). The text is kept locally so you can copy or
re-insert it, and deleted after its retention window. Your dictionary, your history and
your settings are files on this Mac; signing out does not remove them, and only Reset does.

When you are signed in and Clipboard is enabled, Uttrflow records copies it can keep in
`~/Library/Application Support/Uttrflow` — encrypted JSON indexes and encrypted copied
picture files beside them. Files use a device-only key held in Keychain; the clipboard
panel decrypts its in-memory copy as needed. Clips age out after the retention window
(seven days by default, five hundred clips) unless you pin them. None of it leaves this
Mac: there is no clipboard sync.

- **Password managers' concealed mark is honoured.** Concealed text is treated as a secret
  and is not written to clipboard history or saved clips.
- **Clipboard capture can be excluded per app or paused for an hour.** Settings keeps a
  private list of excluded apps and offers a one-hour pause. Exclusions use the declared
  clipboard writer when available, with the frontmost app as a fallback.

Clips that look like secrets are masked in the panel until you ask to see them, at a
fixed width that does not reveal how long the token is, and they get no tooltip. Secret
text can appear in the running panel, but is not written to clipboard history or saved
clips.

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
"Share usage statistics" turns it on, and turning it off drops anything not yet sent. [`Docs/account-telemetry.md`](Docs/account-telemetry.md) has the detail.

**Crash reports are off unless you turn them on.** Settings → Privacy → *Send crash
reports* is the one exception to the paragraph above, and it starts off. When it is on, a
crash or a freeze is reported to Sentry, the error tracker the project uses: the app and
macOS versions, the Mac model and architecture, the exception, and the stack as binary
names and addresses. No user or host name, no file paths (each is cut to its file name), no
breadcrumbs, and nothing you dictated or copied. Builds made from source carry no reporting
key and never send anything. [`Docs/crash-reporting.md`](Docs/crash-reporting.md) has the details.

The app is not hermetic and does not claim to be: it downloads a speech model on first run,
roughly 646 MB, and signs you in once. After that it dictates with no network at all. No
clean-up engine is hosted, and the evaluation corpus is not a library product so it cannot
be imported into the app.

## Contributing

- [`CONTRIBUTING.md`](CONTRIBUTING.md) — how a change gets in, and what review looks for
- [`RELEASING.md`](RELEASING.md) — how a release is cut, and why there is no staging branch
- [`SECURITY.md`](SECURITY.md) — reporting a vulnerability, and what runs automatically
- [`CHANGELOG.md`](CHANGELOG.md) — what changed, per version
- [uttrflow.com](https://uttrflow.com) — the site, and what the app is for

## Licence

MIT — see [`LICENSE`](LICENSE). The code is yours to fork, modify and ship, commercially
included.

The name and the mark are not covered by it, and MIT has no trademark clause of its own,
so [`TRADEMARK.md`](TRADEMARK.md) says the one thing this asks of a fork: give it your own
name and your own icon. Somebody who cannot tell a fork from the original cannot make an
informed decision about what is reading their microphone.

Sign-in provider marks belong to their owners and are not in this repository at all; see
`Scripts/fetch-provider-marks.sh`.

## Star Us ⭐

If Uttrflow helps you communicate faster or write better code, please give us a star!
Every star helps us build better features and serve the community.

<a href="https://github.com/uttrflow/uttrflow-swift/stargazers">
  <img src="https://img.shields.io/github/stars/uttrflow/uttrflow-swift?style=social" alt="Star us on GitHub">
</a>
