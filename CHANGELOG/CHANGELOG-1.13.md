# v1.13.0

## Changes by Kind

### Improvement

- Add the NextSRE platform prerequisites: an Alertmanager webhook receiver with a bearer token and workload alert rules, Tempo and Loki access for the nextsre namespace, and a nextsre destination in the root AppProject
- Bound NextSRE's writes on Deployments to replicas 1-20 and restart annotations with an admission policy
- Default deploy-to-libvirt's addresses to RFC 5737 documentation addresses and add --manager-ips and --node-ips, every address checked to be IPv4 (existing deployments must now pass them)
