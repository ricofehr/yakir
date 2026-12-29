# v1.10.0

## Changes by Kind

### Improvement

- Add a tracing role on the large sizing: tempo for trace storage, an OpenTelemetry collector as the one in-cluster OTLP endpoint for traces, metrics and logs, and the OpenTelemetry operator for auto-instrumentation
- Link traces, logs and metrics in grafana: span to loki logs and to span metrics, trace id in a log line to tempo, prometheus exemplar to tempo
- Let prometheus receive OTLP and remote-write metrics and store exemplars on the large sizing, and refuse both write endpoints on the public exporter host
- Send the spans of traefik, Argo CD, grafana, loki and tempo to the collector, so a request through the ingress is one trace from the edge to the application
