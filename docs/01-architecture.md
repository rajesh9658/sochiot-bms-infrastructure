# 01 — Architecture Overview

## Deployment Architecture

```mermaid
flowchart TB
    Client["Web / Mobile / API Clients"] -->|"HTTPS :443 / :8443"| Nginx["Nginx Gateway (nginx:1.27.4-alpine)"]
    GW["Physical IoT Gateways"] -->|"MQTTS :8883"| EMQX["EMQX 5.8.6 Broker"]

    subgraph Edge["sochiot_edge network"]
        Nginx
        EMQX
    end

    subgraph Internal["sochiot_internal network (internal: true)"]
        BMS["bms-backend (:3001)"]
        CFG_API["config-api (:3101)"]
        CFG_WRK["config-worker (:3102)"]
        EVT_API["event-api (:3201)"]
        EVT_WRK["event-worker (:3202)"]
        EVT_BW["event-batch-writer (:3203)"]
        SCH_API["scheduler-api (:3301)"]
        SCH_WRK["scheduler-worker (:3302)"]

        PG["PostgreSQL 16.8"]
        MONGO["MongoDB 8.0.6"]
        REDIS["Redis 7.4.2"]
    end

    Nginx -->|"/api/v1/, /socket.io/, /invitations/"| BMS
    Nginx -->|"/api/config/v1/"| CFG_API
    Nginx -->|"/api/events/v1/"| EVT_API
    Nginx -->|"/api/scheduler/v1/"| SCH_API

    BMS --> PG
    BMS --> REDIS
    BMS -->|"Read-only"| MONGO

    CFG_API --> PG
    CFG_WRK --> PG
    CFG_WRK -->|"MQTTS :8884"| EMQX
    CFG_API -->|"HTTP :18083"| EMQX
    CFG_API -->|"Introspect / Sites"| BMS
    CFG_WRK -->|"Projections"| EVT_API

    EVT_API --> MONGO
    EVT_WRK --> MONGO
    EVT_WRK -->|"MQTTS :8884"| EMQX
    EVT_WRK -->|"Streams"| REDIS
    EVT_WRK -->|"L3 Mapping"| CFG_API
    EVT_BW --> REDIS
    EVT_BW --> MONGO
    EVT_API -->|"Introspect / Sites"| BMS

    SCH_API --> PG
    SCH_WRK --> PG
    SCH_API -->|"Introspect / Sites"| BMS
    SCH_WRK -->|"Rollouts / Commands"| CFG_API
```

## Image Distribution Flow

```mermaid
flowchart LR
    Dev["Developer Workstation\n(App Source Repos)"] -->|"docker build + push"| Hub["Docker Hub\n(raj967/sochiot-*:latest)"]
    Hub -->|"Online: docker compose pull / up -d --build"| Server["Staging / Prod / On-Prem Host\n(sochiot-bms-infrastructure only)"]
    Hub -->|"offline-export.sh -> .tar.gz"| AirGap["Air-Gapped Host\n(offline-import.sh + docker-compose.offline.yml)"]
```
