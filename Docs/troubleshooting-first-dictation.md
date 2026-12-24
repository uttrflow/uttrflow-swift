# Troubleshooting the first dictation

Hold **⌃⌥**, talk, let go, and the words land at the cursor. When that does not happen the cause
is almost always Microphone access, Accessibility access, or a field that cannot take typed text.
Each section gives the symptom, the cause and the fix. The messages quoted are the ones the app
shows; the code behind them is in
[`AudioCaptureError.swift`](../Sources/UttrflowCore/Errors/AudioCaptureError.swift) and
[`TextInsertionError.swift`](../Sources/UttrflowCore/Errors/TextInsertionError.swift).

A dictation that could not be typed is kept in History, where the page has a Copy button.

## Nothing happens when I hold ⌃⌥

**Symptom.** No floating button level, no words.

**Cause.** The shortcut is watched through the keyboard event tap
([core-hotkeys.md](core-hotkeys.md)), which needs Accessibility. It can also be that the shortcut
was changed in Settings, or that another app holds the same keys.

**Fix.**
1. Check Accessibility is on for Uttrflow (see "Accessibility access is required" below).
2. Check the dictation shortcut in Settings. The default is ⌃⌥ held. An install that finished
   onboarding before that became the default keeps ⌥Space.

## "Microphone access is required"

**Symptom.** "Microphone access is required. Turn it on in System Settings to start dictating."
Or the quick panel's dictation row reads "Microphone access is off".

**Cause.** macOS has the microphone off for Uttrflow, because the first prompt was refused or a
device policy blocks it ("Microphone access is blocked by a device policy, so dictation cannot
start."). Uttrflow cannot turn it on itself.

**Fix.** Open System Settings → Privacy & Security → Microphone, switch Uttrflow on, and hold ⌃⌥
again. The message offers an Open System Settings button that goes to that pane. When a policy
blocks it, only whoever manages the Mac can change that.

**"No microphone was found. Connect one and try again."** No input device is available. Connect
one, then try again.

## "Accessibility access is required"

**Symptom.** Dictation records, but nothing is typed in the other app: "Accessibility access is
required to insert text into other applications."

**Cause.** Typing into another app needs Accessibility. macOS shows no dialog for it. Uttrflow
opens System Settings and you switch it on there ([ux-onboarding.md](ux-onboarding.md)).

**Fix.**
1. Open System Settings → Privacy & Security → Accessibility.
2. Switch Uttrflow on, then return to the app. It reads the setting again when you come back.
3. A build from source and an installed app are separate entries in that list
   ([development-build.md](development-build.md)); switch on the one you are running.

The clipboard panel (⇧⌘V) opens without Accessibility. Dictation and tab-to-complete need it.

## The words did not land in the field

**Symptom.** You dictated, and the app in front shows nothing new.

| Message | Cause | Fix |
|---|---|---|
| "There's no text field to type into. Your dictation is saved in History." | The cursor was not in a text field, for example a page body, a list or a file browser, where letters are commands. | Click into the field and dictate again, or copy the words from History. |
| "The app in front changed. Focus the intended field and try again." | You switched apps before the words arrived. | Focus the field and dictate again. |
| "The field you dictated into closed. Your dictation is saved in History." | The field went away mid-dictation. | Copy the words from History. |
| "The text couldn't be inserted here. It's been copied, so press ⌘V to paste it." | The app refused typing and the last-resort paste. | Press ⌘V in the field. |
| "The app hasn't confirmed whether the text was inserted. Check the field before trying again." | The app did not report back. | Look at the field before dictating again, so the words are not doubled. |

**Terminals and remote-desktop clients.** When such an app publishes no text field, Uttrflow does
not type, because a key there could reach a shell or a remote machine. It keeps the words for an
explicit Copy. [insertion.md](insertion.md) explains the routes and
[compatibility.md](compatibility.md) lists results app by app.

**Password fields.** A password field takes the words like any other field. No History row or
clip is kept for them.

## Check from a terminal

If you build from source, this reports the permissions and the audio hardware:

```bash
swift run uttrflow-dev doctor
```

Run from a terminal, the permissions belong to the terminal app, not to Uttrflow, so a grant
there does not show that the app bundle is allowed.

## Still stuck

Open an issue with your macOS version, the app you dictated into and the exact message.
