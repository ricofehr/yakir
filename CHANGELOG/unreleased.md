# Unreleased

## Changes by Kind

### Improvement



### Bug Fix

- The sysctls the deployment sets now survive a reboot: they live in `/etc/sysctl.d/60-yakir-*.conf` (recent Ubuntu no longer reads `/etc/sysctl.conf`), and `net.ipv4.conf.all.rp_filter` is 0 with Cilium, so a replay no longer flips it
