# v1.20.0

## Changes by Kind

### Improvement

- Admit a second destination with the same switch, gcloud-console, the namespace of the cloud-in-k8s web console, created at Pod Security restricted, and generate once, then reuse, the two credentials it signs in with: the OIDC client secret cloud-portal-oidc, in the identity namespace and, with the switch on, in gcloud-console, and the cloud realm's first administrator cloud-realm-admin
