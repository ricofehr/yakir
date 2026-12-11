#!/bin/bash
# Runs the virtualization role's CDI CRD filter and its assert, taken from the
# role as they are, against the operator manifests of cases.yml, off-cluster.
# Needs ansible-playbook only. Run from anywhere.
set -euo pipefail

cd "$(dirname "$0")"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# PyYAML ships with Ansible: use the interpreter Ansible runs on.
python="$(ansible --version 2> /dev/null | sed -n 's/^ *python version = .*(\(\/.*\))$/\1/p')"
"$python" -I build.py "$PWD/../../tasks/main.yml" "$PWD/../../vars/main.yml" cases.yml "$work/play.yml"

ANSIBLE_DEPRECATION_WARNINGS=False \
  ansible-playbook -i localhost, -c local "$work/play.yml" > "$work/out" 2>&1 || true
if grep -q '"msg": "unexpected outcome' "$work/out"; then
  grep -E '^PLAY \[|"msg": "unexpected outcome' "$work/out" | grep -B1 'unexpected outcome' | grep -v '^--$'
  exit 1
fi
if ! grep -q 'failed=0' "$work/out"; then
  tail -n 20 "$work/out"
  exit 1
fi
echo "$(grep -c '^PLAY \[' "$work/out") cases, all as expected"
