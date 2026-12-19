---
name: deployment-pull-request
description: >-
  Rules, a description template and a checker for pull requests of the shopsys/deployment package: the branch, the
  commit subjects, the title, the description, the checks before opening, the link of the upgrade note, the CI check
  and the review threads. Use this skill whenever you open a pull request in this repository, write or rewrite a pull
  request title or description, prepare a branch for review (commits, tests, upgrade note) or answer or fix review
  comments of a pull request here, even when the request only says "push it" or "open a PR".
---

# Pull requests of shopsys/deployment

The repository is public (`github.com/shopsys/deployment`), its default branch is `main` and only maintainers merge.
A pull request is merged either squashed or by a merge commit (rebase merging is off).
Both take the title of the pull request as the subject of the commit on `main` and GitHub appends ` (#<number>)`; a merge commit also brings the commits of the branch to `main` as they are.
This file holds the rules, `templates/description.md` the skeleton of the description, `examples/description.md` a filled one and `scripts/check-pr.sh` checks the mechanical rules.
Everything about the documentation is in the `deployment-docs` skill and everything about the notes in `UPGRADE.md` in the `deployment-upgrade-notes` skill; neither is repeated here.

## What the skill may do

- On the branch of the pull request: commit, push, force push after a history rewrite, open the pull request, edit its title and description, reply to review comments. No question is asked for these.
- Never: merge a pull request, enable auto-merge, commit or push to `main` or change `main` in any other way, resolve a review thread unless the user asks for it.
- Before every commit and every push, run `git symbolic-ref --short HEAD`; stop and tell the user when it prints `main` or nothing.
- A force push is always `git push --force-with-lease origin <branch>` and the report says afterwards "force pushed `<branch>`" and why.
- Never run `kubectl`, `helm`, `kind` or anything else that talks to a cluster while preparing a pull request. The tests use the stand-in in `tests/lib/deploy-simulation/`.

## Branch

- The work happens on a branch in the main checkout, created from `origin/main`: `git fetch origin` and `git switch -c <branch> origin/main`. No worktrees.
- Name: `<initials>-<topic>`, the initials of the author in lowercase and one to four lowercase words joined by hyphens naming the feature, e.g. `ab-website-check-timeout`. Older branches use a slash (`ab/topic`), new ones the hyphen.
- When `origin/main` moved during the work, say so; rebase onto it only when a conflict or the user asks for it.

## Commits

- Subject: the style of the title below. A body is optional, plain text, and says why when the subject cannot.
- One logical change per commit. Before the first review a tidy history (code, tests, documentation) is welcome; after it the history is rewritten only when the user asks for it.
- Each commit adds only the upgrade note of its own change.
- A fix found by a review that belongs to one commit of the branch is `git commit --fixup=<that commit>`. A fix that belongs to no commit of the branch, or to several, is its own commit with a normal subject.
- Fixup commits stay while the review runs. `git rebase --autosquash origin/main` and a force push happen only when a tidy history is asked for. A merge commit would bring them to `main`, so the report says when an approved pull request still has fixup commits.
- No attribution: no `Co-Authored-By`, no `Claude-Session`, no "Generated with Claude Code", no session link, in commits or anywhere in the pull request.

## Title

- One lowercase sentence in the imperative saying what changes for projects, no final full stop. Names keep their case (`TTFB`, `RabbitMQ`, `Prometheus`, variables and file names as written), without backticks.
- No ticket prefix, no conventional-commit prefix (`feat:`), no ` (#<number>)`, no past tense.
- Examples from `main`: `add TTFB monitoring of selected pages by Prometheus probes`, `fix adding consumers to the kustomizations with bash 5.1 and older`, `report why the check of a running website failed`, `allow setting the images of nginx, RabbitMQ and the Redis exporter`.
- Not: `Added website check timeout`, `feat: website check timeout`, `Fix the website check.`

## Description

Copy `templates/description.md` to the scratchpad (never into the repository), fill it in and delete its comments.
Sections that do not apply are deleted, never left empty.

- **Above the rule**, for the human reviewer, about 10 to 20 lines: one paragraph saying what the pull request does and why, `**Changes**` with a short list, `**For existing projects**` saying what changes for them (or that nothing does). A pull request that builds on another open one has one line under the paragraph: `Builds on #<number>, its commits are the first <n> of this branch.`
- **Below the rule** (`---`), one `<details>` block with the summary `Details for AI-assisted review`: design decisions and rejected alternatives, how the tests were run and their result, what is verified and what is not, conflicts with other open pull requests, places in the code that look wrong and are not changed here, what is deferred. Short too: facts, no story of how the work went.
- Never in it: commit hashes (a rebase invalidates them), internal labels (task numbers, review rounds, names of agents or sessions), names of customers, customer projects or people, real hostnames, credentials, URLs with credentials. Log lines come from the test scenarios, which use `example.com`.
- A place in the code that looks wrong and is not fixed goes into the details block, never into the documentation.
- Language: English and the language rules of `deployment-docs` (plain sentences, no em or en dashes, no filler words). Code, variables and files in backticks. No `@login` unless that person is meant to be notified.
- The description says what the branch contains now. After review fixes, update the parts whose facts changed.

## Before opening

1. Check the branch: `git symbolic-ref --short HEAD` is not `main`, `git status` shows only files of the change, and the diff has no debug output (`set -x`, temporary `echo`), commented-out code or scratch files.
2. Run the tests and read the result:

   ```bash
   docker run --rm --user "$(id -u):$(id -g)" -v "$(pwd)":/workspace -w /workspace shopsys/kubernetes-buildpack:2.0 ./tests/run-tests.sh
   ```

3. Regenerate expected files with `--update` (see `tests/README.md`) only for an intended change of the output, then read `git diff -- tests/scenarios` line by line: every changed line has to follow from the change.
4. A change of a feature, a variable, a check or a message has its pages updated by the `deployment-docs` skill, and `.claude/skills/deployment-docs/scripts/check-docs.sh` prints nothing about the changed files.
5. `UPGRADE.md` gets a note only when a project has to do or may do something, written by the `deployment-upgrade-notes` skill. Until the pull request exists, its top-level bullet ends without the link.
6. Look for overlapping open pull requests: `gh pr list --state open --json number,title,files`. Name the overlaps in the details block.
7. Write the title and the description, then run `scripts/check-pr.sh --title "<title>" <description file>` and fix every problem it prints.

## Opening

1. Push: `git push -u origin <branch>`.
2. Open against `main`, also for a pull request that builds on another one (the `Tests` workflow runs only for pull requests into `main`):

   ```bash
   gh pr create --repo shopsys/deployment --base main --head <branch> --title "<title>" --body-file <description file>
   ```

3. Add the link to each top-level note of `UPGRADE.md` this pull request adds, at the end of its bullet: `([#<number>](https://github.com/shopsys/deployment/pull/<number>))`.
4. Commit the link: amend when the note is in the last commit, otherwise `git commit --fixup=<commit of the note>`. Before the first review the fixup may be folded by `git rebase --autosquash origin/main`.
5. Push; after an amend or a rebase that is `git push --force-with-lease origin <branch>`. Run `scripts/check-pr.sh --pr <number>`.
6. Wait for the check `Test Kubernetes Manifests`: `gh pr checks <number> --watch`. When it fails, read `gh run view <run id> --log-failed` and name the failing scenarios.
7. Report: the URL, the state of the check (a failure said plainly), what is not verified, and any force push with its branch.

## Review comments

1. Read every thread, from people and from bots, with its state:

   ```bash
   gh api graphql -F owner=shopsys -F repo=deployment -F number=<number> -f query='query($owner:String!,$repo:String!,$number:Int!){repository(owner:$owner,name:$repo){pullRequest(number:$number){reviewThreads(first:100){nodes{id isResolved path line comments(first:20){nodes{databaseId author{login} body}}}}}}}'
   ```

2. Each unresolved thread is either fixed (a fixup commit or its own commit, see Commits) or answered with the reason why not.
3. Run the tests and `scripts/check-pr.sh` again, push, then reply in the thread with what changed or why nothing did: `gh api repos/shopsys/deployment/pulls/<number>/comments/<comment databaseId>/replies -f body='<reply>'`.
4. Update the description where its facts changed: `gh pr edit <number> --body-file <description file>`.
5. Resolve a thread on GitHub only when the user asks for it.

## The checker

`scripts/check-pr.sh [--base <ref>] [--pr <number>] [--title "<title>"] [<description file>]`, run from anywhere in the repository, changes nothing and does not fetch.
It checks the branch (not `main`), `git diff --check`, the commit subjects and their attribution trailers (`fixup! ` subjects are accepted), the links of the top-level notes the branch adds to `UPGRADE.md`, the output of `check-docs.sh` for the changed files, and the description: the rule, one details block with its summary, no template comments, no commit hashes, no attribution, no dashes, no URLs with credentials.
Lines starting with `note:` need a look and do not fail it. Judgement is not checked: whether the text is true, short and public.
