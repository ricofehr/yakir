# Proposal

## Why

The cloud-in-k8s platform now has a web console, and people sign in to it through the
factory's identity provider instead of handling service-account keys. The GitOps repository
deploys the console and declares the identity realm, but three things it needs cannot come
from git: a namespace with a Pod Security level, the root AppProject admitting that
namespace, and two credentials (the console's OIDC client secret, and the first
administrator of the realm). The GitOps repository's rule is that such credentials are
generated here, once, and referenced there by name; the AppProject denies `Secret` to it.

## What Changes

Everything rides on the existing cloud-in-k8s switch (`global_cloud_in_k8s_enabled`,
`--cloud-in-k8s`). No flag is added, and a cluster deployed without the switch is unchanged
except for two Secrets in the identity namespace, which nothing reads there.

- **Console namespace.** With the switch on, the gitops role creates `gcloud-console` at Pod
  Security `restricted` (the console's pod meets it), and the root AppProject admits it as a
  destination only: the Namespace object stays the role's, so nothing committed to a source
  of the project can relabel it to a weaker Pod Security level or prune it. The name is not `cloud-…`: that prefix belongs to the
  project namespaces the platform's controller creates at runtime.
- **OIDC client secret, generated once, published twice.** `cloud-portal-oidc`, key
  `client-secret`: always in the identity namespace, where the realm configuration Job of
  the GitOps repository reads it, and, with the switch on, in `gcloud-console`, where the
  console mounts it. One value, the way the LiteLLM master key is already published to two
  namespaces.
- **First administrator of the realm, generated once.** `cloud-realm-admin`, keys `username`
  and `password`, in the identity namespace: the account the realm configuration creates on
  its first run. The password is an initial one; it is never regenerated.
- **README and CHANGELOG**: the new destination, the two Secrets, and the order of delivery
  with the GitOps repository.

**Not in this change, on purpose:** the project's second source, the cloud-in-k8s git
repository, stays. The live Application still reads its chart from it until the GitOps
repository's change is merged; dropping it here, first, would leave that Application refused
by its own project. It is removed in a follow-up change once the platform runs from the
GitOps repository's own chart (see `design.md`, decision 5).

Nothing is removed and nothing is **BREAKING**.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `factory-bootstrap`: the root AppProject gains a second conditional destination,
  `gcloud-console`, created at Pod Security `restricted`; the role seeds two more
  generated-once credentials, one of them in two namespaces.

## Impact

- Branch: `feat/cloud-console-prerequisites`.
- Changed: `ansible/roles/gitops/defaults/main.yml`, `ansible/roles/gitops/vars/main.yml`,
  `ansible/roles/gitops/tasks/main.yml`, `README.md`, `CHANGELOG/CHANGELOG-1.5.md`.
  `ansible/roles/gitops/templates/app-project.yml.j2` is not edited: it already loops over
  the two lists this change extends.
- No new flag on `deploy-to-libvirt` or `deploy-to-baremetal`, no new dependency, no change
  to `deploy-tooling`.
- On a live cluster with the switch on, one replay of the `gitops` tag creates the namespace,
  three Secret objects and one more AppProject destination. Nothing is restarted.
- **Order of delivery.** This change is merged and applied (`--ansible-tags gitops`) before
  the GitOps repository's `cloud-console-rollout` change is merged. The other way round,
  that repository's console Application is refused by the project, and the console pod and
  the realm configuration Job wait for Secrets that do not exist. Applied alone, this change
  breaks nothing: an empty namespace and unread Secrets.
- The cluster-scoped kinds the upgraded platform chart ships (two more
  CustomResourceDefinitions, wider ClusterRoles) are kinds the project's whitelist already
  admits: `gitops_project_cluster_resources` does not change.
