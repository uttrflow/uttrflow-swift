# CI questions from contributors

What runs when you open a pull request from a fork, why a check may be waiting, and how to
run it again. Which gate belongs to which tier is in [ci-tiers.md](ci-tiers.md).

## What runs on my pull request?

Every pull request into `main` starts these checks, none of which needs a secret:

| Check | What it looks at |
|---|---|
| `make verify` | The static checks and audits, on a Linux runner |
| `make eval` | The corpus lane, compared with the commit your branch starts from |
| `Review new dependencies` | Licences and known problems in any dependency you add |
| `Release notes render before a tag`, `Nothing private to building this`, `The workflows say what they mean`, `No typos outside the fixtures`, `Links still resolve` | Repository hygiene |
| `No secrets in the history`, `The CI is not itself a hole`, `No known-vulnerable dependencies` | Security |

`make verify (full)` shows as skipped on a pull request. It needs a macOS runner and runs on
demand before a release, so a skipped line there is expected, not a failure.

## Why does a check say "Waiting for approval"?

GitHub holds the workflows of a pull request from a first-time contributor until a maintainer
approves the run. This protects the repository: a fork's workflow file is code that would
otherwise run on our runners. Nothing is wrong with your branch. Once a maintainer approves,
your later pushes to that pull request normally start on their own.

If the run has waited more than a working day, say so in a comment on the pull request.

## Do I need a secret or a token?

No. A fork's pull request has no access to repository secrets and a read-only token, so no
check depends on either. A check that asks for one is a bug in the workflow; open an issue.

## How do I run a check again?

- **Push a commit.** A new push supersedes the old run for that branch.
- **Run it locally first.** `make verify` is the same gate the static job runs. `make hooks`
  installs the pre-push check.
- **Re-run from the pull request.** "Re-run" buttons on the Checks tab need write access to
  the repository, so a fork author usually cannot press them. Ask in a comment and a
  maintainer will.
- **Do not push an empty commit** just to retry: it cancels the run that was in progress.

## A check failed and my change did not touch that area

Open the failing check's log and read the first error, not the last. If the same check fails
on `main`, it is not your change; say so in a comment. If `make eval` reports a scorecard
change, it names the cases that moved: either the change is intended and you say so in the
pull request, or it is a regression to fix.

## Why does the macOS gate not run on my pull request?

macOS runners cost far more than Linux ones and the full gate takes the longest. It runs
before a release instead, so a maintainer may find something after merge that the pull
request did not show. That is a maintainer's job to fix, not yours.
