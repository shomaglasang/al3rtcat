# AlertCat Event Manager

`event_manager` is the first event-processing worker for AlertCat. It subscribes to:

```text
event/+/device/+/datapoint/+/+
```

The topic is interpreted as:

```text
event/<scope>/device/<device_id>/datapoint/<datapoint_id>/<reason>
```

`reason` may be `change`, `up`, `down`, or `offline`. The event payload may contain a current value:

```json
{"reason":"change","value":27.8,"time":"2026-12-03T10:00:00Z"}
```

If `value` is absent, the worker reads the datapoint's latest decoded telemetry value from MySQL.

The worker:

- Resolves the active datapoint and device by the IDs in the topic.
- Uses the device profile threshold to calculate Online, Offline, or Unknown.
- Selects the first matching indicator range, preferring an exact `Offline` or `Unknown` range for those states.
- Checks the datapoint's Enable Notification setting and Notification Profile reason switches.
- Checks the current day/time against the assigned Period.
- Sends when indicator-change, Flag Color, Dot Color, or Icon criteria match the profile.
- Sends email to active contacts in the profile's Contact Groups.
- For `offline` events, requires **Notify When Offline** and the assigned Period to be open.
- Prints datapoint, device, profile, group, and recipient tracing to stdout.

## Docker Compose

Add the `event_manager` service from the project `docker-compose.yml` and create `event-manager/.env` from `.env.example`. Mount the same SMTP configuration used by the existing worker.

The worker uses no public port.

Give its MQTT user read access to the event topic:

```conf
user alertcat_event_manager
topic read event/+/device/+/datapoint/+/+
```

## Build and run

```bash
docker compose build event_manager
docker compose up -d event_manager
docker compose logs -f event_manager
```

Expected startup output includes:

```text
connected to MQTT and subscribed to event/+/device/+/datapoint/+/+
```

The event producer must publish numeric database IDs in the device and datapoint topic segments. Set `NOTIFICATION_TIMEZONE` in `.env` for the period schedule; it defaults to `Asia/Manila`. Notification history is persisted and `Max Notifications`/`Notification Interval` are enforced before sending.
