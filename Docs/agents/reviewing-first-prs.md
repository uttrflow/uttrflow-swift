# Reviewing a first-time contributor's pull request

For the reviewer. A first pull request is reviewed to the same bar as any other and in a kinder voice. The rules themselves live in `AGENTS.md`, [workflow.md](workflow.md) and [code-quality.md](code-quality.md); this page says what to look at, in what order, and how to say it.

## Tone

1. **Thank them by name in the first line**, for the pull request and not only for the code.
2. **Say what works before what does not.** One specific, true sentence, not praise in general.
3. **Ask for at most three changes per round.** Group the rest as "optional, can be a follow-up".
4. **Every requested change names the file, the line, the rule and what a passing version looks like**, with a link to the rule.
5. **Explain the why in one sentence.** Do not cite a gate by name alone.
6. **Offer the fix when it is small.** "Want me to push this one-line change to your branch?" beats a second round trip. Never push without asking.
7. **Reply within two hours; finish the first review the same day.** Silence loses contributors faster than a rejection does.
8. **Never say "just", "obviously" or "as per the docs".** If the docs were unclear, that is a docs issue: file it.
9. **A change you will not take is declined with the reason and a pointer to what would be accepted.** Do not leave it open.

## What to check, in order

| # | Check | How |
|---|---|---|
| 1 | The pull request fixes the issue it links, and the issue is claimed by the author | read the issue, then the diff |
| 2 | One logical change, 400 changed lines or fewer | `gh pr diff <n> --stat` |
| 3 | The diff holds only files the task needs; no unrelated reformatting | read the file list |
| 4 | The pull request body names the commands run and their results | read the body |
| 5 | New behaviour has a test that asserts something a person cares about; a bug fix has a test that fails before and passes after | read the test, not its name |
| 6 | Comments are one line, in the present tense | `make comment-audit` result in CI |
| 7 | No personal data, secrets or private-conversation text in fixtures, comments or the body | read the diff; `make pii-audit` and `make disclosure-audit` in CI |
| 8 | No new dependency, workflow or protected-file change without an agreed issue | `Package.swift`, `.github/` |
| 9 | `gh pr checks` shows 0 failing and 0 pending | wait; a running check is not a pass |
| 10 | Anything the user sees follows `Design/released/` | [design.md](design.md) |

A first pull request often comes from a fork. Fork CI must run and pass; if it needs approval to start, approve it first.

## Common first-pull-request misses

- Multi-line comments or comments describing history.
- A test named for an issue number (`make test-name-audit`).
- A fixture with a real-looking email or address; use `example.com` and invented streets.
- Rebase or force-push after review; bring in `main` with a merge instead.
- Formatting changes outside the lines the task changes.

## Before you merge

1. All review threads resolved; one approving review from someone other than the last pusher.
2. Branch is up to date with `main`.
3. Merge, delete the branch, close the linked issue.
4. Comment with a thank-you by name, and tell `community` so the contribution is credited.
