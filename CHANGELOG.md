# Changelog

Notable changes to Uttrflow. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Versions are
`YY.MMDD.REVISION` for the day a release is cut: `26.0926.0`, then `26.0926.1` for a second
release that day. 2026.9.14 used `YEAR.MONTH.DAY`, and releases up to 0.5.0 used semantic
versioning.

Each released version is a git tag and a build at
[uttrflow/releases](https://github.com/uttrflow/releases).

## [Unreleased]

### Changed
- Dictation quality is automatic. Settings no longer offers how much clean-up runs, eight of the clean-up steps, English correction, pause length, learning, or what dictation reads: the most accurate choice is always on. Layout words and Emoji by name stay, under Spoken commands (#8881).
- One choice about keeping dictations is left: Delete dictations after 7 days, off by default. On, their text is deleted everywhere Uttrflow stored it, except in clips you pinned, named or filed. Words it learned stay (#8881).
- If you had made a privacy choice that is gone, Uttrflow shows it to you once and keeps following it until you answer (#8881).

### Thanks
- Documentation fixes from outside contributors: @flaviomartil (#8453, #8462), @5UM-4N (#8476) and Sophonie Sapeya Kanedja (@sapeyasapeya-create, #8492).
- Code cleanup from an outside contributor: @flaviomartil removed an unused panel field (#8573, #8534).
- Accessibility: @SyedFrazAli hid the decorative callout and rejection icons in Settings from VoiceOver (#8639).
- Wording: @tnalbant made counts of one read "1 character" rather than "1 characters" in clipboard rows, the typing-interrupted message, Diagnostics and Insights (#8055).
- README: @GITTANNAGARI changed the Download badge to a darker colour so its text is easier to read (#8656).
- More documentation fixes:
  - @SyedFrazAli listed `code-mixing-matrix.md` in the Docs index (#8616).
  - @sapeya-dev listed `destination-matrix.md` in the Docs index (#8611).
  - @MuhammadArsalanSiddique listed `learning-simulator.md` in the Docs index (#8557).
  - @Aaqibhafeezkhan wrote down how `clipboard-store.md` names an unreadable file that is set aside when the name is taken (#8385).
  - @flaviomartil added to `startup.md` that the menu bar icon's accessibility label says whether clipboard capture is on, and fixed a code comment to match (#8473).
- Spreadsheet formulas, in 26.1214.0: @NginxL fixed the word spacing beside formula values (#8434).

### Contributors
Thank you to everyone outside the core team whose pull request has been merged:

- @tnalbant: singular counts in app copy (#8055), and clipboard tests, docs and a masking fix (#6054, #6282, #6289, #6326, #6333, #6671)
- @flaviomartil: Undo-last-dictation fix, spreadsheet formula dictation, docs and cleanup (#8453, #8457, #8460, #8462, #8473, #8573)
- @Aaqibhafeezkhan: brand typography alignment, clipboard docs (#8385, #8386), picture existence checks (#2134)
- @SyedFrazAli: VoiceOver fix for decorative icons, docs index (#8616, #8639)
- @NginxL: word spacing beside formula values (#8434)
- @5UM-4N: startup docs fix (#8476)
- @sapeyasapeya-create: History retry docs (#8492)
- @sapeya-dev: destination matrix docs index (#8611)
- @pawanshrivas7: formatting coverage docs index (#8609)
- @MuhammadArsalanSiddique: learning simulator docs index (#8557)
- @GITTANNAGARI: README Download badge contrast (#8656)
- @minutechreview: README and settings docs fixes (#5476, #5477)
- @efegokdemir: duplicate cleanup rule removed (#3467)
- @timerloggedout-spec: help-wanted proposal (#3719)
- @nishthasagta: 45 pull requests on dictation clean-up, number and date handling, timing measurements and the evaluation corpus (#120, #293 to #350)
- @vijit-vishnoi: spoken dates and spoken money amounts written as numerals (#242, #280)
- @sonalisrisivani: test-suite size and module paths in the docs (#90, #91)
- @sukriti-g: Homebrew install instructions (#62)
- @mikemikimike: offline setup flow docs (#108)
- @be-student: unused evaluation profile metrics removed (#117)
- @Rayan-and-beyond: prose spelling guard in the evaluation corpus (#437)
- @addu2612: manual and workflow release docs reconciled (#471)
- @Arman16-1998: clipboard panel shortcuts documented (#728)
- @tayfuryldz: test for refused suggestion acceptance (#799)
- @iibaranov-IG: right System Settings pane for blocked recovery (#800)
- @kmadiar: one closing brace no longer scores two code signals (#829)
- @isaim0011: model debounce sleep documented (#1034)
- @Cid-oe: dock success colour docs (#1196)
- @nooraja: stale dock meter state removed (#1331)
- @Tiyatrotist: cold-load docs corrected (#1437)

## [26.1214.0] — 2026-12-14

### Added
- **Correct my English**, a switch on the Dictation tab in Settings, on by default. It asks the
  on-device model to repair broken grammar in dictated English sentences. Commands, code, search
  boxes, recipient fields and Hindi or Hinglish words stay as spoken (#8461, #8475).
- **Undo the last dictation** from the menu bar, the floating button or ⌃⌥Z. It takes the words back
  out, and puts back the selection they replaced, only while the field still holds exactly what was
  typed; otherwise the words are copied (#4206, #8401, #8410).
- **Recently learnt words are listed on the Dictionary page**, each with an Undo (#4471).
- **The floating button shows that it is listening as soon as you press the key**, before the
  microphone has opened (#3942).
- **Go, Rust and Java operators can be spoken in code editors** (#4223).

### Changed
- **The sidebar groups History, Dictionary and Snippets under a Dictation heading** (#131).
- **The menu bar icon no longer carries a clipboard dot** (#8447).
- **Whether a dictation is code or other notation is decided once, from all of it**, not piece by
  piece (#4192, #8388).
- **The Corrections page says that Undo leaves text already in another app unchanged** (#692).

### Fixed
- **SQL**: a comparison said with "is" or "equal to" is written as its symbol, a date after a
  comparison word is quoted, and a clause that continues the statement before the caret takes no
  full stop (#8389, #8433, #4232).
- **Spreadsheet formulas** keep spoken words apart from cell references and numbers, and "sheet one
  bang a one" is written `sheet1!A1` (#8434, #8459).
- **A spoken option letter before a port pair** is written as `-p 8080:80` (#8431).
- **Three or more items each introduced with "is" become a list** (#8464).
- **A layout phrase split across two sentences no longer loses its words** (#8430).
- **A key still waiting when AI suggestions stop watching the keyboard is no longer acted on**
  (#8474).

### Security
- **The updater library, Sparkle, is now 2.9.6**, which fixes its published advisories (#8425).

## [26.1115.0] — 2026-11-15

### Added
- **Choose which dictations History keeps**, and leave an app's dictations out of History and of
  learning (#4269, #8246, #8258, #8272).
- **Name apps dictation never learns from**, and learning is skipped in private-browsing windows
  (#8313, #8204).
- **Dictate under a quality preset** chosen for every app or for one app (#4277, #8222).
- **Reformat the last dictation by voice** without changing a word (#8227).
- **Clear a pasted secret** from the clipboard after a delay you set in Settings.
- **Flag a dictionary entry that sounds like ordinary words** before it can change your dictation
  (#8329).
- **Say in the panel when clipboard capture is off or paused** (#8343).
- **Spoken spreadsheet formulas, JSON values, attribute selectors and markup** are written as such
  in the places that take them (#4208, #8299, #8262, #8268).
- **A command line's variables, substitutions, single quotes and escapes, and `||` and `&&`, are
  written as said** (#4213, #8353).
- **SQL**: "count of star" before a table becomes `COUNT(*)`, a spoken quotation takes the
  statement's quotes, and a piece cut from the middle of a statement is read with it (#4201, #4219,
  #4192).
- **A statement's words are written as the identifier on screen they spell** (#4203, #3565).
- **A spoken name request is written in the file's own naming convention** (#4214).
- **Commit messages, browser address bars and Markdown headings** are written as their field
  expects (#4249, #4248, #4253).

### Changed
- **Grammar is repaired only in documents and mail**, never in chat, code, terminals or one-line
  fields; data-only requests are finished by the rules (#4453).
- **Quality layers declare where they run**, the optional clean-up stages share one deadline after
  the key is released, and learning runs off the dictation's path (#3980, #4015, #4151).
- **Each piece is decoded and tidied after the previous piece as corrected**, on every path
  (#4162, #4163).
- **A field labelled as a card number or a one-time code is treated as a secure field** (#8347).
- **Names and addresses are kept as spoken**, and a number field gets numerals (#4254).
- **Onboarding shows its five approved steps**, without the clipboard page (#8337).
- **The hardware floor is stated in one place** (#3943).
- **A speech model load that outlasts its limit is kept and adopted when it ends** (#8208).
- **Numbers**: "return four thirteen" is 413, "python three" is python 3, "pages four and seven"
  follow their plural label, and a hundred said after a status verb is one code (#8224, #8281,
  #8287).

### Fixed
- **A correct address is no longer refused in a field labelled Email** when its mailbox is a plain
  word (#8365).
- **The pronoun I stays capital as spoken** (#2343).
- **Recogniser stops are judged by who wrote them**, so pieces join as the whole text does: a stop
  before a lowercase word or a conjunction is kept or dropped for the right reason (#3412, #3470).
- **Fillers held longer than their listed spelling, a discourse tag said three times, and a mark
  name said again past a pause** are read correctly (#2274, #3611, #8271).
- **An ellipsis glued before a capitalised word is spaced**, and the space before a hidden file's
  leading dot is kept (#3608, #4458).
- **The caret is put back** when a write over a widened selection is unconfirmed (#5016).
- **A Hindi noun in a Hindi sentence is no longer restored to an English word** (#8234).
- **Transcripts in Arabic script count as answered in Arabic script** (#495).

## [26.1106.0] — 2026-11-06

### Changed
- **A new look for the name and the Home headline.** The sidebar and the onboarding logo read
  UttrFlow, in Bricolage Grotesque with a heavy "Uttr" and a regular "Flow". The Home greeting
  and the headline are set in Inter Tight, with "finished for you." in Instrument Serif Italic.
  The mark, the hero card and its colours are unchanged (#8196).

### Fixed
- **No dark box behind the floating button or the menu bar popover.** Their shadows were cut off
  by the window's edge into a rectangle. The floating button now uses the system window shadow,
  and the popover has room for its whole shadow (#8194).

## [26.1105.0] — 2026-11-05

### Added
- **Dictate a nested list.** "Sub bullet", "sub point" and "sub bullet point" write one level of
  items indented under the item above (#3630).
- **Lettered and roman item labels are written as labels on their own lines**: "item a", "sub
  clause b" and "part i" (#4257, #8173).

### Changed
- **A kept clip now survives a relaunch even when it looks like a secret.** A named, tagged, filed
  or pinned secret is saved sealed with the on-device key; an unkept secret is still not saved
  (#8180, #4264, #2051).
- **Ordinary web addresses and public values stop being masked as secrets.** Words inside an
  address, the parameters `key`, `code` and `auth`, public keys, certificates, valid wallet
  addresses and 40 or 64 digit hex digests stay readable. The cost: a bare 40 digit hex token of an
  older format is no longer masked either (#8181, #3722).
- **Pasting a hidden clip no longer asks first**, and its setting is gone. The question before
  pasting into a terminal is unchanged (#8182).
- **"Getting ready" is quieter.** The floating button no longer announces a background speech model
  load; a download or a failure still shows there, and the menu bar and Home still say a load is
  running. A model is released only at critical memory pressure and reloads by itself once memory
  is calm. This does not eliminate the wait: a cold load can still take minutes (#8183).
- **Pause length for sentence breaks comes from the quiet in the audio**, not from word times
  (#3346).
- **A counted series becomes a list only when it is plainly announced**, and a sentence that goes on
  after the announcement stays prose (#3629).
- **A paragraph break or list mark needs a reason.** One with no evidence, or one inside a sentence,
  bracket, quotation, number or address, is taken out and every word kept (#4013).

### Fixed
- **Speaking while the speech model loads no longer loses your words.** The press records and the
  words arrive when the load ends, in the application you were in; if you have moved on they are
  copied instead of typed elsewhere (#8183).
- **Dictation reaches more fields.** Paste is now the last resort after Accessibility and typing,
  never in a secure field. A write the field accepts but cannot prove no longer warns. A field that
  applies a write late can receive the words twice (#8168).
- **Text from the panel is no longer lost when the target refuses it.** The words, picture or files
  are copied and the report says what really happened; "Copied" is no longer shown when nothing
  was (#8178).
- **The panel follows the caret past another app's floating panel** (#8179).
- **A sentence really said twice at a fast pace is no longer cut to one** (#8170).
- **A full-screen editor inside a terminal no longer receives dictation as typed commands**, when
  the terminal's title names it (#4136).

## [26.1013.0] — 2026-10-13

### Added
- **A letter's greeting and signature names are capitalised** ("Dear Ms Alvarez", "Asha Verma"), without a list of names (#7717).
- **Spoken HTML and CSS are written by the slot the caret is in.** A tag, attribute, selector or
  declaration comes out as markup, not prose (#7281).
- **Spoken SQL is laid out as a statement.** Keywords, operators, star and parentheses are written
  as notation, a multi-clause statement goes on clause lines that follow the layout already in the
  field, and a SQL statement in a query editor is continued from its grammar position without an
  added full stop (#6953, #7313, #7171, #7167).
- **A Markdown list, numbering or heading you already wrote is continued** when you say the next
  item word, and Markdown structure commands work over the selection from the command key
  (#7355, #6375).
- **Choose how each app's words are formatted in Settings**, and set the quality preset for all
  apps or per app. A per-app override can fix the final full stop and first letter (#7162,
  #7237, #7310).
- **Choose the dictation microphone in Settings.** Recording tells you when the microphone is
  sending nothing, and Diagnostics tells a muted or dead input from a quiet room (#5953, #5465,
  #5175).
- **Any shortcut can be switched off, and the default shortcuts can be restored** (#7280).
- **One switch in Settings stops dictation learning everywhere**, and learning skips private
  windows and password managers until you allow it (#7010, #7177).
- **Each clean-up step shows an example in Settings**, cleaned on and off (#7350).
- **Snippets can be marked secret**, so their text is masked and copied concealed, limited to
  chosen applications, and given a caret marker for where the cursor lands after they are written.
  Settings warns when a trigger is a single everyday word or says a spoken command (#7215, #6939,
  #5310, #5941, #6805).
- **A dictionary word can hold several pronunciations**, be edited in place, be ticked in groups to
  delete or restore, and be tried with a Try it button. It shows when it last appeared, and words
  unused for 90 days are listed (#6295, #5951, #6816, #6346, #7243).
- **Corrections shows refused dictionary pairings and lets you allow one again** (#6345, #5314).
- **History shows the words as heard and what the clean-up changed on each row**, names the signal
  behind each dictionary change, shows which kind of notation formatted a dictation, and lets you
  fix a word or flag a dictation from the row (#6707, #6576, #6714, #7241, #5316, #5916).
- **Report This Dictation** from a History row, with preview, edit, copy and save (#6386).
- **Insights charts from your first retained dictation** and says what is kept, and it shows
  suggestion counts (#7282, #4872).
- **Diagnostics explains more**: why the speech model failed to load, the last ten loads, which
  quality layers run, why the last dictation read no screen text, the decoder's reliability beside
  decode effort, and a local tally of tidy outcomes per engine (#5942, #5174, #5562, #6676, #6694,
  #6342).
- **Settings > Privacy has clipboard retention and a clear-history button**, and shows what leaves
  this Mac by purpose (#7263, #5198).
- **A copied secret is cleared from the clipboard after a delay** (#7183).
- **Uttrflow says to lower the microphone volume** when the input clipped (#7219).
- **Dictation is recognised while the previous piece is still being tidied**, so long dictations
  finish sooner (#6779).

### Changed
- **AI suggestions start switched off in editors with their own inline completions**, so their
  completion and Uttrflow do not compete for the accept key.
- **A person who pauses a lot can say so**, so a long pause no longer cuts a piece or ends a
  sentence (#5403).
- **Clean speech is accepted at lower input levels** (#4562).
- **Fresh installs hold clipboard capture until you acknowledge the clipboard choice.** Onboarding
  says copies are kept and offers to turn that off, and introduces AI suggestions on the first-try
  page (#7322, #6504, #6741).
- **The speech recogniser is fetched from its published source** instead of a redirect (#7154).
- **Dictation into a terminal stays on one line**, and fields where Return sends or runs the text
  keep line breaks out (#5557, #6935).
- **Email bodies set their greeting and sign-off on their own paragraphs**, and recipient and
  subject fields are formatted by what they are (#7157, #6004).
- **Dictating over a selection replaces it** on every route (#5282).
- **Romanised Hindi** is capitalised for names and weekdays, reads number words before units in
  English sentences, and keeps one spelling for each listed word (#7239, #6811, #6396).
- **Numbers**: a recogniser's numerals use your place's digit grouping, "twenty oh five" after a
  cue is the year 2005, and "double" or "triple" before a digit word repeats the digit (#7368,
  #5415, #5408).

### Fixed
- **Secrets are recognised in more places**: storage, subscription, auth and recovery fields,
  short codes in field names, and netrc passwords. No History row or lesson is kept for a
  credential-shaped dictation (#6009, #6008, #5977, #5985, #5229).
- **Destructive commands are caught in more forms**: SQL UPDATE without WHERE, SQL carried through
  pipes, and git worktree remove, git rm and forced submodule deinit (#6194, #6240, #5347).
- **A kept clip stays on disk when a detector update calls it a secret**, and you can unmask a clip
  wrongly taken for one (#6789, #6455).
- **Clipboard history survives more faults**: an undecodable clip no longer hides the rest, a
  refused write is retried, files survive upgrades, and order stays stable (#6199, #6011, #6410,
  #4826).
- **VoiceOver no longer speaks into an open microphone**, and collection actions work from the
  keyboard and VoiceOver (#6459, #4875).
- **A dictation that left out a piece of speech keeps its recording**, and a recording the
  microphone left and came back to is cut at the hole (#5189, #5254).
- **Suggestions are withdrawn when the session ends or the app is disabled**, and return when
  Accessibility access changes (#4679, #6197, #6279).
- **Spoken file references, long options and paths are written correctly**, such as main.py:42:7
  and a negated long option (#5444, #6850).
- **A spoken colon before a numbered list, or an initialism plural like KPIs**, is written as
  meant (#6582, #6394).

## [26.0926.0] — 2026-09-27

The first release numbered `YY.MMDD.REVISION`. Nothing about updating changes: an installed
copy of 2026.9.14 is offered this release like any other.

### Added
- **A redesigned app, in light and dark.** A new sidebar holds Home, History, Insights, Dictionary,
  Snippets and Settings, with your account card at its foot (#1960).
- **Home** greets you for the time of day over an illustration, with a search that opens History
  (⌘K) and a Start speaking button (#1960).
- **History** lists each day's dictations on a time rail. A recording whose words were lost can be
  played back and tried again (#1972).
- **Insights** is a calendar of what you said over 7, 30 or 90 days, with your words, dictations,
  pace and streak (#1971).
- **Dictionary and Snippets** are searchable tables. Dictionary shows today's corrections, each
  with Undo (#1973).
- **Settings is a page of the main window**, with a search field and six tabs. The separate Settings
  window is gone (#1977).
- **Profile** shows your account on one page, with one button to sign in or out (#1974).
- **The menu bar opens a popover** with Talk, Clipboard, Settings and Home, your last dictation and
  your newest clips (#1969).
- **The clipboard panel and the floating button are redrawn on glass**, and the clipboard panel now
  follows the app's light or dark appearance (#1967, #1953).
- **Onboarding is five steps on one card**, ending with a first try of your own shortcut (#1976).
- **Empty pages show a small scene and one action.** Notices appear as a toast, and confirmations as
  a centred sheet (#1970).
- **The speech model's state shows on Home, the floating button and the menu bar**, with a way to
  download it or try again when it is missing or did not load (#1968).
- **An estimated time left while the speech model loads**, in place of an open-ended "Getting
  ready…" (#1982).
- **Uttrflow now shares usage statistics linked to your account, and this is on by default**, also
  for copies updated from an earlier release. It sends counts and timings, such as how many
  dictations ran and how long they took, with your dictation language and the app and macOS
  versions, never your words or audio. Turn it off in Settings › Privacy › "Share usage statistics"
  (#1810).

### Changed
- **Uttrflow needs you to sign in before anything opens.** Without a session only the sign-in
  window shows: the main window, Settings, the menu bar popover, the floating button, the
  clipboard panel, suggestions and dictation all wait for it. Signing out, or a session that
  has ended, closes them and returns to sign-in. A signed-in Mac still works offline.
- **A new install dictates with ⌃⌥ held.** Hold Control and Option, talk, and let go. Installs
  that finished onboarding on an earlier build keep ⌥Space, and a shortcut already chosen in
  Settings is left as it is (#1986).
- **New, softer start and stop sounds**, shaped from the Mac's own system sounds (#1978).
- **Transcripts are now kept until you delete them, by default.** A period you already chose is
  kept, and installs that finished onboarding on an earlier build keep a week (#1977).
- **AI suggestions now start on in Xcode and Zed**, like any other app. A choice you already made is
  kept (#1977).
- **Suggestions is now called AI suggestions.** The Settings tab and its heading, the menu
  bar switch, the notes on that screen and what VoiceOver reads for a suggestion all use the
  new name. Nothing you chose there changes: every setting is kept as it was.

### Fixed
- **History, snippets and the dictionary are no longer read from disk again after every save**
  (#1983).
- **The AI suggestions lists in Settings name apps as they are installed**, so Messages no longer
  shows as "Mobilesms" (#1980).
- **Pressing the shortcut during a dictation started from the floating button no longer cancels
  it** and loses its words (#1907).
- **Dictating into a terminal keeps the case of commands**: `npm run build` no longer becomes
  `Npm run build` (#1923).
- **Dictated words are spaced from the text beside the caret**, so `I went to the` and "store" no
  longer read `thestore` (#1908).
- **AI suggestions no longer read the same text on a page twice**, which pushed the message you
  were replying to out of view (#1947).
- **An accepted AI suggestion whose save failed is no longer lost.** It is saved again before the
  next keystroke (#1597).
- **Forgetting a learned line also forgets what it led to and followed**, so it is not offered
  again (#1655).
- **Shell history is imported only into a terminal that AI suggestions may learn from** (#1648).
- **`find -exec` through `sudo` or `env`, and a forced `git checkout`, are never learned or
  offered** (#1659).
- **AI suggestions read only a field that belongs to the app in front**, never one of Uttrflow's own
  panels (#1666).
- **A field read for AI suggestions stops as soon as you move on** (#1575).
- **Repeated calm memory notices no longer put off reloading the AI suggestion model** (#1561).
- **Diagnostics no longer calls a missing speech model downloaded**, and the Home hint names your
  own shortcut (#1975, #1985).
- **Small print keeps 4.5:1 contrast in both appearances** (#1985).
- **The performance doc's memory headline no longer reads as a whole-app claim.** It reported
  a suggestions-off dictation reading (379 MB peak footprint) as unconditional 8 GB-Mac safety,
  while the same document budgets AI suggestions on as a separate multi-gigabyte mode. The
  headline now names the mode it was measured under and points at that budget and at the open
  soak result tracking it (#475), and a documentation check keeps a future edit from dropping
  the mode again (#1240).
- **Inline ghost stops at the host window's edge when the field's frame is unusable.** When the
  focused field's Accessibility frame was a caret-shaped 3pt rectangle or the caret was scrolled
  outside it, the ghost ran all the way to the screen's right edge, painting over the host
  window's chrome and controls. The host window's rectangle is now the second rung of the bound
  ladder, between the field and the screen, and a caret-shaped field frame is no longer taken
  as a real field at all (#1101).
- **Copy Diagnostics no longer puts dictated words on the clipboard.** When the AI clean-up refused
  an answer, the copied report quoted the words it refused over — a name, a number, whatever was
  said — though the report promises it counts and never quotes. It now names the kind of refusal
  and not the words. The Diagnostics page on your Mac still shows the full reason (#645).
- **Uttrflow no longer sends your Hugging Face token when it downloads the AI suggestion model.**
  If you had ever signed in to Hugging Face on this Mac, the app attached your personal token to
  its own downloads. It now asks for public files as nobody, and ignores `HF_ENDPOINT` (#666).
- **The AI suggestion models and the speech tokenizer are pinned to exact versions.** A new install
  gets the version this release was tested against rather than whatever was published since, and
  the tokenizer is checked against a recorded hash before it is used (#666).
- **Forgetting what AI suggestions learned now removes it from disk straight away.** The lines
  were deleted from the store but stayed readable in a file beside it until you quit Uttrflow, so
  a backup taken in between still held them. If that file cannot be emptied, forgetting now says
  so rather than reporting success (#642).
- **Turning AI suggestions off for an app now also stops it being learned from.** The switch filed
  its answer under one spelling of the app's identifier and the capture side looked it up under
  another, so for any app whose identifier has a capital letter the second of the two checks
  answered "carry on". A file holding both spellings is read as the refusal (#668).
- **What Uttrflow keeps about you is now readable only by you.** The clipboard list, copied
  pictures, the dictation history, the personal dictionary, your snippets, what AI suggestions
  learned and the folder they all sit in were created readable by anything else running on the
  Mac, and are now the owner's alone. Existing files are tightened the next time they are
  written (#656).
- **Typing over an AI suggestion no longer waits half a second per key.** The ghost panel hides
  without AppKit's fade, which held the main thread until it finished; Tab inserts at once (#954).
- **The clipboard panel no longer closes under you after "Copied — press ⌘V".** Any key or click
  after a notice keeps it open, and an open sheet is never closed by the notice (#868).
- **A copy another app has not delivered yet no longer keeps the clipboard panel shut.** ⇧⌘V opens
  from what is already stored, a promised or Universal Clipboard read is given up on after 2 s, and
  the clip appears when it arrives (#895).
- **An AI suggestion pass no longer walks the other app's window twice for one line.** The
  alternatives pass reuses the context the first pass built, and an unchanged window is walked at
  most once a second (#879).
- **Typing a new line in a field with a lot of learned history is no longer slower with every
  keystroke.** Lines too short to match are ruled out in SQL, and only a line that matches is built
  up and checked for being destructive (#870).
- **The recent-lines read for AI suggestions no longer groups every learned line of every folder or
  conversation.** Each scope is read through its index and the few lines shown are chosen in Swift (#880).
- **An AI suggestion appears sooner after a pause.** The 120 ms quiet is now counted from the last
  key rather than from the work that follows it, and the two context reads run side by side (#878).
- **AI suggestions no longer read the focused field in applications where they are off or paused.**
  The per-application switch and the pause are checked before any Accessibility call (#903).
- **AI suggestions step aside while you dictate.** No suggestion model pass starts while a dictation
  records, recognises, tidies or inserts, and a drawn ghost is withdrawn when recording begins (#881).
- **The speech log now says what a piece cost beyond one decode** — temperature fallbacks, their
  seconds, encoder runs, and whether the empty-result retry ran — so a slow dictation can name its
  cause (#871).
- **AI suggestions in a terminal stop re-scanning PATH and re-listing a program's verbs in every
  directory.** Those answers are now cached once for the machine, and a listing that keeps timing
  out is left alone for longer each time, up to ten minutes (#890).
- **A field read that a turn gave up on no longer delays the next one.** Reads queued behind a stall
  are dropped when a newer one arrives, and a read past its deadline stops sending messages (#888).
- **The first dictation after an idle spell is tidied by a session warmed during that dictation.**
  A prepared session older than a minute is replaced at key-down instead of being used cold (#876).
- **`uttrflow-dev bench` can idle between jobs** with `--idle-before`, so a cold tidier session is
  reproducible, and each `clean` line names the steps that changed something and any refused
  answer (#916).
- **A copied picture the clipboard does not keep no longer leaves its file on disk.** A
  screenshot dropped the moment it arrives, because the pictures folder is already at its
  limit, used to leave a PNG behind that nothing ever deleted, so repeated copies grew the
  folder past the limit it declares. Pictures left behind by an earlier version are removed
  the next time Uttrflow starts; no clip refers to them, so nothing you can still see goes
  with them (#777).
- **Hiding an AI suggestion that is already hidden no longer redraws the panel.** Each keystroke
  with nothing drawn used to rebuild the view and look up the screens two or three times on the
  main thread (#889).
- **Dictating into a slow field while AI suggestions are on no longer times out after 100 ms.**
  Each Accessibility caller now sets its timeout on its own elements, so a suggestion read can no
  longer shorten an insertion write to 0.1 s, and the context read keeps its budget (#887).
- **Typing at a clipboard confirmation no longer filters the list behind it.** Letters and arrow
  keys under "Delete this clip?", a collection delete or a formatter diff are held, so the clip
  being asked about stays listed (#946).
- **Branch names, slugs and dated file names are no longer hidden as credentials.** Words joined
  by `-`, `_` or `/` such as `fix/796-paste-confirmation-cancel` stay readable in the clipboard
  panel (#919).
- **Search finds text copied with curly quotes, dashes or line breaks.** Typing `don't` now finds
  `don’t`, `-` finds an em dash, and a space matches a line break or a run of spaces (#900).
- **Undoing the delete of a picture clip brings the picture back.** The file is kept until the
  undo window passes, so ⌘Z restores a picture that still pastes (#869).
- **A clip that arrives while the clipboard panel is open gets its Format action and missing-picture
  state at once**, rather than after the panel is reopened (#947).
- **A resumed Name, Move or Rename sheet has the caret again.** Reopening the clipboard panel over
  a half-typed sheet now types into the sheet, not the search behind it (#920).
- **A search under a kind chip says which chip hid the match.** With Code chosen, a search that
  finds nothing now reads "Nothing under Code mentions …" and points at All, instead of claiming
  the whole clipboard was searched (#899).
- **A clip whose text is exactly the search, or a picture in a collection named exactly, is always
  listed.** The six-rows-per-group cap no longer hides a match that typing more could not reach (#898).
- **Copying one enormous decorated character no longer hangs clipboard history.** Text with tens
  of KB of combining marks or joined emoji in a single character is classified in milliseconds (#896).

### Removed
- **Working on this Mac without an account.** A Mac that used it is asked to sign in after
  updating; its transcripts, dictionary and snippets stay where they are.

## [2026.9.14] — 2026-09-14

The first release named by its date. Nothing about updating changes: an installed copy of
0.5.0 is offered this release like any other.

### Fixed
- **Uttrflow crashed after a few thousand key presses.** Every keystroke the app passed on
  left the stack a little deeper, so after about 2,500 presses — and again when the
  keyboard monitor stopped — it ran out. A keystroke now costs the same at the five
  hundredth press as at the first, and the microphone's change handler, which had the same
  shape, is fixed with it.
- **A selection reported by another app could crash Uttrflow.** Accessibility hands over
  whatever range an app reports, and one near the "not found" marker overflowed when its
  end was worked out. Every place that reads such a range now treats an impossible one as
  unknown: no text either side of the caret, rather than a crash.
- **One damaged file in the shared model cache crashed Suggestions every time it
  started.** A weights file whose header claimed a size near the largest number there is
  overflowed the check that measured it. A header that does not add up now counts as an
  incomplete download, and the model is fetched again instead.
- **An unreadable clipboard file deleted the pictures of your pinned and saved clips.** If
  either of the clipboard's two index files could not be read at launch, the tidy-up that
  removes orphaned pictures ran against a list missing half its entries, and the next save
  wrote over the damaged file. A file that cannot be read is now set aside beside the
  original rather than overwritten, and no picture is removed while one is. Dictation
  history, the dictionary and snippets set an unreadable file aside the same way.
- **The microphone could stay open after a dictation.** Stopping the shortcut monitor at
  the instant a key went down could deliver the release before the press, and the
  recording then waited for a release that had already gone. The two now always arrive in
  the order they happened. Switching between hold-to-talk and press-to-toggle in the middle
  of a dictation had the same result; the dictation now finishes, and keeps its words, when
  the mode changes.
- **The arrow keys started dictation.** macOS marks the arrow and navigation keys with the
  same flag as Fn, and the Fn shortcut read that flag from any key. It is now read only
  when a modifier key itself changes, so moving the cursor no longer opens the microphone.
- **A shortcut made only of modifiers dictated during other shortcuts.** With `⌃⌥⌘` as the
  dictation shortcut, pressing `⌃⌥⇧⌘K` started a dictation on the way. A press of modifiers
  alone now waits a fifth of a second, and a key typed or another modifier added in that
  time withdraws it. Settings also draws such a shortcut with all of its keys rather than
  one, and refuses `⌘`, `⌥`, `⌃` or `⇧` held on its own, which is part of too many other
  shortcuts to be one; a saved one returns to the default.
- **The clipboard shortcut could stop working after a shortcut change.** When the old
  registration was removed off the main thread, the new one could be refused and the old
  one then removed anyway, leaving the keys to the app in front. That path is closed; other
  reports of `⇧⌘V` pasting are still being looked into.
- **Dictation stopped until relaunch when macOS switched off the keyboard tap.** The tap is
  switched back on when that happens. The menu bar also shows the shortcut you set rather
  than `⌥Space`.
- **An interrupted speech model download left a model that never loaded and could not be
  repaired.** A download that ended early — a quit, a crash, the Mac sleeping — left some
  weights behind and counted as installed, and Try Again loaded the same broken files. The
  weights now download to a separate folder and are moved in only when every file is
  there, and a model that fails to load offers to download it again.
- **Hindi and Hinglish sometimes came out in Urdu script, or translated into English.** A
  confident Hindi decode looked repetitive by a measure tuned to English, so it was retried
  with sampling, and the retry could pick another language. Detection is now held to
  English and Hindi, and a Hindi decode is judged by its own measure.
- **A dictation with dictionary words could lose whole sentences.** The words from your
  dictionary are handed to the recogniser as a prompt, and its word timings were then
  lined up against the prompt instead of the speech, so sentences at the start, middle or
  end were dropped. The timings are now read from where the speech begins.
- **Two recognitions could run on the model at once.** A dictation started while a
  cancelled or timed-out one was still being recognised shared the model with it, and one
  could be decoded with the other's dictionary words. The recogniser now takes one job at a time.
- **The last moment of every recording was thrown away.** Releasing the key discarded the
  audio the microphone was still holding, up to about 85 milliseconds. It is kept now.
- **A microphone that disconnected mid-dictation joined the words either side of the gap
  into one sentence.** The microphone is retried when a device changes; a recording with a
  hole in it is refused rather than inserted as if nothing were missing, and the level
  meter falls to silence instead of freezing on its last reading.
- **The stop sound was recorded.** It played while the microphone was still open, so its
  start landed at the end of every recording. It now plays once the microphone has closed.
- **History filed a dictation under the app it started in**, not the one the words landed
  in when you switched windows while speaking.
- **Tab could apply a suggestion meant for an earlier line.** A key typed just before Tab
  left Tab applying the edit worked out before it, so the letter just typed came out twice. An
  out-of-date suggestion is now refused, and the text being replaced is checked before it
  is taken back.
- **A line you typed in a chat and never sent could become a suggestion later.** In a chat
  app only a sent line is learned from.
- **Suggestions interrupted you with a dialog** asking whether to learn from an app that
  the Suggestions screen had already allowed. The switch there is the only question now.
- **Check Now in Settings did not check for updates.** It does, as the menu bar did.
- **Turning Suggestions on showed nothing while about 3 GB downloaded.** The download's
  size and progress are shown, and so is a failure.
- **Copying a transcript sent it to your other devices.** The panel's Copy and the menu
  bar's Copy cleared the clipboard in the ordinary way, so Universal Clipboard offered the
  words to every device on the same account. Every copy Uttrflow makes now stays on this
  Mac.
- **Spoken dates and small amounts of money stayed as words.** "the twenty fifth of March"
  is written "25 March", and "five dollars" is "5 dollars" in any place.

### Changed
- **A reply of three words or fewer lands in well under a second.** "Ship it.", "Are you
  free?" — the rules already write these exactly as the model would, but the model was
  still asked, which cost about half a second on a quiet Mac and several on a busy one. A
  short reply the recogniser was sure of, in English, now skips it.
- **Suggestions cost a fifth of the processor they did.** Each pass re-read the whole
  prompt to add one typed character; the fixed part is now read once and each line once,
  which took a hundred keystrokes from about 170 processor-seconds to about 30. The page
  around the field is held to a budget rather than a length, so a busy web page no longer
  fills the prompt, and a pass over one takes about half as long. And a page is read as a
  conversation only when people are visibly taking turns on it, so a comment box or an
  email is no longer suggested to as if it were a chat.
- **Uttrflow no longer works while you are not using it.** The Home page's clipboard
  demonstration used a third of a core whenever any part of its window was on screen; it
  now moves only in the window you are using, with the card in view, and at 30 frames a
  second. Tab-to-complete's once-a-second check stops shortly after you stop typing, and the
  clipboard is checked twice a second rather than five times, catching up the moment the
  panel opens.
- **Reduce Motion, Low Power Mode and a hot Mac are honoured.** Animations hold still under
  any of the three, the meter draws at the rate its data arrives in Low Power Mode, and
  Suggestions pause in Low Power Mode and when the Mac is under thermal pressure. Their
  work runs at a lower priority than what you are doing at all times.
- **The suggestion model gives its memory back.** It holds about 2.5 GB while loaded. It is
  now released when Suggestions is turned off, when macOS reports memory pressure — and
  loaded again once the pressure has passed — and after an idle spell whose length depends
  on how much memory the Mac has, loading again on the next keystroke that needs it. While
  it is loaded, its working memory no longer grows with every pass: it reached 10 GB after
  forty passes and now stays at the weights. Reloading it no longer leaks a little more each
  time, and neither does opening sign-in.
- **Copying something large no longer stalls the clipboard.** Looking for a password in a
  long run without spaces could take minutes, and comparing a large block of code when
  formatting it took 10 seconds and 4 GB. Both now grow with the text rather than its
  square, and working out what a 2 MB copy is takes hundredths of a second instead of
  seconds. A very long terminal line, which Suggestions took 15 seconds to read at 100 KB,
  is read in under a millisecond.

### Added
- **Uttrflow says when the speech model is still loading.** The first load after a restart
  can take two or three minutes, and until now pressing the shortcut in that time opened
  the microphone and waited. The floating button, Home and the clipboard panel now say the
  model is loading and roughly how long, a dictation tried during the load is told why
  nothing is happening, and a failed load says so with a way to try again.
- **A broken speech model can be downloaded again** from the message that says it did not
  load.
- **Opening Uttrflow a second time brings up the copy already running**, rather than
  starting another with its own speech model and keyboard monitor.
- **Card numbers, and passwords copied from a password manager, are hidden in clipboard
  history.** A card number is recognised by its length, its grouping, the prefix its
  network issues and its check digit, so a phone number or an order number is left alone. A
  copy a password manager marks as concealed is hidden whatever it looks like, and one it
  marks as temporary is not kept at all.

### Security
- **What you type no longer reaches the system log.** The suggestion loop wrote the line
  being typed, in any app, into the unified log in plain text. The text
  is gone from every log line, and `make verify` now refuses a log message that carries
  text a person typed, read or said.
- **The suggestion model loads without going online when it is already on this Mac.** Every
  load asked the model host for a file list before using the copy on disk. A complete copy
  is now used directly, and the offline audit checks that it stays that way.

## [0.5.0] — 2026-09-06

### Changed
- **Dictation is ready almost as soon as the key comes up, however long you spoke.** The
  recording is cut at your own pauses and each piece is recognised and tidied while you
  are still talking, so releasing the key leaves only the last piece to do. A two-minute
  dictation used to wait fourteen seconds; the tidier is also warmed as recording starts.
  A retried recording is processed in the same pieces, which is what stops the tidier
  losing words past about four minutes. A speaker who never pauses for half a minute is
  cut at their quietest moment rather than mid-word. `Docs/early-transcription.md` has
  the numbers, measured before and after on the real pipeline.

### Added
- **Every shortcut can be changed, and there are four of them.** Settings lists each one
  with its own keys: the dictation shortcut, the clipboard panel — which could be stored
  but never changed until now — and two new ones, `⌃⌘V` to put the last thing you
  dictated back at the caret and `⌃⌘C` to put it on the clipboard. Pasting takes the same
  route a dictation takes, so putting a transcript back does not cost you what was on
  your clipboard; copying is the one place the clipboard is written on purpose. Binding
  a shortcut to keys another one already holds is refused, and says which one holds them.
- **Double-tap the dictation key to keep talking without holding it.** Two quick taps
  leave the microphone open; two more close it. It is the same key you already dictate
  with rather than a second shortcut to learn, and a single stray tap does nothing.
- **A word the recogniser half-heard is offered the readings it could be, and the model
  picks the one that fits.** Three sources answer at once, in under two milliseconds for
  a whole dictation: your own dictionary, the words on screen — the window title, the
  selection and the text either side of the caret — and ordinary words that sound alike.
  So "the crash is in payment sheet" comes out as "PaymentSheet" over a window called
  `PaymentSheet.swift` and stays two words in a chat, and "clear the cash" becomes
  "clear the cache" over `Cache.swift`. The readings go into the same model call the
  tidying already makes, never a second one, and the guard refuses a rewrite that wrote
  a word nobody offered. Nothing fires unless the recogniser actually reported how sure
  it was, word by word. `Docs/cleanup.md` has the rule.
- **You can see what the clean-up did, and switch parts of it off.** Diagnostics now lists
  what each clean-up step changed in the last dictation, by word — "Filler words: removed
  3: um, uh, um" — so a word that went missing can be accounted for rather than guessed
  at; a step that is switched off is named as off, because that is why a word you expected
  to go is still there. It stays on this Mac, and the Copy Diagnostics report counts the
  words rather than quoting them. Settings → Dictation offers the nine deterministic
  steps with a switch each, all on to begin with, and lets you tell Uttrflow what kind of
  place an app really is when the built-in table has it wrong — every override you make is
  listed there with a button that puts it back. All three take effect on your next
  dictation rather than at the next launch.
- **Grammar slips are repaired where the place calls for it.** "there is three", "he
  don't", "we have went", "a apple", a tense that drifts mid-sentence — the model may
  fix these in a document, an email or plain text, and leaves them alone in a message,
  a cell, code or SQL. The bound keeps it a cleaning rather than a rewrite: a fix
  changes only the form of a word the speaker said, or adds or removes an article or a
  preposition, never which words. Dialect is not a slip — "gonna", "ain't", "me and
  him" and a double negative go out as spoken. The guard enforces the bound
  mechanically (every content word of the draft must survive; at most three small
  words may change per sentence), the deterministic floor never repairs grammar, and a
  new `grammar` corpus category measures repair against overreach per destination.
- **The tidier knows where the words are going.** The context read now takes the text
  either side of the caret from the focused field, and the app is classified as a
  document, spreadsheet, SQL editor, code editor, messaging app, email client or plain
  text from one table of bundle identifiers and window titles. Two decisions follow
  from that: dictation into the middle of a sentence starts lower-case ("…because " +
  "the build failed") unless the first word is a name the screen or the rest of the
  dictation shows capitalised, and a message of one or two sentences in Slack, WhatsApp,
  Telegram, Discord, Messages or Teams ends without a full stop, as does a spreadsheet
  cell or a line in a code editor. Apps that do not report their field, Electron ones
  among them, keep today's capital. `Docs/cleanup.md` has the rules.
- **The tidier's rules now do every cleaning that needs no model, before any model is
  asked.** Ten small passes run in order over the words — fillers, stammers, a phrase
  said twice, a spoken self-correction ("at four no sorry at five" → "at five"), spoken
  punctuation ("milk comma eggs" → "milk, eggs", but "put a comma there" stays, and
  "period" is a full stop only at the end, so "the trial period ended" keeps its word), "new
  line" and "new paragraph", numbers ("sixteen point two" → "16.2", "two thirty pm" →
  "2:30 pm", "five percent" → "5%", "port eight thousand eighty" → "port 8080"), spacing,
  capitals and the final full stop — and each records what it did to every word. The
  language model is handed the result, so it cannot rewrite around a filler it no longer
  sees, and its answer is judged against the words the rules kept. `Docs/cleanup.md` has
  the rules; ten corpus cases were added to measure them.
- **The tidier's model is told about the place, not just the words.** Its instructions
  are now three layers: a contract that is the same everywhere (the goal, what may be
  removed, what may never be changed, and that a window title is only ever a spelling),
  a short block of style rules and worked examples for the kind of place the words are
  going — a chat message ends without a full stop but a question keeps its mark, a
  spreadsheet cell is one line with numerals, a code editor keeps line breaks and takes
  identifiers from the screen, a SQL editor keeps prose as prose, an email is sentences
  and paragraphs — and, when the caret sits mid-sentence, the text just before it, so the
  dictation continues the sentence rather than starting a new one. Every place is shown
  the same nine worked examples — the bake-off showed that taking them away made the
  model passive — and its own only where its layout or final stop differs, so the
  instructions for any place are at most a tenth longer than the single prompt they
  replace. The model is warmed for the place the moment the key goes down, and the
  bake-off now scores each place on its own. Fifteen corpus cases were added so every
  place has at least three. Where the model repeats the text before the caret at the
  head of its answer, that echo is taken back; a list it writes with dashes is laid out
  with a capital on each item and no stop; in a document, an email, a message or plain
  text every paragraph and the last sentence end with a full stop whatever line breaks
  the text holds, while code and SQL keep theirs and a cell is one line; and a number the
  model writes without its thousands separator is no longer refused as invented.
- **A dictation that fails can be retried from its audio.** Every recording is written to
  this Mac while the key is held, beside the buffer the recogniser reads, and deleted the
  moment the words land. When the words are lost — the recogniser fails, or the app dies
  mid-dictation — the recording stays for a day and sits at the top of the Dictation page
  with a Retry, which runs it through the same stages and copies the result. The floating
  button's failure state gains a Retry that opens that page. Nothing leaves the Mac; the
  privacy wording in Settings, onboarding and History now says exactly this.
- **A long dictation is laid out where its pieces meet.** Each piece of a long dictation
  is cleaned on its own, so three things can only be decided at the seams, and a new
  `PieceJoiner` decides them. A spoken sequence over consecutive pieces — "first… second…
  third", "one… two…", "number one…" — becomes a list where the place takes one (a
  document, an email): two items at least, each of them a clause, the sequence unbroken
  to the end of the dictation, the sequence word dropped and the item given a bullet. A
  chat, a cell, code and SQL keep the prose. A piece that opens on a new topic — "also",
  "next", "okay so", "another thing", "moving on", an ordinal — starts a new paragraph
  where the place has paragraphs, and never inside a list or in a spreadsheet cell. And a
  correction the speaker made across the pause — "let's meet at four" | "no sorry at
  five" — now drops the half they replaced, by the same rule the self-correction pass
  uses inside one piece.
- **Contractions are repaired without a model.** "dont", "cant", "youre", "thats" and
  their kind get their apostrophe back deterministically, so a dictation the model
  declines — Hindi, a refusal, a timeout — no longer keeps them broken. Only the words
  that are a contraction and nothing else: "Ill" and "Id" are repaired where the capital
  says the speaker meant "I", and "its", "wed" and "were" are left as they were said.
- **Numbers follow the place they are going.** A spreadsheet, a SQL editor and a code
  editor now write every number as a numeral, "one of them" → "1 of them"; a document, an
  email, a message and plain text keep ten and up, as before.

### Fixed
- **The tidier deleted words the speaker said.** A sentence holding the word "wait"
  opened a search for a correction, and the search would settle on an ordinary small word
  as the point the two halves met — so "grab a coffee and wait a moment" came out as
  "Grab a moment." and "we need to wait to finish the review" lost its "wait". "Wait" is
  now heard as a correction only in "no wait" and "wait sorry", and a half taken back has
  to hold a word the speaker meant rather than small words alone.
- **The verb "dash" became an em-dash.** "We should dash off a quick note" is punctuation
  nobody asked for; "dash" and "hyphen" now stay words when a particle follows them — off,
  out, over, up, down, back, away, through, in, to, into, across.
- **English doubles lost a word.** "I had had enough", "the thing that that person said"
  and "bye bye for now" were read as stammers. The doubles the language itself makes —
  "had had", "that that", "bye bye", "no no", "so so" — are kept; "we we" and "the the"
  still go.
- **A phrase said twice over lost half of itself.** "I'll pay for lunch for everyone"
  came out as "I'll pay for everyone", "coffee with milk with sugar" as "Coffee with
  sugar", and "the meeting is on Monday on Zoom" as "The meeting is on Zoom". The rule
  that did it read a repeated frame of small words as a correction the speaker made
  without saying so — but that shape is a list at least as often, and which of the two
  halves was meant to stand is a question about meaning, not about shape. The rule is
  gone from the deterministic floor, inside a piece and across a pause both; a correction
  the speaker announced — "no sorry", "I mean", "actually" — is still taken back, and the
  model is now told to drop the earlier of two goes at the same slot.
- **A repeated number word was read as a stammer.** "extension four four two" became
  "Extension 42" and "port eight zero zero zero" became "Port 80". A number word is never
  a stammer now, because each copy of it is a digit of one value.
- **"mm" was removed as a hesitation sound.** It is millimetres, and "MM" is millions, so
  "the gap is three mm" lost its unit. "mmm" is still a hesitation.
- **The nouns "period", "comma" and "dash" turned into punctuation.** "During the trial
  period" became "During the trial", "I love the Victorian period" lost its noun, and
  "the 100 metre dash was close" became "the 100 metre — was close". The check for a word
  being talked about rather than dictated looked only one word back, so any modifier hid
  the determiner in front of it; it now reaches three words, stopping at a mark's own
  name so "did you finish the trial period question mark" still ends in a question mark.
- **An acronym was read as a contraction.** "Reset the user ID" became "Reset the user
  I'd", and "an IM" became "an I'm". A capital past the first letter now says the word is
  an acronym.
- **Part of a number phrase was written as a numeral.** "About a hundred and fifty users"
  became "About a hundred and 50 users" — and when the model wrote the sentence correctly
  the guard threw the good answer away, so the mangled floor text was what the user got.
  A phrase whose scale the parser cannot read whole is now left whole.
- **A sentence started after "p.m."** "Call me at five p.m. tomorrow" became "Call me at
  5 p.m. Tomorrow." A word carrying a stop inside itself — "p.m.", "a.m.", "e.g." — no
  longer ends a sentence.
- **A rewrite could drop a negation and be accepted.** "not" and the "n't" forms count as
  small words, so "I do not think we should ship" becoming "I think we should ship"
  passed every check the guard made — the worst edit it could let through. Negation is
  now counted on both sides, and a rewrite holding less of it is refused.
- **A good rewrite was thrown away over a word the caret echo had taken back.** The pass
  that removes the model's repetition of the text before the caret runs before the guard,
  so a word inside that repetition looked to the guard like a word the model had lost.
  The echo now counts as written.
- **Reset left the last dictation's words on the Diagnostics page.** "Reset everything"
  emptied the dictionary, the transcripts, the clipboard and every preference, and the
  clean-up section went on naming the words of the dictation before it. It is cleared with
  the transcripts now.
- **Switching a clean-up step off stopped your own spellings informing a half-heard word**
  until the next launch. The tidier is rebuilt in one place now, and that place hands it
  the dictionary.
- **An app you told Uttrflow to treat as somewhere else was treated that way only for a
  short dictation.** A long one, cut into pieces at your pauses, was laid out for the app
  the built-in table names instead.
- **Pressing the key, giving up and pressing it again could send the second dictation to
  the first one's app.** The screen read for a dictation you abandoned is now dropped with
  it.
- **A setting changed while you were speaking changed that dictation halfway through.**
  Clean-up steps and per-app places now take effect on the next dictation, as they say.
- **One correction from your dictionary silenced the half-heard-word readings for the rest
  of the sentence.** Every other word keeps the score the recogniser gave it, so "clear the
  cash in payment sheet" can have both its dictionary spelling and its doubtful word.
- **One unreadable entry threw away every app you had told Uttrflow about.** An entry this
  build has no word for now costs only itself.
- **Diagnostics named clean-up steps by their internal names**, listed a different set of
  them depending on how the dictation had been tidied, and ran a long row off the edge of
  the page. It lists the steps you are offered, the same ones either way, and quotes the
  first few words with a count of the rest.
- **A step's work vanished from Diagnostics when a later step touched the same word.**
  "dont" → "don't" → "Don't" was credited only to the last of them; both are named now.
- **An app you dictate into was listed twice** under "Where your words go" once you had
  given it a place of its own.
- **An email whose subject mentioned Google Docs was written as a document.** What an app
  is now beats what its window happens to be called.
- **A shortcut recorded with two keys could end up watching for a third.** Letting go of
  one modifier while another was still held stored the key code of the one that left
  beside the modifiers that stayed, so a shortcut set to `⌥` fired on `⌘`, and `fn` — set
  deliberately — did nothing at all. The keyboard now reads whether a key went down or up
  rather than inferring it, a binding whose keys and modifiers disagree cannot be stored,
  and one already saved repairs itself when the app opens. Caps Lock is refused with it:
  it sets no modifier at all, so nothing could ever see it held.
- **A dictation interrupted by changing the shortcut could leave the microphone open.**
  The release owed for a hold in progress was thrown away a moment before it was sent.
- **Removing a filler left the comma that bracketed it** — "we should, uh, ship" came out
  as "we should, ship".
- **Changing the clipboard shortcut took effect only after a relaunch.**

## [0.4.0] — 2026-09-01

### Changed
- **The floating button's meter is the microphone now.** It was seventeen bars running a
  canned loop with staggered durations — the same animation whether you shouted, whispered
  or said nothing at all. It is a real level: root mean square, mapped in decibels because
  speech sits near −30 dBFS and a linear meter spends nine tenths of its travel on the
  loudest tenth.
- **The meter is a recording rather than a decoration.** Capsules, mirrored about a centre
  line, one per arrival, walking from the edge where sound comes in toward the mark — so
  the horizontal axis is time and every bar on screen is a moment that was actually said.
  Bars past half scale take the accent teal.
- **Listening went from 286 × 52 points to 136 × 32**, and working is identical to it so
  the panel cannot change shape at the instant the key is released. The old width was what
  a sixty-character transcript preview and a recovery button need, paid on every dictation
  for a state listening never enters.
- **A success needs no words.** Inserted, copied and nothing-heard were a 286-point panel
  each; they are a 26-point disc, an expanding ⌘V keycap and a struck level. When the text
  has landed in the document, a panel repeating it narrates something you are already
  looking at. Only a blocked microphone stays wide, because it is the one with something to
  do about it.
- **Inserted is the mark opening into a checkmark.** Both are one round-capped stroke — a
  short arm, a turn, a long arm — so confirming an insertion needs no second glyph.
- The resting grip is three dots rather than five, and 34 points tall rather than 46.

### Fixed
- **The resting grip had a box drawn round it, and in fact two.** Every form was built on
  the same translucent slab, whose hairline and 34%-black shadow read as depth around a
  pill and as an outline nobody meant to draw around nine points of dots — and the panel
  was drawing a second ring outside the first. Both are gone; the dots keep a half-point
  shadow so they hold on a pale wallpaper, and the hit target is unchanged because it never
  came from the slab.
- Working no longer loops. A loop says *indefinite*, which is the animation of a download
  with no progress bar; tidying up a sentence takes about a second and always ends, so it
  now plays once and resolves into the tick.

## [0.3.0] — 2026-08-30

### Added
- **Any modifier combination can be the dictation shortcut** — ⌃⌥, ⌘⌥, or a single
  modifier on its own. Only Fn was allowed before, on an argument about ⌘ that had been
  applied to every modifier-only binding.
- **Updates in Settings**: the version, a Check Now button, and a switch for whether an
  update installs itself or asks first. Updating was reachable only from the menu bar.
- **The menu bar says when an update is happening.** Downloading, waiting for a quiet
  moment, and installing each say so. Before this the app replaced itself and relaunched
  in silence, which reads as a crash.
- Continuous integration on every pull request, and a tag-driven release workflow.
- `CONTRIBUTING.md`, `RELEASING.md`, `SECURITY.md` and a code of conduct.
- `Docs/measuring-accuracy.md` — what it would actually take to measure a speech-engine
  change, which turns out to be fifteen minutes rather than the sixteen hours assumed.

### Fixed
- The "install updates automatically" preference is now read at launch. It was hardcoded
  on, so any change to it was forgotten the next time the app started.
- The shortcut field's refusal no longer says "Try a letter, a number or Space" to
  somebody who pressed a perfectly ordinary modifier combination.

## [0.2.2] — 2026-08-29

First public release of the source. The app itself has been shipping since 0.1.0; this is
where its code became readable.

### Added
- Work on this Mac without an Uttrflow account, using the name macOS already knows you by.
  Sign-in was the one screen that could not work offline; it now has a way through that
  needs nothing.
- Automatic updates through Sparkle, checked against a key compiled into each build.
- A Position Monitoring view, and version reporting at the foot of the sidebar.

### Fixed
- The sidebar no longer claims a session nobody has.
- One retention window now governs both copies of a transcript, rather than two that could
  disagree.

[Unreleased]: https://github.com/uttrflow/uttrflow-swift/commits/main
[26.1214.0]: https://github.com/uttrflow/releases/releases
[26.1115.0]: https://github.com/uttrflow/releases/releases
[26.1106.0]: https://github.com/uttrflow/releases/releases
[26.1105.0]: https://github.com/uttrflow/releases/releases
[26.1013.0]: https://github.com/uttrflow/releases/releases
[26.0926.0]: https://github.com/uttrflow/uttrflow-swift/releases/tag/v26.0926.0
[2026.9.14]: https://github.com/uttrflow/uttrflow-swift/releases/tag/v2026.9.14
[0.5.0]: https://github.com/uttrflow/releases/releases/tag/v0.5.0
[0.4.0]: https://github.com/uttrflow/releases/releases/tag/v0.4.0-test.90a5262
[0.3.0]: https://github.com/uttrflow/releases/releases/tag/v0.3.0-test.0f0a7ad
[0.2.2]: https://github.com/uttrflow/releases/releases/tag/v0.2.2-test.346aad1
