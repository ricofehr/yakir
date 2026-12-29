## ADDED Requirements

### Requirement: A pod cannot exhaust the node's processes
The kubelet SHALL limit every pod to `k8s_pod_pids_limit` processes and threads (default 4096),
on a fresh install and on a running node, and the limit SHALL survive a `kubeadm upgrade`. Pods
created before the limit was set keep none until they are recreated.

#### Scenario: Running node without a limit
- **WHEN** `deploy-to-baremetal --ansible-tags kubelet-limits` runs on a node whose kubelet has no
  `podPidsLimit`
- **THEN** `/var/lib/kubelet/config.yaml` and kubeadm's `kubelet-config` both say
  `podPidsLimit: 4096`, the kubelet is restarted once, and a new pod's `pids.max` reads 4096

#### Scenario: Fork bomb in a pod
- **WHEN** a process in a pod keeps forking
- **THEN** its forks fail at the limit and the node and its other pods keep running

#### Scenario: Replay
- **WHEN** it runs again with the limit in place
- **THEN** nothing changes and the kubelet is not restarted
