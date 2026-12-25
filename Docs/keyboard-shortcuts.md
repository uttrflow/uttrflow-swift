# Keyboard shortcuts

Every shortcut Uttrflow shows in Settings and in the menu bar, with the file each row was checked
against. How the shortcuts are watched is [`shortcuts.md`](shortcuts.md); this page is the list.

## Settings: Shortcuts

Open **Settings → General**. Each row has an Edit button; Remove clears a shortcut, and Restore
Defaults puts all six back. The defaults are `ShortcutSet.default`, and the labels and sentences
are `ShortcutRegistry.all`.

| Action | Default | What it does | Verified in |
|---|---|---|---|
| Dictate | ⌃⌥ held | Hold to talk. Double-tap the same keys to keep talking hands-free. | `Sources/UttrflowUX/ShortcutRegistry.swift`, `Sources/UttrflowCore/Keyboard/ShortcutSet.swift`; Dictate row and hands-free note in `Design/released/settings.html` |
| Clipboard | ⇧⌘V | Opens the clipboard panel from any app. | `ShortcutRegistry.swift`, `ShortcutSet.swift`; Clipboard row in `Design/released/settings.html` |
| Paste last dictation | ⌃⌘V | Puts the last thing you dictated at the caret. Never uses the clipboard. | `ShortcutRegistry.swift`, `ShortcutSet.swift` |
| Copy last dictation | ⌃⌘C | Puts the last thing you dictated on the clipboard. | `ShortcutRegistry.swift`, `ShortcutSet.swift` |
| Undo last dictation | ⌃⌥Z | Takes the last dictation back out of the field if it still holds what was typed. | `ShortcutRegistry.swift`, `ShortcutSet.swift` |
| Edit command | ⌃⇧ held | Hold and say an edit for the selected text. Nothing you say is typed. | `ShortcutRegistry.swift`, `ShortcutSet.swift` |

## Menu bar icon: menu and popover

| Item | Shortcut | Verified in |
|---|---|---|
| Talk (Stop while dictating) | your Dictate shortcut, ⌃⌥ by default | `Sources/UttrflowUX/MenuBarPopover.swift`, `buttons(for:)`; "hold ⌃⌥ to talk" in `Design/released/menubar.html` |
| Clipboard | your Clipboard shortcut, ⇧⌘V by default; no shortcut is shown if it could not be registered | `MenuBarPopover.swift`, `buttons(for:)` |
| Open Uttrflow | ⌘0 | `Sources/UttrflowUX/MenuBarPresentation.swift`, `items(for:statusLine:emphasis:)` |
| Settings… | ⌘, | `MenuBarPresentation.swift`, `items(for:statusLine:emphasis:)` |
| Quit Uttrflow | ⌘Q | `MenuBarPresentation.swift`, `items(for:statusLine:emphasis:)` |

## Menu bar at the top of the screen

Shown while an Uttrflow window is in front. Source: `Sources/Uttrflow/MainMenu.swift`.

| Menu | Item | Shortcut |
|---|---|---|
| Uttrflow | Settings… | ⌘, |
| Uttrflow | Hide Uttrflow | ⌘H |
| Uttrflow | Hide Others | ⌥⌘H |
| Uttrflow | Quit Uttrflow | ⌘Q |
| Edit | Undo | ⌘Z |
| Edit | Redo | ⇧⌘Z |
| Edit | Cut | ⌘X |
| Edit | Copy | ⌘C |
| Edit | Paste | ⌘V |
| Edit | Select All | ⌘A |
| Edit | Find | ⌘F |
| View | Show Sidebar | ⌃⌘S |
| Window | Close | ⌘W |
| Window | Minimise | ⌘M |
| Window | Uttrflow | ⌘0 |

About, Show All, Bring All to Front and Help → Uttrflow Diagnostics have no shortcut.

## Not on this page

The quick panel has its own shortcuts, listed in the app under Keyboard Shortcuts
(`Sources/Uttrflow/Panel/PanelShortcutHelpWindow.swift`). The settings mockup draws ⌘1 to ⌘8 beside
the sidebar items; no code binds them yet, so they are not listed.
