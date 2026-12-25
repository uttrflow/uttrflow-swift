# Contributing to Uttrflow

Thanks for looking. This is a small project, so the process is short.

Try it first: [download Uttrflow](https://github.com/uttrflow/releases/releases/latest/download/Uttrflow.dmg).

## You need no account or key

You need no account, no API key and no access to our servers. Only the sign-in screen uses the network, and it has a **"continue on this Mac"** button. So clone, build and run.

## Quickstart: a first pull request in about 10 minutes

You need an Apple Silicon Mac, macOS 26 or later, and Xcode 26.6 or later installed.
Installing Xcode takes the longest.

```bash
git clone https://github.com/<you>/uttrflow-swift.git   # your fork
cd uttrflow-swift
make bootstrap                                          # checks your Mac, installs hooks, builds once
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift test --filter ClipboardPauseTests                 # one test case, to see the loop work
```

Then change something small, add or edit a test next to it, and run that test again.
On a clean clone, `make bootstrap` took 2 min 26 s and the first `swift test --filter`
took 3 min 11 s on an Apple Silicon Mac (measured 2026-12-23).

Before you push, run the full gate once:

```bash
make verify        # audits, lint, build, tests, coverage floor, offline audit
```

Changing only documentation (Markdown, `Docs/`, issue forms)? Run this instead. It needs Python,
not an Xcode build:

```bash
make verify-static   # the same checks CI runs on a docs pull request, including links
```

`make verify` is the last step before a pull request, not the first. It runs many checks and
takes a while. Open the pull request when it passes.

To try the app itself:

```bash
make app           # builds and ad-hoc signs dist/Uttrflow.app
open dist/Uttrflow.app
```

A few tests need data from our backend service, which is not open source. They skip
themselves and say so. You cannot run them, and no change needs them.

### From your first change to an open pull request

The quickstart gets you building. These steps take one small change the rest of the way.

1. **Claim an issue.** Pick a
   [good first issue](https://github.com/uttrflow/uttrflow-swift/labels/good%20first%20issue)
   and comment that you are taking it. See [Claiming an issue](#claiming-an-issue-and-what-claiming-it-guarantees-you).
2. **Fork, then clone your fork.** `gh repo fork uttrflow/uttrflow-swift --clone` clones
   your fork as `origin` and adds the project as `upstream`. Run `make bootstrap` in it.
3. **Branch from the latest `main`.**

   ```bash
   git fetch upstream
   git switch -c fix-short-name upstream/main
   ```

4. **Change only what the issue asks for**, and add a test next to it. [`AGENTS.md`](AGENTS.md)
   says which rules apply to your kind of change.
5. **Run the checks.** Docs only: `make docs-audit` and `make disclosure-audit`.
   Anything else: `make verify`.
6. **Commit.** The subject is imperative, 72 characters or fewer, with no `fix:` or `feat:`
   prefix and no trailing period. The body is 2 to 4 lines saying why. Do not add a `Co-Authored-By:`
   line; the commit-msg hook refuses it.

   ```bash
   git add path/to/changed-file
   git commit
   ```

7. **Push and open the pull request against `main`.**

   ```bash
   git push -u origin fix-short-name
   gh pr create --base main --web
   ```

   In the template, list the commands you ran and what they printed under "How you tested it",
   and paste your `make verify` result. Say which checks you did not run.
8. **Wait for CI and review.** CI must pass. If a check fails, fix it in a new commit.
   Once review starts, do not rebase or force-push. Run `git merge upstream/main` to bring in
   new changes. A maintainer reviews and merges.

Stuck? Comment on the issue or the pull request with the command you ran and what it printed.

## Where is the code

![Map of the Uttrflow Swift modules under Sources/, in three lanes. Dictation: Audio, Speech, AI, Pipeline, Dictionary, Context, Input. Clipboard: Clipboard, History. AI suggestions: Predict, PredictStore, PredictCapture, LocalModel. Shared by every lane: Core, Settings, Permissions, Account, Diagnostics, UX. Sources/Uttrflow is the app target that wires them together.](Docs/media/where-is-the-code.svg)

Pick the lane for what you are changing, then read that module's page in
[`Docs/README.md`](Docs/README.md). Tests mirror `Sources/`: `UttrflowPipeline` is tested in
`Tests/UttrflowPipelineTests`.

## If the build or tests misbehave

After you change a type, a test build can report an impossible failure, such as `nil` not
equalling `nil` after you add an enum case. Delete the build files and run the checks again:

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift package clean
make verify
```

If it still fails after a clean build, treat it as a real failure.

## Randomised and property tests

Every randomised test draws from `Seeded` in `UttrflowTestSupport`; a test module never
declares its own generator. `make verify` runs fixed seeds, so it is the same on every
run. A property test takes its seeds from `Seeded.seeds(...)` and names the generator
(`seed=<n>`) in its failure message, so the failure can be replayed alone:

```bash
UTTRFLOW_SEED=<n> swift test --filter <TestCase>
```

A test that finds a bug adds the minimal failing case as a fixed example in the same pull
request.

## How a change gets in

1. **Fork, and branch from `main`.** Keep branches short. A branch that lives for weeks
   will conflict with `main`.
2. **Run `make verify` yourself before pushing a branch.** The pre-push hook runs the
   disclosure check on every push, but runs `make verify` only when pushing to `main`;
   `make hooks` installs that hook. CI then builds and verifies the signed app bundle
   separately; those packaging, resource, entitlement, and signing checks are not part of
   `make verify`. When a change can affect them, run the same sequence CI uses:
   `make verify` followed by `make app-preflight`. A change to dictation, clean-up, latency or
   memory also needs a before-and-after measurement; [`Docs/measure-a-change.md`](Docs/measure-a-change.md)
   says which command, how long it takes and what it needs. A new cleaning or a new kind of
   place follows [`Docs/adding-a-pass.md`](Docs/adding-a-pass.md) or
   [`Docs/adding-a-destination.md`](Docs/adding-a-destination.md). Unsure what a word in the
   code means? [`Docs/glossary.md`](Docs/glossary.md) defines the common ones.
3. **Open a pull request against `main`.** The [pull request template](.github/PULL_REQUEST_TEMPLATE.md)
   asks for what changed, how you tested it and your `make verify` result. CI runs on it. It must be green.
4. **A maintainer reviews and merges.** Nobody can push to `main` directly, including the
   maintainer.

Small pull requests get reviewed first. If you plan something big, open an issue first, so
you do not build something we would decline.

## Claiming an issue, and what claiming it guarantees you

![Issue labels: good first issue, help wanted, claimed](Docs/media/issue-labels.svg)

**Comment on the issue that you are taking it, and it is yours.** One comment is enough. You
do not need to wait for a reply.

A claim gives you this:

- The issue gets the `claimed` label, and an assignee if GitHub will let us set one.
- **No maintainer works on it while it is claimed.** Not a smaller version of it, not "just
  the doc part", not as a side effect of a larger branch that happens to cross it.
- If a maintainer must change the same lines for another reason, we say so on the issue
  before we push.
- A claim ends after two weeks of silence. We ask on the issue before we release it.

If we work on a claimed issue anyway, that is our mistake. Say so on the issue.

## What the code review is looking for

The rules are in [`AGENTS.md`](AGENTS.md) and the files it links, for people and agents alike.
The ones a first pull request most often misses:

- **Comments are one line, in the present tense**, and say what the code does now; history and
  measurements go on a `Docs/` page.
- **Tests assert behaviour somebody cares about**, and their names are sentences.
- **Test files and suites are named for the behaviour they pin, never for an issue.** A regression
  case lands beside the others for that behaviour, with the issue number as a `.bug(id:)` trait;
  `make test-name-audit` refuses a file named `Issue<number>`.
- **`make verify` is green**: it runs the coverage floor, the PII audit, the disclosure audit and
  the offline audit, among others.

## Releases, and how quality is kept without a staging branch

There is one long-lived branch: `main`. A release is a **tag**, not a branch.

The gate is on the pull request, not after it: CI builds and runs the full suite against the
merge result before the merge is allowed, so there is no staging branch. A release candidate is
a prerelease tag such as `v26.0926.0-rc.1`; `v26.0926.0` ships it.

Full detail in [`RELEASING.md`](RELEASING.md).

## Reporting a bug

Use the issue templates. Tell us what you expected and what happened instead, and list the
steps you took.

**Do not open an issue for a security problem.** See [`SECURITY.md`](SECURITY.md).

### Labels for a wrong dictation

A dictation that came out wrong carries one class label and one layer label, so every issue of
one kind is a single label query.

| Label | Meaning |
|---|---|
| `quality:meaning` | the output says something the speaker did not say, or nothing was inserted |
| `quality:format` | the words are right; punctuation, casing, numbers or layout are wrong |
| `quality:cosmetic` | the meaning and format are right; a spacing or style detail is off |
| `layer:recogniser` | the speech model heard the wrong words |
| `layer:candidates` | the right word was among the alternatives and a different one was chosen |
| `layer:rules` | a deterministic clean-up rule changed the text |
| `layer:model` | the clean-up model changed the text |
| `layer:seam` | text was lost, doubled or joined wrongly between chunks or sessions |
| `layer:insertion` | the text was right but reached the target app wrong or not at all |

Priority follows the class: `quality:meaning` is P1, and P0 when nothing was inserted.

An accuracy fix names the corpus case it adds, failing before the fix and passing after, or says
why no case can exist. Adding a case is one JSON object; [`Docs/adding-a-corpus-case.md`](Docs/adding-a-corpus-case.md)
gives the schema, the checks and the command that scores the case alone.

## Licence

By contributing you agree that your contributions are licensed under the MIT Licence, as
in [`LICENSE`](LICENSE). See [`TRADEMARK.md`](TRADEMARK.md) for the one thing the licence
does not cover: the name and the mark.
