# Proposal

## Why

ai-factory's change `factory-build-and-delivery` (steps 2-4 of the headless factory) builds
images on a BuildKit daemon in the cluster and deploys the factory's apps with Argo CD from a
GitHub deployments repository. Both need what only yakir can provide: a privileged namespace and
an AppArmor profile for the daemon, a bounded project and admission policies for the apps, a
read-only credential for the repository, and the lab registry's name, which no repository may
hold. #76 removed the GitLab-era versions of the first two.

## What Changes

- **Restored, for GitHub, prod only:**
  - the `ai-build` namespace at Pod Security `privileged`, a destination of the root project
    (not a whitelisted Namespace name);
  - the `buildkitd` AppArmor profile (`crio` role, `apparmor` tag), and the Localhost AppArmor
    policy's exception for `ai-build`;
  - the `factory-apps-*` admission policies, on `prod-*` only;
  - the AppProject `factory-apps`, on `prod-*` only.
- **New flags** on `deploy-to-baremetal` and `deploy-to-libvirt`:
  - `--factory-deployments-repo` / `--factory-deployments-ssh-key`: the project's single source,
    and its Argo CD repository Secret with a read-only deploy key;
  - `--factory-registry` / `--factory-registry-ip`: a marked `hosts` block in CoreDNS, and Argo
    CD's local cluster Secret labelled `factory.nextdeploy.io/registry-cluster` and annotated
    `factory.nextdeploy.io/registry`, which ai-factory's delivery ApplicationSet reads. On bare
    metal the address defaults to `--host-ip`.
- README (*Factory delivery*) and CHANGELOG.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `factory-bootstrap`: the root project admits `ai-build` again. The Localhost AppArmor policy
  exempts `ai-build`. New requirements cover the factory-apps project and policies, the
  deployments repository credential, and the registry's name.

## Impact

- Branch: `feat/factory-build-delivery-prereqs`.
- Roles: `crio` (BuildKit profile), `gitops` (namespace, policies, project, repository Secret,
  `tasks/factory_registry.yml`).
- Scripts: `deploy-to-baremetal`, `deploy-to-libvirt`.
- A running cluster takes it with `deploy-yakir --ansible-tags apparmor,gitops` and the four flags.
