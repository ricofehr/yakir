# Unreleased

## Changes by Kind

### Improvement


### Bug Fix

- Refresh the cri-o, Kubernetes and Helm apt keyrings before the first apt update, so a repository key whose expiry upstream extended no longer stops every replay at its first apt update
- Load br_netfilter at every boot and before any sysctl reload: after a reboot, replays failed at the first sysctl task on the net.bridge settings
