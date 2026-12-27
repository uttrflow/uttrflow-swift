# Troubleshooting

## macOS says UttrFlow is damaged or cannot be opened

Use the install command in the README so the quarantine flag is cleared, or build from source with `make app`. Do not download the app from a third party mirror.

## Dictation does not start

1. Confirm that UttrFlow is running in the menu bar.
2. Check Microphone permission in System Settings, then quit and reopen UttrFlow.
3. Try the default Control and Option hotkey in a plain text field before testing in a browser or code editor.
4. If another app uses the same shortcut, change one of the shortcuts and test again.

## Words are transcribed but do not land at the cursor

Check Accessibility permission in System Settings, because UttrFlow needs it to insert text into other apps. Click into an editable field first, and note that some password fields and remote desktop windows block synthetic typing.

## The first run is slow or seems stuck

The speech model downloads on first launch and is cached after that. Keep the app open on a stable connection until the download finishes. Dictation itself runs on your Mac after setup.

## Clipboard history contains something sensitive

Open the clipboard manager and delete the entry. Avoid copying passwords while clipboard history is enabled, and never attach clipboard exports or private dictation text to a public issue.

## Still stuck

Open an issue with your macOS version, UttrFlow version, the app you dictated into, and the exact steps that fail. Remove private text, audio, and clipboard contents from screenshots and logs. For a security problem, follow `SECURITY.md` instead.
