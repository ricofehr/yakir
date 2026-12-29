# yakir — agent rules

These rules are self-contained: they apply to every coding agent working in this repository
(Claude Code, opencode, Antigravity `agy`) and to every subagent, whatever is or is not
configured in the user's home directory. When home-level rules also exist, these win inside
this repository. [README.md](README.md) covers what the project does and how to deploy it;
this file is about not breaking it.

## What this is

Yakir installs a base Kubernetes cluster on Ubuntu (tested on Noble) with
kubeadm. Three deployment paths, one Ansible stack behind all of them:

- **Vagrant** (`./up`) — local VMs, sizings `small` / `medium` / `large`.
- **Terraform + libvirt** (`./deploy-to-libvirt`) — VMs on a KVM hypervisor.
- **Bare metal** (`./deploy-to-baremetal`) — one all-in-one node on an existing,
  shared Ubuntu host. One switch, `global_baremetal`, from which `group_vars`
  derives every difference; roles never test it themselves. Anything that
  touches the host itself (identity, accounts, boot, network, sysctl, PAM, ssh)
  must stay safe for the other services that host runs.
- The deploy scripts create the symlinks and inventories everything else
  depends on: `Vagrantfile`, `ansible/inventory`, `ansible/sizing_vars.yml`,
  `ansible/tfinventory` and `ansible/baremetalinventory`. They are gitignored
  and generated — never commit them, never hand-edit them. `deploy-lib.sh`
  holds the address checks both deploy scripts source.

## Commands

```sh
cd ansible && ansible-lint          # the gate; must be clean at profile "production"
cd ansible && ansible-galaxy collection install -r requirements.yml -p ./collections
terraform fmt -check -recursive tf  # must be clean
tflint --recursive --chdir=tf --config="$PWD/.tflint.hcl"   # must be clean
shellcheck -x deploy-to-libvirt deploy-to-baremetal deploy-lib.sh   # must stay clean
shellcheck up                       # only the pre-existing SC1091 info on venv/bin/activate
.github/scripts/release-test.sh     # the release rules (bump, pending, notes, fold); must pass
```

**Run `ansible-lint` from `ansible/`, not from the repo root.** `ansible.cfg`
lives there and sets `collections_path`; from anywhere else every module
resolves as unknown and you get ~30 phantom `syntax-check[unknown-module]`
errors that are really one missing install.

CI (`.github/workflows/ansible-lint.yml`, job `build`) copies `ansible/.ansible-lint` and
`ansible/requirements.yml` to the root and runs the ansible-lint action there.
Local and CI invocations differ; local is the one you can actually run. The `lint` job
(`.github/workflows/lint.yml`) runs shellcheck on every tracked `*.sh`, plus
`shellcheck -x deploy-to-libvirt deploy-to-baremetal .claude/scripts/base-ref` and `shellcheck -e SC1091 up`,
then `.github/scripts/release-test.sh`, then `terraform fmt -check -recursive tf` and tflint over `tf/` with the root `.tflint.hcl`
(terraform ruleset, `recommended` preset). Both are scoped to `tf/` because the gitignored
collections under `ansible/` ship `.tf` test fixtures. `terraform validate` needs `terraform init -backend=false` in `tf/libvirt`;
its `hashicorp/template` provider has no darwin/arm64 build, so on Apple silicon use an amd64
Terraform binary. Without `terraform`, run tflint alone and report the reduced coverage.

## Layout that matters

```
ansible/
  group_vars/all/global    global + transversal variables — the widest scope
  group_vars/{leader,managers,nodes}/
  sizing_vars/             per-sizing topology (small/medium/large VMs, baremetal)
  inventories/             inventory_small | inventory_medium | inventory_large
  roles/                   26 roles, see README for the one-line description of each
tf/libvirt/                KVM provisioning
vagrantfiles/              one Vagrantfile flavour per sizing
```

Variable precedence is load-bearing: `group_vars/` overrides a role's
`defaults/main.yml`. Put environment-shaped values in `group_vars`, overridable
defaults in `defaults/`, and genuine constants in role `vars/`. Reaching for a
higher scope to fix a value that belongs in a role default is how this stack
gets hard to reason about.

## Playbook order

`ansible/playbook.yml` runs four plays, and the order is a dependency chain,
not a preference:

1. **managers + nodes** — `baremetal_host` (bare metal only, first, so its
   checks fail before anything changes), `internal_repos`, `base`,
   `linux_hardening`, `crio`
2. **managers**, `serial: 1` — `helm`, `keepalived` (not on bare metal), `k8s`, `haproxy`
3. **nodes** — `k8s` (worker tag)
4. **leader** — `cni`, `csi`, `postinstall`, `ingress`, `cert_manager`,
   `reloader`, `reflector`, `monitoring`, `logcollect`, `backup`, `bench`,
   `gitops`

`serial: 1` on the manager play is deliberate — control-plane init is not
parallelisable. Some cluster roles are conditional on `global_cluster_sizing`
(`monitoring` skips `small`, `logcollect` runs only on `large`) or on a secret
being set (`backup`, `gitops`). Preserve those guards when editing.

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
- **Never commit** `ansible/inventory`, `ansible/sizing_vars.yml`,
  `Vagrantfile`, `ansible/group_vars/master/passwords`, `*.tfvars`, or
  `*.tfstate`. All are gitignored for a reason.
- **Never run `terraform apply` or `destroy`.** Produce a plan and hand it to a
  human. Same for `./up` and `./deploy-to-libvirt` — these provision real VMs —
  and for `./deploy-to-baremetal`, which reconfigures a real host.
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
| Terraform | `terraform fmt` + `tflint` |

The CI jobs are the contract: `build` (`.github/workflows/ansible-lint.yml`, ansible-lint) and
`lint` (`.github/workflows/lint.yml`, shellcheck, terraform fmt, tflint) must pass locally before a push. A sub-package
config never overrides the repository root config.

## Specialist agents

Delegate scoped implementation work to the language IC agent (`ansible-ic`, `shell-ic`,
`terraform-ic`) and reviews to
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
