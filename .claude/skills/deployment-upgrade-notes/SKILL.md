---
name: deployment-upgrade-notes
description: >-
  Rules for the upgrade notes in UPGRADE.md of the shopsys/deployment package: whether a change needs a note, what a
  note holds, how long it may be, how a breaking change is marked and how a new version section is opened. Use this
  skill whenever you add, shorten, review or reword a note in UPGRADE.md, decide whether a change needs one, or open a
  new `## Upgrade from v<old> to v<new>` section, even when the request only says "add the upgrade note". The pages a
  note links: `deployment-docs`. The pull request link, commits and `scripts/check-pr.sh`: `deployment-pull-request`.
---

# Upgrade notes of shopsys/deployment

A note tells a project upgrading the package what to do, and links the page that explains the rest.
The rules of the pages a note links (`diff` blocks, wording, vocabulary, example values) are in the `deployment-docs` skill, the pull request link and the commits in the `deployment-pull-request` skill; neither is repeated here.
`examples.md` holds before and after pairs.

## Does the change need a note?

A note exists only when a project has to do something or may want to do something.

| Change | Note |
| --- | --- |
| A new part or feature a project adopts by a change of `deploy-project.sh` | Yes, with the `diff` block |
| A variable the project may want to set, with a default that keeps the behavior | Yes, one line and the link |
| A removed or renamed variable, part or file, or a behavior a project has to react to | Yes, marked breaking |
| A fix in a file projects usually copy (`deploy/functions.sh`), where a copy stays broken | Yes, only `if your project has its own copy of <file>, update it` |
| A change of a manifest or a config file of the package that projects override (`kubernetes/`) | Yes, only `if your project overrides <file>, take over the changes of the pull request` |
| A bug fix, a version bump of an image or a tool, a security fix that changes nothing in the project | No |
| Refactoring, tests, documentation, wording of a message, a change of the internals of a part | No |
| A new requirement of an optional feature on the cluster or the deployment account | No, it is in the `Cluster requirements` of the guide |
| A check or an error state of a new feature | No, it is in the guide and in `deployment-checks.md` |

## Form

````markdown
- <what changed, lowercase, no final full stop>, see [<Title>](docs/guides/<page>.md) ([#<number>](https://github.com/shopsys/deployment/pull/<number>))
  - add <what> to `deploy-project.sh`:
    ```diff
    + <line>
    ```
  - <what the project may fill in, one short example>
  - <at most one warning about something easy to get wrong>
````

- A top-level bullet is at the start of the line, a sub-bullet is indented by 2 spaces, a `diff` block by 4 spaces under its bullet. No third level.
- The first line says what changed in one clause and links the page by its path `docs/<group>/<page>.md`. The link text is the title of the page, or of a `###` task when the note is only about that task.
- When the action is the whole note, the first line is the action, as in the note of #90: set `CONFIG_DIRECTORY` if your application keeps its configuration elsewhere than in `config/`.
- Sub-bullets are imperative and addressed to the project: `add`, `set`, `remove`, `move`, `update`.
- A `diff` block follows the rules of `deployment-docs`.
- The link of the pull request ends every top-level bullet. It is added when the pull request exists, see `deployment-pull-request`.

## What a note holds

1. What the project adds or changes in `deploy-project.sh` or in its files under `orchestration/`, as a `diff` block.
2. What it may fill in to use the feature, as one short example.
3. At most one practical warning about something easy to get wrong, not a check, not an error state.
4. `if your project has its own copy of <file>, update it`, when the change is in a file projects copy.
5. `if your project overrides <file>, take over the changes of the pull request`, when the change is in a manifest or a config file projects override. Do not list the changes: the pull request shows them.

Never write what is obvious for a project built on the package, such as a requirement every such project already meets (`php` in the application image, the port PHP-FPM listens on). Every project starts from the package and changes only pieces of its configuration.

Everything else is in the page behind the link: permissions of the deployment account and other requirements of the cluster, restrictions to an environment, optional variables and switches, checks and error states, edge cases, how it works inside, reasons, benefits, and sentences such as "nothing changes for projects that ...".

## Length

- Typical: one top-level bullet with one to three sub-bullets.
- Hard upper bound: four lines per note without `diff` blocks (the bullet and three sub-bullets). The merged note of #70 has four. A note that needs more explains something its page should explain: cut it and extend the page.
- The test for every sentence: would a project do something different after reading it? If not, delete it. If it explains, check that the page holds it, then delete it.

## Language

- Plain, imperative or present tense, one sentence per bullet, no final full stop, no praise, no ticket numbers.
- The language rules of `deployment-docs` apply (dashes, filler words, vocabulary, names, example values). A note also has none of the history words `now`, `new` and `no longer`.

## Breaking changes

A change is breaking when the deployment of a project fails or behaves differently without the action.
`UPGRADE.md` has no marker for it yet. This is a proposal: start the bullet with `**Breaking:**`, then the text as usual, for example `- **Breaking:** the part `x.sh` is renamed to `y.sh`, ...`.
The pull request link stays at the end. Add no other bold text to a note.

## Order and sections

- The open section is the first one under `## How to Upgrade`, the one whose target version has no tag (`git tag --list 'v<new>'` prints nothing). A note goes at the end of it, in the order the pull requests are merged.
- When every section is tagged, open one above the first: `## Upgrade from v<last tag> to v<new>`, a blank line before and after, the notes below it. The new version is decided by the maintainers: a patch for fixes with a note, a minor for features, a major for a breaking change. Say which you chose.
- Each commit adds only the note of its own change. Sections of released versions are not edited, except to repair a link.
- A page of a feature that gets its note has the `**Since**` row of the same version, see `deployment-docs`.

## Before you finish

1. Apply the test of the Length section to every sentence, and confirm that every statement is true and every fact the note drops is on the page.
2. Run `.claude/skills/deployment-docs/scripts/check-docs.sh`: it checks the links of `UPGRADE.md` (that the pages and sections exist).
3. Run `.claude/skills/deployment-pull-request/scripts/check-pr.sh`: for the notes the branch adds it checks the dashes, the history and filler words, the third level, the four lines, the language of the fences and the link.
