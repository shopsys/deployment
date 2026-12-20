---
name: deployment-docs
description: >-
  Rules, page templates and a checker for the documentation of the shopsys/deployment package: README.md (the index)
  and the pages in docs/ (getting started, guides, reference). Use this skill whenever you create or edit README.md or
  anything under docs/, and whenever a change adds or changes a feature, a variable, a part in deploy/parts/, a check,
  a message printed by the deployment or a resource it deletes, even when the request does not mention documentation:
  such a change is finished only when its pages follow these rules; a change of the internals of the package that
  a project does not configure gets no page. Upgrade notes in UPGRADE.md: see
  `deployment-upgrade-notes`. Commits and pull requests: see `deployment-pull-request`.
---

# Documentation of shopsys/deployment

The documentation is plain Markdown read on GitHub, without a site generator.
Every page has the same layout, headings, tables and wording, so a reader who knows one page knows them all.
This file holds the rules, `templates/` holds the skeletons to copy and `scripts/check-docs.sh` checks the mechanical rules.

## Layout

| File | Title | Contents |
| --- | --- | --- |
| `README.md` | Kubernetes deployment of Shopsys Platform | what it is, what is deployed, quick start, index of the documentation |
| `docs/getting-started/overview.md` | Overview | what the package deploys, how a deployment runs, terms |
| `docs/getting-started/installation.md` | Installation | installation, GitLab CI, CI/CD variables, first deployment |
| `docs/getting-started/deploy-project.md` | Structure of deploy-project.sh | the declarations, the parts and their order |
| `docs/guides/domains.md` | Add and remove domains | domains, launching only some of them |
| `docs/guides/access.md` | Restrict access to the domains | HTTP auth, IP whitelist, MCP ingress |
| `docs/guides/environment-variables.md` | Pass environment variables to the containers | variables of the containers, custom variables |
| `docs/guides/components.md` | Configure the components | switching off the Storefront, RabbitMQ, Gotenberg; images; RabbitMQ management |
| `docs/guides/cron.md` | Add cron instances | cron instances |
| `docs/guides/consumers.md` | Declare consumers | `DEFAULT_CONSUMERS`, `deploy/consumers.yaml` |
| `docs/guides/consumer-autoscaling.md` | Autoscale consumers by queue backlog | scaling by backlog, scaling to zero |
| `docs/guides/autoscaling.md` | Autoscale PHP-FPM and the Storefront | autoscalers of PHP-FPM and the Storefront |
| `docs/guides/customizing-manifests.md` | Customize the manifests | patches, additional resources, overridden manifests |
| `docs/guides/ttfb-monitoring.md` | Monitor the time to first byte | probes, taking over existing ones |
| `docs/guides/cloudflare.md` | Serve the domains through Cloudflare only | refusing requests that bypass Cloudflare |
| `docs/guides/slack-notifications.md` | Notify Slack about deployments | Slack messages at the start and the end |
| `docs/guides/node-placement.md` | Run background jobs on selected nodes | taints and labels of nodes |
| `docs/reference/variables.md` | Variables | every variable in one place |
| `docs/reference/deployment-checks.md` | Deployment checks | what the deployment checks and how it ends |
| `docs/reference/leftover-resources.md` | Resources that are no longer deployed | what stays in the namespace, what is deleted |

- `UPGRADE.md`, `tests/README.md` and `docs/images/` stay where they are. There is no `docs/README.md`: the index is the `## Documentation` section of `README.md`, one line per page.
- Getting started is read once, in order. A guide covers one task area of a project developer. Reference pages are for lookup.
- File names are lowercase words joined by hyphens, named after the feature (a noun), with `.md`. Images are `docs/images/<page>-<what>.png`.
- Titles of guides say what the reader achieves (imperative), titles of the other pages are nouns. The title is also the link text everywhere.

## Where new content goes

A page exists for what a project sets up, decides or has to react to in the log. A change of how the package works inside (probes, timeouts, how a pod stops, defaults of the manifests, the order of the steps) gets no page and no section; its upgrade note is all it needs. Do not write a page for every part of the deployment. When it is unclear whether a change deserves a page, ask before writing one.

1. A new option or behavior of a feature that has a guide goes into that guide.
2. A new feature gets a new guide when it has its own setup (a variable, an array, a part or a file) and its own checks or cluster requirements. Otherwise it becomes a `###` task under `## Setup` of the closest guide.
3. Every new or changed variable, check and left behind or deleted resource also goes into its reference page.
4. A new part, or a change of the order of the parts, goes into `deploy-project.md`. A new component or stage goes into `overview.md`.
5. Never add a directory under `docs/` or another kind of page. `README.md` gets only the index line of a new page and a bullet of `## What is deployed` for a new component.

## Pages

Copy a skeleton and delete its comments: `templates/guide.md`, `templates/getting-started.md`, `templates/reference.md`, `templates/readme.md`.
Sections that do not apply are left out, never left empty. The order never changes and no other `##` headings are added.

- **Every page in `docs/`**: the first line is the breadcrumb `[Documentation](../../README.md#documentation) / [<Group>](../../README.md#<group>)` (Group is `Getting started`, `Guides` or `Reference`), then `# <Title>`, then one to three sentences, and `## Related pages` is the last section.
- **Guide**: intro, the at a glance table, `## Setup`, `## Options`, `## What happens during the deployment`, the `Cluster requirements` block, edge case blocks, `## Related pages`. A guide with several tasks has one lead-in sentence naming the tasks under `## Setup`, then each task as a `###` heading named after the task in the imperative; `## Options` and `## What happens during the deployment` then hold the rows of all its tasks. A guide with nothing to set in the project (a cluster side feature) leaves out `## Setup` and `## Options`, and its **You set** is `Nothing in the project`.
- **Getting started**: the fixed sections listed in `templates/getting-started.md` for each of the three pages.
- **Reference**: one `##` per page that explains the entries, named exactly as that page's title, in the order of the index, starting with `See [<Title>](<link>).` and one table. `deployment-checks.md` starts with `## Stages`, `leftover-resources.md` shows the log of the report under its intro. `variables.md` has one more group right after `## Installation`, `## Variables read by deploy-project.sh of the project`: one sentence saying the package does not read them, with a link to the reference `deploy-project.sh` of project-base, then its table. It is the only `##` of a reference page that is not a page title.
- **README.md**: no breadcrumb. Title, intro, `## What is deployed`, `## Quick start`, `## Documentation` with `### Getting started`, `### Guides` and `### Reference`, `## Upgrading`, `## Contributing`. About 60 to 100 lines. Each page has one index line `- [<Title>](docs/<group>/<page>.md): <what the reader does or finds there>`.

## Collapsed blocks

```markdown
<details>
<summary>Cluster requirements</summary>

Ask the administrator of the cluster whether it meets these requirements.

The cluster needs:

- **Prometheus Operator** with the `Probe` CRD (`monitoring.coreos.com/v1`)

</details>
```

- `<details>`, `<summary>` and `</details>` start at the beginning of the line, never inside a list, a table or a quote. Leave a blank line after `</summary>` and before `</details>`, otherwise GitHub renders the Markdown inside as plain text.
- Summary texts: `Cluster requirements`, exactly. An edge case block is named after its task in the imperative (`Take over probes that already exist`). Never `Details`, `More` or `Advanced`.
- The first sentence of `Cluster requirements` is one of these two, exactly. Use the first only when the maintainers confirmed it for this feature, otherwise the second:
  - `Clusters operated by the maintainers of this package meet these requirements.`
  - `Ask the administrator of the cluster whether it meets these requirements.`
- Inside, in this order: `The cluster needs:` with one bullet per requirement (CRD, operator, metric, feature gate, ingress controller setting, permissions of the deployment account), `To check it:` with read-only commands (`kubectl get`, `kubectl auth can-i`), `Example configuration:` with the smallest cluster side configuration. `Example configuration:` and `To check it:` are left out when there is no verified example or command.
- Permissions of the deployment account go into the block of the guide whose setup makes the deployment need them.
- Never inside: anything a project needs for the normal setup (variables, changes of `deploy-project.sh`, steps, warnings that apply on every cluster). The page must read complete with every block collapsed.
- The content inside follows every other rule of this file. A guide has at most one `Cluster requirements` block, placed after `## What happens during the deployment` and before the edge case blocks.

## Single source of variables, checks and resources

| Content | Described in full | Table columns |
| --- | --- | --- |
| Variables | `docs/reference/variables.md` | `\| Variable \| Default \| Set in \| Description \|` |
| Keys of a YAML file, entries of an array | its guide only | `\| Key \| Default \| Description \|` |
| Checks and their messages | `docs/reference/deployment-checks.md` | `\| Check \| Stage \| Result \| Message in the log \|` |
| Resources left behind or deleted | `docs/reference/leftover-resources.md` | `\| Resource \| Left behind when \| What the deployment does \|` |
| Anything else with two or more attributes (targets of patches, placement of pods, parts of `deploy-project.sh`) | the page it belongs to, in the section it belongs to | columns chosen for the page; the parts table of `deploy-project.md` has `\| Part \| Required \| Must be sourced \| What it prepares \|`, `Required` being `Yes` or `No` |

- **Default**: the value in backticks, `Required` (the deployment needs it) or `Not set`.
- **Set in**: `CI/CD variable`, `` `deploy-project.sh` ``, `Either`, `` `.gitlab-ci.yml` `` (the CI job defines it: `TAG`, `STOREFRONT_TAG`, `KUBE_CONFIG`) or `Predefined by GitLab` (GitLab sets it in every job: `CI_REGISTRY`, `CI_API_V4_URL`, `CI_COMMIT_SHA`, `CI_JOB_URL`, `CI_PROJECT_ID`, `CI_ENVIRONMENT_SLUG`, `CI_COMMIT_SHORT_SHA`). Arrays are always `` `deploy-project.sh` ``, a CI/CD variable cannot hold one.
- **Description**: at most two sentences in the reference. A guide and a getting started page repeat the rows of their own variables (the same first three cells, only the first sentence of the description), of their own checks and of their own leftover resources (identical rows, only those of their own reference group), then follow the table with `All variables are listed in [Variables](../reference/variables.md).`, `All checks are listed in [Deployment checks](../reference/deployment-checks.md).` or `All resources are listed in [Resources that are no longer deployed](../reference/leftover-resources.md).` A guide has no resources table when its group in `leftover-resources.md` has no rows.
- **Keys of a YAML file** used by two guides are described in the guide whose setup creates the file, the other guide links to that table.
- **Sorting**: variables alphabetically by name, case-insensitive. Checks and the Stages table keep the order of the deployment: checks by `Stage` in the order below, alphabetically by the first cell within a stage. Resources alphabetically by the first cell.
- **Stage**: `Preparation` (the parts prepare the manifests, nothing is deployed), `Validation` (before anything is deployed), `Cluster check` (the namespace and its secrets (registry, HTTP auth, API keys) are prepared and the cluster is asked in dry runs, before the crons are locked), `Deployment` (the crons are locked, the application is migrated, the new version is applied and waited for), `End` (after the maintenance page is turned off: the check of the websites, the report of leftover resources).
- **Result** starts with `Stops`, `Warns` or `Skips`; a `Skips` row says what is skipped (`Skips the deletion`, `Skips the step`). **Message in the log** is the message as printed, without the status tag in square brackets wherever it stands (`[ERROR]`, `[WARNING]`, `[SKIP]`, `[FAILED]`, `[OK]`), without the trailing `, see <URL>` reference, up to the end of its first sentence (a full stop inside `e.g.`, a file name or parentheses does not end it), variable parts as `<placeholders>`. When what is printed is not a message of the deployment (for example a Python traceback), the cell holds the first line that is printed, as code.
- **What the deployment does**: `Reports it`, `Deletes it` or `Nothing`.

## Formatting

- **Top of a guide**: breadcrumb, title, intro of one to three sentences, then the at a glance table with exactly these rows (and **Since** as the last row only for a feature added after the documentation was introduced): **You set** (names), **Where** (file names in backticks, `` `deploy-project.sh` ``, `` `deploy/consumers.yaml` ``, and `CI/CD variable` as plain text, as in the `Set in` column), **Default** (a short phrase saying what happens without any setup, e.g. `Off`), **Cluster** (`Nothing extra`, or a short list and `see Cluster requirements below`).
- **Procedures** are numbered steps with one action each, the code block or table of a step indented under it (3 spaces under `1.`). Alternatives and facts are bullets. A paragraph has one idea and at most four sentences.
- **Tables** for anything with two or more attributes per item, with the fixed columns above (other content: columns chosen for the page). Never a table for running text, never a list of variables written as sentences. Cells hold no lists or code blocks.
- **Emphasis**: bold only for the term a list item or a table row is about and for the one warning that matters. No italics, no ALL CAPS, no emoji, no horizontal rules.
- **Headings**: `#`, `##`, `###` only, sentence case, no backticks, no numbers, no final punctuation. Text always follows a heading before the next heading.
- **Callouts**: only `> [!NOTE]` (a fact easy to miss that changes the outcome) and `> [!WARNING]` (something that can take the site down, lose data or leave a deployment half done; not a check that safely stops it). At most two per page, never next to each other, never in a list.
- **Related pages**: `## Related pages` with two to five bullets `- [<Title>](<file>.md): <why, a few words>`.
- **Source**: one sentence per line, no hard wrapping inside a sentence. A blank line before and after every list, table, code block, callout and `<details>`. Table pipes are not aligned: `| a | b |` and `| --- | --- |`.

## Code examples

- Every block is fenced with a language: `diff` (a change of `deploy-project.sh`), `bash` (commands), `yaml`, `xml`, `nginx`, `dockerfile`, `python`, `text` (output of the deployment). One line before each block says what it is or where it goes.
- A block shows only what the reader needs: the changed lines and enough context to place them. Elided lines are `...` at their indentation.
- `diff` lines start with two characters: `+ `, `- ` or two spaces, then the line exactly as in the file. A declaration is placed in `deploy()` right after `DOMAINS`, with `DOMAINS` as context, unless it belongs next to another declaration (`ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS` after `ENVIRONMENT_VARIABLES`): then right after that one, with it as context. A `source` line is placed among the parts with the parts before and after it as context. Inside `merge()` the function line and `...` are the context.
- Indentation as in the package: 4 spaces in bash and YAML, list items in YAML written `-   key:` when the item is a mapping (as the package does) and `- value` when it is a scalar. A file example starts with a comment line holding its path, e.g. `# orchestration/kubernetes/patches/webserver/robots-txt.yaml`. No other comments when a table describes the keys.
- Placeholders in examples are `<lowercase-words>`. Example values: project `myproject`, `PROJECT_NAME` `myproject-prod` or `myproject-devel`, hosts `www.example.com`, `www.example.net`, `www.example.org`, a path domain `www.example.com/en`, addresses from `192.0.2.0/24`, `198.51.100.0/24`, `203.0.113.0/24`, credentials `username:password`.
- Output of the deployment is optional: show it only when an expected file `tests/scenarios/<scenario>/expected/*.log` shows the situation, with an HTML comment holding that path directly above the fence, e.g. `<!-- tests/scenarios/ttfb-takeover/expected/output.log -->`. Lines may be left out (`...`), never edited. Lines the test simulation produces itself (starting with `===` or containing `simulated`) are left out with `...`. When a needed line shows a host that is not `example.com`, `.net` or `.org`, pick another scenario or leave the line out.

## Language

- English, plain declarative sentences, present tense. Steps are imperative, the reader is `you`.
- No em or en dashes and no ` - ` used as a dash: use a comma, a colon, parentheses or a new sentence. No marketing or filler words (simply, just, easily, seamlessly, powerful, please, note that).
- Variables, files, paths, values, commands, Kubernetes kinds and resource names are in backticks.
- No names of customers, customer projects, people or real hostnames, except links to the sources of facts (project-base, Kubernetes, tools).

| Write | Meaning | Not |
| --- | --- | --- |
| package | shopsys/deployment | bundle, library, tool |
| project | the application that installs the package | app, eshop, shop |
| application root | the directory with `deploy/` and `orchestration/` (`app/` in project-base); every path is relative to it | `app/deploy/...` |
| deployment | one run of `deploy-project.sh deploy`; `Deployment` in backticks is the Kubernetes kind | deploy (as a noun), release |
| environment | one deployed instance of the project, the second dash-separated part of `PROJECT_NAME` (`prod` in `myproject-prod`) | stage, instance |
| CI/CD variable | a variable set in GitLab, Settings > CI/CD > Variables | env variable on CI, GitLab variable |
| environment variable | a variable given to a container | env var |
| part, source a part | a script in `deploy/parts/`, sourced by `deploy-project.sh` | module, step, load, include |
| component | the Storefront, RabbitMQ or Gotenberg, which can be switched off | service (for these three) |
| switch on, switch off | set a `*_ENABLED` switch to `1` or `0` | enable, disable (for switches) |
| stops the deployment | the deployment ends with an error | fails the deploy, aborts |
| autoscaler | a `HorizontalPodAutoscaler` | HPA (outside commands) |
| consumer | a Symfony Messenger worker deployed as `consumer-<name>` | worker |
| deployment account | the Kubernetes user of `KUBE_CONFIG` the deployment runs as | deploy account |
| Storefront, PHP-FPM, RabbitMQ, Gotenberg, Redis, nginx, GitLab, Cloudflare | names as written here | storefront, php-fpm, Gitlab |

## Links and references

- Links between pages are relative (`../reference/variables.md`) and their text is the title of the target page or the heading of the target section. Never `here`, `this page` or a bare URL.
- Link to a page. Link to a section (`consumers.md#setup`) only for a fixed heading or a `###` task; the anchor is the heading in lowercase, punctuation removed, spaces as hyphens.
- A message printed by `deploy/` links its page by full URL: `see https://github.com/shopsys/deployment/blob/HEAD/docs/guides/consumers.md`. The URL is the last thing on its line, with no punctuation after it (log viewers pull trailing punctuation into the link). A comment in `deploy/` refers to the page by path: `see docs/guides/consumers.md`. Never `README.md, section ...`.
- Pages are never renamed or moved, because messages of released versions link to them. When it cannot be avoided, a short page stays at the old path and links to the new one.

## Truth

- Check every statement against the code (`deploy/`, `kubernetes/`) or a test (`tests/scenarios/*/expected/`) before you write it. Copy names, defaults, limits and messages from there, never from memory or from older text. Keep the `file:line` you checked in your notes or in the collapsed part of the pull request description, never in the page.
- Facts outside this repository (project-base files, Kubernetes, Prometheus Operator, ingress-nginx) are written only with a link to their source or when the maintainers confirmed them. What is not verified is not written.
- The links of the messages lead to the documentation of the latest version, so a guide of a feature added after the documentation was introduced gets a row `**Since**` with the version (e.g. `5.9.0`) at the end of its at a glance table, and a variable, key or check added later to an existing feature ends its description with `Since 5.9.0.` The version is the one of the open section of `UPGRADE.md`, see `deployment-upgrade-notes`. This is the only history allowed in the pages; existing rows and pages get nothing.
- Links to project-base always go to the `shopsys/shopsys` repository on its default branch, `https://github.com/shopsys/shopsys/blob/HEAD/project-base/app/...`, never to a named branch, never to a commit hash and never to the `shopsys/project-base` mirror.
- Describe what the code does now. No plans and no history (`new`, `now`, `no longer`), except the `Since` version above, the page title "Resources that are no longer deployed" and quoted messages of the deployment.
- When old text contradicts the code, the code wins. When the code looks wrong, say so in the pull request instead of documenting it.

## UPGRADE.md

The upgrade notes are written by the `deployment-upgrade-notes` skill: whether a change needs a note, its form, its links to the pages and the version sections.
`check-docs.sh` only checks that the links of `UPGRADE.md` lead to existing pages and sections.

## When a feature changes

Touch every page that applies, in the same pull request. A change that has no page by "Where new content goes" touches none: do not create one for it.

1. The guide: setup, options rows, checks rows, a log example from the scenario that tests it, the cluster requirements.
2. `docs/reference/variables.md`, `docs/reference/deployment-checks.md`, `docs/reference/leftover-resources.md`.
3. `docs/getting-started/deploy-project.md` for a new part or order, `overview.md` for a new component or stage.
4. `README.md`: the index line of a new page, `What is deployed` for a new component.
5. `UPGRADE.md`: the note of the change, when a project has to or may do something (`deployment-upgrade-notes`).
6. `CLAUDE.md` when the architecture changes (a part, a component, a kind of check).
7. Messages in `deploy/`: the URL of the page. After changing a message, run `./tests/run-tests.sh --update` (see `tests/README.md`), review the diff of the expected files and update the copied log examples.

## Before you finish

1. Run `.claude/skills/deployment-docs/scripts/check-docs.sh` from the repository root and fix every problem it prints. It looks at the files git tracks (or would track) in `docs/getting-started/`, `docs/guides/` and `docs/reference/`, `README.md`, the links of `UPGRADE.md` and `deploy/`, and checks the breadcrumbs, the sections of guides, the at a glance rows, the `<details>` blocks, code fences, YAML lists, headings, callouts, table columns, sorting, the repeated rows against the reference, dashes, italics, links, project-base links and anchors, log lines against their source files, the `Since` row and the references in `deploy/` (printed ones by full URL of an existing page, comments by path).
2. Preview each changed page as GitHub renders it: every `<details>` collapses and the lists and code inside it render.
3. Read each page with every block collapsed: it is complete and starts with what the feature does.
4. Compare the rows of each guide with the reference rows: variables with the same first three cells and the first sentence of the description, checks and resources identical, only those of its own group.
5. Compare the page with the rules a script cannot check: the at a glance values, the `Since` version of a new feature or variable, the lead-in under `## Setup`, `Cluster requirements` without anything every project needs, log examples only where a scenario shows the situation, no history words.
6. Confirm each statement against the code or a test, and that no customer, person or real hostname is named.
7. A change a project has to react to also gets its note (`deployment-upgrade-notes`), and a finished change goes into a pull request (`deployment-pull-request`).
