# Reviewing a first pull request

A first pull request is the most fragile one this project gets. The reviewer's job is to get it
merged, not to find the reason it cannot be. This page says what a reviewer checks, what the
reviewer fixes without asking, and how the feedback is written. The contributor-facing version
is "How a change gets in" in [CONTRIBUTING](../CONTRIBUTING.md).

## What the reviewer checks

Read the diff, not the description (`gh pr diff <n>`). Each check has one answer.

| Check | How | Pass |
|---|---|---|
| The change fixes the issue it links | read the issue, then the diff | the diff does what the issue asks and nothing else |
| Scope | `gh pr diff <n> --stat` | 0 files the issue does not need; 0 reformatting or renames outside the changed lines |
| A test pins the behaviour | read the test files in the diff | a new or changed test fails without the fix; its name is a sentence |
| CI is green | `gh pr checks <n>` | 0 failing and 0 pending checks; a fork PR runs the same checks |
| `make verify` passes | the CI result; run locally only to see a number the log hides | exits 0 |
| The rule files are followed | [code-quality.md](agents/code-quality.md) and, for anything visible, [design.md](agents/design.md) | 0 violations the gates do not already catch |
| Public text is clean | `make disclosure-audit`, `make pii-audit` | exits 0; 0 real names, emails or addresses in fixtures |

A change to `Sources/UttrflowInput/`, to secrets or entitlements, or to network reach is not
merged on this checklist alone; it also gets the review its own area needs.

## What the reviewer fixes without sending it back

A round trip costs a first-timer a day and sometimes the contributor. A fix of one or two lines
that changes no behaviour is made by the reviewer, pushed to the contributor's branch when
"Allow edits from maintainers" is on, and named in the review:

- a typo or wording slip in a comment, doc or string;
- a comment of several lines that should be one;
- a test name that is not a sentence;
- a missing entry in a `Docs/README.md` index or in the changelog;
- formatting that `make format` rewrites;
- a merge from `main` to clear a conflict in a file the PR does not own.

The reviewer says what was changed, in one line, so the contributor learns the rule.

## What goes back to the contributor

- the fix is wrong, or fixes a different problem than the issue describes;
- there is no test, or the test passes without the fix;
- the diff touches files the issue does not need;
- a gate fails for a reason that needs a decision, not a rewrite;
- a new dependency, workflow or protected file was added without an issue that asked for it.

Each of these names the file and line, which rule it breaks, and what a passing version
looks like. "Needs more tests" is not a review.

## How feedback is written

- Start with what works, in one sentence that names the specific thing.
- Give the smallest next step first. If three things are wrong, say which one blocks the merge.
- Link the rule that explains the request instead of restating it.
- Say "we" for the project's rules, never "you should have".
- One review comment per issue found, not one long essay.
- Reply the same day. A first PR that waits is how a contributor is lost.

## When it merges

Squash-merge, delete the branch, close the linked issue, and thank the contributor by name on
the pull request. A first merged contribution is credited in `CHANGELOG.md`.
