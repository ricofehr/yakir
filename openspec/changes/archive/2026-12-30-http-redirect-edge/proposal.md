## Why

Port 80 of the ingress address has to stay open to the internet for Let's Encrypt HTTP-01
challenges, but HAProxy forwards it as raw TCP to Traefik, so every application is also served
in clear on port 80 to anyone who can reach it. Only the challenge needs port 80.

## What Changes

- HAProxy's port 80 frontend switches to HTTP mode:
  - requests under `/.well-known/acme-challenge/` go to Traefik's web entry point unchanged
    (no redirect: the validator must get the token over plain HTTP, and port 443 may be closed
    from the internet);
  - every other request gets a `301` to the same host and path over `https`, from HAProxy
    itself, without reaching Traefik.
- Port 443 stays TCP passthrough to Traefik (TLS ends in Traefik, as today).
- The configuration is checked with `haproxy -c` before it replaces the live one, so a bad
  render never stops the running proxy.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `baremetal-deployment`: port 80 of the ingress address only serves ACME challenges and
  redirects everything else to https.

## Impact

- Branch: `feat/http-redirect-edge`. Release: minor (`feat:`).
- Files: `ansible/roles/haproxy/templates/haproxy.cfg.j2`, `ansible/roles/haproxy/tasks/main.yml`,
  README (ingress section), CHANGELOG.
- Behaviour: `http://<app host>/…` now answers `301` to `https://<app host>/…` instead of the
  application. Every Ingress deployed today has TLS. An Ingress served only over HTTP would
  stop answering on port 80.
