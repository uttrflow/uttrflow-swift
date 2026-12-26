# Contributing to Uttrflow

Thank you for looking. This is a small project, so the process is deliberately
short.

Try it first: [download Uttrflow](https://github.com/uttrflow/releases/releases/latest/download/Uttrflow.dmg).

## I want to...

| I want to | Go to |
|---|---|
| fix a typo or a doc line | open a pull request directly |
| fix a bug | find or open the issue, then open a pull request |
| add a feature | start a [Discussion](https://github.com/uttrflow/uttrflow-swift/discussions) first |
| report a wrongly heard word | use the "Dictation error" issue form |
| find something small to start with | open issues labelled `good first issue` |
| take an issue | comment "I'll take this" on it (see below) |

## You do not need anything of ours to work on this

**No account, no API key, no access to any server of ours.** The only screen that needs a network is sign-in, and it offers **"continue on this Mac"** beside the providers.

So: clone, build, run. Everything works.

## Quickstart: a first pull request in about 10 minutes

You need an Apple Silicon Mac, macOS 26 or later, and Xcode 26.6 or later installed.
Installing Xcode is the one step this page cannot shorten.

```bash
git clone https://github.com/<you>/uttrflow-swift.git   # your fork
cd uttrflow-swift
make bootstrap                                          # checks your Mac, installs hooks, builds the app and tests once
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift test --filter ClipboardPauseTests                 # one test case, to see the loop work
```

Then change something small, add or adjust a test next to it, and run that test case again.
`make bootstrap` needs about 8 GB of free disk and builds the app and every test target, so the
first `swift test --filter` starts running at once. On a cold clone, an earlier bootstrap that
built only the app took 9 min 16 s, and the first test run then spent 9 min 29 s building the
test targets before running (Apple Silicon, Xcode 26.6). Rebuilds after that take seconds.

**Python tasks** (a `Scripts/*_test.py` or audit script) need only `python3`: no Xcode, no build.
Run your test directly, then the Makefile target for the script's audit, and add your test to
that target in the `Makefile` as the issue says:

```bash
python3 Scripts/<name>_test.py     # about 0.2 s
make <name>-audit                  # for example make type-name-audit, about 0.3 s
```

Measured 2026-12-24 on an Apple Silicon Mac with Python 3.14: `type_name_audit_test.py` took
0.2 s, `make type-name-audit` 0.3 s and `make python-imports-audit` 1.4 s. Run the full gate
below once before you push.

Before you push, run the full gate once:

```bash
make verify        # audits, lint, build, tests, coverage floor, offline audit
```

Changing only documentation (Markdown, `Docs/`, issue forms)? Run the checks a pull request runs
for it, which need Python only and no Xcode build:

```bash
make verify-static   # the same checks CI runs on every pull request, including links and spelling of claims
```

`make verify` is the pull request gate, not the first step: it runs far more than a first
change needs and takes longer. Open the pull request when it is green.

`make verify` is the full gate. Measured on an Apple M5 Pro (18 cores), a fresh clone takes about
15 minutes the first time, because it compiles everything, and about 2.5 minutes on a later run.
`make check` takes about 20 minutes the first time for the same reason and about 25 seconds after.
While you work, use the quick loop instead:

```bash
make check         # lint, build, and the tests of only the modules your branch changes
```

`make check` compares your branch with `origin/main` and does not replace `make verify`, which you
still run before you push.

To try the app itself:

```bash
make app           # builds and ad-hoc signs dist/Uttrflow.app
open dist/Uttrflow.app
```

The test suites that check this app against fixtures emitted by the backend service, which
is not open source, are skipped for you and say so when they are. They are the only part of
the suite you cannot run, they are not required for any change, and their
absence is reported rather than silently passing.

### From your first change to an open pull request

The quickstart gets you building. These steps take one small change the rest of the way.

1. **Claim an issue.** Pick one from the
   [good first issues](https://github.com/uttrflow/uttrflow-swift/labels/good%20first%20issue)
   and comment that you are taking it. See [Claiming an issue](#claiming-an-issue-and-what-claiming-it-guarantees-you).
2. **Fork first, then clone your fork.** `gh repo fork uttrflow/uttrflow-swift --clone` clones
   your fork as `origin` and adds the project as `upstream`. Run `make bootstrap` in it, as above.
3. **Branch from the latest `main`.**

   ```bash
   git fetch upstream
   git switch -c fix-short-name upstream/main
   ```

4. **Change only what the issue names**, with a test next to it. Check the rule file for your
   kind of change in [`AGENTS.md`](AGENTS.md).
5. **Run the check for your change.** Docs only: `make docs-audit` and `make disclosure-audit`.
   Anything else: `make verify`.
6. **Commit.** The subject is imperative, 72 characters or fewer, with no `fix:` or `feat:`
   prefix and no trailing period. The body is 2 to 4 lines on why. Do not add a `Co-Authored-By:`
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

   Make the title say what changed and where, for example `Add the retry page to Docs/README.md`.
   Put `Fixes #N` in the body. In the template, fill "How you tested it" with the commands you ran and what they
   printed, and paste your `make verify` result. Name any check you did not run.
8. **Wait for CI, then review.** CI must be green. If a check fails, fix it in a new commit. CI on a
   fork pull request has no secrets and a read-only token; [`Docs/ci-tiers.md`](Docs/ci-tiers.md#what-a-fork-pull-request-can-see)
   says what that means.
   After review starts, do not rebase or force-push; run `git merge upstream/main` to bring in
   new changes. Answer review comments within a day so the pull request does not go stale. A
   maintainer reviews and merges.

Stuck? Comment on the issue or the PR with the command and what it printed.

## Where to ask for help

| You want to | Go to |
|---|---|
| ask how something works, or whether an idea fits | [Discussions](https://github.com/uttrflow/uttrflow-swift/discussions) |
| ask about the issue you claimed | a comment on that issue |
| report a bug or a wrong dictation | an issue, using the template |
| report a security problem | [`SECURITY.md`](SECURITY.md), privately |

## How you are credited

Once your pull request is merged, your avatar joins the contributors wall in
[`README.md`](README.md#build-it-with-us), which GitHub builds from the contributor graph, and the
next release's [`CHANGELOG.md`](CHANGELOG.md) entry for your change names you by your GitHub
handle. Docs, tests and bug reproductions are credited the same way as code.

## Where is the code

![Map of the Uttrflow Swift modules under Sources/, in three lanes. Dictation: Audio, Speech, AI, Pipeline, Dictionary, Context, Input. Clipboard: Clipboard, History. AI suggestions: Predict, PredictStore, PredictCapture, LocalModel. Shared by every lane: Core, Settings, Permissions, Account, Diagnostics, UX. Sources/Uttrflow is the app target that wires them together.](Docs/media/where-is-the-code.svg)

Pick the lane for what you are changing, then read that module's page in
[`Docs/README.md`](Docs/README.md). Tests mirror `Sources/`: `UttrflowPipeline` is tested in
`Tests/UttrflowPipelineTests`.

## If the build or tests misbehave

An incremental test build can report an impossible mismatch after a type changes — for
example, `nil` not equalling `nil` after an enum case is added. Clear SwiftPM's build
products and run the full verification again:

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift package clean
make verify
```

If the failure remains after a clean run, investigate it as a real failure.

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

1. **Pick and claim an issue.** Start with an issue labelled
   [`good first issue`](https://github.com/uttrflow/uttrflow-swift/labels/good%20first%20issue)
   and read [`Docs/good-first-issue.md`](Docs/good-first-issue.md) before you start. Comment on
      the issue that you are taking it.
2. **Fork, and branch from `main`.** Short-lived branches, please — a branch that lives for
   weeks is a merge conflict being written slowly.
3. **Run `make verify` yourself before pushing a branch.** The pre-push hook runs the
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
4. **Open a pull request against `main`.** The [pull request template](.github/PULL_REQUEST_TEMPLATE.md)
   asks for what changed, how you tested it and your `make verify` result. CI runs on it. It must be green.
   A green pull request means the static checks passed on a Linux runner, about two minutes after
   the push. They need no secrets, so they run the same for a fork. The Swift build, unit tests and
   signed-bundle check run on macOS before a release, not on every pull request, so run
   `make verify` yourself. The corpus lane (`make eval`) runs only when the change touches
   what it reads. If a first pull request shows "Approve and run", a maintainer approves it
   within hours; later pull requests run without it.
5. **A maintainer reviews and merges.** Nobody can push to `main` directly, including the
   maintainer. What the reviewer checks, and the small fixes we make ourselves instead of sending
   your PR back, are in
   [`Docs/reviewing-a-first-pull-request.md`](Docs/reviewing-a-first-pull-request.md).

Small PRs get reviewed. Large ones get reviewed eventually. If you are planning something
substantial, open an issue first so you do not build something that then gets declined for
a reason that could have been said in a paragraph.

Once your pull request is merged, your GitHub handle is added to the contributors list in the
[README](README.md#build-it-with-us). Only the handle is listed, never a real name or email.

## Claiming an issue, and what claiming it guarantees you

![Issue labels: good first issue, help wanted, claimed](Docs/media/issue-labels.svg)

**Comment "I'll take this" on the issue and start. No approval needed, and it is yours.**
You do not need to wait for an answer.

What the claim buys you is specific, because a vaguer promise would be worth nothing:

- The issue gets the `claimed` label, and an assignee if GitHub will let us set one.
- **No maintainer works on it while it is claimed.** Not a smaller version of it, not "just
  the doc part", not as a side effect of a larger branch that happens to cross it.
- If a maintainer branch has to touch the same lines for an unrelated reason, we say so on
  the issue before pushing, not after.
- A claim lapses after two weeks of silence, and we ask on the issue before releasing it.

If we take a claimed issue anyway, that is a bug in how this project is run — please say so
on the issue, and it will be treated as one.

## What the code review is looking for

The full checklist, with the command for each line, is [`Docs/pr-review-checklist.md`](Docs/pr-review-checklist.md).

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

### What makes a pull request mergeable

Reviewers read the whole diff and check these eight things. Each is a yes or no.

1. **It closes one issue, and the PR body names it.** The diff does what that issue asks and
   nothing beside it; anything else you notice becomes its own issue.
2. **The change is in the file the issue names.** A docs-index row goes in the table in
   `Docs/README.md`, not at the end of the root `README.md`.
3. **Every link resolves from the file it is in.** A link written as `formatting-matrix.md`
   works from `Docs/` and breaks from the repository root.
4. **Every sentence you add matches the page or code it describes.** Open the target and
   compare; a description that says "in English and Hindi" fails if the page never mentions Hindi.
5. **A removal is backed by a repository-wide search.** Say in the PR that you searched for the
   name and found no other reference.
6. **A change in behaviour comes with a test that fails before it and passes after.** A change
   to docs or comments only needs none.
7. **`make verify` is green on the PR's checks.** A fork PR waits for a maintainer to start CI.
   A red check that never ran on a runner is not your change; say so and a maintainer reruns it.
8. **The branch is up to date with `main` and has no conflicts.** Bring `main` in with a merge,
   not a rebase, after review has started.

### Reply to a first pull request

For reviewers. The first reply goes out within two hours and says three things: thanks by name,
what happens next, and when to expect the review. Edit it to fit the pull request; never paste it
unchanged. [`Docs/agents/reviewing-first-prs.md`](Docs/agents/reviewing-first-prs.md) is the checklist
a first pull request is read against.

```text
Thanks for your first pull request, @<name>. <One specific, true sentence about what it does well.>

Next: I read the diff and the checks, then reply with a review within <one working day>. If
something needs changing I will name the file, the line and the rule, and ask for at most three
changes. Fork checks that wait for approval start once I approve them.

Questions in the meantime are welcome here.
```

After the merge, thank them by name again and add them to the changelog credits.

## Releases, and how quality is kept without a staging branch

There is one long-lived branch: `main`. A release is a **tag**, not a branch.

The gate is on the pull request, not after it: CI builds and runs the full suite against the
merge result before the merge is allowed, so there is no staging branch. A release candidate is
a prerelease tag such as `v26.0926.0-rc.1`; `v26.0926.0` ships it.

Full detail in [`RELEASING.md`](RELEASING.md).

## Reporting a bug

Use the issue templates. The one thing that helps most is what you expected versus what
happened — a transcript of the steps beats a description of the conclusion.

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
