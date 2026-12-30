## ADDED Requirements

### Requirement: The deployment's sysctls survive a reboot
Every sysctl the deployment sets SHALL live in a `60-yakir-*.conf` file under
`/etc/sysctl.d/`, which the host applies at every boot. The deployment SHALL leave none of
its own lines in `/etc/sysctl.conf`. It SHALL remove there only the lines with exactly the
key and value it wrote, never a line with another value, and keep a backup of the file.

#### Scenario: Bridge settings after a reboot
- **WHEN** the host reboots after a deployment
- **THEN** `net.bridge.bridge-nf-call-iptables` and `net.bridge.bridge-nf-call-ip6tables` read 1,
  from `/etc/sysctl.d/60-yakir-bridge.conf`, before any replay

#### Scenario: Host upgraded from an earlier version
- **WHEN** the deployment runs on a host whose `/etc/sysctl.conf` holds the lines an earlier
  version wrote
- **THEN** those lines are gone afterwards, and the same values are in the `60-yakir-*.conf` files

#### Scenario: Owner's own value
- **WHEN** `/etc/sysctl.conf` holds a line of the host's owner for a key the deployment sets,
  with another value
- **THEN** that line is kept

#### Scenario: Replay
- **WHEN** the deployment runs again on a host where it already ran with this change
- **THEN** no sysctl task reports a change
