## MODIFIED Requirements

### Requirement: Prometheus ingests pushed metrics
Prometheus SHALL accept metrics pushed over OTLP and over the remote-write protocol, from
inside the cluster. OTLP resource attributes `service.name`, `service.namespace`,
`k8s.namespace.name` and `k8s.pod.name` SHALL become labels.

#### Scenario: OTLP metrics from the collector
- **WHEN** the collector forwards an OTLP counter from service `litellm`
- **THEN** Prometheus stores the series with a `service_name="litellm"` label

#### Scenario: Span metrics from the trace store
- **WHEN** the trace store produces span metrics and service-graph metrics
- **THEN** Prometheus stores `traces_spanmetrics_*` and `traces_service_graph_*` series

### Requirement: Prometheus stores exemplars
Prometheus SHALL store exemplars, so a metric sample can carry the trace id that produced it.

#### Scenario: Span metric with exemplar
- **WHEN** the trace store remote-writes a span-metrics histogram with exemplars
- **THEN** querying exemplars for that series in Prometheus returns entries labelled with
  the trace id (`traceID` from the trace store, `trace_id` from OTLP metrics)

## REMOVED Requirements

### Requirement: Correlation settings follow the sizing gate
**Reason**: The sizings are removed; the correlation settings are always on.
**Migration**: None.
