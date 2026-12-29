## MODIFIED Requirements

### Requirement: A subset of roles can be applied to a live cluster
`deploy-to-baremetal --ansible-tags <list>` SHALL pass the list to `ansible-playbook --tags`,
leaving every other role untouched.

#### Scenario: Prerequisites on a live cluster
- **WHEN** an operator runs `deploy-to-baremetal … --ansible-tags gitops,csi,ingress,haproxy,monitoring`
- **THEN** only those roles' tasks run

### Requirement: The cloud-in-k8s prerequisites are switched on by a flag
`deploy-to-baremetal --cloud-in-k8s` SHALL turn the cloud-in-k8s prerequisites switch on for
the playbook run. Without the flag the switch SHALL stay off.

#### Scenario: Flag given
- **WHEN** an operator runs `deploy-to-baremetal … --cloud-in-k8s`
- **THEN** the playbook receives the switch as on

#### Scenario: Flag absent
- **WHEN** an operator runs `deploy-to-baremetal` without the flag
- **THEN** the playbook receives nothing about the prerequisites and their roles are skipped

### Requirement: The external network is described by flags and checked before anything is built
`deploy-to-baremetal` SHALL accept `--nat-external-cidr`, `--nat-external-gateway` and
`--nat-external-exclude-ips` (comma-separated addresses or `first..last` ranges) and pass
them to the playbook with the ingress interface name. Before the playbook runs, it SHALL
refuse the three unless all are given with `--cloud-in-k8s`, and any value that is not a valid
IPv4 CIDR, or an address or range inside it.

#### Scenario: A complete external network
- **WHEN** an operator runs `deploy-to-baremetal … --cloud-in-k8s --nat-external-cidr 192.0.2.0/24 --nat-external-gateway 192.0.2.1 --nat-external-exclude-ips 192.0.2.1..192.0.2.199`
- **THEN** the playbook receives the three values and the interface name

#### Scenario: Gateway or excluded ranges missing
- **WHEN** `--nat-external-cidr` is given without `--nat-external-gateway` or without `--nat-external-exclude-ips`
- **THEN** the script says the three go together and exits before the playbook runs

#### Scenario: Out-of-range values
- **WHEN** the CIDR has an octet above 255 or a prefix above 32, the gateway or an excluded range lies outside the CIDR, or a range ends before it starts
- **THEN** the script names the offending value and exits before the playbook runs

#### Scenario: External network without the switch
- **WHEN** `--nat-external-cidr` and `--nat-external-gateway` are given without `--cloud-in-k8s`
- **THEN** the script says the flags need `--cloud-in-k8s` and exits before the playbook runs

#### Scenario: A value spanning several lines
- **WHEN** `--nat-external-exclude-ips` holds a valid range followed by a newline and more text
- **THEN** the script refuses the whole value and exits before the playbook runs

#### Scenario: Malformed value
- **WHEN** `--nat-external-exclude-ips` holds something that is not an IPv4 address or a `first..last` range
- **THEN** the script names the offending value and exits before the playbook runs

### Requirement: The GitHub runner prerequisites are enabled by four flags
`deploy-to-baremetal` SHALL accept the four `--github-runners-*` flags (App ID, installation
ID, key file, repository list) and pass them to the playbook, the key file as an absolute path
only. Before the playbook runs, it SHALL refuse a run that gives some but not all four, gives
them without `--gitops-repo`, names an unreadable key file, or names a repository that cannot
be part of a namespace name.

#### Scenario: All four flags
- **WHEN** an operator runs the script with the four flags and a readable key file
- **THEN** the playbook receives the App ID, the installation ID, the key file's absolute path and the repository list, and never the key's content

#### Scenario: Some of the flags
- **WHEN** an operator runs the script with `--github-runners-app-id` alone
- **THEN** the script prints which flags are missing and exits before running Ansible

#### Scenario: Without the gitops role
- **WHEN** an operator gives the four flags without `--gitops-repo`
- **THEN** the script says `--gitops-repo` is missing and exits before running Ansible

#### Scenario: Unreadable key file
- **WHEN** an operator gives a `--github-runners-app-key-file` the script cannot read
- **THEN** the script says so and exits before running Ansible

#### Scenario: Relative key file
- **WHEN** an operator gives a readable key file as a relative path
- **THEN** the playbook receives its absolute path

#### Scenario: A repository name that is not a namespace label
- **WHEN** an operator gives `--github-runners-repos` a name with an uppercase letter, a quote or more than 52 characters
- **THEN** the script names it and exits before running Ansible

#### Scenario: No flag
- **WHEN** an operator runs the script without the four flags
- **THEN** the playbook receives no runner variable and the runner prerequisites are skipped

## ADDED Requirements

### Requirement: The external network holds the host and ingress addresses
`deploy-to-baremetal` SHALL refuse, before the playbook runs, a `--nat-external-cidr` that does
not contain the host address and the ingress address: the NAT gateways reach the external
network through the host's interface.

#### Scenario: A network the host is not on
- **WHEN** `--nat-external-cidr 198.51.100.0/24` is given while the host is at `192.0.2.10`
- **THEN** the script names the address outside the CIDR and exits before the playbook runs

#### Scenario: A subnet holding both addresses
- **WHEN** the CIDR contains the host address and the ingress address
- **THEN** the check passes

## REMOVED Requirements

### Requirement: The external network is the nodes' own network
**Reason**: Its VM scenarios go with the VM paths; replaced by "The external network holds the host and ingress addresses".
**Migration**: None.
