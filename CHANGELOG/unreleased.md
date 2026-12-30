# Unreleased

## Changes by Kind

### Improvement



### Bug Fix

- A GPU pod left waiting on unresolvable CDI devices after a reboot is now replaced by a timer on its node, so it gets a fresh claim without a manual delete

