# Spec Delta

## Purpose

Records changes to security-relevant files and privileged commands on every yakir host with
auditd, without disturbing the host's own audit setup, and keeps that trail in Loki.

## ADDED Requirements

### Requirement: auditd runs on every host
Every deploy SHALL install auditd on every manager and worker, enable it, and start it, so it
starts again at boot.

#### Scenario: After a run
- **WHEN** a host is inspected after the run
- **THEN** the `auditd` service is enabled and active, and `auditctl -s` reports auditing enabled

### Requirement: yakir's audit rules cover the security-relevant paths
yakir SHALL load audit rules that record writes and attribute changes to:
- the identity files: `passwd`, `group`, `shadow`, `gshadow`, `opasswd`;
- `sudoers` and `sudoers.d`;
- the sshd configuration and its drop-in directory;
- `/etc/kubernetes`, which holds the configuration, the PKI and the static manifests;
- the kubelet's configuration and PKI;
- the cron files and spools;
- systemd unit directories;
- the audit configuration itself.

Each group SHALL carry its own audit key.

#### Scenario: sudoers edited
- **WHEN** a user edits a file in `/etc/sudoers.d`
- **THEN** `ausearch -k sudoers` returns that event with the user's login uid

#### Scenario: Kubernetes PKI touched
- **WHEN** a file below `/etc/kubernetes/pki` is written
- **THEN** an event with the Kubernetes key records the file and process

### Requirement: Privileged commands by human users are recorded
yakir SHALL record every program executed with effective uid 0 by a session whose login uid is
a human user (1000 or above, and set), and every run of the privilege tools `sudo`, `su`,
`passwd`, `chsh`, `newgrp`, `mount`, `umount` and `crontab` by such a session. Processes with no
login uid, such as containers, system services and the kubelet mounting volumes, SHALL NOT be
recorded by these rules.

#### Scenario: sudo by an operator
- **WHEN** an operator logged in over SSH runs `sudo systemctl restart kubelet`
- **THEN** events record the `sudo` execution and the `systemctl` command with the operator's login uid

#### Scenario: A container's root process
- **WHEN** a root process inside a container executes a program
- **THEN** the privileged-command rule records nothing for it

#### Scenario: The kubelet mounts a volume
- **WHEN** the kubelet runs `mount` for a pod's volume
- **THEN** no privileged-tool event is recorded

### Requirement: The host's own audit rules are kept
yakir SHALL add its rules as a single file of its own and SHALL NOT change or remove the host's
other audit rule files. It SHALL NOT make the audit configuration immutable, so the host's owner
can still change rules without a reboot.

#### Scenario: A host with its own rules
- **WHEN** a host already has a rules file of its own under `/etc/audit/rules.d`
- **THEN** after the run that file is unchanged, and both its rules and yakir's are loaded

#### Scenario: Not locked
- **WHEN** `auditctl -s` is read after the run
- **THEN** it reports `enabled 1`, not `2`

### Requirement: auditd rotates its log and never stops the host
yakir SHALL configure auditd to rotate its own log files at a fixed size and keep a fixed number
of them. Low or full disk SHALL be reported to syslog or suspend logging. It SHALL NOT halt the
host or switch it to single-user mode.

#### Scenario: The log reaches its size
- **WHEN** `audit.log` reaches the configured size
- **THEN** auditd rotates it and keeps at most the configured number of files

#### Scenario: The disk fills up
- **WHEN** the filesystem holding the audit log runs out of space
- **THEN** auditd suspends logging or reports to syslog, and the host keeps running

### Requirement: The auditd log reaches Loki
The cluster's log pipeline SHALL ship every host's auditd log to Loki with the labels
`job=auditd` and the node's name, without the records that carry command arguments
(`EXECVE`, `PROCTITLE`, sudo's `USER_CMD`, `TTY`, `USER_TTY`): those stay in the host's own log, so a secret passed on a root
command line never reaches Loki.

#### Scenario: Query an event
- **WHEN** a sudoers change was recorded on a node a minute ago
- **THEN** `{job="auditd", node="<node>"}` in Loki returns its record

#### Scenario: A root command with a secret argument
- **WHEN** an operator runs `sudo <command> --token <value>`
- **THEN** Loki holds its `SYSCALL` record (binary, user, key) and no record with `<value>`, while `/var/log/audit/audit.log` on the host still has it

### Requirement: A host-audit replay is idempotent
Running the host-audit role twice SHALL report no change on the second run and SHALL NOT reload
the rules or restart auditd.

#### Scenario: Second run
- **WHEN** the `auditd` tag is replayed on a host where it already ran
- **THEN** no task reports a change
