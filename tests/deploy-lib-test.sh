#!/usr/bin/env bash
#
# Off-line test of the checks deploy-to-baremetal sources from deploy-lib.sh:
# each check runs in a subshell whose deployhelp prints "refused" and exits, as
# the script's own exits before anything runs.
#
# The variables set below are read by the sourced checks (SC2034); the lint
# job follows the source with shellcheck -x, the plain pass cannot (SC1091).
# shellcheck disable=SC1091,SC2034

set -uo pipefail

# shellcheck source=SCRIPTDIR/../deploy-lib.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/deploy-lib.sh"
failures=0

deployhelp() {
  echo refused
  exit 1
}

# Runs the rest of the arguments in a subshell and checks its last line:
# "refused" when deployhelp ran, "passed" otherwise.
check() {
  local name="$1" want="$2" got
  shift 2
  got="$( ("$@" && echo passed) | tail -n 1)"
  if [[ "${got}" == "${want}" ]]; then
    echo "ok   ${name}"
  else
    echo "FAIL ${name}: wanted ${want}, got ${got}"
    failures=$((failures + 1))
  fi
}

nodes_file="$(mktemp)"
trap 'rm -f "${nodes_file}"' EXIT

# --- check_nodes_flags ---------------------------------------------------
NODES_FILE="" ADD_NODE="" ANSIBLE_TAGS=""
check "single-host flags alone" passed check_nodes_flags --host-ip --gpu
NODES_FILE="${nodes_file}"
check "nodes file alone" passed check_nodes_flags
check "nodes file and --host-ip" refused check_nodes_flags --host-ip
NODES_FILE="/nonexistent/nodes.yml"
check "unreadable nodes file" refused check_nodes_flags
NODES_FILE="" ADD_NODE="192.0.2.11"
check "--add-node without a nodes file" refused check_nodes_flags
NODES_FILE="${nodes_file}" ADD_NODE="worker1"
check "--add-node not an address" refused check_nodes_flags
ADD_NODE="192.0.2.11"
check "--add-node with a nodes file" passed check_nodes_flags
ANSIBLE_TAGS="worker"
check "--add-node with --ansible-tags" refused check_nodes_flags
ANSIBLE_TAGS=""
NODES_FILE="" ADD_NODE=""

# --- check_cni_for_nodes -------------------------------------------------
CNI_PLUGIN=calico
check "calico on one node" passed check_cni_for_nodes 1
check "calico on two nodes" refused check_cni_for_nodes 2
CNI_PLUGIN=cilium
check "cilium on two nodes" passed check_cni_for_nodes 2

# --- check_nat_external_network ------------------------------------------
CLOUD_IN_K8S=true NAT_EXTERNAL_CIDR=192.0.2.0/24 NAT_EXTERNAL_GATEWAY=192.0.2.1
NAT_EXTERNAL_EXCLUDE_IPS=192.0.2.1..192.0.2.199
check "every node in the network" passed check_nat_external_network 192.0.2.250 192.0.2.10 192.0.2.11
check "a worker outside the network" refused check_nat_external_network 192.0.2.250 192.0.2.10 198.51.100.5
check "the host outside the network" refused check_nat_external_network 192.0.2.250 198.51.100.10
NAT_EXTERNAL_EXCLUDE_IPS=""
check "half an external network" refused check_nat_external_network 192.0.2.250
NAT_EXTERNAL_CIDR="" NAT_EXTERNAL_GATEWAY=""
check "no external network" passed check_nat_external_network 192.0.2.250

if ((failures > 0)); then
  echo "${failures} failed"
  exit 1
fi
echo "all passed"
