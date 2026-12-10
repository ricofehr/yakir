# Spec Delta

## ADDED Requirements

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

