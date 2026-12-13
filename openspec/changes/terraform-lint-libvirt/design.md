## Context

`tf/libvirt` was written for Terraform 0.12-era syntax and the `dmacvicar/libvirt` 0.7.1
provider. It renders cloud-init through the archived `hashicorp/template` provider, which it
never declared. `deploy-to-libvirt` runs `terraform init && terraform apply` in that directory with
`terraform.tfvars` (copied from `terraform.tfvars.dist` when missing) and passes no `-var`. The
lock file is gitignored, so each deploy resolves providers from the constraints alone.

## Goals / Non-Goals

**Goals:** `terraform fmt -check`, tflint (`recommended`) and `terraform validate` clean; CI gates
them; same infrastructure as before.

**Non-Goals:** replacing the `template` provider with `templatefile()` or `cloudinit_config`
(changes the dependency set and the data-source graph; a separate change), removing the commented
provisioner blocks, committing a lock file, raising `required_version`.

## Decisions

- **One root `.tflint.hcl`**, terraform plugin at `preset = "recommended"`, no rule disabled:
  every warning had a behaviour-neutral fix.
- **Commands scoped to `tf/`** (`terraform fmt -check -recursive tf`,
  `tflint --recursive --chdir=tf --config="$PWD/.tflint.hcl"`), not the template's repo-wide form:
  the Ansible collections installed (gitignored) under `ansible/` ship `.tf` test fixtures that a
  repo-wide local run would lint. CI and local runs stay identical. The absolute `--config` is
  needed because `--chdir` resolves a relative one against `tf/`.
- **Equivalent rewrites only.**
  - `list.*.name` → `list[*].name` (same legacy splat result for a list of objects).
  - `"${expr}"` → `expr` for the four string-valued interpolation-only expressions.
  - `lookup(element(...), "id")` → `element(...).id`: on an object, the two-argument lookup is
    plain attribute access.
- **Variable types follow the values the code and `terraform.tfvars.dist` already use:** `string`
  for URIs, paths, names and the bridge; `number` for sizes, RAM and vCPU counts; `list(string)` for
  disk, VM name and MAC lists. tfvars numbers and quoted lists convert to these without change.
- **`hashicorp/template` pinned to `2.2.0`**: the implicit source the code already used, and its
  final release (the provider is archived), so an unconstrained init resolves to the same version.
  Exact pin in the style of the existing `dmacvicar/libvirt = "0.7.1"`.
- **`required_version` stays `>= 1.1.0`.** CI uses Terraform 1.17.3 and tflint v0.66.0 with the
  SHA-pinned `hashicorp/setup-terraform` v4.0.1 and `terraform-linters/setup-tflint` v6.3.2 used by
  the other repositories' lint templates; Dependabot's `github-actions` entry keeps them current.
- **Steps guarded with `hashFiles('**/*.tf') != ''`** so the job still passes if the Terraform tree
  is ever removed.

## Risks / Trade-offs

- `template` 2.2.0 has no darwin/arm64 build, so `terraform init` fails natively on Apple silicon
  (as it did before). CI runs on linux/amd64. Local validation on such a host needs an amd64
  Terraform binary under emulation.
- Typed variables reject values that used to be coerced loosely (e.g. a bare string where a list
  was expected). The shipped tfvars and the defaults all match the types.
