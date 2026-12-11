# Proposal

## Why

Ubuntu 26.04 no longer ships `apt-key`. Two roles still add their package signing key with
`ansible.builtin.apt_key`, which runs it: `crio` and `helm`. On such a host the run stops at
the cri-o key ("Failed to find required executable apt-key"), before any Kubernetes component
is installed, so a bare-metal deploy on a current Ubuntu host cannot get past the first play.
The `k8s` role already does without `apt-key`.

## What Changes

- **`crio` role.** The key is downloaded with `get_url` and dearmored with `gpg --dearmor`
  into the keyring the repository line already names with `signed-by`
  (`crio_keyring_key_path`), as the `k8s` role does for its own repository. The keyring is
  rebuilt whenever the downloaded key changes, so an upstream expiry extension reaches apt.
- **`helm` role.** The `apt_key` task is removed: it only imported into apt's legacy trusted
  keys a keyring the repository line already names with `signed-by`, so nothing needs it.
- **CHANGELOG** entry.

## Capabilities

### New Capabilities

### Modified Capabilities

- `baremetal-deployment`: adds a requirement saying that package sources are added without
  `apt-key`, so the deployment runs on Ubuntu releases that no longer ship it.

## Impact

- Branch: `fix/apt-keyrings`.
- Files: `ansible/roles/crio/tasks/main.yml`, `ansible/roles/helm/tasks/main.yml`,
  `CHANGELOG/CHANGELOG-1.5.md`.
- Hosts already deployed get their cri-o keyring rebuilt once, from the newly downloaded key
  (same key, dearmored format); the repository lines are unchanged.
