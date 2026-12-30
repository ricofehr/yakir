## Context

See proposal.md for the failure. Facts checked on the bare-metal host:

- The node identity (`/etc/kubernetes/kubelet.conf`, user `system:node:<name>`) can list pods
  only with a `spec.nodeName` field selector. A server-side dry run of a delete on one of its
  own pods passes: the node authorizer and NodeRestriction allow it.
- `kubectl` is on every node (the `k8s` role installs it). `jq` is not installed by yakir.
- The `gpu` role runs in the leader play and already reaches every GPU node with
  `delegate_to` (amdgpu and cri-o prechecks). `gpu_hosts` and `gpu_other_hosts` list the nodes
  with and without a GPU.

## Goals / Non-Goals

**Goals:**
- A stale GPU pod recovers with no human action, whatever made its claim's CDI devices
  unresolvable.
- The least privilege possible: no cluster-wide identity, no new image.

**Non-Goals:**
- Stopping card renumbering itself, which is a boot parameter on the host.
- Changing the driver, or the kubelet's DRA checkpoint.
- Recovering pods with no controller: deleting one would lose it.

## Decisions

### Host-side timer with the node's kubelet credentials
- A oneshot service, run by a timer two minutes after boot and every minute after. It runs a
  script installed at `/usr/local/libexec/yakir-gpu-claim-recovery`, whose node name is
  templated in.
- The script lists the pods of its own node:
  `kubectl --kubeconfig /etc/kubernetes/kubelet.conf get pods -A --field-selector spec.nodeName=<node> -o json`.
- It keeps the pods that match the criteria in the spec, through one `jq` filter, and deletes
  each with `--wait=false`. Each deletion is echoed, so it lands in the journal.
- Alternative considered: a CronJob in `kube-amd-gpu`. It would need a `kubectl` + shell image
  pinned by digest, and a ClusterRole allowed to list and delete every pod in the cluster.
  The node identity is already limited to its own pods by the API server.

### Match on the waiting message, not only the reason
`CreateContainerError` has many causes, such as a bad mount or a missing config key. Only
"unresolvable CDI devices" means the claim, not the pod spec, is wrong, so the filter requires
both the reason and that message.

### Two-minute age floor
The floor leaves the kubelet and the driver time to settle right after a pod is created.
Together with the timer's two-minute boot delay, the recovery acts within about three minutes
of the condition persisting.

### Nodes without GPU lose the job
On `gpu_other_hosts` the timer is stopped and disabled, and its files are removed. A node
taken off the GPU list keeps no dangling job.

## Risks / Trade-offs

- [A future cause makes the same error permanent, so pods are deleted again and again] →
  Every deletion is logged, and the controller's replacement uses a new claim. A loop would
  show up in the journal and in the pod restart history, not silently.
- [The kubelet's client certificate is rotated] → The kubeconfig points at
  `kubelet-client-current.pem`, which the kubelet keeps current.
- [The API is unreachable] → The service fails for that run and the timer tries again a
  minute later.

## Migration Plan

1. Merge, then replay `--ansible-tags gpu` with `--gpu`. The timer is active on the GPU
   node(s).
2. Live check: make the engine's claim unresolvable, as a reboot does, and watch the pod being
   replaced. To do that, remove the claim's CDI spec file and kill the container so the kubelet
   recreates it.
3. Rollback: revert the PR, then on each GPU node
   `systemctl disable --now yakir-gpu-claim-recovery.timer` and remove the script and the two
   units.
