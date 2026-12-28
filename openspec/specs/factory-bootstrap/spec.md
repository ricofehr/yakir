# factory-bootstrap Specification

## Purpose
Defines what yakir's gitops role hands the ai-factory: the namespaces it pre-creates, the
credentials it seeds there, the envelope Argo CD may apply into, and how soon a commit lands.

## Requirements

### Requirement: The AppProject admits only what the factory deploys
The ai-factory AppProject SHALL list neither `ai-gitlab` nor `ai-runners` among its
destinations, SHALL list `ai-build` as a destination but not as a whitelisted Namespace name,
SHALL NOT list `kube-system` or the cert-manager namespace, and SHALL list `arc-system` only when
the GitHub runners are enabled. Its cluster-resource whitelist SHALL admit
`ValidatingAdmissionPolicy` and `ValidatingAdmissionPolicyBinding`, and SHALL NOT admit
`ClusterIssuer` or `APIService`.

#### Scenario: Rendering the project
- **WHEN** `app-project.yml.j2` is rendered with the role's defaults
- **THEN** the destinations and whitelist match the requirement

### Requirement: Retired credentials are no longer seeded
The gitops role SHALL NOT create the `ai-devpods` namespace, the OVH DNS-01 credential or
the GitHub App credential, and `deploy-to-libvirt` SHALL NOT accept the flags that supplied
the last two.

#### Scenario: An old flag is passed
- **WHEN** `deploy-to-libvirt` is called with `--ovh-credentials-file` or `--github-app-key`
- **THEN** it rejects the unknown option before terraform runs

### Requirement: Argo CD picks up a commit within a minute
Argo CD SHALL poll the factory repository every 60 seconds.

#### Scenario: A merge on main
- **WHEN** a commit lands on the tracked branch
- **THEN** the affected applications reconcile against it within about a minute, without a manual refresh

### Requirement: The API proxy is not on the network
The k8s role SHALL run `kubectl proxy` on the managers bound to the loopback only, and SHALL
restart it when its unit changes.

#### Scenario: A LAN client calls the proxy port
- **WHEN** a host on the LAN requests `http://<manager>:8001/version`
- **THEN** the connection is refused

### Requirement: The root project admits the cloud-in-k8s platform's namespace on request
When the cloud-in-k8s prerequisites switch is on, the ai-factory AppProject SHALL list
`cloud-in-k8s` among its destinations and admit the Namespace of that name. With the switch
off, it SHALL NOT. The project's cluster-resource whitelist and its denied namespaced kinds
SHALL be the same in both cases, and the project SHALL NOT admit the `cloud-<project>`
namespaces the platform's controller creates at runtime.

#### Scenario: Rendering the project with the switch on
- **WHEN** `app-project.yml.j2` is rendered with the switch on
- **THEN** `cloud-in-k8s` is a destination and a whitelisted Namespace name, and the rest of the project is identical to the rendering with the switch off

#### Scenario: Rendering the project with the role's defaults
- **WHEN** `app-project.yml.j2` is rendered with the role's defaults
- **THEN** `cloud-in-k8s` appears nowhere in the project

#### Scenario: The namespace has a Pod Security level
- **WHEN** the gitops role runs with the switch on
- **THEN** the namespace `cloud-in-k8s` exists and enforces Pod Security `baseline`

#### Scenario: A runtime project namespace
- **WHEN** an Argo CD Application of the root project targets a namespace named `cloud-<project>`
- **THEN** the project refuses the destination

### Requirement: The root project admits the cloud-in-k8s repository as a source on request
When the cloud-in-k8s prerequisites switch is on, the ai-factory AppProject SHALL list
`https://github.com/ricofehr/cloud-in-k8s.git`, in exactly that form, among its source
repositories, next to the ai-factory repository. With the switch off, the ai-factory
repository SHALL be its only source.

#### Scenario: Switch off
- **WHEN** `app-project.yml.j2` is rendered with the role's defaults
- **THEN** `sourceRepos` is exactly the ai-factory repository url

#### Scenario: Switch on
- **WHEN** `app-project.yml.j2` is rendered with the switch on
- **THEN** `sourceRepos` lists the ai-factory repository url and `https://github.com/ricofehr/cloud-in-k8s.git`

#### Scenario: Another repository
- **WHEN** an Application of the root project names a source that is neither of the two
- **THEN** the project refuses it

### Requirement: The GitHub runner namespaces exist on request, owned by the role
When the GitHub runners are enabled, the gitops role SHALL create the namespaces
`arc-system`, `ai-gh-runners` and `ai-gh-jobs-<repository>` for every repository of
`gitops_github_runners_repos`, each enforcing Pod Security `baseline`. The ai-factory
AppProject SHALL list them among its destinations and SHALL NOT admit a Namespace of any of
those names. When the runners are not enabled, the role SHALL NOT create them and the project
SHALL NOT mention them.

#### Scenario: Rendering the project with the runners enabled
- **WHEN** `app-project.yml.j2` is rendered with the runners enabled
- **THEN** compared with the rendering with the defaults, the project gains exactly `arc-system`, `ai-gh-runners` and one `ai-gh-jobs-<repository>` per listed repository as destinations, and its Namespace whitelist, cluster-scoped kinds and denied kinds are unchanged

#### Scenario: Rendering the project with the role's defaults
- **WHEN** `app-project.yml.j2` is rendered with the role's defaults
- **THEN** no `arc-system`, `ai-gh-runners` or `ai-gh-jobs-` name appears in the project

#### Scenario: The namespaces have a Pod Security level
- **WHEN** the gitops role runs with the runners enabled
- **THEN** each runner namespace exists and its `pod-security.kubernetes.io/enforce` label is `baseline`

#### Scenario: The repository list drives the job namespaces
- **WHEN** a repository is added to `gitops_github_runners_repos`
- **THEN** its job namespace is created, admitted as a destination and given the LimitRange and ResourceQuota, with no other change

#### Scenario: No repository is named in the role
- **WHEN** the role's defaults are read
- **THEN** `gitops_github_runners_repos` is empty

### Requirement: The GitHub App credential is stored in the runner namespace only
When the GitHub runners are enabled, the gitops role SHALL store the Secret
`github-runners-app` (Opaque; keys `github_app_id`, `github_app_installation_id`,
`github_app_private_key`) in `ai-gh-runners` only, the key read on the controller from the
key file. The role SHALL refuse to run, before changing anything, when only some of the App
ID, installation ID, key file and repository list are set. The key SHALL NOT
appear in a log, a command line or the repository.

#### Scenario: Runners enabled
- **WHEN** the gitops role runs with the four values set
- **THEN** `github-runners-app` exists in `ai-gh-runners` with the three keys, and no job namespace holds a Secret of that name

#### Scenario: Replay
- **WHEN** the gitops role runs again with the same values
- **THEN** the Secret task reports no change

#### Scenario: Partial configuration
- **WHEN** the gitops role runs with the App ID set and the key file empty
- **THEN** the role fails before creating anything, naming the missing values

#### Scenario: Nothing in the log
- **WHEN** the gitops role runs with the runners enabled, at any verbosity
- **THEN** every task reading or writing the key is censored by `no_log`

### Requirement: Job pods are held to the runner hook's shape, whoever creates them
With the runners enabled, an admission policy (`failurePolicy: Fail`) SHALL refuse any
pod created in a job namespace, by any requester, unless it has `hostUsers: false`, runs as
`github-runner-job` without a token, uses only ephemeral volume types and no Localhost
seccomp profile, requests only cpu, memory and ephemeral storage, has no positive priority, and has an `activeDeadlineSeconds` of at most 21600. It SHALL report no
type-checking warning.

#### Scenario: A compliant pod
- **WHEN** a pod meeting every rule, running as an existing `github-runner-job`, is created in a job namespace with `--dry-run=server`
- **THEN** it is admitted

#### Scenario: Host user namespace
- **WHEN** a pod without `hostUsers: false` is created in a job namespace with `--dry-run=server`
- **THEN** it is refused with the policy's user-namespace message

#### Scenario: Another service account
- **WHEN** a pod running as `default` is created in a job namespace with `--dry-run=server`
- **THEN** it is refused with the policy's service-account message

#### Scenario: A mounted token
- **WHEN** a pod with `automountServiceAccountToken` unset, or with a projected `serviceAccountToken` source, is created in a job namespace with `--dry-run=server`
- **THEN** it is refused

#### Scenario: A projected source other than configMap, secret or downwardAPI
- **WHEN** a pod with a projected `clusterTrustBundle` or `podCertificate` source is created in a job namespace with `--dry-run=server`
- **THEN** it is refused with the policy's volume message

#### Scenario: A forbidden volume
- **WHEN** a pod with a `hostPath`, `persistentVolumeClaim`, generic `ephemeral`, `nfs`, `iscsi` or `csi` volume is created in a job namespace with `--dry-run=server`
- **THEN** it is refused with the policy's volume message, if Pod Security has not refused it first

#### Scenario: A device or hugepage resource
- **WHEN** a pod whose container or init container requests a device plugin resource (such as `devices.kubevirt.io/kvm`) or hugepages, at container or pod level, or that names a resource claim, is created in a job namespace with `--dry-run=server`
- **THEN** it is refused with the policy's resource message

#### Scenario: A Localhost seccomp profile
- **WHEN** a pod whose pod-level or container-level seccomp profile is of type `Localhost` is created in a job namespace with `--dry-run=server`
- **THEN** it is refused with the policy's seccomp message

#### Scenario: A positive priority
- **WHEN** a pod naming a PriorityClass with a positive value, or a `system-*` class, is created in a job namespace
- **THEN** it is refused

#### Scenario: No deadline or too long a deadline
- **WHEN** a pod without `activeDeadlineSeconds`, or with 21601, is created in a job namespace with `--dry-run=server`
- **THEN** it is refused with the policy's deadline message

#### Scenario: Through a Job
- **WHEN** a Job whose pod template breaks a rule is created in a job namespace
- **THEN** the Job controller's pod creation is refused, and its `FailedCreate` event carries the policy's message

#### Scenario: Outside the job namespaces
- **WHEN** the same non-compliant pod is created in `ai-gh-runners` with `--dry-run=server`
- **THEN** this policy does not refuse it

### Requirement: The job-namespace policies match every job namespace by prefix
Both job-namespace policies SHALL apply to every namespace whose name starts with
`ai-gh-jobs-`, whether or not its repository is in `gitops_github_runners_repos`, and to no
other namespace.

#### Scenario: A namespace dropped from the list
- **WHEN** a non-compliant pod is created with `--dry-run=server` in an `ai-gh-jobs-` namespace whose repository is not in the list
- **THEN** it is refused, as in a listed job namespace

### Requirement: No service account token Secret in a job namespace
When the GitHub runners are enabled, a ValidatingAdmissionPolicy with `failurePolicy: Fail`,
bound with `Deny` to the job namespaces, SHALL refuse the creation there of a Secret of type
`kubernetes.io/service-account-token`, and SHALL admit Secrets of other types.

#### Scenario: A token Secret
- **WHEN** a Secret of type `kubernetes.io/service-account-token` is created in a job namespace with `--dry-run=server`
- **THEN** it is refused

#### Scenario: An Opaque Secret
- **WHEN** an Opaque Secret is created in a job namespace with `--dry-run=server`
- **THEN** it is admitted

### Requirement: Job containers get default and maximum resources
When the GitHub runners are enabled, every job namespace SHALL hold a LimitRange that gives
containers default requests of 100m CPU, 128Mi memory and 256Mi ephemeral-storage, default
limits of 1Gi memory and 2Gi ephemeral-storage, and caps each container at 2 CPU, 4Gi memory
and 10Gi ephemeral-storage.

#### Scenario: A container without resources
- **WHEN** a compliant pod whose container sets no resources is created in a job namespace with `--dry-run=server -o yaml`
- **THEN** the returned container carries the LimitRange's default requests and limits

#### Scenario: A container over the maximum
- **WHEN** a compliant pod requesting 3 CPU for one container is created in a job namespace with `--dry-run=server`
- **THEN** it is refused

### Requirement: Job namespaces are capped by a quota
When the GitHub runners are enabled, every job namespace SHALL hold a ResourceQuota capping it
at 8 pods, 4 CPU and 8Gi memory requested, 16Gi of memory limits, 20Gi ephemeral-storage
requested, 40Gi of ephemeral-storage limits, 32 Secrets and 0 PersistentVolumeClaims.

#### Scenario: Too many Secrets
- **WHEN** a job namespace already holds 32 Secrets and an Opaque Secret is created there with `--dry-run=server`
- **THEN** it is refused by the ResourceQuota

#### Scenario: A claim
- **WHEN** a PersistentVolumeClaim is created in a job namespace with `--dry-run=server`
- **THEN** it is refused by the ResourceQuota

### Requirement: No pod outside kube-system may use a Localhost AppArmor profile
The gitops role SHALL install an admission policy that refuses any pod outside `kube-system` and
the build namespace `ai-build` selecting a Localhost AppArmor profile, by field or by
annotation, in any of its containers.

#### Scenario: A pod asks for a Localhost profile
- **WHEN** a pod in `ai-llm` sets `appArmorProfile: {type: Localhost, localhostProfile: rootlesskit}`
- **THEN** the API server refuses it

#### Scenario: The runtime default
- **WHEN** a pod sets `appArmorProfile: {type: RuntimeDefault}`
- **THEN** it is admitted

#### Scenario: BuildKit in the build namespace
- **WHEN** a pod in `ai-build` sets `appArmorProfile: {type: Localhost, localhostProfile: buildkitd}`
- **THEN** it is admitted

### Requirement: BuildKit has a privileged namespace and its profile
The gitops role SHALL create `ai-build` at Pod Security `privileged`, and the `crio` role SHALL
install and load the `buildkitd` AppArmor profile on every node of a cluster with GitOps.

#### Scenario: Profile loaded
- **WHEN** the `apparmor` tag runs on a node of a GitOps cluster
- **THEN** `/sys/kernel/security/apparmor/profiles` lists `buildkitd`

### Requirement: Factory apps stay inside the prod envelope
The gitops role SHALL install admission policies on namespaces starting with `prod-` that refuse:
- a namespace below Pod Security baseline, or without `factory.nextdeploy.io/app-namespace`;
- an Ingress or Certificate for any name but `<app>.apps.<domain>`;
- a Certificate from an issuer other than `letsencrypt-prod` or `letsencrypt-staging`;
- a quota above the role's maximum, and any pod while the namespace has no such quota.

#### Scenario: Foreign hostname
- **WHEN** an Ingress in `prod-demo` routes `llm.<domain>`, created with `--dry-run=server`
- **THEN** the API server refuses it

#### Scenario: Pod before the quota
- **WHEN** a pod is created in a labelled `prod-demo` namespace that has no factory quota
- **THEN** the API server refuses it

### Requirement: The factory-apps project reads one repository with a read-only key
Given `--factory-deployments-repo` and `--factory-deployments-ssh-key` together, the gitops role
SHALL create the AppProject `factory-apps`, with that repository as its only source, `prod-*`
as its only destinations, and Namespaces of those names as its only cluster-scoped kind. It
SHALL also store the key as Argo CD's repository Secret for that url. Without both flags it
SHALL create neither, and the deploy scripts SHALL refuse one flag without the other.

#### Scenario: Both flags
- **WHEN** `gitops` runs with both flags
- **THEN** `factory-apps` and `factory-deployments-repo` exist in Argo CD's namespace

#### Scenario: Half the pair
- **WHEN** a deploy script gets `--factory-deployments-repo` alone
- **THEN** it stops before building anything

### Requirement: The factory registry is resolvable in the cluster and named for delivery
Given `--factory-registry` and an address, the gitops role SHALL make CoreDNS resolve that name
to that address for pods. It SHALL also label Argo CD's local cluster Secret
`factory.nextdeploy.io/registry-cluster: "true"` and annotate it with
`factory.nextdeploy.io/registry: <name>`. Replays SHALL leave one such block in CoreDNS. The
role SHALL refuse to edit a server block that already has its own hosts plugin.

#### Scenario: A pod resolves the registry
- **WHEN** `gitops` has run with both registry flags
- **THEN** a pod's `getent hosts <name>` returns the address

#### Scenario: Replay
- **WHEN** `gitops` runs twice with the same flags
- **THEN** the CoreDNS ConfigMap holds one factory registry block

### Requirement: The claw namespace exists, owned by the role
The gitops role SHALL create the namespace `ai-claw` enforcing Pod Security `restricted`.
The ai-factory AppProject SHALL list `ai-claw` among its destinations and SHALL NOT admit a
Namespace of that name in its cluster-resource whitelist, so no commit to a source of the
project can relabel or prune it.

#### Scenario: The namespace has a Pod Security level
- **WHEN** the gitops role runs
- **THEN** the namespace `ai-claw` exists and enforces Pod Security `restricted`

#### Scenario: Rendering the project
- **WHEN** `app-project.yml.j2` is rendered with the role's defaults
- **THEN** `ai-claw` is a destination and is not a whitelisted Namespace name

#### Scenario: A pod that is not restricted
- **WHEN** a pod running as root or keeping capabilities is created in `ai-claw`
- **THEN** the API server refuses it
