# Writing a good first issue

A `good first issue` is a task written for someone who has never opened this repository. It
is inventory for them, not a work queue for maintainers: once it is open under that label,
no maintainer branch touches its lines (see "Claiming an issue" in
[CONTRIBUTING](../CONTRIBUTING.md)).

## File it from the form

Open a new issue and choose **Task for a contributor**. The form asks for the nine things
below, and the issue is not ready until each is filled in. Add the `good first issue` label
only after the checklist passes.

| Field | What goes in it |
|---|---|
| What changes, and why it helps | Two or three plain sentences, no jargon from inside the codebase |
| Verified against | The file and line that make the task true, and the short commit of `main` you checked them on. A docs task names the doc line and the code line it disagrees with |
| Files to touch | One path per line, with what changes there, including the test file |
| Steps | Numbered, concrete, naming existing code to copy the shape from |
| Expected result, exactly | The exact string, or file and line, quoted character for character. Never reworded in a later comment |
| Steps to check by hand | What to run or click, and what you should see |
| Test to add | Test file, test name and what it asserts |
| Done when | A command and its expected result |
| Time | The honest estimate for someone who knows Swift but not this repository |

## The checklist before the label

1. One change, one pull request, well under the 400-line limit in
   [agents/workflow.md](agents/workflow.md).
2. About 30 minutes. A task that needs half a day is `help wanted`, not `good first issue`.
3. Every file is named, and a path you wrote exists on `main` today. The "Verified against"
   commit is no more than a few days behind `main`, and `git log <commit>..origin/main --
   <file>` prints nothing for each file the task cites; if it prints a commit, re-read the
   lines and update the issue before anyone starts.
4. It needs no decision. A choice between two designs is a discussion first.
5. It builds and tests with `swift test --filter <TestCase>`, as in
   [CONTRIBUTING](../CONTRIBUTING.md); it does not need a microphone, an account or a
   release build.
6. It adds or changes a test, so the contributor sees a red-to-green result.
7. It touches no protected file and no gated limit
   ([agents/code-quality.md](agents/code-quality.md)).
8. Docs, translations of the README, accessibility labels and bug reproductions qualify the
   same way, as long as steps one to seven hold.

## After it is filed

Reply to the first person who asks for it the same day. Say the issue is theirs, add the
`claimed` label, and leave it alone until they are done or the claim lapses. When their pull
request merges, thank them by name on the thread.

## Checks

`make issue-template-audit` reads every form under `.github/ISSUE_TEMPLATE/` and refuses
wording that asks a reporter to name another product. `make issue-template-test` proves that
audit still catches what it was written for.
