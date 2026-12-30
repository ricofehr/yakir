## Context

`haproxy.cfg.j2` has two TCP frontends on the ingress address: `:80` → Traefik `web` NodePort,
`:443` → Traefik `websecure` NodePort, both on the loopback. cert-manager's HTTP-01 solver is an
Ingress served by Traefik's `web` entry point. Only the first manager runs HAProxy.

## Goals / Non-Goals

**Goals:** port 80 serves only ACME challenges; everything else is told to use https.

**Non-Goals:** terminating TLS in HAProxy, HSTS, a per-host allow-list, serving a blank page
(the owner chose the redirect).

## Decisions

1. **Redirect in HAProxy, not Traefik.** A Traefik entry-point redirect also catches the solver
   Ingress; Let's Encrypt follows redirects, so the challenge would end on a 443 that is closed
   from the internet. HAProxy sees the path first and answers the redirect itself.
2. **`http-request redirect scheme https code 301 unless acme_challenge acme_method`** in a
   `mode http` frontend, with `acme_challenge` an exact match of the prefix plus one base64url
   token (`path_reg ^/\.well-known/acme-challenge/[A-Za-z0-9_-]+$`) and `acme_method` `GET` or
   `HEAD`. A prefix match is not enough: HAProxy matches the raw path while Traefik resolves
   `..` and `//` before routing, so `/.well-known/acme-challenge/../../login` would reach any
   Ingress over plain HTTP. Tokens never hold `.`, `/` or `%`, so no such path matches.
   `redirect scheme` keeps the host, path and query. `301`, as the owner chose.
3. **The challenge backend stays plain HTTP to the `web` NodePort**, `mode http`, Host header
   unchanged (cert-manager routes the challenge by host).
4. **`mode http` only on the port 80 frontend and its backend.** `defaults` stays `mode tcp` for
   the 443 passthrough. The port 80 frontend logs HAProxy's HTTP log line without the query
   string (a token sent in clear before the redirect stays out of the host's logs), and sets
   `timeout http-request 10s` / `timeout http-keep-alive 2s`: HAProxy now parses requests from
   the internet itself.
5. **`validate: haproxy -c -f %s`** on the template task, so a broken config never replaces the
   live one. The handler keeps restarting HAProxy, as today.

## Risks / Trade-offs

- An Ingress without TLS stops working on port 80. All current Ingresses have TLS, and the
  README says so.
- A client with no `Host` header gets a redirect to an empty host. HTTP/1.0 clients like that do
  not matter here.
