## Why

`tf/libvirt` fails `terraform fmt -check` and carries 29 tflint warnings, so the `lint` CI job
checks shell only and the agent rules describe Terraform as known, ungated debt. Agents working
there have to "leave it no worse", and nothing stops new drift. The libvirt path is no longer the
default deployment (bare metal is), but it stays supported, so it should be held to the same
gate as the rest of the repository.

## What Changes

- Format `tf/libvirt` with `terraform fmt`.
- Clear the tflint warnings under the terraform ruleset's `recommended` preset, configured in a
  new root `.tflint.hcl`, without changing what Terraform builds: square-bracket splats instead of
  `.*`, plain expressions instead of interpolation-only strings, attribute access instead of
  two-argument `lookup`, a type on every variable, and a version constraint for the implicit
  `hashicorp/template` provider.
- Add Terraform fmt and tflint steps to the `lint` job of `.github/workflows/lint.yml`, guarded on
  the presence of `.tf` files.
- Update the agent rules (`CLAUDE.md`, the `post-impl-check` skill, `terraform-ic` in its three
  formats, the verify hook) to say Terraform is gated, instead of describing ungated debt.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `agent-tooling`: the CI lint requirement now covers Terraform as well as shell.

## Impact

- `tf/libvirt/*.tf`: formatting and equivalent expressions; no resource, argument value or
  variable name changes. A `terraform plan` against an existing libvirt deployment is expected to
  show no change.
- New `.tflint.hcl`; `.github/workflows/lint.yml`; agent rule files, `README.md`, `.claude/hooks/verify.sh`
  and `lint.sh`.
- `tf/libvirt/terraform.tfvars.dist` fmt-aligned (whitespace only), so the `terraform.tfvars`
  `deploy-to-libvirt` copies from it passes `terraform fmt -check`.
- `deploy-to-libvirt` is untouched: it passes no `-var` and reads `terraform.tfvars`, whose values
  match the new variable types.
