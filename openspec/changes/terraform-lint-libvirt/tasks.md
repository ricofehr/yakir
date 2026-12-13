## 1. Terraform

- [x] 1.1 Add root `.tflint.hcl` (terraform ruleset, `recommended` preset)
- [x] 1.2 Rewrite the deprecated index, interpolation and lookup expressions in `tf/libvirt/main.tf`
- [x] 1.3 Type every variable in `tf/libvirt/variables.tf`
- [x] 1.4 Declare `hashicorp/template` `2.2.0` in `tf/libvirt/provider.tf`
- [x] 1.5 `terraform fmt -recursive tf/`; `terraform fmt -check -recursive` and `tflint --recursive` clean
- [x] 1.6 `terraform init -backend=false && terraform validate` in `tf/libvirt`

## 2. CI

- [x] 2.1 Add Set up Terraform, Set up TFLint and Terraform lint steps to the `lint` job, guarded on `.tf` files
- [x] 2.2 actionlint clean

## 3. Agent rules

- [x] 3.1 `CLAUDE.md`: Terraform is gated in CI; commands section
- [x] 3.2 `.agents/skills/post-impl-check/SKILL.md`: Terraform lint row and CI note
- [x] 3.3 `terraform-ic` repo note in `.claude/agents/`, `.opencode/agents/`, `.agents/agents/`
- [x] 3.4 `.claude/hooks/verify.sh`: drop the "not gated" tflint debt note; `lint.sh` uses the root `.tflint.hcl`
- [x] 3.5 `README.md`: the `lint` job row
- [x] 3.6 fmt-align `tf/libvirt/terraform.tfvars.dist` (whitespace only)
