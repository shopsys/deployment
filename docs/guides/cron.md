[Documentation](../../README.md#documentation) / [Guides](../../README.md#guides)

# Add cron instances

The cron pod of the project runs the Phing targets of its cron instances on a schedule.
A project adds an instance when part of its cron work has to run on its own schedule or separately from the others.

| At a glance | |
| --- | --- |
| **You set** | `CRON_INSTANCES`, a Phing target |
| **Where** | `deploy-project.sh`, the Phing configuration of the application |
| **Default** | No instance is declared |
| **Cluster** | Nothing extra |

## Setup

1. Create a Phing target that runs the instance in the Phing configuration of the application:

   ```xml
   <target name="cron-customers" description="Runs the cron instance customers">
       <exec executable="${path.php.executable}" passthru="true" checkreturn="true">
           <arg value="${path.bin-console}" />
           <arg value="shopsys:cron" />
           <arg value="--instance-name=customers" />
       </exec>
   </target>
   ```

2. Add the instance to the array `CRON_INSTANCES` in `deploy-project.sh`. The key is the Phing target of step 1, the value is its [crontab](https://crontab.guru/#*/5_*_*_*_*) schedule:

   ```diff
       declare -A CRON_INSTANCES=(
           ["cron"]='*/5 * * * *'
   +       ["cron-customers"]='*/5 * * * *'
       )
   ```

## Options

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `CRON_INSTANCES` | Not set | `deploy-project.sh` | The cron instances as an associative array: the key is the Phing target, the value its crontab schedule. |

All variables are listed in [Variables](../reference/variables.md).

## What happens during the deployment

The part `deploy/parts/cron.sh` writes a line to the crontab of the cron pod for every instance, and the deployment replaces the cron pod after the application is migrated.

- **Crontab**: the line of an instance is `<schedule> . /root/.project_env.sh && cd /var/www/html/ && ./phing <target> > /dev/null 2>&1`. The job runs with the environment variables of the project, see [Pass environment variables to the containers](environment-variables.md).
- **New pod**: the part sets the time of the deployment as a label of the pod template, so every deployment replaces the cron pod.
- **Before the migration**: when a cron pod is ready, the deployment locks the crons by `phing cron-lock` so that no new iteration starts, and waits by `phing -S cron-watch` until the running cron jobs are done.
- **After the migration**: the deployment applies the new cron pod. When the migration fails, it restarts the previous cron pod and turns the maintenance page off.

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| The cron cannot be applied | Deployment | Stops | `Deploy new cron container` |
| The crons cannot be locked | Deployment | Stops | `Lock crons to prevent run next iteration` |
| The running cron jobs cannot be waited for | Deployment | Stops | `Waiting until all cron instances are done` |

The log of a deployment of a project with a cron instance:

<!-- tests/scenarios/basic-production/expected/output.log -->
```text
Prepare Cron [OK]
...
Lock crons to prevent run next iteration [OK]
Waiting until all cron instances are done [OK]
...
Deploy new cron container [OK]
```

All checks are listed in [Deployment checks](../reference/deployment-checks.md).

## Related pages

- [Pass environment variables to the containers](environment-variables.md): variables of the cron jobs
- [Structure of deploy-project.sh](../getting-started/deploy-project.md): where the part `cron.sh` is sourced
- [Overview](../getting-started/overview.md): the stages of a deployment
- [Variables](../reference/variables.md): every variable in one place
