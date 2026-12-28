# Design

## Context

kubeadm's systemd drop-in starts the kubelet with `$KUBELET_KUBEADM_ARGS` from `/var/lib/kubelet/kubeadm-flags.env`
(written by `kubeadm init`/`join`, rewritten by some `kubeadm upgrade` paths) and `$KUBELET_EXTRA_ARGS` from
`/etc/default/kubelet` (shipped empty by the package, meant for local overrides, never written by kubeadm). Neither
sets `--node-ip` today. `k8s_node_ip` exists but is only defined for managers (`sizing_k8s_manager_to_ip`) and only
feeds the API server's advertise address and a wait.

## Goals / Non-Goals

**Goals:**
- One mechanism that covers a fresh install, a running node and a reboot.
- No kubelet restart when nothing changes.

**Non-Goals:**
- Recreating pods automatically after a node's address changes (documented instead).
- Approving kubelet serving certificate renewals.

## Decisions

- **`/etc/default/kubelet`, not kubeadm's `nodeRegistration.kubeletExtraArgs`.** kubeadm only applies its
  configuration at `init`/`join`, so a running cluster would still need a separate task writing `kubeadm-flags.env`
  (a kubeadm-owned file). `/etc/default/kubelet` is read at every kubelet start, including the one `kubeadm init`
  triggers, so a single task placed before `kubeadm.yml` serves both cases. The task owns the whole
  `KUBELET_EXTRA_ARGS=` line (`lineinfile` on `^KUBELET_EXTRA_ARGS=`); yakir sets no other extra argument.
- **`k8s_node_ip: "{{ ansible_host }}"`** in group_vars instead of the managers-only lookup. Every sizing builds
  `sizing_k8s_managers` from `ansible_host`, so managers keep the same value, and workers get one.
- **Restart through the existing `Restart kubelet service` handler, flushed at once**, like `max_pods.yml`: on a
  fresh node the kubelet is still waiting for `kubeadm init` and the restart is harmless; on a running node the
  new address is applied before later tasks talk to the cluster.
- **Own tag `kubelet-node-ip`**, so a live cluster takes it without replaying the control plane.

## Risks / Trade-offs

- [A running node whose InternalIP changes keeps host-network pods on the old pod IP] → README caveat with the
  Kube-OVN pod list to recreate, in dependency order.
- [The kubelet requests a serving certificate for the new address and nothing approves it after install] →
  the kubelet keeps serving with its current certificate; the README names `kubectl certificate approve`; an
  approver is a follow-up.
- [Vagrant nodes registered on the NAT address change address on their next run] → intended: their InternalIP
  becomes the private-network address Ansible already uses.

## Migration Plan

- Merge, then run `deploy-yakir --ansible-tags kubelet-node-ip` on the bare-metal node: it already carries the
  same line (applied by hand on 2026-12-27), so the run reports no change and nothing restarts.
- Rollback: revert the commit, then remove the line (`KUBELET_EXTRA_ARGS=`) and restart the kubelet; this brings
  back the address flip at the next reboot.
