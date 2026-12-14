# 08 — Networking and Ports

## Container Networking

```mermaid
flowchart LR
    Internet["Public / LAN"] -->|"80/443 or 8080/8443"| Nginx
    Gateways["ESP32 / BMS Gateways"] -->|"8883 (MQTTS)"| EMQX

    subgraph Edge["sochiot_edge (bridge)"]
        Nginx
        EMQX
        BMS["bms-backend:3001"]
        CFG["config-api:3101"]
        EVT["event-api:3201"]
        SCH["scheduler-api:3301"]
    end

    subgraph Internal["sochiot_internal (internal: true)"]
        PG["postgres:5432"]
        MONGO["mongo:27017"]
        REDIS["redis:6379"]
        CFG_W["config-worker:3102"]
        EVT_W["event-worker:3202"]
        EVT_B["event-batch-writer:3203"]
        SCH_W["scheduler-worker:3302"]
    end

    BMS --- PG
    BMS --- MONGO
    BMS --- REDIS
    CFG --- PG
    CFG_W --- PG
    CFG_W --- EMQX
    EVT --- MONGO
    EVT_W --- MONGO
    EVT_W --- REDIS
    EVT_W --- EMQX
    EVT_B --- REDIS
    EVT_B --- MONGO
    SCH --- PG
    SCH_W --- PG
```

See [docs/audit/04-network-and-port-audit.md](audit/04-network-and-port-audit.md) for every container port and exposure rule.
