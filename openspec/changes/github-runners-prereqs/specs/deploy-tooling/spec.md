# Spec Delta

## ADDED Requirements

### Requirement: The GitHub runner prerequisites are enabled by four flags
Both deploy scripts SHALL accept the four `--github-runners-*` flags (App ID, installation
ID, key file, repository list) and pass them to the playbook, the key file as an absolute path
only. Before anything is built, they SHALL refuse a run that gives some but not all four,
gives them without `--gitops-repo`, names an unreadable key file, or names a repository that
cannot be part of a namespace name.

#### Scenario: All four flags
- **WHEN** an operator runs either script with the four flags and a readable key file
- **THEN** the playbook receives the App ID, the installation ID, the key file's absolute path and the repository list, and never the key's content

#### Scenario: Some of the flags
- **WHEN** an operator runs either script with `--github-runners-app-id` alone
- **THEN** the script prints which flags are missing and exits before running Terraform or Ansible

#### Scenario: Without the gitops role
- **WHEN** an operator gives the four flags without `--gitops-repo`
- **THEN** the script says `--gitops-repo` is missing and exits before running Terraform or Ansible

#### Scenario: Unreadable key file
- **WHEN** an operator gives a `--github-runners-app-key-file` the script cannot read
- **THEN** the script says so and exits before running Terraform or Ansible

#### Scenario: Relative key file
- **WHEN** an operator gives a readable key file as a relative path
- **THEN** the playbook receives its absolute path

#### Scenario: A repository name that is not a namespace label
- **WHEN** an operator gives `--github-runners-repos` a name with an uppercase letter, a quote or more than 52 characters
- **THEN** the script names it and exits before running Terraform or Ansible

#### Scenario: No flag
- **WHEN** an operator runs either script without the four flags
- **THEN** the playbook receives no runner variable and the runner prerequisites are skipped
