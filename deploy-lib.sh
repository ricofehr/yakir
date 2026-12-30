#!/bin/bash
# Address checks of deploy-to-baremetal. Sourced, not run: the functions
# below that refuse a value print why and call the caller's deployhelp, which
# exits.

IPV4='[0-9]{1,3}(\.[0-9]{1,3}){3}'

# Prints an IPv4 address as a number; fails on an octet above 255.
ip_to_int() {
  local IFS=. octet value=0
  for octet in $1; do
    ((10#$octet <= 255)) || return 1
    value=$((value * 256 + 10#$octet))
  done
  echo "$value"
}

# Succeeds when the value is a dotted IPv4 address with every octet <= 255.
is_ipv4() {
  [[ "$1" =~ ^${IPV4}$ ]] && ip_to_int "$1" > /dev/null
}

# Succeeds when the value is an IPv4 network in CIDR notation.
is_ipv4_cidr() {
  [[ "$1" =~ ^${IPV4}/[0-9]{1,2}$ ]] && ((10#${1#*/} <= 32)) && ip_to_int "${1%/*}" > /dev/null
}

# Succeeds when the address is a valid one inside the CIDR (assumed valid).
in_cidr() {
  local address network mask
  address=$(ip_to_int "$1") || return 1
  network=$(ip_to_int "${2%/*}")
  mask=$(((0xFFFFFFFF << (32 - 10#${2#*/})) & 0xFFFFFFFF))
  (((address & mask) == (network & mask)))
}

# Checks the external network of the cloud-in-k8s NAT gateways, given by
# CLOUD_IN_K8S, NAT_EXTERNAL_CIDR, NAT_EXTERNAL_GATEWAY and
# NAT_EXTERNAL_EXCLUDE_IPS. The arguments are the nodes' addresses, which must
# be on that network. Checked before anything runs: its roles run at the very
# end of the playbook.
check_nat_external_network() {
  local range ip
  local -a exclude_list
  [[ -n "$NAT_EXTERNAL_CIDR$NAT_EXTERNAL_GATEWAY$NAT_EXTERNAL_EXCLUDE_IPS" ]] || return 0
  if [[ -z "$CLOUD_IN_K8S" ]]; then
    echo "--nat-external-cidr, --nat-external-gateway and --nat-external-exclude-ips need --cloud-in-k8s"
    deployhelp
  fi
  # Without excluded ranges every address of the network would be handed out.
  if [[ -z "$NAT_EXTERNAL_CIDR" || -z "$NAT_EXTERNAL_GATEWAY" || -z "$NAT_EXTERNAL_EXCLUDE_IPS" ]]; then
    echo "the external network needs --nat-external-cidr, --nat-external-gateway and --nat-external-exclude-ips together"
    deployhelp
  fi
  if ! is_ipv4_cidr "$NAT_EXTERNAL_CIDR"; then
    echo "not an IPv4 CIDR: '$NAT_EXTERNAL_CIDR'"
    deployhelp
  fi
  if [[ ! "$NAT_EXTERNAL_GATEWAY" =~ ^${IPV4}$ ]] || ! in_cidr "$NAT_EXTERNAL_GATEWAY" "$NAT_EXTERNAL_CIDR"; then
    echo "not an IPv4 address of $NAT_EXTERNAL_CIDR: '$NAT_EXTERNAL_GATEWAY'"
    deployhelp
  fi
  # The whole value at once: checked piece by piece, anything after a newline
  # would reach ansible-playbook unchecked, as extra variables of its own.
  local ipv4_range="${IPV4}(\.\.${IPV4})?"
  if [[ ! "$NAT_EXTERNAL_EXCLUDE_IPS" =~ ^${ipv4_range}(,${ipv4_range})*$ ]]; then
    echo "not a comma separated list of IPv4 addresses or first..last ranges: '$NAT_EXTERNAL_EXCLUDE_IPS'"
    deployhelp
  fi
  IFS=, read -r -a exclude_list <<< "$NAT_EXTERNAL_EXCLUDE_IPS"
  for range in "${exclude_list[@]}"; do
    if ! in_cidr "${range%%..*}" "$NAT_EXTERNAL_CIDR" || ! in_cidr "${range##*..}" "$NAT_EXTERNAL_CIDR" \
       || (($(ip_to_int "${range%%..*}") > $(ip_to_int "${range##*..}"))); then
      echo "not an address or a first..last range of $NAT_EXTERNAL_CIDR: '$range'"
      deployhelp
    fi
  done
  # The NAT gateways reach the external network through the nodes' interface:
  # it is the network the nodes are on, or nothing they send would arrive.
  for ip in "$@"; do
    if ! in_cidr "$ip" "$NAT_EXTERNAL_CIDR"; then
      echo "--nat-external-cidr must be the network the nodes are on: $ip is not in $NAT_EXTERNAL_CIDR"
      deployhelp
    fi
  done
}

# Checks how the nodes are given, from NODES_FILE, ADD_NODE and ANSIBLE_TAGS; the arguments
# are the single-host flags given on the command line, which a nodes file
# replaces.
check_nodes_flags() {
  if [[ -n "$NODES_FILE" ]]; then
    if (($# > 0)); then
      echo "--nodes-file and $* exclude each other: give these per node in the file"
      deployhelp
    fi
    if [[ ! -r "$NODES_FILE" ]]; then
      echo "cannot read $NODES_FILE"
      deployhelp
    fi
  fi
  if [[ -n "$ADD_NODE" ]] && { [[ -z "$NODES_FILE" ]] || ! is_ipv4 "$ADD_NODE"; }; then
    echo "--add-node takes the address of a worker listed in --nodes-file: '$ADD_NODE'"
    deployhelp
  fi
  # A new node needs every role: a tag-scoped run would half-install it.
  if [[ -n "$ADD_NODE" && -n "$ANSIBLE_TAGS" ]]; then
    echo "--add-node runs the whole playbook: leave --ansible-tags out"
    deployhelp
  fi
}

# Refuses a CNI plugin that the host firewall does not let across nodes, given
# by CNI_PLUGIN; the argument is the node count. Calico peers over BGP (179/tcp)
# and tunnels over IP-in-IP, which the yakir nodes rules do not open; Flannel
# and Cilium tunnel over VXLAN (8472/udp), which they do.
check_cni_for_nodes() {
  if (($1 > 1)) && [[ "$CNI_PLUGIN" == "calico" ]]; then
    echo "-c calico is not supported with several nodes: use cilium or flannel"
    deployhelp
  fi
}

# Checks --reserved-pod-range and --no-pod-range-check, given by
# RESERVED_POD_RANGE, NO_POD_RANGE_CHECK, CLOUD_IN_K8S and CNI_PLUGIN. The
# platform is told which pod addresses to keep tenant subnets off; the cni role
# checks every node's pod range against that same value. The check only exists
# for Cilium, so do both flags.
check_reserved_pod_range() {
  if [[ -n "$RESERVED_POD_RANGE$NO_POD_RANGE_CHECK" ]] \
     && [[ -z "$CLOUD_IN_K8S" || "$CNI_PLUGIN" != "cilium" ]]; then
    echo "--reserved-pod-range and --no-pod-range-check need --cloud-in-k8s and -c cilium"
    deployhelp
  fi
  if [[ -n "$RESERVED_POD_RANGE" && -n "$NO_POD_RANGE_CHECK" ]]; then
    echo "--reserved-pod-range and --no-pod-range-check exclude each other"
    deployhelp
  fi
  if [[ -n "$CLOUD_IN_K8S" && "$CNI_PLUGIN" == "cilium" && -z "$RESERVED_POD_RANGE$NO_POD_RANGE_CHECK" ]]; then
    echo "--cloud-in-k8s with -c cilium needs --reserved-pod-range, the pod range given to the platform"
    deployhelp
  fi
  # No leading zeros: the platform may read 010 as octal.
  local octet='(0|[1-9][0-9]{0,2})'
  if [[ -n "$RESERVED_POD_RANGE" ]] \
     && { [[ ! "$RESERVED_POD_RANGE" =~ ^${octet}\.${octet}\.0\.0/16$ ]] \
          || ! ip_to_int "${RESERVED_POD_RANGE%/*}" > /dev/null; }; then
    echo "not a /16 such as 10.244.0.0/16: '$RESERVED_POD_RANGE'"
    deployhelp
  fi
}
