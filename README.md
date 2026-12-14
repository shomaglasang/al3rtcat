# Al3rtCat

Al3rtCat is an IoT telemetry, device-management, dashboard, and alert-notification platform primarily designed to integrate with LoRaWAN sensors and devices through ChirpStack. It provides a central interface for monitoring sensor data, managing device fleets, and responding to actionable events.

## Common LoRaWAN applications

Al3rtCat can support applications such as:

1. **Smart parking systems** — parking-space occupancy, vehicle detection, and gate or barrier status.
2. **Environmental monitoring** — temperature, humidity, air quality, CO₂, noise, and flood detection.
3. **Smart buildings and facilities** — room occupancy, energy usage, water leaks, lighting, and HVAC monitoring.
4. **Agriculture and livestock monitoring** — soil moisture, weather conditions, irrigation, animal location, and asset health.
5. **Industrial and asset monitoring** — equipment condition, tank levels, cold-chain temperatures, asset tracking, and predictive-maintenance signals.

## Screenshots

### Main page

![Main page](docs/images/al3rtcat-page.png)

### Dashboards

![Dashboard](docs/images/al3rtcat-dashboard1.png)

![Dashboard with additional panels](docs/images/al3rtcat-dashboard2.png)

### Public Dashboards

![Public dashboard](docs/images/al3rtcat-public-dashboard.png)

### Devices

![Devices](docs/images/al3rtcat-devices1.png)

### Datapoints

![Datapoints](docs/images/al3rtcat-datapoints1.png)

### Alert History

![Alert history](docs/images/al3rtcat-alerts1.png)

## Architecture

```text
                         Internet / Users
                               |
                               v
                    +-----------------------+
                    | Flutter Web UI        |
                    | Desktop and mobile    |
                    +-----------+-----------+
                                |
                         HTTPS / JSON
                                |
                                v
                    +-----------------------+
                    | Nginx                  |
                    | Static files + routing |
                    +-----------+-----------+
                                |
                                v
                    +-----------------------+
                    | PHP/PDO API            |
                    | Auth, authorization,   |
                    | devices, dashboards,  |
                    | alerts, system settings|
                    +-----------+-----------+
                                |
                                v
                    +-----------------------+
                    | MySQL                  |
                    | Users, devices,        |
                    | telemetry, alerts,     |
                    | notifications          |
                    +-----------------------+

 LoRaWAN sensors -> Gateway -> ChirpStack -> MQTT broker
                                             |
                       +---------------------+---------------------+
                       |                     |                     |
                       v                     v                     v
                alertcat_worker        event_manager           watchdog
                Go MQTT ingestion      Go event processor      Go health monitor
                       |                     |                     |
                       +-----------> MySQL <---+---- SMTP email
                                             |
                                             v
                                      AlertCat UI/API
```

Major components:

- **Flutter Web UI**: dashboards, devices, monitors, notifications, alerts, administration, and public dashboards.
- **Nginx**: serves Flutter files, routes client-side paths, and forwards API requests to PHP-FPM.
- **PHP/PDO API**: authentication, authorization, validation, CRUD, public dashboards, and system settings.
- **MySQL**: AlertCat application data and telemetry history.
- **ChirpStack**: LoRaWAN network-server and device/application management.
- **Mosquitto**: MQTT transport between ChirpStack and the AlertCat workers.
- **alertcat_worker**: receives uplinks, stores telemetry, updates device state, evaluates datapoints, and publishes events.
- **event_manager**: applies notification rules, sends email, and records alerts.
- **watchdog**: detects stale devices and publishes Offline events.

## Run locally

```bash
flutter pub get
flutter run -d chrome
```

## Build for Ubuntu 24.04 hosting

```bash
flutter build web --release
```

Deploy the contents of `build/web` behind a web server such as Nginx or Apache.

## Supported features

- Public registration with email verification and password reset.
- Administrator, Network Admin, and Operator roles.
- Administrator-only **Admin → Users** and **Admin → Systems** menus.
- Operator invitations with Read-Only and Read-Write access.
- Last-login tracking for users and operators.
- Devices with DevEUI, profiles, telemetry, operational status, and last-seen data.
- Online, Offline, Unknown, and Manual device operational statuses.
- Device Groups, Locations, Networks, and relationship management.
- ChirpStack raw/decoded telemetry, gateway metadata, RSSI, SNR, FPort, and timestamps.
- Manual telemetry entry, editing, deletion, and last-telemetry viewing.
- Datapoints, indicators, indicator ranges, notification icons, and graph history.
- Panels containing Datapoints or Notes, including Note `colspan` and `rowspan`.
- Dashboard display settings, statistics, public slugs, and public-dashboard search.
- Contacts, Contact Groups, Periods, Notification Profiles, and alert history.
- Online, Offline, Up, Down, and indicator-change notification events.

## MySQL-backed API and local setup

Flutter web must never connect directly to MySQL. The PHP/PDO API owns database credentials, password hashing, authentication, authorization, validation, telemetry, dashboards, alerts, and system settings.

Fresh installation:

```bash
mysql -u root -p < backend/schema.sql
cp backend/.env.example backend/.env
```

Edit `backend/.env`, then seed an administrator without committing the password:

```bash
ADMIN_PASSWORD='use-a-strong-password' php backend/seed_admin.php
```

Run locally:

```bash
php -S localhost:8000 -t backend/public
flutter run -d chrome \
  --dart-define=ALERTCAT_API_URL=http://localhost:8000
```

## Database migrations

Fresh installations use `backend/schema.sql`. Existing installations must apply the numbered migrations in order. The current sequence is `001` through `043`, covering devices, ChirpStack telemetry, alerts, datapoints, panels, dashboards, indicators, notifications, registration/reset tokens, manual telemetry, notes, panel elements, device relationships, operator access, public dashboards, and system settings.

Apply migrations in order:

```bash
for migration in backend/migrations/*.sql; do
  mysql -u al3rtcat -p al3rtcat < "$migration" || exit 1
done
```

Back up production before migrating and verify the current migration state before rerunning files. The latest system-settings migration is:

```bash
mysql -u al3rtcat -p al3rtcat \
  < backend/migrations/043_create_system_settings.sql
```

## Production deployment

Build Flutter:

```bash
flutter build web --release --dart-define=ALERTCAT_API_URL=/
```

Deploy `build/web` behind Nginx. Nginx must route Flutter client-side paths, including public dashboard slugs, to `index.html`.

The Compose stack contains Nginx, PHP-FPM, MySQL, Mosquitto, ChirpStack PostgreSQL, Redis, ChirpStack, Gateway Bridge, `alertcat_worker`, `event_manager`, and `watchdog`.

Create private environment files from the examples:

```bash
cp backend/.env.example backend/.env
cp worker-go/.env.example worker-go/.env
cp event-manager/.env.example event-manager/.env
cp watchdog/.env.example watchdog/.env
```

Create `configuration/alertcat/notification.conf` from `worker-go/notification.conf.example`; keep the SMTP password private.

Validate and start:

```bash
docker compose config
docker compose build
docker compose up -d
docker compose ps
```

See [worker-go/README.md](worker-go/README.md), [event-manager/README.md](event-manager/README.md), and [watchdog/README.md](watchdog/README.md) for service-specific setup, MQTT ACLs, SMTP settings, and troubleshooting.

## ChirpStack integration

```text
LoRaWAN sensor -> gateway -> ChirpStack -> MQTT -> alertcat_worker -> MySQL/events
events -> event_manager -> SMTP notifications and alert history
```

The Go worker subscribes to `application/+/device/+/event/up`, matches `deviceInfo.devEui` to an AlertCat device, stores raw and decoded telemetry, updates operational status, evaluates datapoints, and publishes events. Unknown or inactive DevEUIs are ignored.

The event manager subscribes to `event/+/device/+/datapoint/+/+` and applies notification profiles, periods, contact groups, notification limits, and alert persistence before sending email. The watchdog detects stale devices and publishes Offline events.

## Public dashboards and search

Public active dashboards are available without login at:

```text
https://your-domain.example/<dashboard-slug>
```

Administrators control the home-page search box through **Admin → Systems → Enable Public Dashboard Search**. The default is enabled. Search results contain only public, active dashboards and match dashboard names. Clicking a result opens the public dashboard.

## Security and GitHub publishing

Do not commit:

- `.env` files and real passwords.
- `configuration/`, `etc/ssl/`, database data, MQTT data, and logs.
- Mosquitto `passwd`, private ACLs, certificates, private keys, and SMTP configuration.
- `configuration.tgz`, `etc.tgz`, `build/`, `.dart_tool/`, and generated binaries.

Commit source code, migrations, schema, Dockerfiles, `.env.example` files, sanitized configuration examples, and documentation. Review staged files before pushing:

```bash
git add .
git diff --cached --name-only
git diff --cached --check
```

If a real credential was ever committed, rotate it before publishing the repository.

## Verification

```bash
php -l backend/public/index.php
php -l backend/src/bootstrap.php
dart format lib/main.dart
flutter test
flutter build web --release --dart-define=ALERTCAT_API_URL=/
git diff --check
```
