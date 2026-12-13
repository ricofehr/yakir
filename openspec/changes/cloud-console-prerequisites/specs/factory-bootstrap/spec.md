# Spec Delta

## MODIFIED Requirements

### Requirement: The root project admits the cloud-in-k8s platform's namespace on request
When the cloud-in-k8s prerequisites switch is on, the ai-factory AppProject SHALL list
`cloud-in-k8s` among its destinations and admit the Namespace of that name. With the switch
off, it SHALL NOT. The project's cluster-resource whitelist and its denied namespaced kinds
SHALL be the same in both cases, and the project SHALL NOT admit the `cloud-<project>`
namespaces the platform's controller creates at runtime.

#### Scenario: Rendering the project with the switch on
- **WHEN** `app-project.yml.j2` is rendered with the switch on
- **THEN** `cloud-in-k8s` is a destination and a whitelisted Namespace name, and the kinds the project whitelists and denies are identical to the rendering with the switch off

#### Scenario: Rendering the project with the role's defaults
- **WHEN** `app-project.yml.j2` is rendered with the role's defaults
- **THEN** `cloud-in-k8s` appears nowhere in the project

#### Scenario: The namespace has a Pod Security level
- **WHEN** the gitops role runs with the switch on
- **THEN** the namespace `cloud-in-k8s` exists and enforces Pod Security `baseline`

#### Scenario: A runtime project namespace
- **WHEN** an Argo CD Application of the root project targets a namespace named `cloud-<project>`
- **THEN** the project refuses the destination

## ADDED Requirements

### Requirement: The cloud console has its own namespace, on request
When the cloud-in-k8s prerequisites switch is on, the gitops role SHALL create the namespace
`gcloud-console` enforcing Pod Security `restricted`, and the ai-factory AppProject SHALL
list it among its destinations without admitting the Namespace of that name, so that the
namespace and its Pod Security level stay the role's. With the switch off,
the namespace SHALL NOT be created and SHALL NOT appear in the project.

#### Scenario: Rendering the project with the switch on
- **WHEN** `app-project.yml.j2` is rendered with the switch on
- **THEN** compared with the rendering with the switch off, the project gains exactly the destinations `cloud-in-k8s` and `gcloud-console`, the Namespace whitelist entry of `cloud-in-k8s` only, and the cloud-in-k8s source repository

#### Scenario: Rendering the project with the role's defaults
- **WHEN** `app-project.yml.j2` is rendered with the role's defaults
- **THEN** `gcloud-console` appears nowhere in the project

#### Scenario: The namespace has a Pod Security level
- **WHEN** the gitops role runs with the switch on
- **THEN** the namespace `gcloud-console` exists and its `pod-security.kubernetes.io/enforce` label is `restricted`

#### Scenario: The name stays out of the platform's own prefix
- **WHEN** the console's namespace is rendered
- **THEN** its name does not start with `cloud-`, the prefix of the namespaces the platform's controller creates and deletes

### Requirement: The console's OIDC client secret is generated once and shared
The gitops role SHALL store the Secret `cloud-portal-oidc`, key `client-secret`, in the
identity namespace, generating its value on the first run and reusing the stored value on
every later run. With the cloud-in-k8s prerequisites switch on, it SHALL publish the same
value under the same name and key in `gcloud-console`. The value SHALL NOT appear in a log,
a command line or the repository.

#### Scenario: First run
- **WHEN** the gitops role runs on a cluster holding no such Secret, with the switch on
- **THEN** `cloud-portal-oidc` exists in the identity namespace and in `gcloud-console`, and both hold the same `client-secret`

#### Scenario: Replay
- **WHEN** the gitops role runs again
- **THEN** `client-secret` keeps its value in both namespaces

#### Scenario: The switch is turned on later
- **WHEN** the role first ran with the switch off, then runs with it on
- **THEN** `gcloud-console` receives the value already stored in the identity namespace, not a new one

#### Scenario: Switch off
- **WHEN** the gitops role runs with the switch off
- **THEN** the role writes the Secret to the identity namespace only

### Requirement: The cloud realm's first administrator is seeded once
The gitops role SHALL store the Secret `cloud-realm-admin`, keys `username` and `password`,
in the identity namespace when none is stored, with a generated password, and SHALL NOT
change it afterwards: the identity provider takes the password when it creates the account,
and a new value on a replay would describe an account that does not exist.

#### Scenario: First run
- **WHEN** the gitops role runs on a cluster holding no such Secret
- **THEN** `cloud-realm-admin` exists in the identity namespace with a `username` and a generated `password`

#### Scenario: Replay
- **WHEN** the gitops role runs again
- **THEN** neither key changes

#### Scenario: Nothing environment-specific in the repository
- **WHEN** the role's variables, tasks and documentation are read
- **THEN** the account's name is a role default any installation can override, and no host name, domain, address or credential of an installation appears
