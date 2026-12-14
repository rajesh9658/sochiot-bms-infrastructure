# 19 — Service Dependencies

```mermaid
flowchart TD
    PG["postgres (16.8)"]
    MG["mongo (8.0.6)"]
    RD["redis (7.4.2)"]
    EQ["emqx (5.8.6)"]

    BMSM["bms-migrate"] --> PG
    BMS["bms-backend (:3001)"] --> BMSM
    BMS --> PG
    BMS --> RD
    BMS --> MG

    CFGM["config-migrate"] --> PG
    CFGA["config-api (:3101)"] --> CFGM
    CFGA --> EQ
    CFGA -.->|"Introspect / Sites"| BMS
    CFGW["config-worker (:3102)"] --> CFGM
    CFGW --> EQ
    CFGW -.->|"Projections"| EVTA

    EVTB["event-bootstrap"] --> MG
    EVTA["event-api (:3201)"] --> EVTB
    EVTA --> RD
    EVTA -.->|"Introspect / Sites"| BMS
    EVTW["event-worker (:3202)"] --> EVTB
    EVTW --> EQ
    EVTW --> RD
    EVTW -.->|"L3 Mapping"| CFGA
    EVTBW["event-batch-writer (:3203)"] --> EVTB
    EVTBW --> RD

    SCHM["scheduler-migrate"] --> PG
    SCHA["scheduler-api (:3301)"] --> SCHM
    SCHA -.->|"Introspect / Sites"| BMS
    SCHW["scheduler-worker (:3302)"] --> SCHM
    SCHW -.->|"Rollouts / Commands"| CFGA

    NGX["nginx (:8080/:8443)"] -.-> BMS
    NGX -.-> CFGA
    NGX -.-> EVTA
    NGX -.-> SCHA
```

See [docs/audit/02-service-dependency-matrix.md](audit/02-service-dependency-matrix.md) for exact HTTP endpoints and authentication headers.
