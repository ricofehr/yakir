# Spec Delta

## Purpose

Watches what containers and API clients do at runtime with Falco, and turns the suspicious
actions into alerts on the cluster's existing alert path, with every event kept in Loki.

## ADDED Requirements

### Requirement: Falco runs on every node with the modern eBPF driver
Every deploy SHALL run Falco, on every node, control-plane nodes included, in the namespace
`kube-falco` enforcing Pod Security `privileged`. It SHALL use the modern eBPF driver, so no
kernel module is built or loaded and no driver is downloaded.

#### Scenario: A Falco pod on each node
- **WHEN** the run ends on a cluster of one manager and two workers
- **THEN** three syscall Falco pods are Ready, one per node, each reporting the `modern_ebpf` engine

#### Scenario: No kernel module
- **WHEN** a node is inspected after the run
- **THEN** no `falco` kernel module is loaded and no driver loader ran

### Requirement: Falco's artifacts are pinned
The Falco chart SHALL be installed only from an archive whose sha256 the role pins, and every
image it runs SHALL be pinned by digest. The rules and plugins SHALL be pinned versions shipped
by the deploy. Falco SHALL NOT fetch or update rules or plugins at runtime. An archive whose
checksum does not match SHALL be refused before anything is applied.

#### Scenario: Rendered images
- **WHEN** the Falco releases' workloads are inspected
- **THEN** every container image reference carries a `@sha256:` digest

#### Scenario: No runtime rule updates
- **WHEN** Falco has run for a day
- **THEN** its loaded rules files are exactly the ones the deploy installed

#### Scenario: The archive changed upstream
- **WHEN** the downloaded chart archive does not match the pinned checksum
- **THEN** the run fails and no Falco release is installed or upgraded

### Requirement: An interactive shell in a container raises an alert
Falco SHALL raise a Warning event when a process attached to a terminal starts a shell inside a
container. A non-interactive shell, such as an entrypoint script or a CI step, SHALL NOT raise
this event.

#### Scenario: kubectl exec into a shell
- **WHEN** an operator runs `kubectl exec -it <pod> -- sh`
- **THEN** a Warning event names the namespace, pod, container, process and user

#### Scenario: A CI job's shell steps
- **WHEN** a runner pod runs its steps through `sh -c` without a terminal
- **THEN** no shell-in-container event is raised for them

### Requirement: Outbound connections are recorded and some alert
Falco SHALL record a Notice event for every connection a container opens to an address outside
the private, CGNAT, loopback and cluster ranges. It SHALL raise a Warning event instead in two
cases: the connection comes from a namespace on the configurable no-egress list (empty by
default), or it goes to a node's own address or to the link-local range. Namespaces on a
configurable trusted list are excepted from the second case.

#### Scenario: A build pulls from the internet
- **WHEN** a pod outside the no-egress list connects to a public address
- **THEN** a Notice event is recorded in Loki and no alert is sent

#### Scenario: A no-egress namespace reaches out
- **WHEN** a pod in a namespace on the no-egress list connects to a public address
- **THEN** a Warning event is raised and reaches Alertmanager

#### Scenario: A pod probes the node
- **WHEN** a pod in an untrusted namespace connects to a node's address or to `169.254.169.254`
- **THEN** a Warning event is raised

### Requirement: Writes below /etc and the binary directories in a container raise an alert
Falco SHALL raise a Warning event when a process in a container opens a file for writing, or
moves or links one, below `/etc` or below a binary directory (`/bin`, `/sbin`, `/usr/bin`,
`/usr/sbin`, `/usr/local/bin`, `/usr/local/sbin`). Images on a configurable exception list SHALL NOT raise it.

#### Scenario: A process changes /etc
- **WHEN** a process in a container writes `/etc/passwd`
- **THEN** a Warning event names the file, process, container and pod

#### Scenario: A binary moved into place
- **WHEN** a process in a container moves a file from `/tmp` to `/usr/bin`
- **THEN** a Warning event names the source, the target, the process and the pod

#### Scenario: An excepted image
- **WHEN** a container whose image is on the exception list writes below `/etc` at startup
- **THEN** no event is raised for it

### Requirement: kubectl exec and attach raise an alert
Falco SHALL receive the API server's audit events through its k8saudit source. It SHALL raise a
Warning event for every exec into or attach to a pod, naming the user, namespace, pod and
command, whether through the pod API or through `nodes/proxy`, and a Notice event for every
port-forward and for every exec, attach or port-forward the API server refused. Users on a
configurable exception list SHALL NOT raise these events.

#### Scenario: An operator execs into a pod
- **WHEN** a user runs `kubectl exec` against a pod
- **THEN** a Warning event names that user, the pod and the command, within a minute

#### Scenario: Exec through the node proxy
- **WHEN** a user with `nodes/proxy` runs a command in a pod through `/api/v1/nodes/<node>/proxy/exec/...`
- **THEN** a Warning event names that user and the node

#### Scenario: A refused exec
- **WHEN** the API server refuses a user's `kubectl exec`
- **THEN** a Notice event names that user, the pod and the response code

#### Scenario: A port-forward
- **WHEN** a user runs `kubectl port-forward` to a pod
- **THEN** a Notice event is recorded in Loki and no alert is sent

### Requirement: The k8saudit source only listens on loopback
Falco's k8saudit source SHALL run on each control-plane node and accept audit events only on
that node's loopback interface. It SHALL NOT be reachable from pods or from other hosts.

#### Scenario: Reached from a pod
- **WHEN** a pod tries to connect to the k8saudit port on a node's address
- **THEN** the connection is refused or times out

### Requirement: Falco events reach Alertmanager and Loki
Every Falco event SHALL reach Loki through the cluster's log pipeline, as JSON. Events of
Warning priority and above SHALL be sent to the cluster's Alertmanager, with a `severity` label
(`warning` for Warning and Error, `critical` above), so the existing routes deliver them to
ntfy. Falco SHALL NOT add a receiver or a route of its own.

#### Scenario: A Warning event
- **WHEN** Falco raises a Warning event
- **THEN** Alertmanager holds an alert with `severity="warning"` and the rule name, and ntfy delivers it

#### Scenario: A Notice event
- **WHEN** Falco raises a Notice event
- **THEN** it is queryable in Loki and Alertmanager holds no alert for it

### Requirement: A Falco replay is idempotent
Running the Falco role twice SHALL report no change on the second run and SHALL NOT restart the
Falco pods.

#### Scenario: Second run
- **WHEN** the `falco` tag is replayed on a cluster where it already ran
- **THEN** no task reports a change and the Falco pods keep their names
