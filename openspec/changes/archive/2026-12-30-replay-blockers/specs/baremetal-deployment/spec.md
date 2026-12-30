## ADDED Requirements

### Requirement: Host prerequisites are in place before apt and sysctl changes
The deployment SHALL rebuild the cri-o, Kubernetes and Helm keyrings from the keys upstream
serves, with the same pinned-fingerprint checks, before any task of the run updates the apt
cache, so that a key whose expiry upstream extended never stops a replay before the task that
would refresh it. It SHALL load `br_netfilter` before any task reloads the sysctl settings, and
make it load at every boot.

#### Scenario: Replay with an expired Kubernetes key
- **WHEN** the Kubernetes keyring on the host holds an expired key, upstream serves the same
  fingerprint with a later expiry, and the deployment runs
- **THEN** the keyring is rebuilt before the first apt cache update, and the run continues past it

#### Scenario: Replay with unchanged keys
- **WHEN** the deployment runs again and no upstream key changed
- **THEN** no keyring task reports a change

#### Scenario: Replay after a reboot
- **WHEN** the host rebooted since the last run and the deployment runs again
- **THEN** `br_netfilter` is loaded (at boot, from `/etc/modules-load.d`) before any sysctl task,
  and no sysctl reload fails on the `net.bridge` settings

#### Scenario: Fresh host
- **WHEN** the deployment runs on a host without these repositories
- **THEN** the keyrings are written early and the repositories are added later by their roles,
  as before
