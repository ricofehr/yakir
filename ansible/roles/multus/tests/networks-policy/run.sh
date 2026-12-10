#!/bin/bash
# Evaluates the cloud-in-k8s networks admission policy, rendered from the role,
# against the pods of cases.yaml, off-cluster, with the CEL library Kubernetes
# uses. Needs ansible-playbook and go. Run from anywhere.
set -euo pipefail

cd "$(dirname "$0")"
rendered="$(mktemp -d)"
trap 'rm -rf "$rendered"' EXIT

ANSIBLE_DEPRECATION_WARNINGS=False ansible-playbook -i localhost, -c local render.yml \
  -e "networks_policy_dest=$rendered/policy.yml" > /dev/null
go run . "$rendered/policy.yml" cases.yaml
