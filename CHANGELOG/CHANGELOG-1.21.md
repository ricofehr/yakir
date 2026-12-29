# v1.21.2

## Changes by Kind

### Bug Fix

- Raise fs.inotify.max_user_instances to 8192 on every node (k8s_inotify_max_user_instances, persisted in sysctl.d): root's containers share one budget and the kernel default, 128, made KubeVirt's virt-handler crash-loop on the bare-metal node

# v1.21.1

## Changes by Kind

### Bug Fix

- Hand Cilium the MTU of the default-route interface (cni_cilium_mtu) instead of its detection, which on a node whose uplink is a bridge fell back to the loopback and gave pods an MTU of 65520 (transfers from some hosts stalled). The first replay restarts the agents once, and running pods keep the old MTU until recreated

# v1.21.0

## Changes by Kind

### Improvement

- Add opt-in GitHub Actions runner prerequisites, enabled by deploy-to-baremetal and deploy-to-libvirt --github-runners-app-id, --github-runners-app-installation-id, --github-runners-app-key-file and --github-runners-repos together: the namespaces arc-system, ai-gh-runners and one ai-gh-jobs-<repository> per repository listed (none by default) at Pod Security baseline, admitted as project destinations only; the GitHub App Secret github-runners-app in ai-gh-runners only; the admission policies github-jobs-pods (user namespace, the github-runner-job account without a token, ephemeral volume types only, no Localhost seccomp profile, only cpu, memory and ephemeral storage requested, no positive priority, a bounded deadline, whoever creates the pod) and github-jobs-secrets (no service account token Secrets) on every ai-gh-jobs-* namespace, listed or not; and a LimitRange and a ResourceQuota (pods, cpu, memory, ephemeral storage, 32 Secrets, no PVC) in each job namespace
