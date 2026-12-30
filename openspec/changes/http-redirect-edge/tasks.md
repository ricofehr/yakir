## 1. HAProxy

- [x] 1.1 `haproxy.cfg.j2`: port 80 frontend in `mode http` with the HTTP log line minus the query string, `timeout http-request 10s` and `timeout http-keep-alive 2s`, `http-request redirect scheme https code 301` unless the request is a `GET`/`HEAD` on exactly `/.well-known/acme-challenge/<base64url token>`, the rest to a `mode http` backend on the `web` NodePort; 443 unchanged
- [x] 1.2 `tasks/main.yml`: `validate: haproxy -c -f %s` on the template task

## 2. Docs and checks

- [x] 2.1 README: port 80 only serves ACME challenges and redirects the rest to https; Ingresses need TLS
- [x] 2.2 `CHANGELOG/unreleased.md`: an Improvement bullet
- [x] 2.3 Render the template with the role's defaults and check it with `haproxy -c` (in a container), then run a local HAProxy on it and `curl` both cases against a stub backend, plus `curl --path-as-is` negatives (`../`, `%2e%2e`, `//`, a sub-path, `POST`) that must all be redirected
- [x] 2.4 `ansible-lint` (production) and `openspec validate http-redirect-edge --strict`

## 3. Live check (after merge, with the owner's go)

- [ ] 3.1 `deploy-yakir --ansible-tags haproxy` on the bare-metal host: `http://<app host>/` answers `301` to https, a token-shaped request under `/.well-known/acme-challenge/` reaches Traefik (`404` from Traefik, no redirect), `curl --path-as-is` on `/.well-known/acme-challenge/../../` with an application host answers `301`, https unchanged, and a second run changes nothing
