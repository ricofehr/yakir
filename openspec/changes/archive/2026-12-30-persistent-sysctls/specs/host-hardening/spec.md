## MODIFIED Requirements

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

## ADDED Requirements

### Requirement: Hardening sysctls survive a reboot
The hardening SHALL write its sysctls to `/etc/sysctl.d/60-yakir-hardening.conf`, which
the host applies at every boot after its own defaults and before Cilium's override file.

#### Scenario: Reboot
- **WHEN** the host reboots after a deployment
- **THEN** every hardening sysctl has the value the deployment set, before any replay

#### Scenario: Settings reapplied
- **WHEN** `systemd-sysctl` runs again on a deployed host
- **THEN** no hardening sysctl changes value
