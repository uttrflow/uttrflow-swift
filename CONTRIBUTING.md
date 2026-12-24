# Contributing to Uttrflow

Thank you for looking. This is a small project, so the process is short.

Try the app first: [download Uttrflow](https://github.com/uttrflow/releases/releases/latest/download/Uttrflow.dmg).
If it is useful, a star helps others find it.

## Your first pull request

You need no account, no API key and no access to any server of ours. The app runs on your
Mac, and so do all its tests.

You need an Apple Silicon Mac, macOS 26 or later, and Xcode 26.6 or later.

1. **Pick a task.** Open the [`good first issue` list](https://github.com/uttrflow/uttrflow-swift/labels/good%20first%20issue).
   Each one names the files, the steps and the test to add, and takes about 30 minutes.
2. **Claim it.** Comment "I'll take this" on the issue. That is enough. Nobody else works on
   it while it is yours (see below).
3. **Fork and clone.**

   ```bash
   git clone https://github.com/<your-name>/uttrflow-swift.git
   cd uttrflow-swift
   export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
   git switch -c my-change
   ```

4. **Make the change and add the test the issue asks for.** Run just that test while you work:

   ```bash
   swift test --filter <TestCase>
   ```

5. **Run the full check before you push.** It lints, builds, runs every test and runs the
   privacy checks. It is the same check CI runs.

   ```bash
   make verify
   ```

6. **Push and open a pull request against `main`.** The template asks what changed, how you
   tested it, and the result of `make verify`. CI must be green.
7. **A maintainer reviews it.** Small pull requests get a reply the same day. We help you get
   it mergeable, then merge it and thank you by name.

To try the app with your change: `make app`, then `open dist/Uttrflow.app`.

If you want to build something big, open an issue first. A short chat can save you a week.

## If the build or tests misbehave

After a type changes, an old build can report an impossible failure, such as `nil` not equal
to `nil`. Clean the build and run the check again:

```bash
swift package clean
make verify
```

If it still fails, it is a real failure. Ask on the issue and we will help.

Some tests need output from a backend service that is not open source. They skip themselves
and say so. No change needs them.

## Claiming an issue

Say on the issue that you are taking it. It is then yours:

- It gets the `claimed` label.
- No maintainer works on it, not even a small part of it.
- If we must touch the same lines for another reason, we tell you on the issue first.
- A claim ends after two weeks of silence. We ask you on the issue before we free it.

If we take a claimed issue anyway, that is our mistake. Please tell us on the issue.

## What reviewers look for

The full rules are in [`AGENTS.md`](AGENTS.md). These are the ones first pull requests miss most:

- Comments are one line and say what the code does now. History and measurements go on a
  page in `Docs/`.
- Tests check behaviour somebody cares about, and their names are sentences.
- Name test files after the behaviour, not the issue. Put the issue number in a `.bug(id:)`
  trait. `make test-name-audit` rejects a file named `Issue<number>`.
- `make verify` is green.

Some changes need more, and the pull request template tells you when:

- Changes to dictation, clean-up, speed or memory need a before-and-after measurement. See
  [`Docs/measure-a-change.md`](Docs/measure-a-change.md).
- A new clean-up step or a new kind of destination follows
  [`Docs/adding-a-pass.md`](Docs/adding-a-pass.md) or
  [`Docs/adding-a-destination.md`](Docs/adding-a-destination.md).
- Changes to the app bundle or its signing also need `make app-preflight`.
- A random test takes its seeds from `Seeded.seeds(...)`. To replay a failure, run
  `UTTRFLOW_SEED=<n> swift test --filter <TestCase>`.

## Reporting a bug

Use the issue templates. Say what you expected and what happened, with the steps in order.

**Do not open an issue for a security problem.** Follow [`SECURITY.md`](SECURITY.md).

### Labels for a wrong dictation

Each wrong dictation gets one `quality:` label and one `layer:` label.

| Label | Meaning |
|---|---|
| `quality:meaning` | the text says something the speaker did not say, or nothing was inserted |
| `quality:format` | the words are right; punctuation, capitals, numbers or layout are wrong |
| `quality:cosmetic` | the words and format are right; a spacing or style detail is off |
| `layer:recogniser` | the speech model heard the wrong words |
| `layer:candidates` | the right word was an option and a different one was chosen |
| `layer:rules` | a clean-up rule changed the text |
| `layer:model` | the clean-up model changed the text |
| `layer:seam` | text was lost, doubled or joined wrongly between chunks or sessions |
| `layer:insertion` | the text was right but reached the app wrong, or not at all |

`quality:meaning` is P1, and P0 when nothing was inserted.

A fix for a wrong dictation adds a test case that fails before the fix and passes after. Adding
a case is one JSON object: see [`Docs/adding-a-corpus-case.md`](Docs/adding-a-corpus-case.md).

## How releases work

There is one branch, `main`. A release is a tag on it. CI checks every pull request before it
merges. Details are in [`RELEASING.md`](RELEASING.md).

## Licence

Your contributions are licensed under the MIT Licence in [`LICENSE`](LICENSE). The one thing
it does not cover is the name and the mark: see [`TRADEMARK.md`](TRADEMARK.md).
