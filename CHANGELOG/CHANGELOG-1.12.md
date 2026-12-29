# v1.12.2

## Changes by Kind

### Bug Fix

- Split the factory admission policies into one per kind, which removes their CEL typeChecking warnings
- Whitelist Namespaces in the root ai-factory AppProject by destination name, and deny AppProject, so a commit can neither adopt any namespace nor widen its own envelope

# v1.12.1

## Changes by Kind

### Bug Fix

- Serve the Let's Encrypt HTTP-01 solvers on ClusterIP Services instead of NodePort, which opened a port on every node and was refused in app namespaces

# v1.12.0

## Changes by Kind

### Improvement

- Add the factory-apps AppProject for the apps the factory deploys: prod-*/review-* destinations and a whitelist of the kinds the app chart renders
- Guard app namespaces with admission policies: Pod Security, one host per namespace, ACME issuers only, ClusterIP Services without external IPs, no routing objects, a mandatory ResourceQuota
- Add the ai-build namespace for rootless BuildKit with a buildkitd AppArmor profile, and refuse Localhost AppArmor profiles elsewhere

### Bug Fix

- Bind kubectl proxy on the managers to the loopback: it served the API unauthenticated on the LAN address
