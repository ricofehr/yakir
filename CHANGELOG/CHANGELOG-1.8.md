# v1.8.0

## Changes by Kind

### Improvement

- Let the ai-factory AppProject ship a DNS-01 certificate issuer: kube-system and cert-manager's namespace as destinations, ClusterIssuer and APIService whitelisted
- Deny Secret and DaemonSet in the ai-factory AppProject, so no credential can be committed to the factory repository
