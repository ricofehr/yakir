# Tasks

## 1. Role

- [x] 1.1 `cni` defaults: `cni_cilium_mtu` from the default-route interface's MTU, `cni_cilium_mtu_annotation`
- [x] 1.2 `cni/tasks/cilium.yml`: refuse an MTU that is not an integer in 1280..65535; chart value `MTU`
- [x] 1.3 Record the MTU on the agents' pod template with the CNI directory ownership; one restart when either differs

## 2. Docs

- [x] 2.1 README (Cilium MTU, existing pods keep theirs until recreated), CHANGELOG

## 3. Verify

- [x] 3.1 `cd ansible && ansible-lint` clean; `ansible/roles/cni/tests/pod-pool/run.sh` still passes; `openspec validate cilium-pod-mtu --strict`
- [x] 3.2 After merge, `--ansible-tags cni` on the bare-metal node: `cilium-config` `mtu: "1500"`, agents restarted once, a new pod's `eth0` is 1500 and its routes carry `mtu 1450`, and a download from the mirror that stalled completes
- [x] 3.3 Replay: agents not restarted (DaemonSet generation unchanged)

## Live notes

- 3.2 (bare-metal node, uplink 1500): `cilium-config` `mtu: "1500"`, agents restarted once (DaemonSet generation +1, annotation `yakir.io/cilium-mtu: "1500"`); a new pod's `eth0` is 1500, and an HTTP download from the mirror that stalled before completes in a fraction of a second. Every older pod was then recreated.
- 3.3: the replay skipped the restart, the DaemonSet generation unchanged, `changed=0`.
