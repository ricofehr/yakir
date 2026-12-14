# Proposal

## Why

On the bare-metal node every pod interface has an MTU of 65520 while the uplink carries 1500.
The node's uplink is a Linux bridge, which Cilium's device detection does not pick, so the
agent finds no native device, falls back to the loopback MTU and derives 65520 from it
(`--mtu=0`, "MTU updated (65520)"). Pods then advertise a TCP MSS far above what the path
carries. Most remote hosts and paths cope; some do not, and the transfer stalls once the
reply outgrows a few packets: GitHub Actions jobs on the cluster hung in `apt-get update`
on one Ubuntu mirror that the node itself fetches from in a fraction of a second.

## What Changes

- **`cni` role, Cilium**: the chart's `MTU` is always set, from `cni_cilium_mtu`, which
  defaults to the MTU of the leader's default-route interface (Ansible facts). Cilium
  subtracts the tunnel overhead itself from the pods' routes: on a 1500 uplink, a VXLAN pod's
  interface has 1500 and its routes 1450, which sets the MSS it advertises.
- **Agents restart when the MTU changes**: the agents read it at start and the chart does not
  roll them on a ConfigMap change, so the role records the value on their pod template
  (annotation `yakir.io/cilium-mtu`), next to the CNI directory ownership it already records,
  and one rollout applies either change. A cluster built before this change has no record,
  so its first run restarts the agents once; a fresh install
  restarts them once right after the chart creates them.
- **README** (Cilium MTU, and that running pods keep their old MTU until recreated) and
  **CHANGELOG**.

## Capabilities

### New Capabilities

- `pod-network-mtu`: Cilium's pod MTU follows the node's uplink.

### Modified Capabilities

## Impact

- Branch: `fix/cilium-pod-mtu`.
- Files: `ansible/roles/cni/{defaults/main.yml,tasks/cilium.yml}`, `README.md`,
  `CHANGELOG/CHANGELOG-1.5.md`.
- Live: a `cni` run restarts the Cilium agents once, node by node; running pods keep their
  network through it. Pods created afterwards get the new MTU; existing ones keep 65520 until
  they are recreated (a rollout restart of their workloads, or a node reboot).
- VM clusters, whose agents detected `eth0` already, get the same 1500 written explicitly and
  one agent restart.
