# Used by `tflint --recursive --chdir=tf --config="$PWD/.tflint.hcl"` (lint CI job).
plugin "terraform" {
  enabled = true
  preset  = "recommended"
}
