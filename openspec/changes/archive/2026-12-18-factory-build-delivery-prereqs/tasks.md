# Tasks

## 1. Roles and scripts

- [x] 1.1 `crio`: restore the `buildkitd` profile (`files/apparmor-buildkitd`) and its install and
  load tasks (`apparmor` tag, GitOps clusters only). Verify: ansible-lint clean.
- [x] 1.2 `gitops`: restore the `ai-build` namespace (privileged, a destination only), the five
  `apps-*` templates (prod only), the Localhost AppArmor exception for `ai-build`. Verify: the
  templates render and parse (8 `factory-apps-*` policies, the project); ansible-lint clean.
- [x] 1.3 `gitops`: the deployments repository Secret and the project behind
  `gitops_apps_enabled`; `tasks/factory_registry.yml` (CoreDNS block, cluster Secret). Verify:
  the Corefile rewrite is idempotent on a sample; ansible-lint clean.
- [x] 1.4 `deploy-to-baremetal`, `deploy-to-libvirt`: the four flags, pairs enforced, the key
  path absolute, the registry address defaulting to `--host-ip` on bare metal. Verify: `bash -n`,
  shellcheck.
- [x] 1.5 README *Factory delivery* and the GitLab-leftovers note, CHANGELOG.

## 2. Live (after merge, on the bare-metal cluster)

- [x] 2.1 Back up the wrapper, add the four flags, run `deploy-yakir --ansible-tags apparmor,gitops`.
  Verify: `failed=0`; the `buildkitd` profile is loaded; `ai-build` is `privileged`;
  `factory-apps` and `factory-deployments-repo` exist; the 8 policies have no type-checking
  warning.

  Result: `failed=0`; the profile is loaded; `ai-build` is `privileged`; `factory-apps` and
  `factory-deployments-repo` exist; no policy reports a type-checking warning.
- [x] 2.2 Server-side dry runs: an Ingress for a foreign host in a `prod-` namespace refused; a
  Localhost profile in `ai-llm` refused, `buildkitd` in `ai-build` admitted. A pod resolves the
  registry name. Replay `gitops`: one CoreDNS block. All Argo CD apps Synced/Healthy.

  Result: the three dry runs gave the expected answers; the registry name resolved in a pod (the build
  pushed to it by name from the `buildkitd` pod); a `gitops` replay reported `changed=0` and the
  Corefile still holds one block; every Argo CD app was Synced/Healthy.
