# Troubleshooting

## macOS says UttrFlow is damaged or cannot be opened

macOS shows this because Uttrflow is not yet notarised by Apple. Run this once, after installing with Homebrew or from the DMG:

```bash
xattr -dr com.apple.quarantine /Applications/Uttrflow.app
```

You can also build from source with `make app`. Do not download the app from a third party mirror.

## Dictation does not start

1. Confirm that Uttrflow is running in the menu bar, that you have signed in once, and that the speech model has finished downloading.
2. Check Microphone permission in System Settings, then quit and reopen UttrFlow.
3. Try the default Control and Option hotkey in a plain text field before testing in a browser or code editor.
4. If another app uses the same shortcut, change one of the shortcuts and test again.

## Words are transcribed but do not land at the cursor

Check Accessibility permission in System Settings, because UttrFlow needs it to insert text into other apps. Click into an editable field first, and note that some password fields and remote desktop windows block synthetic typing.

## The first run is slow or seems stuck

The speech model downloads on first launch and is cached after that. Keep the app open on a stable connection until the download finishes. Dictation itself runs on your Mac after setup.

## Clipboard history contains something sensitive

Open the clipboard manager and delete the entry. Avoid copying passwords while clipboard history is enabled, and never attach clipboard exports or private dictation text to a public issue.

## A recording will not stop

If a recording keeps running after you release the shortcut, or the menu bar stays lit and the shortcut stops responding, see [The recording that never stops](Docs/stuck-recording.md) for what to try first and how the safeguards work.

## Still stuck

Open an issue with your macOS version, UttrFlow version, the app you dictated into, and the exact steps that fail. Remove private text, audio, and clipboard contents from screenshots and logs. For a security problem, follow `SECURITY.md` instead.
