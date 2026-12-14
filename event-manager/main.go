package main

import (
	"context"
	"crypto/tls"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"log"
	"net"
	"net/smtp"
	"os"
	"strconv"
	"strings"
	"sync"
	"time"
	_ "time/tzdata"

	"github.com/eclipse/paho.mqtt.golang"
	_ "github.com/go-sql-driver/mysql"
)

var logger = log.New(os.Stdout, "alertcat-event-manager ", log.LstdFlags|log.LUTC)
var notificationMu sync.Mutex

const eventTopic = "event/+/device/+/datapoint/+/+"

type config struct {
	MQTTHost, MQTTPort, MQTTUsername, MQTTPassword, MQTTTopic, MQTTClientID string
	DBHost, DBPort, DBName, DBUser, DBPassword string
	NotificationTimezone string
	SMTP smtpConfig
}

type smtpConfig struct {
	Host string
	Port int
	TLS bool
	Authentication bool
	Username string
	Password string
}

type eventTarget struct {
	DatapointID, DeviceID, OwnerID int64
	DatapointName, DeviceName, TelemetryKey, Value, DeviceStatus string
	IndicatorID, NotificationProfileID, PeriodID sql.NullInt64
	NotificationProfileName string
	EnableNotification, NotifyChanges, NotifyOffline, NotifyOnline, MaxNotifications, NotificationInterval int
	NotificationCount int
	LastNotificationSentAt sql.NullTime
}

type contact struct { Name, Email string }
type group struct { ID int64; Name string; Contacts []contact }
type indicatorRange struct { Name, Type, HighValue, LowValue, FlagColor, DotColor, Icon string }

type notificationCriteria struct {
	FlagColors map[string]bool
	DotColors  map[string]bool
	Icons      map[string]bool
}

type incomingEvent struct {
	Reason string `json:"reason"`
	Value json.RawMessage `json:"value"`
	DatapointValue json.RawMessage `json:"datapointValue"`
	IndicatorRangeName string `json:"indicator_range_name"`
	OldIndicatorRangeName string `json:"old_indicator_range_name"`
	Time string `json:"time"`
}

func env(name, fallback string) string {
	if value := strings.TrimSpace(os.Getenv(name)); value != "" { return value }
	return fallback
}

func loadConfig() (config, error) {
	var c config
	c.MQTTHost, c.MQTTPort = env("MQTT_HOST", "mosquitto"), env("MQTT_PORT", "1883")
	c.MQTTUsername, c.MQTTPassword = strings.TrimSpace(os.Getenv("MQTT_USERNAME")), os.Getenv("MQTT_PASSWORD")
	c.MQTTTopic, c.MQTTClientID = env("MQTT_TOPIC", eventTopic), env("MQTT_CLIENT_ID", "alertcat-event-manager")
	c.DBHost, c.DBPort = env("DB_HOST", "mysqldb_al3rtcat"), env("DB_PORT", "3306")
	c.NotificationTimezone = env("NOTIFICATION_TIMEZONE", "Asia/Manila")
	var missing []string
	for name, target := range map[string]*string{"DB_NAME": &c.DBName, "DB_USER": &c.DBUser, "DB_PASSWORD": &c.DBPassword} {
		*target = strings.TrimSpace(os.Getenv(name)); if *target == "" { missing = append(missing, name) }
	}
	if len(missing) > 0 { return c, fmt.Errorf("missing required environment variables: %s", strings.Join(missing, ", ")) }
	var err error
	c.SMTP, err = loadSMTPConfig(); if err != nil { return c, err }
	return c, nil
}

func readSMTPFile(path string) (map[string]string, error) {
	content, err := os.ReadFile(path)
	if errors.Is(err, os.ErrNotExist) { return map[string]string{}, nil }
	if err != nil { return nil, err }
	values := map[string]string{}
	for lineNumber, line := range strings.Split(string(content), "\n") {
		line = strings.TrimSpace(line)
		if line == "" || strings.HasPrefix(line, "#") || strings.HasPrefix(line, ";") { continue }
		parts := strings.SplitN(line, "=", 2); if len(parts) != 2 { return nil, fmt.Errorf("invalid SMTP config line %d", lineNumber+1) }
		values[strings.TrimSpace(parts[0])] = strings.Trim(strings.TrimSpace(parts[1]), "\"'")
	}
	return values, nil
}

func loadSMTPConfig() (smtpConfig, error) {
	values, err := readSMTPFile(env("ALERTCAT_NOTIFICATION_CONFIG", "/etc/alertcat/notification.conf")); if err != nil { return smtpConfig{}, err }
	get := func(key, envName, fallback string) string { if v := strings.TrimSpace(os.Getenv(envName)); v != "" { return v }; if v := strings.TrimSpace(values[key]); v != "" { return v }; return fallback }
	host := get("smtp_host", "SMTP_HOST", "")
	if host == "" { return smtpConfig{}, errors.New("SMTP host is not configured") }
	port, err := strconv.Atoi(get("smtp_port", "SMTP_PORT", "587")); if err != nil || port < 1 || port > 65535 { return smtpConfig{}, errors.New("SMTP port must be between 1 and 65535") }
	parse := func(value string, fallback bool) (bool, error) { if strings.TrimSpace(value) == "" { return fallback, nil }; return strconv.ParseBool(value) }
	tls, err := parse(get("smtp_tls", "SMTP_TLS", "true"), true); if err != nil { return smtpConfig{}, fmt.Errorf("SMTP TLS: %w", err) }
	auth, err := parse(get("smtp_authentication", "SMTP_AUTHENTICATION", "true"), true); if err != nil { return smtpConfig{}, fmt.Errorf("SMTP authentication: %w", err) }
	c := smtpConfig{Host: host, Port: port, TLS: tls, Authentication: auth, Username: get("smtp_username", "SMTP_USERNAME", ""), Password: get("smtp_password", "SMTP_PASSWORD", "")}
	if c.Authentication && (c.Username == "" || c.Password == "") { return smtpConfig{}, errors.New("SMTP username and password are required when authentication is enabled") }
	return c, nil
}

func mysqlDSN(c config) string { return fmt.Sprintf("%s:%s@tcp(%s:%s)/%s?parseTime=true&charset=utf8mb4&collation=utf8mb4_unicode_ci", c.DBUser, c.DBPassword, c.DBHost, c.DBPort, c.DBName) }

func splitTopic(topic string) (deviceID, datapointID int64, reason string, err error) {
	parts := strings.Split(strings.Trim(topic, "/"), "/")
	if len(parts) != 7 || parts[0] != "event" || parts[2] != "device" || parts[4] != "datapoint" { return 0, 0, "", fmt.Errorf("unexpected event topic %q; expected event/+/device/+/datapoint/+/+", topic) }
	deviceID, err = strconv.ParseInt(parts[3], 10, 64); if err != nil { return 0, 0, "", fmt.Errorf("invalid device ID in topic: %w", err) }
	datapointID, err = strconv.ParseInt(parts[5], 10, 64); if err != nil { return 0, 0, "", fmt.Errorf("invalid datapoint ID in topic: %w", err) }
	reason = strings.ToLower(strings.TrimSpace(parts[6])); if reason != "change" && reason != "up" && reason != "down" && reason != "online" && reason != "offline" { return 0, 0, "", fmt.Errorf("unsupported event reason %q", reason) }
	return deviceID, datapointID, reason, nil
}

func rawText(raw json.RawMessage) string {
	if len(raw) == 0 || string(raw) == "null" { return "" }
	var value any; if json.Unmarshal(raw, &value) != nil { return strings.Trim(string(raw), "\"") }
	if text, ok := value.(string); ok { return text }; return fmt.Sprint(value)
}

func latestValue(ctx context.Context, db *sql.DB, deviceID int64, key string) (string, error) {
	var raw sql.NullString
	err := db.QueryRowContext(ctx, `SELECT decoded_payload_json FROM device_telemetry WHERE device_id = ? AND decoded_payload_json IS NOT NULL ORDER BY received_at DESC, id DESC LIMIT 1`, deviceID).Scan(&raw)
	if errors.Is(err, sql.ErrNoRows) || !raw.Valid || strings.TrimSpace(raw.String) == "" { return "", nil }
	if err != nil { return "", err }
	var value any; if err := json.Unmarshal([]byte(raw.String), &value); err != nil { return "", err }
	for _, segment := range strings.Split(key, ".") { object, ok := value.(map[string]any); if !ok { return "", nil }; value, ok = object[segment]; if !ok { return "", nil } }
	if text, ok := value.(string); ok { return text, nil }; return fmt.Sprint(value), nil
}

func lookupTarget(ctx context.Context, db *sql.DB, deviceID, datapointID int64, eventValue string) (eventTarget, error) {
	var t eventTarget
	err := db.QueryRowContext(ctx, `
		SELECT p.id, p.device_id, p.owner_id, p.name, d.name, p.telemetry_key, p.indicator_id,
		       p.notification_profile_id, COALESCE(np.name, ''), np.period_id, p.enable_alert,
		       COALESCE(np.notify_on_indicator_changes, 0), COALESCE(np.notify_when_offline, 0),
		       COALESCE(np.notify_when_online, 0), COALESCE(np.max_notifications, 1),
		       COALESCE(np.notification_interval, 30),
		       p.notification_count, p.last_notification_sent_at,
		       CASE WHEN dp.id IS NULL OR d.last_seen_at IS NULL THEN 'Unknown'
		            WHEN TIMESTAMPDIFF(MINUTE, d.last_seen_at, UTC_TIMESTAMP()) > dp.operational_status_change_max_time THEN 'Offline'
		            ELSE 'Online' END
		FROM datapoints p JOIN devices d ON d.id = p.device_id
		LEFT JOIN notification_profiles np ON np.id = p.notification_profile_id
		LEFT JOIN device_profiles dp ON dp.id = d.alertcat_device_profile_id
		WHERE p.id = ? AND d.id = ? AND p.status = 'active' LIMIT 1`, datapointID, deviceID).Scan(
		&t.DatapointID, &t.DeviceID, &t.OwnerID, &t.DatapointName, &t.DeviceName, &t.TelemetryKey, &t.IndicatorID,
		&t.NotificationProfileID, &t.NotificationProfileName, &t.PeriodID, &t.EnableNotification, &t.NotifyChanges,
		&t.NotifyOffline, &t.NotifyOnline, &t.MaxNotifications, &t.NotificationInterval,
		&t.NotificationCount, &t.LastNotificationSentAt, &t.DeviceStatus)
	if errors.Is(err, sql.ErrNoRows) { return t, fmt.Errorf("active datapoint %d on device %d was not found", datapointID, deviceID) }
	if err != nil { return t, fmt.Errorf("find event target: %w", err) }
	t.Value = eventValue; if t.Value == "" { t.Value, err = latestValue(ctx, db, deviceID, t.TelemetryKey); if err != nil { return t, fmt.Errorf("find latest datapoint value: %w", err) } }
	return t, nil
}

func findRange(ctx context.Context, db *sql.DB, indicatorID sql.NullInt64, status, value string) (indicatorRange, bool, error) {
	if !indicatorID.Valid { return indicatorRange{}, false, nil }
	rows, err := db.QueryContext(ctx, `SELECT name, type, high_value, low_value, COALESCE(flag_color,''), COALESCE(dot_color,''), COALESCE(icon,'') FROM indicator_ranges WHERE indicator_id = ? ORDER BY id ASC`, indicatorID.Int64); if err != nil { return indicatorRange{}, false, err }; defer rows.Close()
	var ranges []indicatorRange
	for rows.Next() { var r indicatorRange; if err := rows.Scan(&r.Name, &r.Type, &r.HighValue, &r.LowValue, &r.FlagColor, &r.DotColor, &r.Icon); err != nil { return indicatorRange{}, false, err }; ranges = append(ranges, r) }
	if status == "Offline" || status == "Unknown" { for _, r := range ranges { if strings.EqualFold(r.Name, status) { return r, true, nil } } }
	for _, r := range ranges {
		if r.Type == "Numeric" { current, e1 := strconv.ParseFloat(value, 64); high, e2 := strconv.ParseFloat(r.HighValue, 64); low, e3 := strconv.ParseFloat(r.LowValue, 64); if e1 == nil && e2 == nil && e3 == nil && current >= low && current <= high { return r, true, nil } } else if value == r.LowValue || value == r.HighValue { return r, true, nil }
	}
	return indicatorRange{}, false, rows.Err()
}

func findRangeByName(ctx context.Context, db *sql.DB, indicatorID sql.NullInt64, name string) (indicatorRange, bool, error) {
	if !indicatorID.Valid || strings.TrimSpace(name) == "" {
		return indicatorRange{}, false, nil
	}
	var result indicatorRange
	err := db.QueryRowContext(ctx, `
		SELECT name, type, high_value, low_value, COALESCE(flag_color,''),
		       COALESCE(dot_color,''), COALESCE(icon,'')
		FROM indicator_ranges
		WHERE indicator_id = ? AND name = ?
		ORDER BY id ASC LIMIT 1`, indicatorID.Int64, name).Scan(
		&result.Name, &result.Type, &result.HighValue, &result.LowValue,
		&result.FlagColor, &result.DotColor, &result.Icon)
	if errors.Is(err, sql.ErrNoRows) {
		return indicatorRange{}, false, nil
	}
	if err != nil {
		return indicatorRange{}, false, err
	}
	return result, true, nil
}

func lookupNotificationCriteria(ctx context.Context, db *sql.DB, profileID int64) (notificationCriteria, error) {
	criteria := notificationCriteria{
		FlagColors: map[string]bool{},
		DotColors:  map[string]bool{},
		Icons:      map[string]bool{},
	}
	queries := []struct {
		table string
		target map[string]bool
	}{
		{"notification_profile_flag_colors", criteria.FlagColors},
		{"notification_profile_dot_colors", criteria.DotColors},
		{"notification_profile_icons", criteria.Icons},
	}
	for _, query := range queries {
		rows, err := db.QueryContext(ctx, "SELECT value FROM "+query.table+" WHERE notification_profile_id = ?", profileID)
		if err != nil {
			return criteria, fmt.Errorf("find notification criteria: %w", err)
		}
		for rows.Next() {
			var value string
			if err := rows.Scan(&value); err != nil {
				rows.Close()
				return criteria, err
			}
			query.target[strings.ToLower(value)] = true
		}
		if err := rows.Err(); err != nil {
			rows.Close()
			return criteria, err
		}
		rows.Close()
	}
	return criteria, nil
}

func isWithinNotificationPeriod(ctx context.Context, db *sql.DB, periodID sql.NullInt64, timezone string, now time.Time) (bool, error) {
	if !periodID.Valid {
		return false, nil
	}
	location, err := time.LoadLocation(timezone)
	if err != nil {
		return false, fmt.Errorf("load notification timezone %q: %w", timezone, err)
	}
	local := now.In(location)
	var matches int
	err = db.QueryRowContext(ctx, `
		SELECT COUNT(*)
		FROM period_day_times
		WHERE period_id = ?
		  AND day = ?
		  AND start_time <= ?
		  AND end_time >= ?`, periodID.Int64, local.Weekday().String(), local.Format("15:04:05"), local.Format("15:04:05")).Scan(&matches)
	if err != nil {
		return false, fmt.Errorf("check notification period: %w", err)
	}
	return matches > 0, nil
}

func lookupGroups(ctx context.Context, db *sql.DB, profileID int64) ([]group, error) {
	rows, err := db.QueryContext(ctx, `SELECT cg.id, cg.group_name, c.fullname, c.email_address FROM notification_profile_contact_groups pcg JOIN contact_groups cg ON cg.id = pcg.contact_group_id LEFT JOIN contact_group_contacts cgc ON cgc.contact_group_id = cg.id LEFT JOIN contacts c ON c.id = cgc.contact_id AND c.status = 'active' WHERE pcg.notification_profile_id = ? ORDER BY cg.group_name, cg.id, c.fullname, c.id`, profileID); if err != nil { return nil, err }; defer rows.Close()
	groups := []group{}; indexes := map[int64]int{}
	for rows.Next() { var id int64; var groupName string; var name, email sql.NullString; if err := rows.Scan(&id, &groupName, &name, &email); err != nil { return nil, err }; index, ok := indexes[id]; if !ok { groups = append(groups, group{ID: id, Name: groupName}); index = len(groups)-1; indexes[id] = index }; if email.Valid && strings.TrimSpace(email.String) != "" { groups[index].Contacts = append(groups[index].Contacts, contact{Name: name.String, Email: strings.TrimSpace(email.String)}) } }
	return groups, rows.Err()
}

func sendEmail(c smtpConfig, recipient, subject, body string) error {
	from := c.Username; if from == "" { from = "alertcat@localhost" }; client, err := smtp.Dial(net.JoinHostPort(c.Host, strconv.Itoa(c.Port))); if err != nil { return err }; defer client.Close()
	if c.TLS { if err := client.StartTLS(&tls.Config{ServerName: c.Host, MinVersion: tls.VersionTLS12}); err != nil { return err } }
	if c.Authentication { if err := client.Auth(smtp.PlainAuth("", c.Username, c.Password, c.Host)); err != nil { return err } }
	if err := client.Mail(from); err != nil { return err }; if err := client.Rcpt(recipient); err != nil { return err }; writer, err := client.Data(); if err != nil { return err }
	message := fmt.Sprintf("From: %s\r\nTo: %s\r\nSubject: %s\r\nMIME-Version: 1.0\r\nContent-Type: text/plain; charset=UTF-8\r\n\r\n%s\r\n", from, recipient, subject, body); if _, err = writer.Write([]byte(message)); err != nil { _ = writer.Close(); return err }; if err = writer.Close(); err != nil { return err }; return client.Quit()
}

func notificationAllowed(ctx context.Context, db *sql.DB, datapointID int64, maxNotifications, intervalMinutes int) (bool, string, error) {
	if maxNotifications <= 0 {
		return false, "Max Notifications is zero", nil
	}
	var count int
	var last sql.NullTime
	if err := db.QueryRowContext(ctx, `
		SELECT notification_count, last_notification_sent_at
		FROM datapoints
		WHERE id = ?
		LIMIT 1`, datapointID).Scan(&count, &last); err != nil {
		return false, "", fmt.Errorf("read notification state: %w", err)
	}
	if count >= maxNotifications {
		return false, fmt.Sprintf("notification count %d reached Max Notifications %d", count, maxNotifications), nil
	}
	if count > 0 && last.Valid {
		if intervalMinutes < 0 {
			intervalMinutes = 0
		}
		elapsed := time.Since(last.Time.UTC())
		if elapsed < time.Duration(intervalMinutes)*time.Minute {
			return false, fmt.Sprintf("Notification Interval has not elapsed (%d minutes)", intervalMinutes), nil
		}
	}
	return true, "", nil
}

func recordNotificationSent(ctx context.Context, db *sql.DB, datapointID int64) error {
	result, err := db.ExecContext(ctx, `
		UPDATE datapoints
		SET notification_count = notification_count + 1,
		    last_notification_sent_at = UTC_TIMESTAMP()
		WHERE id = ?`, datapointID)
	if err != nil {
		return fmt.Errorf("record notification: %w", err)
	}
	if affected, err := result.RowsAffected(); err != nil {
		return err
	} else if affected != 1 {
		return fmt.Errorf("record notification: datapoint %d was not updated", datapointID)
	}
	return nil
}

func recordOfflineIndicatorState(ctx context.Context, db *sql.DB, deviceID, datapointID int64, eventTime string) error {
	updatedAt := time.Now().UTC()
	if strings.TrimSpace(eventTime) != "" {
		if parsed, err := time.Parse(time.RFC3339Nano, eventTime); err == nil {
			updatedAt = parsed.UTC()
		}
	}
	result, err := db.ExecContext(ctx, `
		UPDATE datapoints
		SET last_indicator_range_name = 'Offline',
		    last_indicator_update_at = ?
		WHERE id = ? AND device_id = ? AND status = 'active'`, updatedAt, datapointID, deviceID)
	if err != nil {
		return fmt.Errorf("record offline indicator state: %w", err)
	}
	if affected, err := result.RowsAffected(); err != nil {
		return err
	} else if affected != 1 {
		return fmt.Errorf("record offline indicator state: datapoint %d was not updated", datapointID)
	}
	fmt.Printf("- Offline indicator state updated: range=Offline updated_at=%s\n", updatedAt.Format(time.RFC3339))
	return nil
}

func resetNotificationCount(ctx context.Context, db *sql.DB, datapointID int64, reason string) error {
	result, err := db.ExecContext(ctx, `UPDATE datapoints SET notification_count = 0 WHERE id = ?`, datapointID)
	if err != nil {
		return fmt.Errorf("reset notification count for %s event: %w", reason, err)
	}
	if affected, err := result.RowsAffected(); err != nil {
		return err
	} else if affected > 1 {
		return fmt.Errorf("reset notification count: unexpected rows affected for datapoint %d: %d", datapointID, affected)
	}
	fmt.Printf("- Notification count reset: reason=%s\n", reason)
	return nil
}

func recordAlert(ctx context.Context, db *sql.DB, target eventTarget, eventName, subject, rangeName, groupNames string) error {
	var profileID any
	if target.NotificationProfileID.Valid {
		profileID = target.NotificationProfileID.Int64
	}
	var value any = target.Value
	if strings.TrimSpace(target.Value) == "" {
		value = nil
	}
	_, err := db.ExecContext(ctx, `
		INSERT INTO alerts
		(owner_id, device_id, datapoint_id, notification_profile_id,
		 device_name, device_operational_status, datapoint_name, datapoint_value,
		 event_name, indicator_range_name, contact_group_names, severity, message, status, triggered_at)
		VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'info', ?, 'active', UTC_TIMESTAMP())`,
		target.OwnerID, target.DeviceID, target.DatapointID, profileID,
		target.DeviceName, target.DeviceStatus, target.DatapointName, value,
		eventName, rangeName, groupNames, subject)
	if err != nil {
		return fmt.Errorf("record alert: %w", err)
	}
	fmt.Printf("- Alert recorded: event=%s datapoint=%d\n", eventName, target.DatapointID)
	return nil
}

func handleMessage(cfg config, db *sql.DB, topic string, payload []byte) error {
	deviceID, datapointID, reason, err := splitTopic(topic); if err != nil { return err }
	var event incomingEvent; if len(payload) > 0 { if err := json.Unmarshal(payload, &event); err != nil { return fmt.Errorf("decode event payload: %w", err) } }
	if event.Reason != "" { reason = strings.ToLower(event.Reason) }
	if reason != "change" && reason != "up" && reason != "down" && reason != "online" && reason != "offline" { return fmt.Errorf("unsupported event reason %q", reason) }
	eventValue := rawText(event.Value); if eventValue == "" { eventValue = rawText(event.DatapointValue) }
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second); defer cancel()
	target, err := lookupTarget(ctx, db, deviceID, datapointID, eventValue); if err != nil { return err }
	if reason == "online" || reason == "offline" {
		if err := resetNotificationCount(ctx, db, datapointID, reason); err != nil { return err }
	}
	if reason == "offline" {
		if err := recordOfflineIndicatorState(ctx, db, deviceID, datapointID, event.Time); err != nil { return err }
	}
	fmt.Printf("- Datapoint ID: %d\n- Device ID: %d\n- Notification Profile ID: %s\n- Notification Profile Name: %s\n- Device Oper. Status: %s\n", target.DatapointID, target.DeviceID, nullableID(target.NotificationProfileID), display(target.NotificationProfileName), target.DeviceStatus)
	if target.EnableNotification == 0 { fmt.Println("- Enable Notification: disabled; sending skipped"); return nil }
	if !target.NotificationProfileID.Valid { fmt.Println("- No Notification Profile set; sending skipped"); return nil }
	fmt.Println("- Enable Notification: enabled")
	if reason == "online" && target.NotifyOnline != 1 { fmt.Println("- Notify When Online: disabled; sending skipped"); return nil }
	if reason == "offline" && target.NotifyOffline != 1 { fmt.Println("- Notify When Offline: disabled; sending skipped"); return nil }
	rangeValue, matched, err := findRangeByName(ctx, db, target.IndicatorID, event.IndicatorRangeName)
	if err != nil { return err }
	if !matched { rangeValue, matched, err = findRange(ctx, db, target.IndicatorID, target.DeviceStatus, target.Value); if err != nil { return err } }
	if !matched { fmt.Println("- No matching indicator range; sending skipped"); return nil }
	criteria, err := lookupNotificationCriteria(ctx, db, target.NotificationProfileID.Int64); if err != nil { return err }
	periodOpen, err := isWithinNotificationPeriod(ctx, db, target.PeriodID, env("NOTIFICATION_TIMEZONE", "Asia/Manila"), time.Now()); if err != nil { return err }
	if !periodOpen { fmt.Println("- Outside Notification Profile period; sending skipped"); return nil }
	oldRange := event.OldIndicatorRangeName
	indicatorChanged := oldRange != "" && oldRange != rangeValue.Name
	if event.OldIndicatorRangeName == "" && rangeValue.Name != "" { indicatorChanged = true }
	changeMatch := reason == "change" && target.NotifyChanges == 1 && indicatorChanged
	statusMatch := ((reason == "up" || reason == "online") && target.NotifyOnline == 1) || ((reason == "down" || reason == "offline") && target.NotifyOffline == 1)
	criteriaMatch := reason != "offline" && reason != "online" && (criteria.FlagColors[strings.ToLower(rangeValue.FlagColor)] || criteria.DotColors[strings.ToLower(rangeValue.DotColor)] || criteria.Icons[strings.ToLower(rangeValue.Icon)])
	if !changeMatch && !statusMatch && !criteriaMatch { fmt.Printf("- Notification criteria did not match range %q; sending skipped\n", rangeValue.Name); return nil }
	groups, err := lookupGroups(ctx, db, target.NotificationProfileID.Int64); if err != nil { return err }
	contacts := []contact{}; seen := map[string]bool{}
	groupNames := []string{}
	for _, g := range groups { fmt.Printf("- Contact Group ID: %d\n- Contact Group Name: %s\n", g.ID, g.Name); groupNames = append(groupNames, g.Name); for _, c := range g.Contacts { key := strings.ToLower(c.Email); if !seen[key] { seen[key] = true; contacts = append(contacts, c) } } }
	if len(contacts) == 0 { fmt.Println("- No contact email addresses found; sending skipped"); return nil }
	notificationMu.Lock()
	defer notificationMu.Unlock()
	allowed, skipReason, err := notificationAllowed(ctx, db, target.DatapointID, target.MaxNotifications, target.NotificationInterval)
	if err != nil { return err }
	if !allowed { fmt.Printf("- %s; sending skipped\n", skipReason); return nil }
	rangeName, rangeValues := rangeValue.Name, fmt.Sprintf("%s - %s", rangeValue.LowValue, rangeValue.HighValue)
	var subject string; if reason == "change" { if !matched { return errors.New("no indicator range matched the current datapoint value") }; if strings.EqualFold(strings.TrimSpace(rangeName), strings.TrimSpace(oldRange)) { subject = fmt.Sprintf("Alert: %s - %s is %s", target.DeviceName, target.DatapointName, strings.ToUpper(rangeName)) } else { subject = fmt.Sprintf("Alert: %s - %s has changed to %s", target.DeviceName, target.DatapointName, strings.ToUpper(rangeName)) } } else { subject = fmt.Sprintf("Alert: %s - %s is %s", target.DeviceName, target.DatapointName, strings.ToUpper(reason)) }
	eventTime := time.Now().Format(time.RFC3339); if event.Time != "" { eventTime = event.Time }
	body := fmt.Sprintf("Datapoint Name: %s\nDatapoint Value: %s\nIndicator Range Name: %s\nIndicator Range Values: %s\n", target.DatapointName, display(target.Value), rangeName, rangeValues)
	if !strings.EqualFold(strings.TrimSpace(rangeName), strings.TrimSpace(oldRange)) { body += fmt.Sprintf("Previous Indicator Range Name: %s\n", display(oldRange)) }
	body += fmt.Sprintf("Device Name: %s\nTime: %s", target.DeviceName, eventTime)
	for _, c := range contacts { name := c.Name; if name == "" { name = c.Email }; fmt.Printf("-- Sending email notification to %s for %s\n", c.Email, name); if err := sendEmail(cfg.SMTP, c.Email, subject, body); err != nil { return fmt.Errorf("send email to %s: %w", c.Email, err) } }
	if reason == "offline" { target.DeviceStatus = "Offline" }
	if reason == "online" { target.DeviceStatus = "Online" }
	if err := recordAlert(ctx, db, target, reason, subject, rangeName, strings.Join(groupNames, ", ")); err != nil { return err }
	if err := recordNotificationSent(ctx, db, target.DatapointID); err != nil { return err }
	fmt.Printf("- Notification recorded: count incremented and last sent timestamp updated\n")
	return nil
}

func nullableID(value sql.NullInt64) string { if !value.Valid { return "-" }; return strconv.FormatInt(value.Int64, 10) }
func display(value string) string { if value == "" { return "-" }; return value }

func main() {
	cfg, err := loadConfig(); if err != nil { logger.Fatal(err) }
	db, err := sql.Open("mysql", mysqlDSN(cfg)); if err != nil { logger.Fatal(err) }; defer db.Close()
	options := mqtt.NewClientOptions().AddBroker(fmt.Sprintf("tcp://%s:%s", cfg.MQTTHost, cfg.MQTTPort)).SetClientID(cfg.MQTTClientID).SetAutoReconnect(true).SetConnectRetry(true)
	if cfg.MQTTUsername != "" { options.SetUsername(cfg.MQTTUsername); options.SetPassword(cfg.MQTTPassword) }
	options.OnConnect = func(client mqtt.Client) {
		if token := client.Subscribe(cfg.MQTTTopic, 0, func(_ mqtt.Client, message mqtt.Message) {
			logger.Printf("received MQTT message topic=%s payload=%s", message.Topic(), string(message.Payload()))
			if err := handleMessage(cfg, db, message.Topic(), message.Payload()); err != nil {
				logger.Printf("event failed topic=%s: %v", message.Topic(), err)
			}
		}); token.Wait() && token.Error() != nil {
			logger.Printf("subscribe failed: %v", token.Error())
			return
		}
		logger.Printf("connected to MQTT and subscribed to %s", cfg.MQTTTopic)
	}
	options.OnConnectionLost = func(_ mqtt.Client, err error) { logger.Printf("MQTT connection lost: %v", err) }
	client := mqtt.NewClient(options); if token := client.Connect(); token.Wait() && token.Error() != nil { logger.Fatal(token.Error()) }; defer client.Disconnect(250)
	select {}
}
