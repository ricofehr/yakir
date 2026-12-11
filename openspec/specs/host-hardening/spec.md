# host-hardening Specification

## Purpose
Defines what yakir's hardening changes on a host, per profile: disposable VMs (`vm`) or a
shared bare-metal host (`baremetal`), so hardening never breaks login or boot.

## Requirements

### Requirement: The VM profile is the default
Without a profile the hardening SHALL apply the `vm` profile, which keeps the boot loader,
interface naming, full SSH configuration and kernel parameters the VM paths use today.

#### Scenario: libvirt deployment
- **WHEN** `deploy-to-libvirt` runs
- **THEN** the grub configuration, `sshd_config` and sysctl values are the ones rendered before this change

### Requirement: Bare-metal hardening leaves the boot setup alone
With the `baremetal` profile the hardening SHALL NOT change the boot loader configuration,
rename network interfaces or reboot the host.

#### Scenario: Boot configuration
- **WHEN** the deployment runs
- **THEN** `/etc/default/grub` is unchanged, interface names are unchanged and the host was not rebooted

### Requirement: SSH hardening keeps the host's access patterns
With the `baremetal` profile SSH hardening SHALL be applied without replacing the main `sshd_config`: root
login and password authentication are refused, while TCP port forwarding and IPv6
listening keep working.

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
With the `baremetal` profile kernel hardening SHALL leave IPv6 enabled with its router
advertisement and address autoconfiguration, keep the kernel's own `pid_max`, and set
reverse-path filtering to loose mode. The remaining hardening sysctls apply as on the VM
paths.

#### Scenario: IPv6 listener
- **WHEN** a service on the host listens on `[::]:443`
- **THEN** it still starts after the deployment

#### Scenario: Many threads
- **WHEN** containers and host applications together run more than 65536 threads
- **THEN** new threads are still created

### Requirement: PAM rules apply only where their module exists
On every profile each PAM rule SHALL be written only when the host provides the module it
references. A rule whose module is missing SHALL be skipped and reported, never written.

#### Scenario: Module missing on a recent Ubuntu
- **WHEN** the host has no `pam_tally.so`
- **THEN** no rule referencing it is written, console login still works, and the run reports the skipped rule

#### Scenario: Module present
- **WHEN** a VM provides `pam_unix.so`
- **THEN** the password hashing rule is written as before

#### Scenario: Blocks of the host's owner
- **WHEN** a bare-metal host has a PAM block written by its owner's own Ansible
- **THEN** the run leaves it untouched

### Requirement: Bare metal keeps sudo, su and password hashing
With the `baremetal` profile the hardening SHALL NOT restrict `sudo` and `su` to the wheel
group, and SHALL NOT change the host's password hashing.

#### Scenario: Password sudo
- **WHEN** an account with password `sudo` rights runs `sudo` after the deployment
- **THEN** it is still allowed
