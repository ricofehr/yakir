# Proposal

## Why

The review of `apt-keyrings` left gaps in how the roles trust package signing keys:

- Each key is trusted on first use: whatever its URL serves is written into the keyring, so
  anyone able to change that file when a host is first deployed owns the repository.
- The Kubernetes keyring is written once (`creates:`) and never rebuilt. The key pkgs.k8s.io
  serves today expires on 2026-12-28; when upstream extends it, deployed hosts keep the old
  copy and apt rejects the Kubernetes repository.
- The Helm key is downloaded to a fixed path under `/tmp`, which another local user of a
  shared host can create first, and earlier runs imported it into apt's legacy global
  keyring, where it is trusted for every repository.
- `gpg` is used before anything installs it, and the keyring's mode follows root's umask.

## What Changes

- **One shared task file, `base/tasks/apt_keyring.yml`**, included by `crio`, `helm` and `k8s`
  (three callers): download the armored key into a scratch gpg home, import it there, export
  only the pinned key, refuse the export unless it holds exactly one primary key with the
  pinned fingerprint, then copy it over the keyring by content (`0644`, root). The scratch home
  and its daemons are removed in every case; the operator's home and root's are not touched.
- **Pinned fingerprints as role defaults**: `crio_signing_key_fingerprint`,
  `helm_apt_key_fingerprint`, `k8s_signing_key_fingerprint`. A rotation fails the run with a
  message saying how to update the default; the keyring apt reads is left untouched.
- **Helm**: the key no longer goes through `/tmp` (an earlier run's file is removed); its URL
  and keyring path become role defaults; the Helm key is deleted from `/etc/apt/trusted.gpg`
  when an earlier run put it there, through a scratch gpg home, and the file is set back to
  `0644` so apt still reads its other keys.
- **Kubernetes**: keyring path as a role default; the armored `.key` an earlier run left is
  removed; the redundant `gnupg2` install goes.
- **`gnupg`** joins the base packages.
- **CHANGELOG** entry.

## Capabilities

### New Capabilities

### Modified Capabilities

- `baremetal-deployment`: the requirement on package sources now covers the Kubernetes
  repository, the fingerprint check, and the removal of the legacy global Helm key.

## Impact

- Branch: `fix/signing-key-pinning`.
- Files: `ansible/roles/base/tasks/apt_keyring.yml` (new), `ansible/roles/base/vars/packages.yml`,
  `ansible/roles/crio/{defaults,tasks}/main.yml`, `ansible/roles/helm/{defaults,tasks}/main.yml`,
  `ansible/roles/k8s/defaults/main.yml`, `ansible/roles/k8s/tasks/packages.yml`,
  `CHANGELOG/CHANGELOG-1.5.md`.
- Hosts already deployed: each keyring is rewritten once into the minimal export of the same
  key, then left alone while upstream serves the same key.
