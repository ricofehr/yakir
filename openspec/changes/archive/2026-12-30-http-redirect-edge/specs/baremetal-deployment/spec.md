## ADDED Requirements

### Requirement: Port 80 serves ACME challenges and redirects the rest to https
HAProxy SHALL forward a `GET` or `HEAD` request to port 80 of the ingress address whose path is
exactly `/.well-known/acme-challenge/` followed by one base64url token to the ingress controller
unchanged. It SHALL answer every other
request to port 80 itself with a `301` redirect to the same host, path and query over `https`.
Port 443 SHALL stay a TCP passthrough to the ingress controller.

#### Scenario: Let's Encrypt HTTP-01 challenge
- **WHEN** a client requests `http://app.example.com/.well-known/acme-challenge/<token>` on the ingress address
- **THEN** the request reaches the ingress controller with its host and path, and the solver's answer is returned without a redirect

#### Scenario: Any other plain HTTP request
- **WHEN** a client requests `http://app.example.com/some/path?x=1` on the ingress address
- **THEN** HAProxy answers `301` with `Location: https://app.example.com/some/path?x=1`, and the ingress controller sees no request

#### Scenario: Path that only starts like a challenge
- **WHEN** the path starts with `/.well-known/acme-challenge/` but is not one token after it (`../` segments, encoded dots, extra slashes, a sub-path)
- **THEN** HAProxy answers the `301` redirect, and the ingress controller, which would normalise such a path and route it to another application, sees no request

#### Scenario: HTTPS unchanged
- **WHEN** a client connects to port 443 of the ingress address
- **THEN** the TLS session is passed through to the ingress controller as before

#### Scenario: Broken configuration
- **WHEN** the rendered configuration fails `haproxy -c`
- **THEN** the run fails and the running HAProxy keeps its previous configuration
