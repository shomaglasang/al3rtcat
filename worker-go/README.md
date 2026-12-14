# AlertCat Integration Worker (Go)

This is the production Go worker for the first AlertCat/ChirpStack integration layer.

It subscribes to ChirpStack JSON uplinks, matches `deviceInfo.devEui` against `devices.dev_eui`, stores telemetry in `device_telemetry`, and marks matched devices `Online`.

Unknown or inactive devices are logged and ignored. The worker does not automatically create AlertCat devices.

## Required database migrations

Apply AlertCat migrations `002`, `003`, and `004` before starting the worker. Migration `004` creates `device_telemetry`.

## Production Compose service

Add this service to the same Compose project/network as `mosquitto` and `mysqldb_al3rtcat`:

```yaml
  alertcat_worker:
    build: ./alertcat/worker-go
    container_name: alertcat_worker
    restart: unless-stopped
    env_file:
      - ./alertcat/worker-go/.env
    depends_on:
      - mosquitto
      - mysqldb_al3rtcat
    networks:
      - evenio
```

For a worker in the same Docker network, use service names:

```env
MQTT_HOST=mosquitto
DB_HOST=mysqldb_al3rtcat
```

The worker should use a dedicated MQTT account with read permission on the application event topics. Keep `.env` out of source control.

## Global SMTP notification configuration

The worker supports an optional global SMTP configuration file at:

```text
/etc/alertcat/notification.conf
```

Use `notification.conf.example` as the template:

```ini
smtp_host=smtp.example.com
smtp_port=587
smtp_tls=true
smtp_authentication=true
smtp_username=alertcat@example.com
smtp_password=replace-with-smtp-password
```

The file is optional for the telemetry-only worker. SMTP authentication requires both username and password. Environment variables `SMTP_HOST`, `SMTP_PORT`, `SMTP_TLS`, `SMTP_AUTHENTICATION`, `SMTP_USERNAME`, and `SMTP_PASSWORD` override the file values. Set `ALERTCAT_NOTIFICATION_CONFIG` to use a different path.

Mount the production file read-only:

```yaml
  alertcat_worker:
    volumes:
      - ./configuration/alertcat/notification.conf:/etc/alertcat/notification.conf:ro
```

Do not commit the production file or expose its password in logs.

## Test notification command

The image also includes `send_notification`. It looks up the latest telemetry for the named datapoint/device, resolves the first matching indicator range, and sends a plain-text email through the configured SMTP server:

```bash
docker compose exec alertcat_worker \
  send_notification --reason change "Temperature" "Indoor CO2 sensor"

docker compose exec alertcat_worker \
  send_notification --reason up "Temperature" "Indoor CO2 sensor"

docker compose exec alertcat_worker \
  send_notification --reason down "Temperature" "Indoor CO2 sensor"
```

The `change` subject uses the matching indicator range name in uppercase. `up` and `down` use `UP` and `DOWN`. The body includes the datapoint name/value, matching range and low/high values, device name, and current server time. The command requires `DB_*` settings and a configured SMTP host.

Before sending, the command traces the datapoint ID, device ID, assigned Notification Profile ID/name, and whether **Enable Notification** is enabled. It reports when sending is skipped because notifications are disabled, no Notification Profile is assigned, or the profile has no contact email addresses. For an enabled profile it prints each Contact Group ID/name, then traces each active contact with an email address as it sends:

```text
- Datapoint ID: 12
- Device ID: 7
- Notification Profile ID: 3
- Notification Profile Name: Operations Alerts
- Enable Notification: enabled
- Contact Group ID: 4
- Contact Group Name: On-call
-- Sending email notification to oncall@example.com for Sho Maglasang
```

Contacts are read from the profile's Contact Groups. Duplicate email addresses are sent only once, and contacts without an email address are skipped.

For Mosquitto, create the user and grant only the uplink topic:

```bash
docker compose run --rm \
  --entrypoint mosquitto_passwd \
  mosquitto \
  /mosquitto/config/passwd alertcat_worker
```

Add this ACL entry:

```conf
user alertcat_worker
topic read application/+/device/+/event/up
topic write event/backend/device/+/datapoint/+/change
topic write event/backend/device/+/datapoint/+/online
```

If your Mosquitto listener requires authentication, put the same username and password in the worker `.env`.

## Run

```bash
docker compose build alertcat_worker
docker compose up -d alertcat_worker
docker compose logs -f alertcat_worker
```

Expected log after a valid connection:

```text
connected to MQTT and subscribed to application/+/device/+/event/up
```

After registering a device in AlertCat with the sensor's DevEUI, an uplink should produce a `stored uplink` log and a row in `device_telemetry`.

After the telemetry commit, the worker evaluates each matching decoded datapoint. For every active datapoint with an Indicator Profile and Enable Indicator enabled, it stores the matching range and update timestamp regardless of notification settings. When Enable Notification is enabled, it publishes every matching evaluation to the event topic, even when no Notification Profile is assigned. The event_manager applies the Notification Profile rules before sending notifications:

```text
event/backend/device/<device_id>/datapoint/<datapoint_id>/change
```

with a payload such as:

```json
{"value":27.8,"time":"2026-12-03T10:00:00Z","indicator_range_name":"Good","old_indicator_range_name":"Warm"}
```

The worker stores `last_indicator_range_name` and `last_indicator_update_at` on the datapoint before publishing. The event payload contains `old_indicator_range_name: null` for the first match and the previous range name thereafter, including when the current range is unchanged.

When an uplink changes a device from a non-Online status to Online, the worker publishes the Online event before the normal change event for each matching datapoint:

```text
event/backend/device/<device_id>/datapoint/<datapoint_id>/online
```

`event_manager` resets that datapoint's notification count when it receives an `online` or `offline` event, before applying notification-profile delivery rules.

## Verify stored telemetry

```sql
SELECT id, device_id, chirpstack_time, decoded_payload_json,
       gateway_id, rssi, snr
FROM device_telemetry
ORDER BY id DESC
LIMIT 10;
```
