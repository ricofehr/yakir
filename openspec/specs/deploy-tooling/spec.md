# deploy-tooling Specification

## Purpose
Defines how `deploy-to-baremetal` applies yakir to a cluster, including a live one that only
needs some roles replayed.

## Requirements

### Requirement: A subset of roles can be applied to a live cluster
`deploy-to-libvirt --ansible-tags <list>` SHALL pass the list to `ansible-playbook --tags`,
leaving every other role untouched.

#### Scenario: Prerequisites on a live cluster
- **WHEN** an operator runs `deploy-to-libvirt … --ansible-tags gitops,csi,ingress,haproxy,monitoring`
- **THEN** only those roles' tasks run, and terraform reports no infrastructure change

### Requirement: The cloud-in-k8s prerequisites are switched on by a flag
`deploy-to-libvirt --cloud-in-k8s` SHALL turn the cloud-in-k8s prerequisites switch on for the
playbook run. Without the flag the switch SHALL stay off.

#### Scenario: Flag given
- **WHEN** an operator runs `deploy-to-libvirt … --cloud-in-k8s`
- **THEN** the playbook receives the switch as on

#### Scenario: Flag absent
- **WHEN** an operator runs `deploy-to-libvirt` without the flag
- **THEN** the playbook receives nothing about the prerequisites and their roles are skipped

### Requirement: The external network is described by flags and checked before anything is built
`deploy-to-libvirt` SHALL accept `--nat-external-cidr`, `--nat-external-gateway` and
`--nat-external-exclude-ips` (comma-separated addresses or `first..last` ranges) and pass
them to the playbook with the VMs' interface name. Before terraform or the playbook run, it
SHALL refuse the three unless all are given with `--cloud-in-k8s`, and any value that is not
a valid IPv4 CIDR, or an address or range inside it.

#### Scenario: A complete external network
- **WHEN** an operator runs `deploy-to-libvirt … --cloud-in-k8s --nat-external-cidr 192.0.2.0/24 --nat-external-gateway 192.0.2.1 --nat-external-exclude-ips 192.0.2.1..192.0.2.199`
- **THEN** the playbook receives the three values and the interface name

#### Scenario: Gateway or excluded ranges missing
- **WHEN** `--nat-external-cidr` is given without `--nat-external-gateway` or without `--nat-external-exclude-ips`
- **THEN** the script says the three go together and exits before terraform runs

#### Scenario: Out-of-range values
- **WHEN** the CIDR has an octet above 255 or a prefix above 32, the gateway or an excluded range lies outside the CIDR, or a range ends before it starts
- **THEN** the script names the offending value and exits before terraform runs

#### Scenario: External network without the switch
- **WHEN** `--nat-external-cidr` and `--nat-external-gateway` are given without `--cloud-in-k8s`
- **THEN** the script says the flags need `--cloud-in-k8s` and exits before terraform runs

#### Scenario: A value spanning several lines
- **WHEN** `--nat-external-exclude-ips` holds a valid range followed by a newline and more text
- **THEN** the script refuses the whole value and exits before terraform runs

#### Scenario: Malformed value
- **WHEN** `--nat-external-exclude-ips` holds something that is not an IPv4 address or a `first..last` range
- **THEN** the script names the offending value and exits before terraform runs

### Requirement: The external network is the nodes' own network
`deploy-to-libvirt` SHALL refuse, before terraform or the playbook run, a `--nat-external-cidr`
that does not contain the control-plane address and every manager and worker address: the NAT
gateways reach the external network through the nodes' interface.

#### Scenario: A network the nodes are not on
- **WHEN** `--nat-external-cidr 198.51.100.0/24` is given while the nodes are in `192.0.2.0/24`
- **THEN** the script names a node address outside the CIDR and exits before terraform runs

#### Scenario: A subnet of the node network holding every node
- **WHEN** the CIDR contains the control-plane address and all eight node addresses
- **THEN** the check passes

### Requirement: The GitHub runner prerequisites are enabled by four flags
Both deploy scripts SHALL accept the four `--github-runners-*` flags (App ID, installation
ID, key file, repository list) and pass them to the playbook, the key file as an absolute path
only. Before anything is built, they SHALL refuse a run that gives some but not all four,
gives them without `--gitops-repo`, names an unreadable key file, or names a repository that
cannot be part of a namespace name.

#### Scenario: All four flags
- **WHEN** an operator runs either script with the four flags and a readable key file
- **THEN** the playbook receives the App ID, the installation ID, the key file's absolute path and the repository list, and never the key's content

#### Scenario: Some of the flags
- **WHEN** an operator runs either script with `--github-runners-app-id` alone
- **THEN** the script prints which flags are missing and exits before running Terraform or Ansible

#### Scenario: Without the gitops role
- **WHEN** an operator gives the four flags without `--gitops-repo`
- **THEN** the script says `--gitops-repo` is missing and exits before running Terraform or Ansible

#### Scenario: Unreadable key file
- **WHEN** an operator gives a `--github-runners-app-key-file` the script cannot read
- **THEN** the script says so and exits before running Terraform or Ansible

#### Scenario: Relative key file
- **WHEN** an operator gives a readable key file as a relative path
- **THEN** the playbook receives its absolute path

#### Scenario: A repository name that is not a namespace label
- **WHEN** an operator gives `--github-runners-repos` a name with an uppercase letter, a quote or more than 52 characters
- **THEN** the script names it and exits before running Terraform or Ansible

#### Scenario: No flag
- **WHEN** an operator runs either script without the four flags
- **THEN** the playbook receives no runner variable and the runner prerequisites are skipped
