# v1.7.1

## Changes by Kind

### Bug Fix

- Exclude terminal pods from every readiness gate: an Evicted or completed pod never reaches Ready, so one corpse left behind by node pressure held the wait for its full timeout and failed the play

# v1.7.0

## Changes by Kind

### Improvement

- Add a reflector role deploying emberstack reflector, which mirrors an annotated configmap or secret into the other namespaces that need it, instead of writing the same value once per namespace
- Exclude kube-system from reflector's watch, so nothing stored there can be used as a reflection source and fanned out across the cluster
