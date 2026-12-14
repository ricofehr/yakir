## REMOVED Requirements

### Requirement: GitLab's object storage lives on the external S3 store
**Reason**: GitHub stays the git source; ai-factory removed GitLab, its runners, the delivery chain and BuildKit (its change remove-gitlab).
**Migration**: Delete the factory-gitlab-* buckets, the gitlab-objects user and policy on the S3 server by hand once (README).

### Requirement: GitOps on bare metal needs the S3 store
**Reason**: Only GitLab's object storage needed it.
**Migration**: Drop --minio-admin-credentials-file and --gitlab-backup-passphrase-file from any wrapper: the scripts no longer accept them.

### Requirement: The host firewall admits cluster traffic
**Reason**: Its scenario on Git over SSH no longer applies: nothing serves 2222.
**Migration**: Replaced by "The host firewall admits cluster traffic, the API only from allowed networks"; delete the 2222 ufw rules on the ingress address by hand once (README).

## ADDED Requirements

### Requirement: The host firewall admits cluster traffic, the API only from allowed networks
When ufw is active, the deployment SHALL allow traffic from the pod network to the host's
cluster ports (a configurable list) and out through the host, refuse pod source addresses
arriving from the network, open ports 80 and 443 on the ingress address to anywhere, and
the API port on the ingress address to the configured source networks only, with no other
path to the ingress through NodePorts. Rules already in place SHALL be kept.

#### Scenario: Pods reach the API
- **WHEN** ufw denies incoming traffic by default
- **THEN** CoreDNS and the other pods reach the API server through the service address

#### Scenario: kubectl from an allowed network
- **WHEN** a client in an `--ingress-allow-cidrs` network connects to the ingress address port 6443
- **THEN** the connection is accepted, and refused from any other network

#### Scenario: Ingress NodePorts
- **WHEN** a client connects to the HTTP or HTTPS ingress NodePort on any host address
- **THEN** nothing answers: the NodePorts listen on the loopback only

#### Scenario: Host service closed to pods
- **WHEN** a pod connects to a host port outside the configured list
- **THEN** ufw refuses it

#### Scenario: ufw inactive
- **WHEN** ufw is not active on the host
- **THEN** no firewall rule is added

## MODIFIED Requirements

### Requirement: The ingress address carries the API and the ingress ports
The Kubernetes API endpoint SHALL be the ingress address on the API port, and HAProxy SHALL
listen on ports 80 and 443 of the ingress address only. No virtual-IP failover is
deployed.

#### Scenario: Web server on the host address
- **WHEN** another web server listens on the host address port 443
- **THEN** HAProxy serves port 443 of the ingress address and the other web server is unaffected

#### Scenario: Port held on all addresses
- **WHEN** a process other than HAProxy listens on `0.0.0.0:443`
- **THEN** the run fails before installing HAProxy and names the port and the process

#### Scenario: kubeconfig
- **WHEN** the admin kubeconfig is used from another machine
- **THEN** it reaches the API at the ingress address

### Requirement: The VM paths keep listening on every address
On the Vagrant and libvirt paths HAProxy SHALL keep binding all addresses and keepalived
SHALL keep floating the control-plane address.

#### Scenario: libvirt deployment
- **WHEN** `deploy-to-libvirt` runs
- **THEN** HAProxy binds `*:80` and `*:443`, and keepalived is deployed on the managers
