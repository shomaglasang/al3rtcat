# AlertCat Watchdog

`watchdog` periodically checks active devices that are currently marked `Online`.
When `last_seen_at` is older than the assigned Device Profile's `operational_status_change_max_time`, it atomically changes the device to `Offline` and publishes one event for each active datapoint:

```text
event/backend/device/<device_id>/datapoint/<datapoint_id>/offline
```

Example payload:

```json
{
  "value": null,
  "time": "2026-12-06T10:00:00Z",
  "indicator_range_name": "Offline",
  "old_indicator_range_name": "Good"
}
```

The atomic status transition prevents duplicate offline events during overlapping polls. A device is only transitioned from `Online` once; a later uplink changes it back to `Online` in `alertcat_worker`.

## Production setup

```bash
cp watchdog/.env.example watchdog/.env
```

Set the database and MQTT credentials in `watchdog/.env`. The MQTT user needs permission to publish:

```conf
user alertcat_watchdog
topic write event/backend/device/+/datapoint/+/offline
```

Build and start:

```bash
docker compose build watchdog
docker compose up -d watchdog
docker compose logs -f watchdog
```

The default poll interval is 30 seconds. Set `WATCHDOG_INTERVAL_SECONDS` to change it; values below 5 seconds are rejected.

`event_manager` subscribes to `event/+/device/+/datapoint/+/+`, accepts `offline`, and sends only when the assigned Notification Profile has **Notify When Offline** enabled and the current time is inside its Period.
