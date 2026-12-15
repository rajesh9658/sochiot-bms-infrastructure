#!/usr/bin/env bash
set -euo pipefail

# Executed automatically by MongoDB 8 on first data-directory initialization.
# Creates least-privilege application users:
#   1. event_engine  -> readWrite on MONGO_DB (device_events)
#   2. bms_readonly  -> read on MONGO_DB (device_events)

mongosh --quiet \
  --username "${MONGO_INITDB_ROOT_USERNAME}" \
  --password "${MONGO_INITDB_ROOT_PASSWORD}" \
  --authenticationDatabase admin <<EOJS
const dbName = process.env.MONGO_DB || 'device_events';
const eventUser = process.env.MONGO_EVENT_USER || 'event_engine';
const eventPass = process.env.MONGO_EVENT_PASSWORD;
const bmsUser = process.env.MONGO_BMS_READONLY_USER || 'bms_readonly';
const bmsPass = process.env.MONGO_BMS_READONLY_PASSWORD;

if (!eventPass || !bmsPass) {
  throw new Error('MONGO_EVENT_PASSWORD and MONGO_BMS_READONLY_PASSWORD are required');
}

const eventDb = db.getSiblingDB(dbName);

if (!eventDb.getUser(eventUser)) {
  eventDb.createUser({
    user: eventUser,
    pwd: eventPass,
    roles: [{ role: 'readWrite', db: dbName }],
  });
}

if (!eventDb.getUser(bmsUser)) {
  eventDb.createUser({
    user: bmsUser,
    pwd: bmsPass,
    roles: [{ role: 'read', db: dbName }],
  });
}
EOJS
