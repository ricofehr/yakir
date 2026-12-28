# Spec Delta

## ADDED Requirements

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
