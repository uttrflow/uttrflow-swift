# Reviewing a pull request from an outside contributor

A first pull request is a stranger's evening. The goal is a merged change or a clear, kind
path to one. The bar is the same as for any change (`AGENTS.md`, [workflow.md](workflow.md));
this page is the order to check it in, so a review is quick and the author never has to ask
what to do next.

## Reply first

1. Reply on the pull request, thanking the author by name, before reading the diff in depth.
2. Say what happens next and who does it, in one sentence.
3. A contributor who has waited a day for a first reply is more likely to leave than one whose
   change needs rework, so the reply does not wait for the full review.

## Check in this order

| # | Check | Command or place | Pass |
|---|---|---|---|
| 1 | The pull request closes an issue, or says why none exists | PR description | linked issue, or a stated reason |
| 2 | The issue was unclaimed, or claimed by this author | issue assignee and comments | 0 other claimants |
| 3 | The change does what the issue asked | `gh pr diff <n>` | the diff, not the description, matches |
| 4 | Checks are green; a fork run waits for approval to start | `gh pr checks <n>` | 0 failing and 0 pending |
| 5 | A new or changed behaviour has a test that fails without the fix | the diff | one such test |
| 6 | The diff holds only what the task needs | `gh pr diff <n> --stat` | 0 unrelated reformatting or renames |
| 7 | No personal data, secret, or reference to a private conversation in text or fixtures | `make pii-audit`, `make disclosure-audit` | both exit 0 |
| 8 | No new dependency, workflow, or protected file without an agreed issue | `Package.swift`, `.github/` | none, or the issue is linked |
| 9 | The `Docs/` page for the changed module still tells the truth | `make docs-audit` | exits 0 |
| 10 | User-visible text and screens follow `Docs/agents/design.md` | `make design-audit` | exits 0 |

Check 4: a first-time contributor's workflow run needs a maintainer to approve it. Approve it
once the diff has no change to `.github/`, `Scripts/` or `Makefile`; otherwise read those
files first.

## Say it kindly and specifically

1. Start with what works.
2. One request per comment, naming the file and line, what to change, and why.
3. Mark each comment as required or optional. Only required ones block the merge.
4. Link the rule instead of restating it, and give the command that checks it.
5. Never ask for a rebase or an amend after review; tell the author to merge `main` into the
   branch (`AGENTS.md`, "Never").
6. If the change is fine but small and mechanical to finish (a missing test line, a typo in a
   comment), say so and offer to push it to the branch, with the author's consent.

## Decide in one pass

| Outcome | What to do |
|---|---|
| Merge-ready | Approve, merge, then thank the author by name and say which release carries it |
| Needs rework | List the required changes in one comment and promise a re-review the same day the author pushes |
| Right idea, wrong place | Say where it belongs and link the module page; offer to help move it |
| Should not exist | Say why in one honest paragraph and what would change the answer; keep the thanks |
| Security or data-loss concern | Stop; follow `SECURITY.md` and do not discuss it in public |

## After the merge

1. Confirm the linked issue closed and the branch is deleted.
2. The author appears in `CHANGELOG.md` under the release that ships the change.
3. If the author's pull request was small and went well, point them to the next open
   `good first issue`.
