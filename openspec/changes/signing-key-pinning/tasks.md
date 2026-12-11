# Tasks

## 1. Roles

- [x] 1.1 `ansible/roles/base/tasks/apt_keyring.yml`: download and import into a scratch gpg home, export the pinned key, assert one valid primary with the pinned fingerprint, copy over the keyring by content (root, 0644)
- [x] 1.2 `gnupg` in `ansible/roles/base/vars/packages.yml`
- [x] 1.3 `crio`, `helm`, `k8s`: include the shared tasks; fingerprints as role defaults; Helm URL and keyring path as defaults
- [x] 1.4 `helm`: delete the Helm key from `/etc/apt/trusted.gpg` when present

## 2. Docs

- [x] 2.1 CHANGELOG-1.5 entry

## 3. Verify

- [x] 3.1 `cd ansible && ansible-lint` clean
- [x] 3.2 On a host without `apt-key`: the three keys pass, a replay changes nothing, a wrong fingerprint fails and leaves the keyring untouched
- [x] 3.3 Grep the diff and the change folder for personal or lab data
