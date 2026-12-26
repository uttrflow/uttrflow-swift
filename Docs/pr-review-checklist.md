# What a reviewer checks in a pull request

A reviewer reads the diff, not the description. This page is the list they work through, so you
can run it on your own change before you push. Every line names the command that checks it;
the rules behind them are in [AGENTS.md](../AGENTS.md) and [code-quality.md](agents/code-quality.md).

## Before you push

| Check | Command | Pass |
|---|---|---|
| The whole gate is green on your branch, merged with fresh `origin/main` | `make verify` | exits 0 |
| The diff holds only files the task needs | `git diff --stat origin/main` | no reformatting or renames outside your lines |
| The change is one logical change | `git diff --shortstat origin/main` | at most 400 lines, excluding generated files, baselines and `Docs/` |
| Commits build, with no `fixup!` or `squash!` | `git log origin/main..HEAD --format=%s \| grep -c -E '^(fixup\|squash)!'` | prints 0 |
| Nothing private in the text you wrote | `python3 Scripts/disclosure_audit.py --range origin/main..HEAD` | exits 0 |

## What the reviewer looks for

1. **It fixes what the issue reported.** The pull request links the issue, and the change
   addresses that behaviour, not a neighbouring one.
2. **A test that fails without the change.** A bug fix shows the new test failing on the old
   code and passing on the fix. Test names are sentences describing the behaviour, and a case
   sits beside the others for that behaviour
   ([what the review looks for](../CONTRIBUTING.md#what-the-code-review-is-looking-for)).
3. **The root cause, not the symptom.** One implementation per capability: a question the code
   already answers (`MeaningPreservationGuard.sameForm`, `WordErrorRate.measure`) is called,
   not rewritten. See [Single source of truth](agents/code-quality.md#single-source-of-truth-dry--non-negotiable).
4. **The change sits where the seam already is.** It lives in the module that owns the
   question and adds no import the layering audit refuses (`make layering-audit`).
5. **No baseline rises.** The comment, loose-match, closed-list and string audits may fall and
   never rise. A new coverage exclusion states its reason.
6. **Comments are one line, in the present tense.** History and measurements go on a
   `Docs/` page (`make comment-audit`).
7. **No new dependency or workflow** without an agreed issue, in its own pull request
   ([dependencies](agents/code-quality.md#dependencies)).
8. **The data stays on the Mac.** Nothing opens a connection on the dictation path
   (`make offline-audit`) and no fixture holds a real email or address (`make pii-audit`).
9. **The evidence matches the change type.** A recognition or clean-up change names the
   `make bakeoff` score before and after; a visible change has a released design page and
   passes `make design-audit`; an input or insertion change shows a real application. The full
   table is in [workflow.md](agents/workflow.md#evidence-each-change-type-needs).
10. **The description says what was not run**, and why.

## What gets a change sent back

- A description that claims a test and a diff that has none.
- A check loosened, skipped, or a baseline raised to make the pull request pass.
- A behaviour change inside a refactor, or an existing assertion edited to fit new output.
- A guard that errs toward accepting wrong output, with no test for the empty or boundary case.
- Reformatting or renames mixed into a fix.

## After you open it

CI runs `make --keep-going verify` and builds the app bundle; `gh pr checks` shows 0 failing
and 0 pending before review starts. Address review comments with new commits and bring in
`main` with a merge: do not rebase, amend or force-push once review has begun. The step-by-step
is in [workflow.md](agents/workflow.md#how-a-pull-request-lands).
