# host-hardening Specification

## Purpose
Defines what yakir's hardening changes on a shared bare-metal host, so hardening never
breaks login, boot or the host's other services.

## Requirements

### Requirement: Bare-metal hardening leaves the boot setup alone
The hardening SHALL NOT change the boot loader configuration, rename network interfaces or
reboot the host.

#### Scenario: Boot configuration
- **WHEN** the deployment runs
- **THEN** `/etc/default/grub` is unchanged, interface names are unchanged and the host was not rebooted

### Requirement: SSH hardening keeps the host's access patterns
SSH hardening SHALL be applied without replacing the main `sshd_config`: root login and
password authentication are refused, while TCP port forwarding and IPv6 listening keep working.

#### Scenario: Port forwarding
- **WHEN** an operator runs `ssh -L 8001:127.0.0.1:8001` to the host after the deployment
- **THEN** the tunnel works

#### Scenario: Password login
- **WHEN** a client tries password authentication
- **THEN** the server refuses it

#### Scenario: Another file allows passwords
- **WHEN** a host file read before the drop-in enables password authentication
- **THEN** the run fails, names the setting, and removes the drop-in so a later sshd restart still works

### Requirement: Kernel hardening keeps IPv6 and pod routing working
Kernel hardening SHALL leave IPv6 enabled with its router advertisement and address
autoconfiguration, keep the kernel's own `pid_max`, and set reverse-path filtering to loose
mode on the host's interfaces. With Cilium as the CNI, `net.ipv4.conf.all.rp_filter` SHALL be
0, the value Cilium requires; `net.ipv4.conf.default.rp_filter` SHALL stay 2. Every other
hardening sysctl it applied before this change SHALL keep its value.

#### Scenario: IPv6 listener
- **WHEN** a service on the host listens on `[::]:443`
- **THEN** it still starts after the deployment

#### Scenario: Many threads
- **WHEN** containers and host applications together run more than 65536 threads
- **THEN** new threads are still created

#### Scenario: Same sysctls as before
- **WHEN** the hardening replays on a node it already ran on with this change
- **THEN** no sysctl task reports a change

#### Scenario: Cilium cluster
- **WHEN** the deployment runs with Cilium as the CNI, and again after it
- **THEN** `net.ipv4.conf.all.rp_filter` reads 0, the host's physical and bridge interfaces
  read 2, and neither run reports a change to it after the first

#### Scenario: Other CNI
- **WHEN** the deployment runs with another CNI
- **THEN** `net.ipv4.conf.all.rp_filter` reads 2

### Requirement: PAM rules apply only where their module exists
Each PAM rule SHALL be written only when the host provides the module it references. A rule
whose module is missing SHALL be skipped and reported, never written.

#### Scenario: Module missing on a recent Ubuntu
- **WHEN** the host has no `pam_tally.so`
- **THEN** no rule referencing it is written, console login still works, and the run reports the skipped rule

#### Scenario: Module present
- **WHEN** the host provides the module a rule references
- **THEN** the rule is written

#### Scenario: Blocks of the host's owner
- **WHEN** the host has a PAM block written by its owner's own Ansible
- **THEN** the run leaves it untouched

### Requirement: Bare metal keeps sudo, su and password hashing
The hardening SHALL NOT restrict `sudo` and `su` to the wheel group, and SHALL NOT change the
host's password hashing.

#### Scenario: Password sudo
- **WHEN** an account with password `sudo` rights runs `sudo` after the deployment
- **THEN** it is still allowed

### Requirement: Key-based SSH login keeps working for the host's users
The hardening SHALL NOT restrict which users, addresses or networks may log in over SSH: it
SHALL NOT set `AllowUsers`, `AllowGroups`, `DenyUsers`, `DenyGroups`, `ListenAddress`, `Port`
or `AuthorizedKeysFile`, SHALL NOT add a `Match` block, and SHALL NOT add, change or remove the
host's firewall rules for the SSH port. Public-key authentication SHALL stay on, and the
drop-in SHALL keep offering ciphers, MACs and key exchanges that current OpenSSH clients
negotiate.

#### Scenario: Key login from an allowed network
- **WHEN** a host user whose public key is in its `authorized_keys` connects from a network the
  host's firewall admits for SSH, after the deployment
- **THEN** the login succeeds with that key, as it did before the deployment

#### Scenario: Replay on a hardened host
- **WHEN** the hardening replays on a host built before this change
- **THEN** the sshd drop-in task reports no change, `sshd -T` prints the same settings as
  before, and sshd is not restarted

#### Scenario: Firewall rules for SSH
- **WHEN** the host's ufw admits SSH from a set of networks
- **THEN** after the deployment exactly the same SSH rules exist

### Requirement: Hardening sysctls survive a reboot
The hardening SHALL write its sysctls to `/etc/sysctl.d/60-yakir-hardening.conf`, which
the host applies at every boot after its own defaults and before Cilium's override file.

#### Scenario: Reboot
- **WHEN** the host reboots after a deployment
- **THEN** every hardening sysctl has the value the deployment set, before any replay

#### Scenario: Settings reapplied
- **WHEN** `systemd-sysctl` runs again on a deployed host
- **THEN** no hardening sysctl changes value
