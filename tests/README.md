# Deployment Manifest Tests

Tests for verifying Kubernetes manifest generation produces expected output, and what the deployment (`deploy/parts/deploy.sh`) does with it.

## Quick Start

```bash
# Run all tests
docker run --rm --user "$(id -u):$(id -g)" -v "$(pwd)":/workspace -w /workspace \
  shopsys/kubernetes-buildpack:2.0 \
  ./tests/run-tests.sh

# Run specific scenario
docker run --rm --user "$(id -u):$(id -g)" -v "$(pwd)":/workspace -w /workspace \
  shopsys/kubernetes-buildpack:2.0 \
  ./tests/run-tests.sh basic-production

# Update expected files after intentional changes
docker run --rm --user "$(id -u):$(id -g)" -v "$(pwd)":/workspace -w /workspace \
  shopsys/kubernetes-buildpack:2.0 \
./tests/run-tests.sh --update

# List available scenarios
docker run --rm --user "$(id -u):$(id -g)" -v "$(pwd)":/workspace -w /workspace \
  shopsys/kubernetes-buildpack:2.0 \
./tests/run-tests.sh --list
```

Using `--user "$(id -u):$(id -g)"` ensures generated files are owned by your local user instead of `root`.

## Options

```
--list, -l      List available scenarios
--update, -u    Update expected files with generated output
--keep-tmp, -k  Keep temporary files after tests
--help, -h      Show help message
```

## Directory Structure

```
tests/
├── run-tests.sh              # Main test runner
├── fixtures/                 # Shared project-level overrides copied to tmp test project
├── lib/
│   ├── test-helpers.sh       # Helper functions
│   ├── default-env.sh        # Shared default environment variables
│   ├── scenario-base.sh      # Configuration and generation shared by the scenarios
│   └── deploy-simulation/    # Deploy simulation: simulate-deploy.sh and the stand-ins of kubectl, curl, ... (bin/)
├── scripts/
│   └── {script-name}/
│       └── test.sh           # Test of a script of the package that is not a deployment (see below)
└── scenarios/
    └── {scenario-name}/
        ├── deploy-project.sh # Scenario configuration (required)
        ├── env.sh            # Environment overrides (optional)
        ├── orchestration/    # Project-level overrides copied by the scenario itself (optional)
        ├── consumers.yaml    # Consumer declaration copied to deploy/consumers.yaml of the test project (optional)
        └── expected/         # Expected output files
```

`run_generate` in `lib/scenario-base.sh` sources `deploy/parts/probes.sh` for every scenario, so a scenario whose `PROJECT_NAME` ends with `-prod` also runs the probe check.

A scenario may set `TEST_DOMAINS_URLS_DIST` in its `env.sh` to the path of the `domains_urls.yaml.dist` of the application (default: `config/domains_urls.yaml.dist`), e.g. for an application using `CONFIG_DIRECTORY`.

## Creating a New Scenario

1. Copy an existing scenario directory
2. Modify `env.sh` with scenario-specific variables (PROJECT_NAME, DOMAIN_HOSTNAME_*, etc.)
3. Modify `deploy-project.sh` for scenario-specific configuration (DOMAINS, CRON_INSTANCES, CONSUMERS, etc.)
4. Generate expected files: `./tests/run-tests.sh --update my-scenario`
5. Verify: `./tests/run-tests.sh my-scenario`

## How It Works

1. Creates mock project structure in `tests/tmp/{scenario}/`
2. Loads `lib/default-env.sh`, then scenario's `env.sh`
3. Runs scenario's `deploy-project.sh merge` and `deploy-project.sh generate` as two separate processes (under `bash -e`), like the image build and the CI job of a real project, so nothing defined by the merge phase (e.g. `DEFAULT_CONSUMERS`) leaks into the generation. The generation generates the manifests and then simulates the deployment (see below). A failed merge phase fails the scenario, the generation is skipped
4. Builds kustomize outputs
5. Checks invariants of the generated consumer manifests that do not depend on the expected files (every consumer has environment variables, replicas are owned either by the deployment or by its autoscaler, every autoscaler targets a generated deployment, watches at least one queue and has `maxReplicas` above `minReplicas`, every consumer declared in `consumers.yaml` has a deployment - or, when `consumers.sh` was not sourced, every simulated deployment is refused before it touches the cluster). The invariants are skipped when the configuration cannot be built
6. Compares with expected files: the built manifests, the logs of the simulated deployments (`deploy-*.log`) and everything the scenario printed (`output.log`, the colors removed and the path of the test project replaced by `<BASE_PATH>`). When the generation itself fails (a scenario testing a configuration error), only `output.log` is compared. A scenario without the `expected/` directory fails, and so does an output without its expected file

## Deploy Simulation

`simulate_deploy` (`lib/deploy-simulation/simulate-deploy.sh`, called at the end of `run_generate`) runs `deploy/parts/deploy.sh` of the package in the shell of the scenario, on a copy of the generated configuration, with stand-ins of `kubectl`, `curl`, `openssl`, `sleep`, `date`, `python` and `pip` on `PATH`. Nothing is deployed anywhere. The stand-ins record every command and every resource the deployment would apply (`    > <kind>/<name>`) in `deploy-<deployment>.log`, which ends with the exit status of the deployment:

```
kubectl apply -f -
    > Namespace/myproject-production
    > Deployment/webserver-php-fpm
kubectl rollout status --namespace=myproject-production deployment/webserver-php-fpm deployment/storefront --watch
...
exit status: 0
```

`kubectl` answers as the cluster would for the simulated environment:

| Deployment (`DEPLOY_SIMULATIONS`) | Environment                                                                                                                        |
|:----------------------------------|:-----------------------------------------------------------------------------------------------------------------------------------|
| `continuous-deploy`               | `FIRST_DEPLOY=0`, the project is deployed already: the namespace, the secrets and the pods of cron and PHP-FPM exist                |
| `first-deploy`                    | `FIRST_DEPLOY=1` and `RUNNING_PRODUCTION=0`, the namespace is empty, the pods of a deployment run once it is applied                |
| `first-deploy-with-demo-data`     | the same with `FIRST_DEPLOY_LOAD_DEMO_DATA=1`                                                                                      |

The first deployment runs `deploy.sh` with `RUNNING_PRODUCTION=0` also in a scenario with `RUNNING_PRODUCTION=1`, because `FIRST_DEPLOY=1` is refused in production. The manifests it applies are still those the scenario generated with its own value, a real first deployment generates them with `RUNNING_PRODUCTION=0` too.

Every scenario simulates `continuous-deploy` and `first-deploy` unless its `deploy-project.sh` sets other ones. More variables of `deploy-project.sh` control the simulation:

- `DEPLOY_SIMULATIONS=(continuous-deploy)` - the deployments to simulate
- `DEPLOY_SIMULATION_FIRST_DEPLOY="false"` - the value of `FIRST_DEPLOY` of `continuous-deploy` instead of `0`, empty stands for a variable that is not set
- `DEPLOY_SIMULATION_FAIL=("kubectl rollout status *")` - glob patterns of the commands that fail (matched against `kubectl <arguments>`, `curl <arguments>`, `pip <arguments>` or `python <type> [<reason>]` of a Slack notification, e.g. `python start`), so the failure paths can be tested. A failing wait for the completion of the migration job means that the job failed, a failing `curl` gets the status code 503. A failing command is marked by `    ! simulated failure` in the log. `kubectl apply --dry-run=server` and `kubectl delete --dry-run=server` are only recorded (and may be failed by a pattern), they do not read their files nor change the simulated namespace
- `DEPLOY_SIMULATION_CURL_STATUSES=(503 200)` - the status codes the calls of `curl` get in turn, the last one repeats (`503 200`: the first request fails, the later ones succeed; `401`: every request gets 401). `sleep` does not wait, so the pause between the attempts of the check of the website costs nothing
- `DEPLOY_SIMULATION_EXISTING_RESOURCES=(deployment.apps/storefront)` - other resources existing in the namespace of a project that is deployed already, as `kubectl get -o name` prints them. The autoscalers whose names start with `consumer` (`horizontalpodautoscaler.autoscaling/consumer-order`) are the autoscalers of the consumers, the deployment deletes those it no longer deploys
- `DEPLOY_SIMULATION_EXISTING_PROBES=("ttfb-homepage|other|ttfb|myproject|Homepage")` - the `Probe` objects existing in the namespace of a project that is deployed already, `<name>|<owner>|<job>|<project>|<type>[|<extra>[|<url>]]`: created by the package (the owner `package`, with its labels) or by other means (`other`; `managed-by-only` and `component-only` carry one of the labels of the package), with the job name and the `project` and `type` labels of its target. `<extra>` is one more label (`<label>=<value>`), a label set by `kubectl apply` (`applied:<label>=<value>`), a label of the target set by `kubectl apply` (`applied-target:<label>=<value>`) or `broken-annotation`; `<url>` is the probed URL (one with credentials by default). A simulated failure of applying probes quotes the probed URL, as `kubectl` does
- `DEPLOY_SIMULATION_WITHOUT_PYTHON=1` - neither `python` nor `pip` is on `PATH`, neither the stand-ins nor those of the image

The stand-ins of `python` and `pip` stand for the Slack notifications of a scenario with `SLACK_CHANNEL`: `python` records the notification (`python slack-notification.py <type> [<reason>]`) instead of running the script, `pip` records `pip install requests`. They are on `PATH` of the merge and the generation too (`scenario-base.sh`), where `deploy/functions.sh` installs requests and the checks of the configuration notify Slack, and print their records there, so they end up in `output.log`. `run_merge` and `run_generate` pass `DEPLOY_SIMULATION_FAIL` and `DEPLOY_SIMULATION_WITHOUT_PYTHON` to them by `simulation_prepare_commands`, which a generate function of a scenario's own calls first when it uses one of them.

The applied manifests are kept in `tests/tmp/{scenario}/var/deploy-simulation-{deployment}/applied.yaml` with `--keep-tmp`.

A scenario generating its manifests by a function of its own has to call `simulate_deploy` at its end, the test fails otherwise.

`tests/fixtures/orchestration/kubernetes/configmap/nginx.yaml` is intentionally tracked because the deployment package no longer ships `kubernetes/configmap/nginx.yaml`, but test scenarios still need a project-level override to build webserver manifests.

## Tests of scripts

A script of the package that is not a deployment is tested by `scripts/<name>/test.sh`, which the runner runs after the scenarios (or alone by its name, `./tests/run-tests.sh slack-notification`). It checks its cases itself, prints a line per case and passes with the exit status 0; it has no expected files, so `--update` only runs it.

- `slack-notification`: runs `deploy/slack-notification.py` with a stand-in of the module `requests` (`stand-in/requests.py`, nothing is sent) against the answers of Slack and of the GitLab API that used to stop the deployment, and checks that the script exits with 0, what it prints, what it sends and that it prints no token.
- `boolean-switches`: calls `normalize_boolean` of `deploy/functions.sh` with every accepted value, the defaults and values that are refused, sources the parts with invalid switches and checks that they stop before anything is deployed, and compares the expected files of `switches-in-other-notation` with those of `development-with-cloudflare`.

## Expected files are not a proof

The expected files only prove that the output is deterministic, not that it is correct: `--update` records whatever was generated. `--update` only warns when it records a failed kustomize build (a file starting with `Error:`) as expected. Read the diff of the expected files after `--update` as a code review, and when a new scenario is added, compare its output with an existing scenario for the same kind of object (e.g. a consumer deployment must look the same regardless of where it was declared). The invariants in step 5 guard against the classes of mistakes that already slipped through this way.
