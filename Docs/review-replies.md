# Review replies for first pull requests

Five short replies a maintainer can paste and adapt when reviewing a contributor's pull request.
Each one says what is wrong or right, names the next step and keeps the tone kind. Replace the
text in angle brackets, and add one specific thing you liked about the change before you send.

The rules the replies point to are in [CONTRIBUTING.md](../CONTRIBUTING.md) and
[agents/workflow.md](agents/workflow.md).

## Needs tests

> Thanks for this, <name>. The change reads well. Before I can merge it I need a test that fails
> without it and passes with it, so the behaviour stays fixed after the next refactor.
>
> Add the case beside the existing tests for `<behaviour>` in `Tests/<Module>Tests/`, and name it
> as a sentence that says what the code now does. Then run `swift test --filter <TestCase>` to
> check it, and `make verify` before you push. Ask here if you are unsure where it belongs.

## Needs `main` merged in

> Thanks, <name>. `main` has moved and the branch is behind it, so the checks cannot say the
> merge result is green yet.
>
> Please bring `main` in with a merge, not a rebase, and push the result:
>
> ```bash
> git fetch origin
> git merge origin/main
> ```
>
> Use the remote that points at this repository if you are working from a fork. Rebasing and
> force-pushing a branch under review hides what changed since my last look, so please avoid it.
> If the merge shows conflicts you are unsure about, say so and I will help.

## Ready to merge

> This looks good to me, <name>. The change is small, the tests pin the behaviour, and the checks
> are green. Merging now.
>
> Thank you for the contribution. Your name goes into the credits with the next release.

Before you send it: `gh pr checks <number>` shows 0 failing and 0 pending checks, and the branch
is up to date with `main`.

## Scope too big

> Thanks for the work on this, <name>. It does more than one thing, so I cannot review it as one
> change, and a problem in one part would hold up the rest.
>
> Could you split it into pull requests that each do one thing and each pass `make verify`? A
> good first cut is `<first part>` on its own, then `<second part>`. The limit is 400 changed
> lines, not counting generated files, baselines and `Docs/`. Keep this branch as it is, and
> open the first piece from it when you are ready. If you would rather not split it, tell me and
> we can agree on a smaller first step.

## Thanks

> Thank you for opening this, <name>. Your first pull request here is a real help. I will review
> it today and tell you what, if anything, needs to change.
>
> While you wait, `make verify` is the check CI will run, so running it yourself on the branch
> saves a round trip.

Use this one for the first reply, ahead of the full review, so a new contributor is never left
without an answer.
