# Design

## Context

What exists today:

- Kubernetes 1.35 on cri-o 1.35. DRA (`resource.k8s.io/v1`) is GA there and on by default.
  cri-o injects CDI devices from `/etc/cdi` and `/var/run/cdi` by default.
- Cluster add-ons follow one of two patterns:
  - `kube_ovn` fetches a Helm chart archive pinned by sha256 into `~/.<chart>` on the
    leader and installs it with `kubernetes.core.helm`;
  - `virtualization` fetches manifests pinned by sha256.

  Both are leader-play roles gated in `playbook.yml` by a `global_*` switch and have their
  own tag.
- The `gitops` role pre-creates the namespaces the ai-factory deploys into. Destination-only
  namespaces (`gcloud-console`, `ai-build`) are added to `gitops_project_destinations` but not
  to `gitops_project_namespaces`, so Argo CD cannot adopt their Namespace object.
- `monitoring` deploys `prometheus-community/prometheus` 28.13.0 (`global_prometheus_version`), whose
  `prometheus-node-exporter` subchart runs node_exporter 1.10.2 (the `drm` collector exists
  since 1.5) with `--path.sysfs=/host/sys`.
- The chart, `k8s-gpu-dra-driver` v1.1.0:
  - its archive sha256 is `a692a1c99545fd70b3268f6ffefc39ebd25766cae3e539836b8b5a59848fac2a`,
    which matches the repository index digest;
  - it renders a privileged kubelet-plugin DaemonSet (hostPath `/dev`, `/sys`,
    `/lib/modules`, kubelet plugin dirs, `cdi.dynamicPath` = `/var/run/cdi`), a DeviceClass
    `gpu.amd.com` and a ValidatingAdmissionPolicy that limits each plugin to its own node's
    ResourceSlices;
  - its webhook is off by default;
  - images are `image.repository:image.tag` for the driver and a literal
    `kubeletPlugin.containers.init.image` for the init container.

## Goals / Non-Goals

**Goals:**
- The bare-metal node's GPUs are published as `gpu.amd.com` devices that a pod claims with
  one ResourceClaim.
- Everything privileged that this adds is pinned: the chart by checksum, the images by digest.
- A failure in the prerequisites (no DRA API, CDI off) stops the run before anything is
  installed.

**Non-Goals:**
- The inference workload, its ResourceClaim and the gaming toggle. They come in ai-factory MR 2.
- GPU partitioning (`AutoPartition`), the driver's webhook, the classic `amd.com/gpu`
  extended resource, and any NVIDIA or Intel driver.
- Any change on the host itself: the amdgpu kernel driver and firmware are the host's.
- The claw admission policy, which is a later yakir MR.

## Decisions

1. **Archive pinned by sha256, fetched like `kube_ovn`.** The archive goes to
   `~/.k8s-gpu-dra-driver/` with `get_url` + `checksum`, and `kubernetes.core.helm` installs
   it from that file. A `helm_repository` + `chart_version` alternative trusts a repository
   that can republish a version, and this chart runs privileged on every node. The URL,
   checksum and chart name live in `vars/main.yml`. The version lives in `defaults/main.yml`
   and must be bumped together with the checksum, as in `kube_ovn`.

2. **Images pinned by digest through the chart's own values.** `image.tag` takes
   `v1.1.0@sha256:7f093b6abd1b138887abdf6a2e92bc75c1ec926477b03989ab542f3bb1586420` (the
   template writes `repository:tag`, which gives a valid `repo:tag@digest`), and
   `kubeletPlugin.containers.init.image` takes
   `docker.io/busybox:1.36@sha256:73aaf090f3d85aa34ee199857f03fa3a95c8ede2ffd4cc2cdb5b94e566b11662`.
   Both are multi-arch index digests, read from Docker Hub on 2026-12-28, and live in
   `vars/` next to the chart checksum.

3. **Namespace created by the role, not by Helm.** `kube-amd-gpu` follows the `kube-*`
   naming of the platform namespaces. It is created with the label
   `pod-security.kubernetes.io/enforce: privileged`, because the plugin is privileged and
   `helm create_namespace` sets no label.

4. **Values the role sets.**
   - `deviceClass.create: true` and `deviceClass.extendedResourceName: ""`. No classic
     `amd.com/gpu` mapping: claims are the only way in, so a stray `resources.limits` cannot
     take a card.
   - `cdi.dynamicPath: /var/run/cdi`, set explicitly so the chart writes where the precheck
     looked, and `webhook.enabled: false`. Both equal the chart's defaults; partitioning
     (`featureGates`) stays at its default, off.
   - Everything else is left at the chart's defaults, so a version bump changes what it
     changes upstream.

5. **Prechecks.**
   - DRA: `kubectl get --raw /apis/resource.k8s.io/v1` (`changed_when: false`), with a
     clear `fail_msg`.
   - CDI: on every host of `managers` + `nodes` (delegated from the leader, `run_once`
     loop), `crio status config` with become. Its `cdi_spec_dirs` must list the chart's
     `cdi.dynamicPath`. That reads the running daemon's configuration, drop-ins included,
     and fails if cri-o is down.
   - amdgpu: on the same hosts, `/sys/class/kfd` and `/sys/module/amdgpu/drivers` exist (what
    the chart's init container otherwise waits for forever, until Helm times out).
  - All three run before the chart is fetched, and the checksummed fetch runs before the
    namespace is created, so a refused archive leaves nothing on the cluster.

6. **Postchecks.**
   - `kubectl wait pod` on `app.kubernetes.io/component=kubeletplugin` in `kube-amd-gpu`,
     with the mandatory `--field-selector=status.phase!=Failed,status.phase!=Succeeded`.
   - Then `kubernetes.core.k8s_info` on `resource.k8s.io/v1` ResourceSlices with field
     selector `spec.driver=gpu.amd.com`, retried until the summed `spec.devices` is ≥ 1. The
     plugin publishes shortly after it is Ready. The check counts devices, not cards: no
     hardware fact goes into git (user decision).
   - Last, the DeviceClass `gpu.amd.com` must exist.

7. **Switch plumbing.**
   - `global_gpu_enabled: false` in `group_vars/all/global`.
   - `deploy-to-baremetal --gpu` (refused with `--sizing small`, which has no monitoring) adds `-e global_gpu_enabled=true` (a new `GPU_PARAMS`
     array, like `CLOUD_PARAMS`). `deploy-to-libvirt` gets nothing, so its catch-all keeps
     refusing the flag.
   - The playbook runs `role: gpu`, tags `["cluster", "gpu"]`, `when: global_gpu_enabled | bool`,
     after `virtualization` and before `bench`.
   - Monitoring reads `monitoring_drm_collector_enabled` (role default `false`), derived
     in `group_vars/leader/monitoring` from `global_gpu_enabled`. The role itself never
     tests the global.

8. **node_exporter arguments.** Under `prometheus-node-exporter` in the Prometheus values:
   `extraArgs: "{{ ['--collector.drm'] if monitoring_drm_collector_enabled | bool else [] }}"`.
   `[]` is the subchart's default, so the rendering off is identical to today's (no
   rollout of the DaemonSet).

9. **`ai-claw`.** Add `gitops_claw_namespace: "ai-claw"` and put it in
   `gitops_project_destinations` only. A task right after the console's creates it at
   `restricted`, on every run with no switch: it costs nothing, and the claw chart arrives
   in a later MR. The spec scenario checks the template rendering.

## Risks / Trade-offs

- **The driver is beta and privileged** (hostPath `/dev`, `/sys`, `/lib/modules`, node
  plugin sockets). Mitigations: pinned chart and images, its own `privileged` namespace, the
  chart's own policy confining each plugin to its node's ResourceSlices, webhook off.
- **The switch must stay on every run.** Monitoring replayed without `--gpu` drops the drm
  collector, and the GPU role then stops checking. Nothing is uninstalled, though. Mitigation:
  the README says to keep `--gpu` in the wrapper permanently, like `--cloud-in-k8s`.
- **Uninstall leaves state on the node**: the ResourceSlice, the
  `/var/run/cdi/k8s.gpu.amd.com-gpu_common.yaml` spec and `/var/lib/kubelet/plugins/gpu.amd.com/`
  (seen in the spike). Mitigation: the README revert procedure removes all three.
- **The CDI precheck depends on `crio status config` output.** A future cri-o could rename
  the key. Mitigation: the check fails closed, with a message naming the key it looked for.
- **The chart's ResourceSlice policy is probably inert.** It matches `resource.k8s.io/v1beta1`
  only, and on 1.35 v1beta1 is served only on explicit opt-in (not set here), so with
  `matchPolicy: Equivalent` v1 requests most likely never match it. Not counted as a
  mitigation: the plugin is privileged on its node anyway. A yakir-owned policy on `v1` is a
  possible follow-up; 5.2 checks which versions the API serves.

## Migration Plan

On the live bare-metal node, after merge:

1. Fast-forward the yakir checkout and add `--gpu` to the deploy wrapper, keeping a backup.
2. Run `deploy-yakir --ansible-tags gpu,monitoring,gitops`, then replay it and expect
   `changed=0` for the `gpu` tasks.
3. Check that the ResourceSlices list the cards, that a throwaway non-root pod with an
   `allocationMode: All` claim sees `/dev/kfd` and `/dev/dri/*`, and that
   `node_drm_memory_vram_used_bytes` is in Prometheus. Delete the test objects.

Rollback: restore the wrapper backup, then follow the README revert procedure:
`helm -n kube-amd-gpu uninstall k8s-gpu-dra-driver`, delete the leftover ResourceSlice, the
CDI spec file and the plugin dir, delete the namespace, and replay `monitoring`.
