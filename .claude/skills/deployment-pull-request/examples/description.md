Title: `allow setting the timeout of the website check at the end of the deployment`

The feature below is invented; the file shows the length and the tone of a description, not a real change.

````markdown
The check of the running websites at the end of the deployment waits a fixed 10 seconds for each domain. A project whose first response after a deployment is slower gets a failed deployment although the website runs.

**Changes**
- `WEBSITE_CHECK_TIMEOUT` sets the time in seconds the check waits for each domain, default `10`.
- A value that is not a positive whole number stops the deployment before anything is deployed.
- Pages: the variable in Variables, the check in Deployment checks. Two new test scenarios.

**For existing projects**
- Nothing changes until a project sets the variable.
- Projects with their own copy of `deploy/parts/deploy.sh` update it to use the variable.

---

<details>
<summary>Details for AI-assisted review</summary>

### Design decisions

- One timeout for all domains. A timeout per domain was rejected: no project needs it and it would need an array next to `DOMAINS`.
- The value is validated with the other variables, so a typo cannot stop the deployment after the crons are locked.

### Tests

- `docker run --rm --user "$(id -u):$(id -g)" -v "$(pwd)":/workspace -w /workspace shopsys/kubernetes-buildpack:2.0 ./tests/run-tests.sh`: 230 passed, 0 failed.
- New scenarios `website-check-timeout` and `website-check-timeout-invalid`. No other expected file changed.

### Not verified

- The timeout ran only against the `curl` stand-in, not against a real website.

</details>
````
