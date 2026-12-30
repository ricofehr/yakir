## ADDED Requirements

### Requirement: GPU support is a switch, off by default
`deploy-to-baremetal` SHALL accept `--gpu`, which turns GPU support on. Without it the GPU role
SHALL NOT run. Turning the switch off on a live cluster SHALL NOT uninstall anything; removal
is the documented revert procedure.

#### Scenario: Deploying without the switch
- **WHEN** a new cluster is deployed without `--gpu`
- **THEN** there is no `kube-amd-gpu` namespace, no DRA driver release and no `gpu.amd.com` DeviceClass

## REMOVED Requirements

### Requirement: GPU support is a bare-metal switch, off by default
**Reason**: The sizings and the libvirt path are removed; replaced by "GPU support is a switch, off by default".
**Migration**: None.
