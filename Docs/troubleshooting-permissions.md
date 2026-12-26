# Uttrflow permissions: what to turn on, and what happens if you don't

Dictation needs two permissions. **Microphone** lets Uttrflow hear you. **Accessibility** lets it type your words into other apps. Without Microphone, dictation does not start. Without Accessibility, dictation still works, but the words are copied to the clipboard for you to paste. If you turn on tab-to-complete suggestions, macOS may also ask you to let Uttrflow monitor input (see the last section).

Neither permission sends anything off your Mac. Recognition runs on the Mac.

### Microphone

**What it does:** lets Uttrflow record you while you hold the shortcut.

**Turn it on:** System Settings › Privacy & Security › Microphone, then switch Uttrflow on.

**If it is off, you will see:**
- During setup, the page "Mic is off." with the line "Microphone access is required. Turn it on in System Settings to start dictating." and a Settings button.
- In the clipboard panel, the microphone button reads "Microphone access is off", with "Turn on the microphone in System Settings to dictate".
- In the Dock menu, "Microphone is off".

**Fix:** open the path above, switch Uttrflow on, then try again. The Settings button in Uttrflow opens that page for you.

**"Mic is blocked." instead of "Mic is off."** means a device policy (for example a managed Mac) blocks microphone access: "Microphone access is blocked by a device policy, so dictation cannot start." Uttrflow cannot change this. Ask whoever manages the Mac. The same applies to Accessibility: if setup shows "Typing is blocked." instead of "Typing is off.", a policy holds it and the fix is the same.

**Different message, "Can't hear you. Check the microphone."** is not a permission problem: the microphone is on but is sending silence. Check that it is not muted and that the input level in Sound settings is up.

### Accessibility

**What it does:** lets Uttrflow type into the app you are using, and watch for your shortcut. (Tab-to-complete suggestions, if you turn them on, also use it to read the text field and write the completion.)

**Turn it on:** System Settings › Privacy & Security › Accessibility, then switch Uttrflow on.

**If it is off, you will see:**
- During setup, the page "Typing is off." Uttrflow says: it cannot type into another app and will put your words on the clipboard instead, for you to paste.
- In the clipboard panel, after a dictation: "Turn on Accessibility and Uttrflow can paste for you." with an "Open Accessibility settings" button.
- In Settings, with AI suggestions on: "Accessibility access needed" and "Allow Uttrflow under Accessibility settings; return to resume suggestions."
- When changing the shortcut: "Uttrflow needs Accessibility to read the keyboard."

**Fix:** open the path above, switch Uttrflow on, then dictate again. Your words are on the clipboard in the meantime, so press ⌘V to paste them.

**The shortcut is switched on in Accessibility but still does nothing.** Uttrflow shows: "The shortcut was refused. In Accessibility settings, turn Uttrflow off and on, or remove and re-add it." Do exactly that.

### Tab-to-complete suggestions: monitoring input

Only if you turn suggestions on. If Settings or the menu bar popover shows "Suggestions could not start" with "Allow Uttrflow to monitor input in Privacy & Security, then turn suggestions off and on again.", open System Settings › Privacy & Security, allow Uttrflow to monitor input, then turn suggestions off and on in Uttrflow. Dictation does not need this.

The same title, "Suggestions could not start", also appears when Uttrflow cannot open its saved suggestions file. That message says so and is not a permission problem: check that the Uttrflow folder in Application Support is available, then turn suggestions off and on again.

### Quick check

| Symptom | Permission | Where to fix |
|---|---|---|
| Nothing happens when you hold the shortcut; "Mic is off." | Microphone | Privacy & Security › Microphone |
| Words go to the clipboard, not the cursor | Accessibility | Privacy & Security › Accessibility |
| Shortcut does nothing, Accessibility already on | Accessibility (stale entry) | Switch Uttrflow off and on, or remove and re-add |
| "Can't hear you." with the mic on | Not a permission | Sound settings input level |
