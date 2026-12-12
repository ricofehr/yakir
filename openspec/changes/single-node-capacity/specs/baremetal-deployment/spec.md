## ADDED Requirements

### Requirement: The single node has room for the cluster's pods
On bare metal, the kubelet SHALL accept up to 250 pods, on a fresh install and on a node that
was built with the default limit, and the limit SHALL survive a `kubeadm upgrade`. Workloads
whose pods may not share a node SHALL roll out without needing a second node.

#### Scenario: Running node built with the default limit
- **WHEN** the deployment runs again on a bare-metal node whose kubelet allows 110 pods
- **THEN** the node reports a capacity of 250 pods and kubeadm's `kubelet-config` says the same

#### Scenario: Replay
- **WHEN** it runs again with the limit in place
- **THEN** nothing changes and the kubelet is not restarted

#### Scenario: Loki gateway restart
- **WHEN** the Loki gateway Deployment is restarted on a single-node cluster
- **THEN** the new pod replaces the old one without staying Pending
