<h1 align="center">Uttrflow: dictation, clipboard and AI suggestions in one macOS app</h1>

<p align="center">Hold Control + Option in any app and talk. Your words land at your cursor.<br>
Open source. Your voice never leaves your Mac.</p>

<div align="center">

```bash
brew install --cask uttrflow/tap/uttrflow
```

</div>

<p align="center">
  Or <a href="https://github.com/uttrflow/releases/releases/latest/download/Uttrflow.dmg">download the DMG</a>
  (Apple Silicon, macOS 26 or later; <a href="#install">first-launch steps</a>).
</p>

<p align="center">
  If it's useful, a <a href="https://github.com/uttrflow/uttrflow-swift">⭐ star</a> helps others find it.
</p>

<p align="center">
  <a href="https://uttrflow.com">uttrflow.com</a> ·
  <a href="#install">Install</a> ·
  <a href="#find-your-way-around">Find your way around</a> ·
  <a href="#build-it-with-us">Contribute</a> ·
  <a href="CONTRIBUTING.md">Fork to first pull request</a>
</p>

<p align="center">
  <a href="https://uttrflow.com">
    <img src="Docs/media/readme-hero.gif" width="880"
         alt="Uttrflow: hold Control and Option, talk, let go, and the words land at your cursor in any app.">
  </a>
</p>

<p align="center">

[![CI status](https://github.com/uttrflow/uttrflow-swift/actions/workflows/ci.yml/badge.svg)](https://github.com/uttrflow/uttrflow-swift/actions/workflows/ci.yml) [![CodeQL scan status](https://github.com/uttrflow/uttrflow-swift/actions/workflows/codeql.yml/badge.svg)](https://github.com/uttrflow/uttrflow-swift/actions/workflows/codeql.yml) [![OpenSSF Scorecard score](https://api.scorecard.dev/projects/github.com/uttrflow/uttrflow-swift/badge)](https://scorecard.dev/viewer/?uri=github.com/uttrflow/uttrflow-swift) [![Licence: MIT](https://img.shields.io/badge/licence-MIT-blue.svg)](LICENSE) [![Download the latest Uttrflow DMG](https://img.shields.io/badge/download-latest-0b7f76.svg)](https://github.com/uttrflow/releases/releases/latest/download/Uttrflow.dmg) [![Uttrflow website](https://img.shields.io/badge/website-uttrflow.com-0b7f76.svg)](https://uttrflow.com)

</p>


## What is Uttrflow?

Uttrflow is a free, open-source macOS app (MIT licence) that combines voice dictation, a clipboard history and AI typing suggestions (the clipboard and suggestions are in beta). Hold Control and Option, talk, let go, and the words are typed at your cursor in any app.

Speech recognition runs on your Mac, so your voice is not uploaded. Dictation works offline after a one-time sign-in and speech model download (about 646 MB). Clean-up removes fillers such as "um", adds punctuation and applies your own dictionary.

It needs an Apple silicon Mac (M1 or later) running macOS 26 or later. Install with `brew install --cask uttrflow/tap/uttrflow` or download the DMG. The source is at github.com/uttrflow/uttrflow-swift.

It is for Mac users who write in many apps and want dictation that does not send audio to a server.

## Dictation: hold two keys, talk, and the text lands at your cursor

<p align="center">
  <img src="Docs/media/readme-dictation.png" width="820"
       alt="A chat composer in a backend channel holding a dictated message. Beside it, a card shows the raw speech with um and uh struck out, and the cleaned sentence that landed.">
</p>

<p align="center"><sub>Raw speech beside the cleaned sentence that lands in the chat box, with the um and uh removed.</sub></p>

**Hold ⌃ ⌥** (Control and Option) in any app and talk. Let go, and the words land at your cursor.

- Recognition runs on your Mac.
- Clean-up removes fillers, adds punctuation and applies your dictionary, matched by sound.
- Works offline after a one-time sign-in and a one-time speech model download (about 646 MB).

**In the code:** `UttrflowAudio` → `UttrflowSpeech` → `UttrflowAI` → `UttrflowPipeline` →
`UttrflowInput`, with the dock in `Sources/Uttrflow/Dock`. Read
[`Docs/pipeline.md`](Docs/pipeline.md) and [`Docs/cleanup.md`](Docs/cleanup.md).

## Smart clipboard (Beta): everything you copied, one shortcut away

<p align="center">
  <img src="Docs/media/readme-clipboard.png" width="720"
       alt="The clipboard panel open over a terminal, searching for pg. Filter chips read All, Text, Links, Code and Images. Below them are six clips: a SQL query, a postgres link, a masked secret with the alias pg-prod, a shell command, a colour and a file path. A strip of keycaps under the panel shows ⇧, ⌘, V, ↓, ⏎ and esc, followed by the word open.">
</p>

<p align="center"><sub>Search the clipboard from any app; secrets stay masked.</sub></p>

**⇧⌘V** opens it · **↑↓** choose · **⌘1** All · **⌘2–⌘9** choose a collection · **⏎** paste · **⌘⏎** paste as plain text · **⌘Z** undo a delete · **esc** close

- It tells code (with a language chip), links, colours, images and paths apart.
- It re-indents or formats code, and shows you the diff first.
- Secrets are masked. Clips can be pinned, aliased and filed into folders.

**In the code:** `UttrflowClipboard` and `Sources/Uttrflow/Panel`. Read
[`Docs/panel.md`](Docs/panel.md) and [`Docs/clipboard-secrets.md`](Docs/clipboard-secrets.md).

## AI suggestions (Beta): finish the line you are typing

<p align="center">
  <img src="Docs/media/readme-suggestions.png" width="820"
       alt="An SSH session in a terminal after a failed service check. Grey ghost text finishes a journalctl command, with a right-arrow key hint to accept it.">
</p>

<p align="center"><sub>Grey ghost text finishes the command; press the right arrow to accept it.</sub></p>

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

Then run this once, after either install, because Uttrflow is not yet notarised by Apple and macOS
refuses the first launch without it:

```bash
xattr -dr com.apple.quarantine /Applications/Uttrflow.app
```

Or download [`Uttrflow.dmg`](https://github.com/uttrflow/releases/releases/latest/download/Uttrflow.dmg)
and drag it to Applications. Either way the app updates itself from then on.
[uttrflow.com/download](https://uttrflow.com/download) names the current version and its size.
On first launch macOS asks for Microphone and Accessibility access; dictation needs both.

To check the DMG, run `shasum -a 256 Uttrflow.dmg` and compare the result with the SHA-256 digest
on the [release page](https://github.com/uttrflow/releases/releases/latest). Homebrew checks it for you.

**First launch**

1. Sign in. This is the one step that needs a network.
2. Let the one-time speech model download finish, roughly 646 MB.
3. Allow the microphone when the first dictation asks for it.
4. Allow Accessibility, which lets Uttrflow type into other apps.

After that, dictation works with no network.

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

## Is it safe?

Six things you can check yourself from a clone. Run each command from the repository root.

1. **Dictation makes no network connection.** Once the speech model is on disk, hold the
   key, talk, and the words land with no network use. `make offline-audit` checks the source,
   and the built app when there is one. Method and limits: [`Docs/offline.md`](Docs/offline.md).
2. **Network code lives in five places, none on the dictation path.** Sign-in and usage
   statistics, first-run sign-in, model downloads (two modules) and opt-in crash reports.
   ```bash
   grep -rlE "URLSession|NWConnection|CFNetwork" Sources | xargs -n1 dirname | sort -u
   ```
   The list also shows `uttrflow-dev` and `uttrflow-eval`, developer tools that ship in no
   release. The listing is a map; the proof is the audit in 1.
3. **Your clipboard, history, dictionary and snippets are never sent anywhere.** They are
   files in `~/Library/Application Support/Uttrflow`. None of the modules that hold them
   appears in the list from 2.
4. **Audio stays on this Mac, encrypted, and is deleted.** It is kept up to a day so a failed
   dictation can be retried, then deleted; audio from a password field is deleted at once.
   `swift test --filter SettingsPrivacyCopyTests` checks that the app's own wording says so.
   Detail: [`Docs/recordings.md`](Docs/recordings.md).
5. **Crash reports and usage statistics are off until you switch them on.** Usage statistics
   carry numbers, never what you dictate.
   ```bash
   grep -nE "sharesUsageStatistics: Bool = false|sendsCrashReports: Bool = false" Sources/UttrflowSettings/SettingsStore.swift
   ```
   Detail: [`Docs/crash-reporting.md`](Docs/crash-reporting.md),
   [`Docs/account-telemetry.md`](Docs/account-telemetry.md).
6. **Updates are signed, and the app asks for one entitlement: the microphone.**
   ```bash
   plutil -extract SUPublicEDKey raw Resources/Uttrflow-Info.plist   # the public update key
   plutil -p Resources/Uttrflow.entitlements                        # the only entitlement
   ```

What this does not claim: that sign-in works offline (it needs a network once), or that a
release build can never send a crash report (it can, if you opt in).

## Privacy

Dictation runs on your Mac and your voice is never sent anywhere. The audio of each dictation
stays on this Mac for at most a day, only so a lost dictation can be retried, then is deleted.
The one-time speech model download (about 646 MB) and signing in need a network once; after
the model download, dictating, the clipboard and history work with Wi-Fi off.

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

## FAQ

<details>
<summary><b>Why does macOS say "Uttrflow is damaged and can't be opened"?</b></summary>

The build is not yet notarised by Apple, so macOS quarantines it and refuses the first launch.
The app is not damaged. Run `xattr -dr com.apple.quarantine /Applications/Uttrflow.app`, then
open it. See [Install](#install).

</details>

<details>
<summary><b>Does my voice leave my Mac?</b></summary>

No. Dictation runs on your Mac and your voice is never sent anywhere. See
[`Docs/privacy.md`](Docs/privacy.md).

</details>

<details>
<summary><b>Which Macs and macOS versions does it run on?</b></summary>

Apple Silicon Macs on macOS 26 or later. See [Install](#install).

</details>

<details>
<summary><b>Does it work offline?</b></summary>

Yes, after setup. The one-time speech model download (about 646 MB) and signing in need a
network once. After that, dictating, the clipboard and history work with Wi-Fi off. See
[`Docs/offline.md`](Docs/offline.md).

</details>

<details>
<summary><b>Does it keep recordings of what I said?</b></summary>

The audio of each dictation stays on this Mac for at most a day, only so a lost dictation can
be retried, then is deleted. See [`Docs/privacy.md`](Docs/privacy.md).

</details>

<details>
<summary><b>What does it do with passwords I copy?</b></summary>

It honours a password manager's concealed mark. Concealed text is not written to clipboard
history or saved clips. You can also exclude an app from clipboard capture, or pause capture
for an hour. See [`Docs/clipboard-secrets.md`](Docs/clipboard-secrets.md).

</details>

<details>
<summary><b>What does it cost, and what permissions does it need?</b></summary>

It is free and MIT licensed, with no subscriptions or paid plans. On first launch macOS asks
for Microphone and Accessibility access; dictation needs both.

</details>

<details>
<summary><b>Which languages does it understand?</b></summary>

English and Hindi. Hindi comes out in Latin letters and nothing is translated. No other language
is planned. See [`Docs/adding-a-language.md`](Docs/adding-a-language.md).

</details>

<details>
<summary><b>What else uses the network?</b></summary>

Update checks (which you can turn off in Settings → General), opt-in crash reports and opt-in
usage counts. None of them carry what you dictate or copy.

</details>

<details>
<summary><b>How do I uninstall it?</b></summary>

With Homebrew, run `brew uninstall --cask uttrflow/tap/uttrflow`. With the DMG, drag Uttrflow from
Applications to the Bin. Delete the folder `~/Library/Application Support/Uttrflow` as well if you
want your saved clips gone.

</details>

<details>
<summary><b>The recording indicator is stuck on. What do I do?</b></summary>

The recording finishes itself after four minutes. To end it sooner, see
[If it happens to you](Docs/stuck-recording.md#if-it-happens-to-you).

</details>

<details>
<summary><b>Why do dictated lists show up as plain text, not a formatted list?</b></summary>

Dictation inserts plain text, so list markers arrive as literal characters. Detecting rich-text
destinations first is tracked in [issue #2397](https://github.com/uttrflow/uttrflow-swift/issues/2397),
which is open.

</details>

### Can I contribute to Uttrflow?

**Do I need an account, an API key or access to a server of yours?**
No. The app runs entirely on your Mac. Clone, build and run; everything works. The only tests
you cannot run are the ones that check fixtures from a closed-source backend. They are skipped
and say so, and no change requires them.

**What do I need to build it?**
An Apple Silicon Mac, macOS 26 or later, and Xcode 26.6 or later. Then `make verify` and
`make app`, as above.

**How does a change get in?**
Fork, branch from `main`, run `make verify` before you push, and open a pull request against
`main`. CI must be green. A maintainer reviews and merges; nobody pushes to `main` directly.
For anything substantial, open an issue first.

**How do I claim an issue?**
Say on the issue that you are taking it, and it is yours. It gets the `claimed` label, and no
maintainer works on it while you hold it. A claim lapses after two weeks of silence, and we ask
on the issue before releasing it.

**How do I report a bug, and what about a security problem?**
Use the issue templates, and say what you expected against what happened. Do not open an issue
for a security problem; follow [`SECURITY.md`](SECURITY.md).

## Find your way around

- **Dictation accuracy or speed**: `Sources/UttrflowSpeech`, `Sources/UttrflowAI`; read [`Docs/cleanup.md`](Docs/cleanup.md), [`Docs/measuring-accuracy.md`](Docs/measuring-accuracy.md).
- **The dock button**: `Sources/Uttrflow/Dock`; read [`Docs/app-dock.md`](Docs/app-dock.md).
- **The clipboard panel**: `Sources/UttrflowClipboard`, `Sources/Uttrflow/Panel`; read [`Docs/panel.md`](Docs/panel.md).
- **AI suggestions**: `Sources/UttrflowPredict`, `Sources/Uttrflow/Suggestion`; read [`Docs/predict.md`](Docs/predict.md), [`Docs/predict-accept.md`](Docs/predict-accept.md).
- **Typing into other apps**: `Sources/UttrflowInput`; read [`Docs/insertion.md`](Docs/insertion.md).

## Build it with us

Every merged pull request puts you on the wall below. Building from source needs no
account, API key or server of ours, so a clone builds and runs complete. (The released app
asks you to sign in once; see [Privacy](#privacy).)

```bash
git clone \
  https://github.com/uttrflow/uttrflow-swift.git
cd uttrflow-swift

# check your Mac, install hooks, build once
make bootstrap

# lint, audits, build, tests
make verify

# build and sign dist/Uttrflow.app
make app
```

- Pick up a [good first issue](https://github.com/uttrflow/uttrflow-swift/issues?q=is%3Aissue+is%3Aopen+label%3A%22good+first+issue%22):
  small and self-contained.
- Ask a question or share an idea in [Discussions](https://github.com/uttrflow/uttrflow-swift/discussions).
- Read [`CONTRIBUTING.md`](CONTRIBUTING.md) for how a change gets in, and
  [`Docs/architecture.md`](Docs/architecture.md) for how the code is arranged.
- [`RELEASING.md`](RELEASING.md), [`SECURITY.md`](SECURITY.md) and [`CHANGELOG.md`](CHANGELOG.md) say how a release is cut, how to report a vulnerability and what changed.

<!-- contributors:start -->
## Contributors

35 people have shipped changes to Uttrflow. Thank you.

<p><a href="https://github.com/devkappiushon"><img src="https://avatars.githubusercontent.com/u/167872771?s=64" width="32" height="32" alt="devkappiushon"></a> <a href="https://github.com/pkray2012"><img src="https://avatars.githubusercontent.com/u/262010918?s=64" width="32" height="32" alt="pkray2012"></a> <a href="https://github.com/blazze-dev"><img src="https://avatars.githubusercontent.com/u/297856007?s=64" width="32" height="32" alt="blazze-dev"></a> <a href="https://github.com/zaiduuxd"><img src="https://avatars.githubusercontent.com/u/140731900?s=64" width="32" height="32" alt="zaiduuxd"></a> <a href="https://github.com/arjunbattula17"><img src="https://avatars.githubusercontent.com/u/294200613?s=64" width="32" height="32" alt="arjunbattula17"></a> <a href="https://github.com/GITTANNAGARI"><img src="https://avatars.githubusercontent.com/u/283735374?s=64" width="32" height="32" alt="GITTANNAGARI"></a> <a href="https://github.com/SyedFrazAli"><img src="https://avatars.githubusercontent.com/u/120725788?s=64" width="32" height="32" alt="SyedFrazAli"></a> <a href="https://github.com/pawanshrivas7"><img src="https://avatars.githubusercontent.com/u/267099274?s=64" width="32" height="32" alt="pawanshrivas7"></a> <a href="https://github.com/sapeya-dev"><img src="https://avatars.githubusercontent.com/u/371130022?s=64" width="32" height="32" alt="sapeya-dev"></a> <a href="https://github.com/MuhammadArsalanSiddique"><img src="https://avatars.githubusercontent.com/u/354846928?s=64" width="32" height="32" alt="MuhammadArsalanSiddique"></a> <a href="https://github.com/sapeyasapeya-create"><img src="https://avatars.githubusercontent.com/u/369740036?s=64" width="32" height="32" alt="sapeyasapeya-create"></a> <a href="https://github.com/5UM-4N"><img src="https://avatars.githubusercontent.com/u/296487808?s=64" width="32" height="32" alt="5UM-4N"></a> <a href="https://github.com/NginxL"><img src="https://avatars.githubusercontent.com/u/8777777?s=64" width="32" height="32" alt="NginxL"></a> <a href="https://github.com/flaviomartil"><img src="https://avatars.githubusercontent.com/u/60192455?s=64" width="32" height="32" alt="flaviomartil"></a> <a href="https://github.com/timerloggedout-spec"><img src="https://avatars.githubusercontent.com/u/233432881?s=64" width="32" height="32" alt="timerloggedout-spec"></a> <a href="https://github.com/tnalbant"><img src="https://avatars.githubusercontent.com/u/182372382?s=64" width="32" height="32" alt="tnalbant"></a> <a href="https://github.com/minutechreview"><img src="https://avatars.githubusercontent.com/u/141821420?s=64" width="32" height="32" alt="minutechreview"></a> <a href="https://github.com/efegokdemir"><img src="https://avatars.githubusercontent.com/u/72094408?s=64" width="32" height="32" alt="efegokdemir"></a> <a href="https://github.com/Aaqibhafeezkhan"><img src="https://avatars.githubusercontent.com/u/292322256?s=64" width="32" height="32" alt="Aaqibhafeezkhan"></a> <a href="https://github.com/Tiyatrotist"><img src="https://avatars.githubusercontent.com/u/179411334?s=64" width="32" height="32" alt="Tiyatrotist"></a> <a href="https://github.com/nooraja"><img src="https://avatars.githubusercontent.com/u/6254116?s=64" width="32" height="32" alt="nooraja"></a> <a href="https://github.com/Cid-oe"><img src="https://avatars.githubusercontent.com/u/228890207?s=64" width="32" height="32" alt="Cid-oe"></a> <a href="https://github.com/isaim0011"><img src="https://avatars.githubusercontent.com/u/297376048?s=64" width="32" height="32" alt="isaim0011"></a> <a href="https://github.com/kmadiar"><img src="https://avatars.githubusercontent.com/u/31612381?s=64" width="32" height="32" alt="kmadiar"></a> <a href="https://github.com/iibaranov-IG"><img src="https://avatars.githubusercontent.com/u/287694593?s=64" width="32" height="32" alt="iibaranov-IG"></a> <a href="https://github.com/tayfuryldz"><img src="https://avatars.githubusercontent.com/u/238304586?s=64" width="32" height="32" alt="tayfuryldz"></a> <a href="https://github.com/Arman16-1998"><img src="https://avatars.githubusercontent.com/u/229973340?s=64" width="32" height="32" alt="Arman16-1998"></a> <a href="https://github.com/addu2612"><img src="https://avatars.githubusercontent.com/u/117341727?s=64" width="32" height="32" alt="addu2612"></a> <a href="https://github.com/Rayan-and-beyond"><img src="https://avatars.githubusercontent.com/u/263488867?s=64" width="32" height="32" alt="Rayan-and-beyond"></a> <a href="https://github.com/vijit-vishnoi"><img src="https://avatars.githubusercontent.com/u/178656787?s=64" width="32" height="32" alt="vijit-vishnoi"></a> <a href="https://github.com/nishthasagta"><img src="https://avatars.githubusercontent.com/u/325703842?s=64" width="32" height="32" alt="nishthasagta"></a> <a href="https://github.com/be-student"><img src="https://avatars.githubusercontent.com/u/80899085?s=64" width="32" height="32" alt="be-student"></a> <a href="https://github.com/mikemikimike"><img src="https://avatars.githubusercontent.com/u/186855910?s=64" width="32" height="32" alt="mikemikimike"></a> <a href="https://github.com/sonalisrisivani"><img src="https://avatars.githubusercontent.com/u/120260089?s=64" width="32" height="32" alt="sonalisrisivani"></a> <a href="https://github.com/sukriti-g"><img src="https://avatars.githubusercontent.com/u/223268145?s=64" width="32" height="32" alt="sukriti-g"></a></p>

<details><summary>All 35 names</summary>

[devkappiushon](https://github.com/devkappiushon), [pkray2012](https://github.com/pkray2012), [blazze-dev](https://github.com/blazze-dev), [zaiduuxd](https://github.com/zaiduuxd), [arjunbattula17](https://github.com/arjunbattula17), [GITTANNAGARI](https://github.com/GITTANNAGARI), [SyedFrazAli](https://github.com/SyedFrazAli), [pawanshrivas7](https://github.com/pawanshrivas7), [sapeya-dev](https://github.com/sapeya-dev), [MuhammadArsalanSiddique](https://github.com/MuhammadArsalanSiddique), [sapeyasapeya-create](https://github.com/sapeyasapeya-create), [5UM-4N](https://github.com/5UM-4N), [NginxL](https://github.com/NginxL), [flaviomartil](https://github.com/flaviomartil), [timerloggedout-spec](https://github.com/timerloggedout-spec), [tnalbant](https://github.com/tnalbant), [minutechreview](https://github.com/minutechreview), [efegokdemir](https://github.com/efegokdemir), [Aaqibhafeezkhan](https://github.com/Aaqibhafeezkhan), [Tiyatrotist](https://github.com/Tiyatrotist), [nooraja](https://github.com/nooraja), [Cid-oe](https://github.com/Cid-oe), [isaim0011](https://github.com/isaim0011), [kmadiar](https://github.com/kmadiar), [iibaranov-IG](https://github.com/iibaranov-IG), [tayfuryldz](https://github.com/tayfuryldz), [Arman16-1998](https://github.com/Arman16-1998), [addu2612](https://github.com/addu2612), [Rayan-and-beyond](https://github.com/Rayan-and-beyond), [vijit-vishnoi](https://github.com/vijit-vishnoi), [nishthasagta](https://github.com/nishthasagta), [be-student](https://github.com/be-student), [mikemikimike](https://github.com/mikemikimike), [sonalisrisivani](https://github.com/sonalisrisivani), [sukriti-g](https://github.com/sukriti-g)

</details>

Want to be here? See [CONTRIBUTING.md](CONTRIBUTING.md); good first issues are labelled.
<!-- contributors:end -->

## Licence

MIT — see [`LICENSE`](LICENSE). You may fork, modify and ship it, commercially too.

The name and the mark are not covered by it; [`TRADEMARK.md`](TRADEMARK.md) asks a fork to use its own name and icon.

Sign-in provider marks belong to their owners and are not in this repository at all; see
`Scripts/fetch-provider-marks.sh`.
