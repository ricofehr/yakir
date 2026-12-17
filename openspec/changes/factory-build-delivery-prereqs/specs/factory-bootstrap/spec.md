# Spec Delta

## MODIFIED Requirements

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

## ADDED Requirements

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
