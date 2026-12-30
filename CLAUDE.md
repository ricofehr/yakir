# yakir — agent rules

These rules are self-contained: they apply to every coding agent working in this repository
(Claude Code, opencode, Antigravity `agy`) and to every subagent, whatever is or is not
configured in the user's home directory. When home-level rules also exist, these win inside
this repository. [README.md](README.md) covers what the project does and how to deploy it;
this file is about not breaking it.

## What this is

Yakir installs a base Kubernetes cluster with kubeadm straight on existing,
shared Ubuntu hosts (tested on Noble and later), through one entry point,
`./deploy-to-baremetal`. The VM paths (Vagrant, Terraform + libvirt) were
removed in v2.0.0; v1.24.0 is the last release that carries them.

- **Shared hosts.** Every host keeps its identity, accounts and other
  services. Anything that touches the host itself (identity, accounts, boot,
  network, sysctl, PAM, ssh) must stay safe for those services, and must never
  lock its owner out: no `AllowUsers`/`Match` block, listen address or port in
  the SSH drop-in, no change to the host's SSH firewall rules.
- **Topology from the inventory.** `group_vars/all/topology` reads the
  managers and workers from the `managers` and `nodes` groups, and each
  host's `yakir_role`, `yakir_interface`, `yakir_local_path_dir` and
  `yakir_gpu`. The control plane's taint follows its role
  (`controlplane+worker` stays schedulable whatever the worker count) and
  Cilium's operator replicas the node count. Only the first manager takes the
  ingress address, its port checks and firewall rules, and runs HAProxy.
- `deploy-to-baremetal` generates `ansible/baremetalinventory` through
  `deploy-nodes.py`, from the operator's nodes file (`--nodes-file`, also
  gitignored) or the single-host flags. Never commit either, never hand-edit
  the inventory. `deploy-lib.sh` holds the address checks the script sources.

## Commands

```sh
cd ansible && ansible-lint          # the gate; must be clean at profile "production"
cd ansible && ansible-galaxy collection install -r requirements.yml -p ./collections
.github/scripts/install-collections.sh   # same, from the repo root, with CI's GitHub fallback
shellcheck -x deploy-to-baremetal deploy-lib.sh   # must stay clean
python3 -m unittest discover -s tests   # deploy-nodes.py (needs PyYAML); flake8, black --check, isort --check-only clean
tests/deploy-lib-test.sh            # the node, CNI and NAT checks of deploy-lib.sh; must pass
.github/scripts/release-test.sh     # the release rules (bump, pending, notes, fold); must pass
```

**Run `ansible-lint` from `ansible/`, not from the repo root.** `ansible.cfg`
lives there and sets `collections_path`; from anywhere else every module
resolves as unknown and you get ~30 phantom `syntax-check[unknown-module]`
errors that are really one missing install.

CI (`.github/workflows/ansible-lint.yml`, job `build`) runs the same command:
`pip install -r requirements.txt`, then `.github/scripts/install-collections.sh` (Galaxy, or
each collection from its GitHub repository at a pinned commit when Galaxy fails; it fails when an
installed version differs from `requirements.yml`), then `ansible-lint --offline` from `ansible/`.
**Bumping a collection in `requirements.yml` means bumping its line in that script's `FALLBACK` too** (every run checks it). Both
CI jobs run on the cluster's runners (`runs-on: yakir`). The `lint` job
(`.github/workflows/lint.yml`) runs shellcheck on every tracked `*.sh`, plus
`shellcheck -x deploy-to-baremetal deploy-lib.sh .claude/scripts/base-ref`,
`tests/deploy-lib-test.sh`, flake8/black/isort and the unit tests of `deploy-nodes.py`, then
`.github/scripts/release-test.sh`.

## Layout that matters

```
ansible/
  group_vars/all/global    global + transversal variables — the widest scope
  group_vars/all/topology  managers and workers, read from the inventory groups
  group_vars/{leader,managers,nodes}/
  roles/                   see README for the one-line description of each
```

Variable precedence is load-bearing: `group_vars/` overrides a role's
`defaults/main.yml`. Put environment-shaped values in `group_vars`, overridable
defaults in `defaults/`, and genuine constants in role `vars/`. Reaching for a
higher scope to fix a value that belongs in a role default is how this stack
gets hard to reason about.

## Playbook order

`ansible/playbook.yml` runs four plays, and the order is a dependency chain,
not a preference:

1. **managers + nodes** — `baremetal_host` (first, so its checks fail before
   anything changes), `internal_repos`, `host_prerequisites` (before any apt
   cache update or sysctl reload), `base`, `linux_hardening`, `crio`
2. **managers**, `serial: 1` — `helm`, `k8s`, `haproxy`
3. **nodes** — `k8s` (worker tag)
4. **leader** — `cni`, `csi`, `postinstall`, `ingress`, `cert_manager`,
   `reloader`, `reflector`, `monitoring`, `logcollect`, `tracing`, `backup`,
   `kube_ovn`, `multus`, `virtualization`, `gpu`, `bench`, `gitops`

`serial: 1` on the manager play is deliberate — control-plane init is not
parallelisable. Monitoring, log collection and tracing always run. Some
cluster roles are conditional on a switch (`kube_ovn`, `multus` and
`virtualization` on `--cloud-in-k8s`, `gpu` on `--gpu`) or on a secret being
set (`backup`, `gitops`). Preserve those guards when editing.

## Rules

- **Idempotence is the contract.** Every task must be safe to run twice. Prefer
  modules over `command`/`shell`; when you must shell out, set `changed_when`
  and `creates`/`removes` deliberately.
- **Readiness gates exclude terminal pods.** Every `kubectl wait
  --for=condition=Ready` carries
  `--field-selector=status.phase!=Failed,status.phase!=Succeeded`, alongside any
  `--selector`. An Evicted pod never goes Ready and would hold the wait for its
  full timeout. Never narrow it to `status.phase=Running`: `kubectl wait`
  resolves its selection once and then watches those pods by name, so that form
  passes as soon as the fastest pod is ready.
- **Don't relax the linter.** `.ansible-lint` pins `profile: production`. A
  targeted `# noqa` with a comment explaining why beats widening
  `exclude_paths`.
- **Collections are pinned** in `requirements.yml`. Don't float a version to
  make something work; the pin is the reproducibility guarantee.
- **Never commit** `ansible/baremetalinventory`, `nodes.yml`,
  `ansible/group_vars/master/passwords`, or what a pre-v2.0.0 checkout left
  behind (`Vagrantfile`, `.vagrant/`, `ansible/inventory`, `ansible/tfinventory`,
  `ansible/sizing_vars.yml`, `tf/`, `*.tfstate`, `*.tfvars`). All are
  gitignored for a reason.
- **Never run `./deploy-to-baremetal`**: it reconfigures a real host. Hand the
  command to a human.
- Task names are read by an operator watching a run at 3am. Write them for that
  reader.

## Workflow phases

Every non-trivial development request follows this sequence, driven by **OpenSpec**
(spec-driven development). Each OpenSpec step is an `openspec-*` skill committed in this
repository (`.agents/skills/`, linked into `.claude/skills/`): `/opsx:explore` below means the
`openspec-explore` skill, `/opsx:propose` the `openspec-propose` skill, and so on. Where
OpenSpec also generated `/opsx:<name>` (Claude Code) or `/opsx-<name>` (opencode, `agy`)
commands, they run the same skills. The chain skills (`new-task`, `post-impl-check`,
`push-pr`) sit next to them in `.agents/skills/`, linked into `.claude/skills/` too.

1. **Task intake** — `new-task`: create the local branch.
2. **Explore** — `/opsx:explore`: think the change through with the user until the requirements
   are agreed. *(user gate 1)*
3. **Propose** — `/opsx:propose`: write the change (proposal, specs, design, tasks). The user
   confirms the proposal. *(user gate 2 — this is the plan approval)*
4. **Apply** — `/opsx:apply`: implement the tasks without asking for further approval, unless
   the scope materially changes or a fork only the user can resolve appears.
5. **Verify** — `/opsx:verify`: check the implementation against the change artifacts.
6. **Post-implementation check** — `post-impl-check`: linters, tests, dev-rules pass, two
   parallel review agents (quality + security).
7. **Push** — `push-pr`: commit, push with `--force-with-lease`, open or update the PR.
8. **Archive** — automatic: when the PR merges, `.github/workflows/openspec-archive.yml` archives
   every complete change onto the rolling `chore/openspec-archive` PR and merges it.
9. **Release** — automatic: when a `feat`, `fix` or `<type>!` PR merges,
   `.github/workflows/release.yml` tags the merge commit `vX.Y.Z`, publishes its GitHub release from
   the notes the PR added to `CHANGELOG/unreleased.md`, and merges a `chore(release)` PR that moves
   them into `CHANGELOG/CHANGELOG-X.Y.md`. After each merge, check that the tag, the release and the
   notes PR came out (`gh run list --workflow release`, `gh release view`); report a red run, and
   never tag or release by hand on top of it.

Phases 4 → 7 run as one automatic chain after gate 2. If a step fails, stop: report what failed
and what was skipped, and wait for the user. A halt is a stop, not a retry. The user can opt out
("just the check", "don't push", "no chain").

### Diff base

Every diff and PR target follows the branch's base, printed by `.claude/scripts/base-ref`
(`--name` for the bare branch name). It uses the `mr-base` helper when installed, else the base
recorded in `git config branch.<branch>.mrbase`, else the remote default branch.

## Development rules — apply on every code change

- **Clean Architecture**: dependencies point inward (domain → application → infrastructure is
  the layering; inner layers never import outer ones). Ports live in the inner layer, adapters
  in the outer.
- **SOLID**: one reason to change per unit; extend by composition; honor supertype contracts;
  small interfaces; inject collaborators.
- **Clean Code**: meaningful names, small functions, no dead code, no commented-out blocks, no
  unused imports, no comments restating the code.
- **KISS**: the simplest implementation that meets the requirement. Rule of three before
  extracting an abstraction. No error handling for impossible states.

## Coding style

The **official** style guide of each language, enforced by its linters:

| Language | Style |
|---|---|
| Ansible | `ansible-lint`, profile `production` (`ansible/.ansible-lint`) |
| Shell | Google Shell Style + `shellcheck` |

The CI jobs are the contract: `build` (`.github/workflows/ansible-lint.yml`, ansible-lint) and
`lint` (`.github/workflows/lint.yml`, shellcheck, the release script test) must pass locally before a push. A sub-package
config never overrides the repository root config.

## Specialist agents

Delegate scoped implementation work to the language IC agent (`ansible-ic`, `shell-ic`)
and reviews to
`quality-reviewer` and `security-reviewer`. Their definitions are in `.claude/agents/` (Claude
Code), `.opencode/agents/` (opencode) and `.agents/agents/` (agy).

## PR discipline

- The PR title's conventional type sets the release: `feat` → minor, `fix` → patch, `<type>!` →
  major (breaking), anything else → none. Choose it deliberately.
- A `feat`, `fix` or breaking PR adds its release notes as one-line bullets under `### Improvement`
  or `### Bug Fix` in `CHANGELOG/unreleased.md`. Never write a version number: the `release`
  workflow picks it at merge.
- Never push until linters pass and both review agents are clean of HIGH and MEDIUM findings.
- Update the commit message and PR description from the full diff on every push.
- Refresh README / docs in the same commit when a public interface, flag or config changes.
- Force-push only with `--force-with-lease`. No PR labels unless asked.

## No personal or sensitive data — ever

**Absolutely never** commit personal or sensitive data to this repository, whatever its
visibility. This covers code, config, comments, OpenSpec artifacts, docs, commit messages,
branch names, and PR or issue text.

- **Personal data**: anything about the people working here or their machines and networks:
  host names, private IP addresses and subnets, SSH users and ports, MAC addresses, Wi-Fi
  names, hardware details, absolute paths containing a username (`/Users/<name>/…`,
  `/home/<name>/…`), and email addresses beyond the git author identity.
- **Sensitive data**: secrets, tokens, API keys and private keys, even revoked or
  placeholder-looking ones.
- **Write it generically**: `192.0.2.10` (RFC 5737), `example.com`, `~/…`, `<host>`. A value
  the code really needs goes in a variable, an ignored local file, or a CI secret.
- **Scan before committing**: grep the diff and the PR text for home paths, RFC 1918 addresses
  (10/8, 172.16/12, 192.168/16) and key prefixes. The security reviewer reports a hit as
  **HIGH** on a public repository and **MEDIUM** on a private one; both block the push.
- **Already pushed?** Stop and tell the user what is exposed and where. Never rewrite history
  on your own.
