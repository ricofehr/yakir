# Tasks

## 1. Roles

- [x] 1.1 `ansible/roles/crio/tasks/main.yml`: replace the `apt_key` task with `get_url` of `Release.key` next to `crio_keyring_key_path` and a `gpg --batch --yes --dearmor` command that runs when the download changed or the keyring is missing
- [x] 1.2 `ansible/roles/helm/tasks/main.yml`: remove the `apt_key` task

## 2. Docs

- [x] 2.1 CHANGELOG-1.5 entry

## 3. Verify

- [x] 3.1 `cd ansible && ansible-lint` clean; no `apt_key` left under `ansible/roles`
- [x] 3.2 Run the new crio key tasks on a host without `apt-key` and check `apt-get update` accepts the repository
- [x] 3.3 Grep the diff and the change folder for personal or lab data
