## 1. Recovery job

- [x] 1.1 `gpu/templates/yakir-gpu-claim-recovery.sh.j2`: bash, `set -euo pipefail`. It lists its node's pods with the kubelet kubeconfig, selects with `jq` the pods matching the spec criteria, and deletes each with `--wait=false`, echoing namespace and name. Verify: `shellcheck` on the rendered script is clean, and running the `jq` filter against sample pod JSON selects only the matching pod
- [x] 1.2 `gpu/templates/yakir-gpu-claim-recovery.{service,timer}.j2`: oneshot service `After=kubelet.service`; timer `OnBootSec=2min`, `OnUnitActiveSec=1min`. Verify: `systemd-analyze verify` on the host after the replay (part of 3.1)
- [x] 1.3 `gpu/tasks/recovery.yml`, included from `main.yml` after the driver checks:
  - on `gpu_hosts`, install `jq`, the script (0755) and both units, then enable and start the timer;
  - on `gpu_other_hosts`, stop and disable the timer and remove the files.

  Verify: ansible-lint (production) is clean

## 2. Docs and checks

- [x] 2.1 README GPU section: what the recovery does; how to read its journal (`journalctl -u yakir-gpu-claim-recovery`); revert list entries
- [x] 2.2 `CHANGELOG/unreleased.md`: a `### Bug Fix` bullet
- [x] 2.3 `cd ansible && ansible-lint`, `--syntax-check`, `openspec validate gpu-claim-recovery --strict`, personal-data scan of the diff

## 3. Live check (after merge, with the owner's go)

- [x] 3.1 Replay `--ansible-tags gpu` with `--gpu`: timer active on the GPU node, a second replay reports no change
- [x] 3.2 Make the LLM engine's claim unresolvable, as a reboot does (remove its claim CDI spec under `/var/run/cdi`, kill the container): the pod waits on "unresolvable CDI devices", then within three minutes the journal logs its deletion and the new pod is Running with a new claim

Live result: on the single GPU node the first replay reported changed=3 (script, units, timer) and the second changed=0. `systemd-analyze verify` was clean, and a manual run succeeded with nothing to delete. After the engine claim's CDI spec was removed and the container stopped, the pod waited on CreateContainerError. The job deleted it 78 seconds later, and its replacement was Ready with a new claim.
