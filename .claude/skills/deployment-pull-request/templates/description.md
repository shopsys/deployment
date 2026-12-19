<!--
Copy to the scratchpad, fill in and delete every comment. Sections that do not apply are deleted, never left empty.
Placeholders start with a capital letter in angle brackets; scripts/check-pr.sh reports any left over.
Above the rule: for the human reviewer, about 10 to 20 lines.
-->
<What the pull request does, in one or two sentences.> <Why: the problem it solves or what projects gain.>

<!-- Only for a pull request that builds on another open one, otherwise delete the line. -->
Builds on #<Number>, its commits are the first <Count> of this branch.

**Changes**
<!-- One bullet per change a reviewer looks at: behavior, part, check, template, pages, test scenarios. No file lists. -->
- <Change>
- <Change>

**For existing projects**
<!-- What a project has to do or may do, or "Nothing changes until a project <does what>." Details stay in UPGRADE.md. -->
- <Effect on existing projects>

---

<details>
<summary>Details for AI-assisted review</summary>

### Design decisions

<!-- Why it is done this way, and the alternatives that were rejected with the reason. Facts, no story. -->
- <Decision, and the alternative rejected with its reason>

### Tests

<!-- The command and its result as counted by the runner; new or changed scenarios; why expected files changed. -->
- `docker run --rm --user "$(id -u):$(id -g)" -v "$(pwd)":/workspace -w /workspace shopsys/kubernetes-buildpack:2.0 ./tests/run-tests.sh`: <Passed> passed, <Failed> failed.

### Not verified

<!-- What only the kubectl stand-in exercised, what no cluster confirmed, known limits. -->
- <What is not verified>

### Conflicts with open pull requests

<!-- Open pull requests touching the same files or behavior, and what a merge of both needs. -->
- #<Number>: <What overlaps>

### Found on the way, not changed

<!-- Places in the code that look wrong and are not fixed here, with file and line. Never put them into the documentation. -->
- `<File>:<Line>`: <What looks wrong>

### Deferred

<!-- What belongs to a later pull request or to the cluster configuration. -->
- <Deferred item>

</details>
