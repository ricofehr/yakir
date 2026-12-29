# v1.16.2

## Changes by Kind

### Bug Fix

- Read the nodes' allocatable KVM devices as resource quantities in the virtualization role: "1k" was parsed as 0 and failed the check on clusters that do offer KVM; a kubectl error during that wait is now reported as such

# v1.16.1

## Changes by Kind

### Bug Fix

- Move Kube-OVN's default subnet from the chart's 10.16.0.0/16 to 100.65.0.0/16, out of the 10.0.0.0/8 pool Cilium allocates pods from, and list the ranges to reserve in cloud-in-k8s (the in-use slice of that pool, the service CIDR, Kube-OVN's ranges, the node network)

# v1.16.0

## Changes by Kind

### Improvement

- Add opt-in cloud-in-k8s prerequisites behind one switch (global_cloud_in_k8s_enabled, deploy-to-libvirt --cloud-in-k8s), off by default and without effect on a cluster that does not set it
- Let Cilium share the CNI directory (cni.exclusive=false) when the switch is on, restarting its agents only when the setting they run with actually changed
- Refuse a run that would make Cilium exclusive again while Multus is deployed, so a forgotten switch cannot detach new pods from their secondary networks
- Add a kube_ovn role deploying Kube-OVN v1.17.2 from a checksum-pinned chart archive, in non-primary mode next to the primary CNI, with VPC NAT gateways enabled
- Add a multus role deploying the Multus v4.3.2 thick daemonset from a checksum-pinned manifest, on the image of its release with a 512Mi memory limit, and with namespace isolation on a cluster without Cloud NAT
- Create the external network of the NAT gateways only from operator-supplied values (--nat-external-cidr, --nat-external-gateway, --nat-external-exclude-ips), which must describe the nodes' own network and are checked before anything is built
- Add a virtualization role deploying CDI v1.67.0 and KubeVirt v1.10.0 from checksum-pinned release manifests, KubeVirt with DeclarativeHotplugVolumes and without emulation
- Refuse, by an admission policy installed with Multus, pods outside the cloud-in-k8s namespaces that name anything but their own attachments by bare name, replace their default network, or set the Kube-OVN annotations that pick their firewalling, subnet or address, letting Kube-OVN's NAT gateways through
- Ship an off-cluster check of that policy (roles/multus/tests/networks-policy/run.sh), evaluating it with cel-go against a list of pods
- Restart the Multus daemons when their namespace isolation setting changes
- Admit the cloud-in-k8s namespace as a destination of the ai-factory AppProject when the switch is on, create it at Pod Security baseline, and accept the cloud-in-k8s repository as a second source of the project
