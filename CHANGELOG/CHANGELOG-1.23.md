# v1.23.1

## Changes by Kind

### Bug Fix

- Pin every kubelet's node address to the one the deployment reaches the node on (`--node-ip` in `/etc/default/kubelet`, tag `kubelet-node-ip`): without it the bare-metal node registered the ingress address after a reboot, Kube-OVN's databases bound to it while its controller dialed the host address, and the controller and CNI crash-looped

# v1.23.0

## Changes by Kind

### Bug Fix

- Bring back the factory's build and delivery prerequisites, for GitHub this time: the ai-build namespace and the buildkitd AppArmor profile, the factory-apps AppProject (prod-* only) and its admission policies, a read-only deploy key Secret for the deployments repository (--factory-deployments-repo, --factory-deployments-ssh-key), and the factory registry's name in CoreDNS and on Argo CD's local cluster Secret (--factory-registry, --factory-registry-ip)
