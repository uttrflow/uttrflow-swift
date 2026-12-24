<p align="center">
  <a href="https://uttrflow.com">
    <img src="Docs/media/readme-banner.png" width="880"
         alt="Uttrflow: hold Control and Option, talk, let go, and the words land at your cursor in any app.">
  </a>
</p>

<h1 align="center">Uttrflow: dictation, a smart clipboard and AI suggestions, in one native macOS app</h1>

<p align="center">Open source. Your voice never leaves your Mac.</p>

<p align="center"><code>brew install --cask uttrflow/tap/uttrflow</code></p>

<p align="center">
  Or <a href="https://github.com/uttrflow/releases/releases/latest/download/Uttrflow.dmg">download the DMG</a>
  (Apple Silicon, macOS 26 or later; <a href="#install">first-launch steps</a>).
  If it's useful, a ⭐ star helps others find it.
</p>

<p align="center">
  <a href="https://uttrflow.com">uttrflow.com</a> ·
  <a href="#install">Install</a> ·
  <a href="#find-your-way-around">Find your way around</a> ·
  <a href="#build-it-with-us">Contribute</a>
</p>

<p align="center">

[![CI status](https://github.com/uttrflow/uttrflow-swift/actions/workflows/ci.yml/badge.svg)](https://github.com/uttrflow/uttrflow-swift/actions/workflows/ci.yml)
[![CodeQL scan status](https://github.com/uttrflow/uttrflow-swift/actions/workflows/codeql.yml/badge.svg)](https://github.com/uttrflow/uttrflow-swift/actions/workflows/codeql.yml)
[![OpenSSF Scorecard score](https://api.scorecard.dev/projects/github.com/uttrflow/uttrflow-swift/badge)](https://scorecard.dev/viewer/?uri=github.com/uttrflow/uttrflow-swift)
[![Licence: MIT](https://img.shields.io/badge/licence-MIT-blue.svg)](LICENSE)
[![Download the latest Uttrflow DMG](https://img.shields.io/badge/download-latest-0b7f76.svg)](https://github.com/uttrflow/releases/releases/latest/download/Uttrflow.dmg)
[![Uttrflow website](https://img.shields.io/badge/website-uttrflow.com-0b7f76.svg)](https://uttrflow.com)

</p>


## Dictation: talk like you'd explain it, and it lands like you wrote it

<p align="center">
  <img src="Docs/media/readme-dictation.png" width="820"
       alt="A chat composer in a backend channel holding a dictated message. Beside it, a card shows the raw speech with um and uh struck out, and the cleaned sentence that landed.">
</p>

**Hold ⌃ ⌥** (Control and Option) in any app and talk. Let go, and the words land at your cursor.

- Recognition runs on your Mac.
- Clean-up removes fillers, adds punctuation and applies your dictionary, matched by sound.
- Works offline once you have signed in.

**In the code:** `UttrflowAudio` → `UttrflowSpeech` → `UttrflowAI` → `UttrflowPipeline` →
`UttrflowInput`, with the dock in `Sources/Uttrflow/Dock`. Read
[`Docs/pipeline.md`](Docs/pipeline.md) and [`Docs/cleanup.md`](Docs/cleanup.md).

## Smart clipboard (Beta): everything you copied, one shortcut away

<p align="center">
  <img src="Docs/media/readme-clipboard.png" width="720"
       alt="The clipboard panel open over a terminal, searching for pg. Kind filters sit above clips for SQL, a link, a masked secret with the alias pg-prod, a shell command, a colour and a file path.">
</p>

**⇧⌘V** opens it · **↑↓** choose · **⌘1** All · **⌘2–⌘9** choose a collection · **⏎** paste · **⌘⏎** paste as plain text · **⌘Z** undo a delete · **esc** close

- It knows code (with a language chip), links, colours, images and paths.
- It re-indents or formats code, and shows you the diff first.
- Secrets are masked. Clips can be pinned, aliased and filed into folders.

**In the code:** `UttrflowClipboard` and `Sources/Uttrflow/Panel`. Read
[`Docs/panel.md`](Docs/panel.md) and [`Docs/clipboard-secrets.md`](Docs/clipboard-secrets.md).

## AI suggestions (Beta): Any tool, get suggestions as you type

<p align="center">
  <img src="Docs/media/readme-suggestions.png" width="820"
       alt="An SSH session in a terminal after a failed service check. Grey ghost text finishes a journalctl command, with a right-arrow key hint to accept it.">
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
On first launch macOS asks for Microphone and Accessibility access; dictation needs both.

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

## Privacy

Dictation runs on your Mac and your voice is never sent anywhere. The audio of each dictation
stays on this Mac for at most a day, only so a lost dictation can be retried, then is deleted.
The one-time speech model download (about 646 MB) and signing in need a network once; after
that dictating, the clipboard and history work with Wi-Fi off.

- **Password managers' concealed mark is honoured.** Concealed text is treated as a secret, and
  a secret nobody kept is not written to clipboard history or saved clips.
- **Clipboard capture can be excluded per app or paused for an hour.** Saved clips are sealed
  with a device-only key and owner-only file permissions; there is no clipboard sync. See
  [`Docs/clipboard-secrets.md`](Docs/clipboard-secrets.md).
- **AI suggestions** read the text around the field you type in and hand it to a model on this
  Mac. What it learns from your typing is sealed, kept per app, and you can forget it.
- **Usage statistics and crash reports are off by default.** Statistics are counts and timings,
  linked to your account. Crash reports are the exception, stack and versions. Neither carries
  anything you dictated or copied.

Every claim, with the code and test behind it: [`Docs/privacy.md`](Docs/privacy.md).
Open source under the MIT licence, free, with no subscriptions or paid plans.

## Find your way around

| I want to work on… | Start in | Read first |
|---|---|---|
| Dictation accuracy or speed | `Sources/UttrflowSpeech`, `Sources/UttrflowAI` | [`Docs/cleanup.md`](Docs/cleanup.md), [`Docs/measuring-accuracy.md`](Docs/measuring-accuracy.md) |
| The dock button | `Sources/Uttrflow/Dock` | [`Docs/app-dock.md`](Docs/app-dock.md) |
| The clipboard panel | `Sources/UttrflowClipboard`, `Sources/Uttrflow/Panel` | [`Docs/panel.md`](Docs/panel.md) |
| AI suggestions | `Sources/UttrflowPredict`, `Sources/Uttrflow/Suggestion` | [`Docs/predict.md`](Docs/predict.md), [`Docs/predict-accept.md`](Docs/predict-accept.md) |
| Typing into other apps | `Sources/UttrflowInput` | [`Docs/insertion.md`](Docs/insertion.md) |

## Build it with us

Every merged pull request puts you on the wall below. You need no account, API key or server
of ours, so a clone builds and runs complete.

```bash
git clone https://github.com/uttrflow/uttrflow-swift.git
cd uttrflow-swift
make bootstrap   # checks your Mac, installs git hooks, builds once
make verify      # lint, audits, build, tests
make app         # build and sign dist/Uttrflow.app
```

- Pick up a [good first issue](https://github.com/uttrflow/uttrflow-swift/issues?q=is%3Aissue+is%3Aopen+label%3A%22good+first+issue%22):
  small, self-contained, and checked to be real before it is filed.
- Ask a question or share an idea in [Discussions](https://github.com/uttrflow/uttrflow-swift/discussions).
- Read [`CONTRIBUTING.md`](CONTRIBUTING.md) for how a change gets in, and
  [`Docs/architecture.md`](Docs/architecture.md) for how the code is arranged.
- [`RELEASING.md`](RELEASING.md), [`SECURITY.md`](SECURITY.md) and [`CHANGELOG.md`](CHANGELOG.md) say how a release is cut, how to report a vulnerability and what changed.

<!-- contributors:start -->
## Contributors

14 people have shipped changes to Uttrflow. Thank you.

<p><a href="https://github.com/GITTANNAGARI"><img src="https://avatars.githubusercontent.com/u/283735374?s=64" width="32" height="32" alt="GITTANNAGARI"></a> <a href="https://github.com/SyedFrazAli"><img src="https://avatars.githubusercontent.com/u/120725788?s=64" width="32" height="32" alt="SyedFrazAli"></a> <a href="https://github.com/pawanshrivas7"><img src="https://avatars.githubusercontent.com/u/267099274?s=64" width="32" height="32" alt="pawanshrivas7"></a> <a href="https://github.com/sapeya-dev"><img src="https://avatars.githubusercontent.com/u/371130022?s=64" width="32" height="32" alt="sapeya-dev"></a> <a href="https://github.com/MuhammadArsalanSiddique"><img src="https://avatars.githubusercontent.com/u/354846928?s=64" width="32" height="32" alt="MuhammadArsalanSiddique"></a> <a href="https://github.com/Aaqibhafeezkhan"><img src="https://avatars.githubusercontent.com/u/292322256?s=64" width="32" height="32" alt="Aaqibhafeezkhan"></a> <a href="https://github.com/sapeyasapeya-create"><img src="https://avatars.githubusercontent.com/u/369740036?s=64" width="32" height="32" alt="sapeyasapeya-create"></a> <a href="https://github.com/5UM-4N"><img src="https://avatars.githubusercontent.com/u/296487808?s=64" width="32" height="32" alt="5UM-4N"></a> <a href="https://github.com/NginxL"><img src="https://avatars.githubusercontent.com/u/8777777?s=64" width="32" height="32" alt="NginxL"></a> <a href="https://github.com/flaviomartil"><img src="https://avatars.githubusercontent.com/u/60192455?s=64" width="32" height="32" alt="flaviomartil"></a> <a href="https://github.com/timerloggedout-spec"><img src="https://avatars.githubusercontent.com/u/233432881?s=64" width="32" height="32" alt="timerloggedout-spec"></a> <a href="https://github.com/tnalbant"><img src="https://avatars.githubusercontent.com/u/182372382?s=64" width="32" height="32" alt="tnalbant"></a> <a href="https://github.com/minutechreview"><img src="https://avatars.githubusercontent.com/u/141821420?s=64" width="32" height="32" alt="minutechreview"></a> <a href="https://github.com/efegokdemir"><img src="https://avatars.githubusercontent.com/u/72094408?s=64" width="32" height="32" alt="efegokdemir"></a></p>

<details><summary>All 14 names</summary>

[GITTANNAGARI](https://github.com/GITTANNAGARI), [SyedFrazAli](https://github.com/SyedFrazAli), [pawanshrivas7](https://github.com/pawanshrivas7), [sapeya-dev](https://github.com/sapeya-dev), [MuhammadArsalanSiddique](https://github.com/MuhammadArsalanSiddique), [Aaqibhafeezkhan](https://github.com/Aaqibhafeezkhan), [sapeyasapeya-create](https://github.com/sapeyasapeya-create), [5UM-4N](https://github.com/5UM-4N), [NginxL](https://github.com/NginxL), [flaviomartil](https://github.com/flaviomartil), [timerloggedout-spec](https://github.com/timerloggedout-spec), [tnalbant](https://github.com/tnalbant), [minutechreview](https://github.com/minutechreview), [efegokdemir](https://github.com/efegokdemir)

</details>

Want to be here? See [CONTRIBUTING.md](CONTRIBUTING.md); good first issues are labelled.
<!-- contributors:end -->

## Licence

MIT — see [`LICENSE`](LICENSE). The code is yours to fork, modify and ship, commercially
included.

The name and the mark are not covered by it, and MIT has no trademark clause of its own,
so [`TRADEMARK.md`](TRADEMARK.md) says the one thing this asks of a fork: give it your own
name and your own icon. Somebody who cannot tell a fork from the original cannot make an
informed decision about what is reading their microphone.

Sign-in provider marks belong to their owners and are not in this repository at all; see
`Scripts/fetch-provider-marks.sh`.
