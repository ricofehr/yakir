## 1. Hardening sysctls

- [x] 1.1 `linux_hardening/vars/main.yml`:
  - `net.ipv4.conf.all.rp_filter` takes `0` when `cni_plugin` is `cilium`, `2` otherwise;
  - new var naming the file, `/etc/sysctl.d/60-yakir-hardening.conf`;
  - the list of legacy `/etc/sysctl.conf` lines (the hardening list plus `net.ipv4.conf.all.rp_filter=2`).

  Verify by rendering the vars with `-e cni_plugin=cilium` and `-e cni_plugin=calico` (`ansible -m debug`).
- [x] 1.2 `linux_hardening/tasks/kernel.yml`:
  - the sysctl loop writes `sysctl_file` (the new file);
  - one `replace` pass (guarded by a `stat`) removes every exact legacy line from `/etc/sysctl.conf`, with one backup.

  Verify: ansible-lint is clean.
- [x] 1.3 Remove the swappiness task from `base/tasks/attributes.yml` and the IPv4 forwarding task from `crio/tasks/main.yml`. Verify: `grep -rn "ansible.posix.sysctl" ansible/roles` lists only `linux_hardening` and `k8s`.

## 2. Bridge sysctls

- [x] 2.1 `k8s/tasks/prerequisites.yml`:
  - the `net.bridge.*` task writes `/etc/sysctl.d/60-yakir-bridge.conf`;
  - one `replace` pass (guarded by a `stat`) removes `<key>=1` for both keys from `/etc/sysctl.conf`, with one backup.

  Verify: ansible-lint is clean.

## 3. Docs and checks

- [x] 3.1 README:
  - hardening bullet: reverse-path filtering, `all` 0 with Cilium, sysctls in `/etc/sysctl.d/60-yakir-*.conf`;
  - reset list: the two new files.
- [x] 3.2 `CHANGELOG/unreleased.md`: a `### Bug Fix` bullet
- [x] 3.3 `cd ansible && ansible-lint` (production) and `ansible-playbook --syntax-check` pass; `openspec validate persistent-sysctls --strict` passes; the personal-data scan of the diff is clean
- [x] 3.4 The rendered removal regexes, run against a sample file, keep the owner's lines (`vm.swappiness=10`, commented lines, trailing comments, other values) and remove only yakir's exact lines

## 4. Live check (after merge, with the owner's go)

- [x] 4.1 `deploy-yakir --ansible-tags core,controlplane` on the bare-metal host:
  - both `60-yakir-*.conf` files exist;
  - `/etc/sysctl.conf` holds no yakir line;
  - live values are unchanged (`all.rp_filter` 0, NICs 2, swappiness 5, bridge keys 1).
- [x] 4.2 After `sudo systemctl restart systemd-sysctl` the same values hold, and a second run of the same tags reports no sysctl change
  - Applied on the bare-metal host (Cilium): the first run (v2.2.1) wrote both files and removed yakir's lines (`changed=4`, values identical before and after, and after `systemctl restart systemd-sysctl`). It also left one backup per removed line, fixed by #119. The replay after #119 reported `changed=0` and wrote no backup.
