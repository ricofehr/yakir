# Tasks

## 1. Roles

- [x] 1.1 `k8s`: `k8s_max_pods` default and bare-metal value, KubeletConfiguration `maxPods`
- [x] 1.2 `k8s/tasks/max_pods.yml` (after kubeconfig.yml): node file and kubelet-config ConfigMap, kubelet restart
- [x] 1.3 `logcollect`: gateway `maxSurge: 0`

## 2. Docs

- [x] 2.1 README caveats, CHANGELOG

## 3. Verify

- [x] 3.1 `cd ansible && ansible-lint` clean
- [x] 3.2 On the bare-metal node: capacity 250 after the run, ConfigMap updated, replay changed nothing
- [x] 3.3 After merge: `--ansible-tags logcollect`, then a gateway rollout restart completes on the single node
