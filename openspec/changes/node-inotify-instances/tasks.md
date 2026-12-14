# Tasks

## 1. Role

- [x] 1.1 `k8s` defaults `k8s_inotify_max_user_instances: 8192`; prerequisites sysctl task with its own sysctl.d file and its own `inotify` tag

## 2. Docs

- [x] 2.1 README bare-metal note, CHANGELOG

## 3. Verify

- [x] 3.1 `cd ansible && ansible-lint` clean; `openspec validate node-inotify-instances --strict`
- [ ] 3.2 After merge, `--ansible-tags inotify` on the bare-metal node: the sysctl.d file exists, the live value is 8192, a replay reports no change for the task
