## REMOVED Requirements

### Requirement: GitLab's namespace and credentials are bootstrapped
**Reason**: GitHub stays the git source; ai-factory removed GitLab, its runners, the delivery chain and BuildKit (its change remove-gitlab).
**Migration**: Delete the namespace ai-gitlab and its Secrets by hand once (README).

### Requirement: The factory's apps have their own narrow project
**Reason**: GitHub stays the git source; ai-factory removed GitLab, its runners, the delivery chain and BuildKit (its change remove-gitlab). The factory-apps project and its policies only served the delivery chain's prod-* and review-* namespaces.
**Migration**: Delete the AppProject factory-apps and the factory-apps-* admission policies and bindings by hand once (README).

### Requirement: Factory app namespaces enforce Pod Security baseline
**Reason**: GitHub stays the git source; ai-factory removed GitLab, its runners, the delivery chain and BuildKit (its change remove-gitlab). The factory-apps project and its policies only served the delivery chain's prod-* and review-* namespaces.
**Migration**: Delete the AppProject factory-apps and the factory-apps-* admission policies and bindings by hand once (README).

### Requirement: Factory app hostnames are fixed per namespace
**Reason**: GitHub stays the git source; ai-factory removed GitLab, its runners, the delivery chain and BuildKit (its change remove-gitlab). The factory-apps project and its policies only served the delivery chain's prod-* and review-* namespaces.
**Migration**: Delete the AppProject factory-apps and the factory-apps-* admission policies and bindings by hand once (README).

### Requirement: Factory app namespaces are bounded
**Reason**: GitHub stays the git source; ai-factory removed GitLab, its runners, the delivery chain and BuildKit (its change remove-gitlab). The factory-apps project and its policies only served the delivery chain's prod-* and review-* namespaces.
**Migration**: Delete the AppProject factory-apps and the factory-apps-* admission policies and bindings by hand once (README).

### Requirement: The factory has a build namespace
**Reason**: GitHub stays the git source; ai-factory removed GitLab, its runners, the delivery chain and BuildKit (its change remove-gitlab). BuildKit was its only workload.
**Migration**: Delete the namespace ai-build by hand once (README).

### Requirement: Rootless BuildKit may create user namespaces
**Reason**: GitHub stays the git source; ai-factory removed GitLab, its runners, the delivery chain and BuildKit (its change remove-gitlab). No workload selects the buildkitd profile.
**Migration**: Unload it (apparmor_parser -R) and delete /etc/apparmor.d/buildkitd on each node by hand once (README).

### Requirement: Only the build namespace may use Localhost AppArmor profiles
**Reason**: No build namespace is left to exempt.
**Migration**: Replaced by the requirement below.

## ADDED Requirements

### Requirement: No pod outside kube-system may use a Localhost AppArmor profile
The gitops role SHALL install an admission policy that refuses any pod outside `kube-system`
selecting a Localhost AppArmor profile, by field or by annotation, in any of its containers.

#### Scenario: A pod asks for a Localhost profile
- **WHEN** a pod in `ai-llm` sets `appArmorProfile: {type: Localhost, localhostProfile: rootlesskit}`
- **THEN** the API server refuses it

#### Scenario: The runtime default
- **WHEN** a pod sets `appArmorProfile: {type: RuntimeDefault}`
- **THEN** it is admitted

## MODIFIED Requirements

### Requirement: The AppProject admits only what the factory deploys
The ai-factory AppProject SHALL list neither `ai-gitlab`, `ai-runners` nor `ai-build` among
its destinations, SHALL NOT list `kube-system` or the cert-manager namespace, and SHALL list
`arc-system` only when the GitHub runners are enabled. Its cluster-resource whitelist SHALL admit
`ValidatingAdmissionPolicy` and `ValidatingAdmissionPolicyBinding`, and SHALL NOT admit
`ClusterIssuer` or `APIService`.

#### Scenario: Rendering the project
- **WHEN** `app-project.yml.j2` is rendered with the role's defaults
- **THEN** the destinations and whitelist match the requirement
