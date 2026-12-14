# 12 — MQTT and EMQX

```mermaid
flowchart LR
    GW["Physical Gateways\n(username == clientId)"] -->|"MQTTS :8883\n(zone=device)"| EMQX["EMQX 5.8.6"]
    EMQX <-->|"MQTTS :8884\n(svc-config-worker)"| CFGW["config-worker"]
    EMQX <-->|"MQTTS :8884\n(svc-event-worker)"| EVTW["event-worker"]
    CFGA["config-api"] -->|"HTTP :18083\n(/api/v5/...)"| EMQX
```

## Security & Listeners (`infrastructure/emqx/emqx.conf`)
- **8883 (`ssl.default`)**: Device MQTTS ingress (`zone = device`, `use_username_as_clientid = true`).
- **8884 (`ssl.internal`)**: Internal backend worker MQTTS (`svc-config-worker`, `svc-event-worker`) supporting shared subscriptions (`$share/cfg-workers/...`, `$share/evt-workers/...`).
- **18083 (`dashboard`)**: Private internal EMQX HTTP API & dashboard; never exposed publicly in production.
- **Authorization**: `no_match = deny`, static service ACLs in `infrastructure/emqx/acl.conf`, and per-gateway ACLs managed dynamically by Config Engine via EMQX HTTP API v5.
