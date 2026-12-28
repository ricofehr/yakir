# v1.5

## Changes by Kind

### Improvement

- Add a gitops role deploying Argo CD and the CloudNativePG operator, and register the ai-factory root application
- Bootstrap the credentials the Argo CD applications cannot generate for themselves: git deploy key, LiteLLM master key, local model api key, GitHub App for the self-hosted runners
- Generate the LiteLLM master key once and reuse it on replays, so issued virtual keys survive a re-run
- Skip the gitops role entirely while gitops_repo_url is empty, leaving a plain cluster install unchanged
- Expose the gitops settings through up and deploy-to-libvirt (--gitops-repo, --gitops-branch, --gitops-ssh-key, --llama-api-key, --github-app-id, --github-app-installation-id, --github-app-key)
- Raise the libvirt worker sizing to 12Go, the headroom the ai-factory workloads need on top of rook-ceph and the monitoring stack
- Raise the libvirt vm root disk from 15Go to 40Go: the base cluster caches ~8Go of images per worker, so 15Go left the nodes one deployment away from DiskPressure and eviction
- Report an Ingress as healthy on its rules rather than on a loadBalancer address, which a NodePort traefik behind keepalived never publishes
- Add a reloader role deploying stakater reloader, which rolls a workload when a configmap or a secret it references changes, instead of needing a manual kubectl rollout restart
- Keep reloader opt-in per workload (reloader.stakater.com/auto), so installing it restarts nothing in the existing platform stack
- Add a reflector role deploying emberstack reflector, which mirrors an annotated configmap or secret into the other namespaces that need it, instead of writing the same value once per namespace
- Exclude kube-system from reflector's watch, so nothing stored there can be used as a reflection source and fanned out across the cluster
- Add a tracing role on the large sizing: tempo for trace storage, an OpenTelemetry collector as the one in-cluster OTLP endpoint for traces, metrics and logs, and the OpenTelemetry operator for auto-instrumentation
- Link traces, logs and metrics in grafana: span to loki logs and to span metrics, trace id in a log line to tempo, prometheus exemplar to tempo
- Let prometheus receive OTLP and remote-write metrics and store exemplars on the large sizing, and refuse both write endpoints on the public exporter host
- Send the spans of traefik, Argo CD, grafana, loki and tempo to the collector, so a request through the ingress is one trace from the edge to the application
- Add opt-in cloud-in-k8s prerequisites behind one switch (global_cloud_in_k8s_enabled, deploy-to-libvirt --cloud-in-k8s), off by default and without effect on a cluster that does not set it
- Let Cilium share the CNI directory (cni.exclusive=false) when the switch is on, restarting its agents only when the setting they run with actually changed
- Refuse a run that would make Cilium exclusive again while Multus is deployed, so a forgotten switch cannot detach new pods from their secondary networks
- Add a kube_ovn role deploying Kube-OVN v1.17.2 from a checksum-pinned chart archive, in non-primary mode next to the primary CNI, with VPC NAT gateways enabled
- Add a multus role deploying the Multus v4.3.2 thick daemonset from a checksum-pinned manifest, on the image of its release with a 512Mi memory limit, and with namespace isolation on a cluster without Cloud NAT
- Create the external network of the NAT gateways only from operator-supplied values (--nat-external-cidr, --nat-external-gateway, --nat-external-exclude-ips), which must describe the nodes' own network and are checked before anything is built
- Add a virtualization role deploying CDI v1.67.0 and KubeVirt v1.10.0 from checksum-pinned release manifests, KubeVirt with DeclarativeHotplugVolumes and without emulation
- Declare the pod CIDR once (global_k8s_pod_cidr, default 10.244.0.0/16) for kubeadm, Calico, Flannel and Cilium, and refuse a value that is not an IPv4 CIDR
- Pin Cilium's cluster pool to the pod CIDR on a fresh install, and hand a running Cilium its own pool and mask size back unchanged, saying so when it differs, since changing them re-addresses every pod; refuse to guess when a running Cilium's pool cannot be read
- Add deploy-to-libvirt --reserved-pod-range, the /16 of pod addresses given to the cloud-in-k8s platform, required by --cloud-in-k8s with Cilium unless --no-pod-range-check is given
- Fail the cni step, with cloud-in-k8s on, when a node's pod range lies outside that /16, or when not every node's range can be read
- Add an off-cluster test of the pod CIDR check, the Cilium pool and the node pod range guard (roles/cni/tests/pod-pool/run.sh)
- Set the CDI StorageProfile of the default StorageClass (ReadWriteMany then ReadWriteOnce Block, ReadWriteOnce Filesystem, csi-clone, pvc import-cron format), which CDI leaves empty for a Rook provisioner named after a non-default namespace, so disk image imports no longer fail; fail the step when CDI does not adopt it
- Leave out of the CDI operator manifest the CRD version its operator retires (v1alpha1 of cdis.cdi.kubevirt.io), so a replay of the virtualization step no longer changes the CRD; refuse a release whose CRD would be left without a stored version, with an off-cluster test (roles/virtualization/tests/cdi-crd/run.sh)
- Refuse, by an admission policy installed with Multus, pods outside the cloud-in-k8s namespaces that name anything but their own attachments by bare name, replace their default network, or set the Kube-OVN annotations that pick their firewalling, subnet or address, letting Kube-OVN's NAT gateways through
- Ship an off-cluster check of that policy (roles/multus/tests/networks-policy/run.sh), evaluating it with cel-go against a list of pods
- Restart the Multus daemons when their namespace isolation setting changes
- Admit the cloud-in-k8s namespace as a destination of the ai-factory AppProject when the switch is on, create it at Pod Security baseline, and accept the cloud-in-k8s repository as a second source of the project
- Admit a second destination with the same switch, gcloud-console, the namespace of the cloud-in-k8s web console, created at Pod Security restricted, and generate once, then reuse, the two credentials it signs in with: the OIDC client secret cloud-portal-oidc, in the identity namespace and, with the switch on, in gcloud-console, and the cloud realm's first administrator cloud-realm-admin
- Add a third deployment path, deploy-to-baremetal: one all-in-one node on an existing, shared Ubuntu host, with the ingress address added beside the host's own, local-path as the default StorageClass instead of Rook, a schedulable control plane, kubelet reservations and host slice CPU weights, additive ufw rules, host-safe base and hardening profiles, GitLab's objects on the existing S3 server, CDI's local-path StorageProfile (ReadWriteOnce Filesystem, copy clones) with cloud-in-k8s, and --reserved-pod-range / --no-pod-range-check as on deploy-to-libvirt; the address and reserved-range checks of deploy-to-libvirt move to a shared deploy-lib.sh
- Add opt-in GitHub Actions runner prerequisites, enabled by deploy-to-baremetal and deploy-to-libvirt --github-runners-app-id, --github-runners-app-installation-id, --github-runners-app-key-file and --github-runners-repos together: the namespaces arc-system, ai-gh-runners and one ai-gh-jobs-<repository> per repository listed (none by default) at Pod Security baseline, admitted as project destinations only; the GitHub App Secret github-runners-app in ai-gh-runners only; the admission policies github-jobs-pods (user namespace, the github-runner-job account without a token, ephemeral volume types only, no Localhost seccomp profile, only cpu, memory and ephemeral storage requested, no positive priority, a bounded deadline, whoever creates the pod) and github-jobs-secrets (no service account token Secrets) on every ai-gh-jobs-* namespace, listed or not; and a LimitRange and a ResourceQuota (pods, cpu, memory, ephemeral storage, 32 Secrets, no PVC) in each job namespace
- Remove the GitLab-era prerequisites now that GitHub stays the git source: the ai-gitlab, ai-runners and ai-build namespaces, GitLab's credentials, S3 buckets and off-site store, the factory-apps project and its policies, the buildkitd AppArmor profile, Git over SSH on 2222, and the --gitlab-backup-passphrase-file and --minio-admin-credentials-file flags (BREAKING for wrappers passing them). The Localhost AppArmor policy now has no namespace exception but kube-system. On Rook clusters, the object store no longer admits users in ai-gitlab and claims no longer accept bucketOwner
- Add opt-in GPU devices through Dynamic Resource Allocation, enabled by deploy-to-baremetal --gpu: refused with --sizing small (no monitoring there); a gpu role that checks the DRA API, that amdgpu is loaded and cri-o's CDI directory before anything is installed, then deploys AMD's k8s-gpu-dra-driver (chart pinned by sha256, images by digest) in kube-amd-gpu at Pod Security privileged with the gpu.amd.com DeviceClass and no extended-resource mapping, and fails unless the driver publishes a device; the same switch turns on node_exporter's drm collector
- Create the ai-claw namespace at Pod Security restricted on every cluster with GitOps, admitted as a destination of the ai-factory AppProject only

### Bug Fix

- Pin every kubelet's node address to the one the deployment reaches the node on (`--node-ip` in `/etc/default/kubelet`, tag `kubelet-node-ip`): without it the bare-metal node registered the ingress address after a reboot, Kube-OVN's databases bound to it while its controller dialed the host address, and the controller and CNI crash-looped
- Read the nodes' allocatable KVM devices as resource quantities in the virtualization role: "1k" was parsed as 0 and failed the check on clusters that do offer KVM; a kubectl error during that wait is now reported as such
- Move Kube-OVN's default subnet from the chart's 10.16.0.0/16 to 100.65.0.0/16, out of the 10.0.0.0/8 pool Cilium allocates pods from, and list the ranges to reserve in cloud-in-k8s (the in-use slice of that pool, the service CIDR, Kube-OVN's ranges, the node network)
- Pass the ansible extra-vars of up and deploy-to-libvirt as arrays, replacing the eval in up: a value containing a space, a glob character or a $ was split, expanded or silently truncated on its way to ansible
- Create every ai-factory namespace at bootstrap, so the wave 0 database application no longer deadlocks writing into namespaces whose own application syncs in wave 3
- Publish the LiteLLM master key to both namespaces that consume it, since a secretKeyRef cannot cross a namespace
- Keep a stored local model api key and GitHub token on a replay that does not re-supply them, instead of overwriting a working credential with a placeholder
- Create the GitHub token unconditionally: the MCPServer CRD has no optional flag on a secret reference, so the github MCP server could not start without it
- Give the waits an until condition, without which ansible ignores retries entirely
- Exclude terminal pods from every readiness gate: an Evicted or completed pod never reaches Ready, so one corpse left behind by node pressure held the wait for its full timeout and failed the play
- Scope the Argo CD root application to its own AppProject rather than default, which permits any destination and any resource kind
- Drop the unused MIRROR_APT_PARAM and MIRROR_PYPI_PARAM assignments from up
- Add the cri-o and Helm signing keys without apt-key, which Ubuntu 26.04 no longer ships: the run stopped at the cri-o key on such a host
- Run one Cilium operator replica on bare metal: the chart's two replicas cannot share a node, so the second stayed Pending and the Cilium readiness wait timed out
- Pin the cri-o, Helm and Kubernetes signing keys to their fingerprints and rebuild each keyring when upstream publishes a new copy (the Kubernetes key served at the time expired on 2026-12-28 and was never refreshed on deployed hosts); keep the Helm key out of /tmp and out of apt's legacy global keyring; install gnupg with the base packages
- Drop Grafana's init-chown-data container: running as root with only CAP_CHOWN, it could not enter the directories Grafana creates on a local-path volume (no fsGroup relabelling), so on bare metal every restart after the first start failed in Init
- Make the kubelet and cri-o require the local-path filesystem on bare metal, so a boot without it keeps the node down instead of creating volumes on the root filesystem
- Give containers a yakir AppArmor profile (cri-o's default plus rules for its stacked label): on Ubuntu 26.04 the runtime stacks the profile on "unconfined", and cri-o's crio-default then denied signals between a container's own processes (PostgreSQL 18 hung at initdb)
- Raise the kubelet's pod limit to 250 on bare metal (k8s_max_pods, also applied to a running node and kubeadm's kubelet-config), and roll the Loki gateway out without a surge, which a single node could never schedule
  On a running VM cluster the first replay writes the same 110 explicitly and restarts each kubelet once.
- Hand Cilium the MTU of the default-route interface (cni_cilium_mtu) instead of its detection, which on a node whose uplink is a bridge fell back to the loopback and gave pods an MTU of 65520 (transfers from some hosts stalled). The first replay restarts the agents once, and running pods keep the old MTU until recreated
- Raise fs.inotify.max_user_instances to 8192 on every node (k8s_inotify_max_user_instances, persisted in sysctl.d): root's containers share one budget and the kernel default, 128, made KubeVirt's virt-handler crash-loop on the bare-metal node
- Bring back the factory's build and delivery prerequisites, for GitHub this time: the ai-build namespace and the buildkitd AppArmor profile, the factory-apps AppProject (prod-* only) and its admission policies, a read-only deploy key Secret for the deployments repository (--factory-deployments-repo, --factory-deployments-ssh-key), and the factory registry's name in CoreDNS and on Argo CD's local cluster Secret (--factory-registry, --factory-registry-ip)
