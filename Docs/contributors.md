# Contributors data

`Docs/contributors.json` lists everyone with a merged pull request named in `CHANGELOG.md`.
The contributors page on the website reads it at build time; nothing is looked up when a visitor
opens the page.

## How it is produced

`Scripts/generate-contributors.py` takes every `#NNNN` in `CHANGELOG.md` and asks the public
GitHub API (`GET /repos/uttrflow/uttrflow-swift/pulls/NNNN`) about it. It keeps merged pull
requests and records, per person: `login`, `profileUrl`, `avatarUrl` and
their `prs` (`number`, `title`, `url`, `version`, `mergedAt`), newest first. People are ordered by
their first merge.

- **Issue numbers and unmerged pull requests** are skipped. Their numbers go in
  `skippedPullRequests` so a rerun does not ask again.
- **Bots** (account type `Bot`, or a login ending in `[bot]`) are left out.
- **Outside contributors only.** Pull requests from the repository's owner, members and
  collaborators, as GitHub reports their association, are skipped. The rule is the one
  `Scripts/contributor_credits.py` applies for the changelog credits.
- **Opting out:** put a login on its own line in `Scripts/contributors_exclude.txt`. That person
  is never written to the file.
- Only the login, profile URL and avatar URL are kept. There are no display names or emails, and no timestamps in the output, so
  running the script twice on the same changelog gives an identical file.

## The README block

The same run rewrites the `## Contributors` section of `README.md` between
`<!-- contributors:start -->` and `<!-- contributors:end -->`: a count, a row of 32 px avatars
(newest first, each linking to the profile, `alt` set to the login), and the same people as a
linked list of logins under "All N names" for screen readers and text-only readers. Past 300
people the avatar row shows the latest 150 and the list still names everyone. Only logins and
public avatar URLs are written. Do not edit the block by hand; `--check` fails when it is stale.
Optional credit for non-code help goes in the `CHANGELOG.md` entry, with the PR number, so the
script finds it.

## Running it

```bash
GITHUB_TOKEN=$(gh auth token) ./Scripts/generate-contributors.py          # update the file
./Scripts/generate-contributors.py --check                                # exit 1 if it is stale
python3 Scripts/generate_contributors_test.py                             # unit test, no network
```

`GITHUB_TOKEN` is optional. Without it the API allows 60 requests an hour, which is too few for a
first run; with it, a first run takes a few minutes and later runs only ask about new numbers.
The test replays a recorded response (`Scripts/fixtures/contributors_api.json`, invented logins).
