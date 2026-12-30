## Why

The `Ansible Lint` check (job `build`) has been red on every push and pull request for days: the
`ansible/ansible-lint` action installs the pinned collections from Ansible Galaxy, and Galaxy answers
`503 Service Unavailable`. The lint itself never runs, merges need an admin override, and a real lint
failure would look the same as the outage. Both CI jobs also still run on GitHub-hosted runners,
while every pipeline is meant to run on the cluster's own runners.

## What Changes

- The `build` job no longer uses the `ansible/ansible-lint` action. It installs the pinned tools from
  `requirements.txt`, installs the collections of `ansible/requirements.yml` into
  `ansible/collections`, and runs `ansible-lint --offline` from `ansible/`, the command the agent
  rules already give for local runs.
- Collections come from Galaxy first. When Galaxy fails, each collection is installed from its
  GitHub repository at the commit of its release tag, pinned in a new script; the job then checks that
  every installed version equals the one `requirements.yml` pins, so the two lists cannot drift.
- Both jobs (`build` and `lint`) run on `runs-on: yakir`. The runner image has no python3 and no
  shellcheck: python comes from a pinned `actions/setup-python`, shellcheck from its pinned upstream
  release checked by sha256. `.github/actionlint.yaml` declares the `yakir` label.
- The check names (`Ansible Lint`, `lint`) do not change.

## Capabilities

### New Capabilities

### Modified Capabilities
- `agent-tooling`: the CI lint requirement states where the jobs run and that the Ansible lint does
  not depend on Galaxy being up.

## Impact

- Branch: `ci/lint-without-galaxy`
- Files: `.github/workflows/ansible-lint.yml`, `.github/workflows/lint.yml`,
  `.github/scripts/install-collections.sh` (new), `.github/actionlint.yaml` (new), `CLAUDE.md`
  (CI description), `README.md` (contributing table).
- No change to the playbooks, roles or the deployment. PR title type `ci`: no release.
- Needs the `yakir-yakir` scale set (already live).
