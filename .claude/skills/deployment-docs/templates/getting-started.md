[Documentation](../../README.md#documentation) / [Getting started](../../README.md#getting-started)

# <Title: Overview, Installation or Structure of deploy-project.sh>

<!--
Copy to docs/getting-started/<page>.md and delete every comment.
Intro: one to three sentences saying what the reader learns or does on this page.

Fixed sections of each page, in this order (a section that does not apply is left out):

overview.md
  ## What the package deploys        table | Component | Kubernetes resources | Can be switched off |
  ## How a deployment runs           numbered steps in the order of deploy/parts/deploy.sh, named with the stages
                                     Preparation, Validation, Cluster check, Deployment, End
  ## Terms                           table | Term | Meaning |, the glossary of the skill in the reader's words

installation.md
  ## Install the package             composer require
  ## Add the files of the project    deploy-project.sh, basicHttpAuth, nginx.yaml, each with its link to project-base
  ## Set up GitLab CI                the stage, the template and the jobs, as yaml blocks
  ## Set the CI/CD variables         table | Variable | Default | Set in | Description |, the rows of the group
                                     Installation of docs/reference/variables.md (first sentence of the description)
  ## Deploy for the first time       FIRST_DEPLOY=1, then FIRST_DEPLOY=0
  <details> Cluster requirements     what every project needs on the cluster

deploy-project.md
  ## Layout of the file              the paths, deploy(), merge() and the case, as an annotated bash skeleton
  ## Declarations                    table | Variable | Default | Set in | Description |, the rows of the group
                                     Structure of deploy-project.sh of docs/reference/variables.md, the other
                                     declarations are named with a link to their guides
  ## Parts and their order           table | Part | Required | Must be sourced | What it prepares |, in the order of the file
  ## The merge function              DEFAULT_CONSUMERS and the merge of the configuration

Tables of variables repeat the rows of the reference group the same way a guide does (same first three cells, first
sentence of the description, sorted by name) and are followed by the same "All variables are listed in ..." line.

Every page ends with ## Related pages, its first item is the next page of getting started (deploy-project.md points
to the guides).
-->
<What the reader learns or does here.>

## <Fixed section>

<Content. Procedures as numbered steps, facts as bullets or tables.>

1. <Step>

   ```bash
   <command>
   ```

2. <Step>

## <Fixed section>

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `<VARIABLE>` | Required | CI/CD variable | <First sentence of the description in the reference.> |

All variables are listed in [Variables](../reference/variables.md).

## Related pages

- [<Title of the next page>](<page>.md): next step
