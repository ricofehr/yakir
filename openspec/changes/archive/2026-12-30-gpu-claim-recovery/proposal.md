## Why

After a reboot of a GPU node, a pod that holds a GPU claim can get stuck in
`CreateContainerError` ("unresolvable CDI devices") and stays there until someone deletes it.
This was seen twice in one day on the bare-metal host, each time on the LLM engine.

There are two causes, and both leave the pod's existing claim pointing at CDI devices the
runtime cannot resolve:

- The DRA driver names devices after the card's DRM minor number. If the firmware framebuffer
  (`simpledrm`) takes `card0` on one boot and not the next, every device is renamed.
- `/var/run/cdi` is a tmpfs, emptied at boot. The kubelet's checkpoint says the claim is
  already prepared, so it never asks the driver to write the claim's spec again.

Only a new pod, which gets a new claim, recovers.

## What Changes

- The `gpu` role installs a small recovery job on every GPU node. It is a systemd service and
  timer: two minutes after boot, then every minute.
- **What it deletes.** It acts only with that node's own kubelet credentials, which the API
  server already limits to pods bound to that node. It deletes a pod only when all of these
  hold:
  - the pod is bound to this node;
  - a controller owns it;
  - it uses a resource claim;
  - a container has been waiting with `CreateContainerError` and an "unresolvable CDI devices"
    message;
  - it is older than two minutes.

  The controller then recreates the pod, with a new claim.
- **What it never touches:** bare pods, pods without a claim, and any other error.
- **Logging and removal.** Each deletion is logged to the journal. Nodes that are no longer GPU
  nodes lose the job. `jq` is installed on the GPU nodes, since the job filters with it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gpu-devices`: a GPU pod stuck on unresolvable CDI devices is replaced automatically.

## Impact

- Branch: `fix/gpu-claim-recovery`. Release: patch (`fix:`).
- Files:
  - `ansible/roles/gpu/{tasks/main.yml,tasks/recovery.yml,templates/,vars/main.yml}`;
  - README (GPU section, revert list), `CHANGELOG/unreleased.md`.
- Host: GPU nodes get `/usr/local/libexec/yakir-gpu-claim-recovery` and the
  `yakir-gpu-claim-recovery.{service,timer}` units.
- No new image, no new RBAC: the job uses the node's kubelet credentials.
