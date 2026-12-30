## MODIFIED Requirements

### Requirement: Retired credentials are no longer seeded
The gitops role SHALL NOT create the `ai-devpods` namespace, the OVH DNS-01 credential or
the GitHub App credential, and `deploy-to-baremetal` SHALL NOT accept the flags that supplied
the last two.

#### Scenario: An old flag is passed
- **WHEN** `deploy-to-baremetal` is called with `--ovh-credentials-file` or `--github-app-key`
- **THEN** it rejects the unknown option before the playbook runs

## REMOVED Requirements

### Requirement: The API proxy is not on the network
**Reason**: No `kubectl proxy` service runs on any node anymore (the VM-only `kubeproxy` task
file is removed).
**Migration**: Use `kubectl` with the admin kubeconfig, or `kubectl proxy` in your own shell.
"No unauthenticated API proxy on the host" in `baremetal-deployment` covers the absence.
