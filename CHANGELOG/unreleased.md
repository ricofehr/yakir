# Unreleased

## Changes by Kind

### Improvement

- Port 80 of the ingress address only forwards Let's Encrypt HTTP-01 challenges to Traefik and answers every other request with a 301 to https, so it can stay open to the internet without serving the applications in clear


### Bug Fix

