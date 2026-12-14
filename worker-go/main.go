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
	"os/signal"
	"path/filepath"
	"strconv"
	"strings"
	"syscall"
	"time"

	"github.com/eclipse/paho.mqtt.golang"
	_ "github.com/go-sql-driver/mysql"
)

var logger = log.New(os.Stdout, "alertcat-worker ", log.LstdFlags|log.LUTC)

type config struct {
	MQTTHost     string
	MQTTPort     string
	MQTTUsername string
	MQTTPassword string
	MQTTTopic    string
	MQTTClientID string
	DBHost       string
	DBPort       string
	DBName       string
	DBUser       string
	DBPassword   string
	SMTP         smtpConfig
}

type smtpConfig struct {
	Host           string
	Port           int
	TLS            bool
	Authentication bool
	Username       string
	Password       string
}

type notificationTarget struct {
	DatapointID   int64
	DeviceID      int64
	DatapointName string
	DeviceName    string
	TelemetryKey  string
	IndicatorID   sql.NullInt64
	NotificationProfileID   sql.NullInt64
	NotificationProfileName string
	EnableNotification      int
	Value         string
}

type notificationContact struct {
	Name  string
	Email string
}

type notificationContactGroup struct {
	ID       int64
	Name     string
	Contacts []notificationContact
}

type indicatorRange struct {
	Name      string
	Type      string
	HighValue string
	LowValue  string
}

type uplink struct {
	DeduplicationID string          `json:"deduplicationId"`
	Time            string          `json:"time"`
	DeviceInfo      deviceInfo      `json:"deviceInfo"`
	FPort           *int            `json:"fPort"`
	Data            string          `json:"data"`
	Object          json.RawMessage `json:"object"`
	RXInfo          []rxInfo        `json:"rxInfo"`
}

type deviceInfo struct {
	DevEUI string `json:"devEui"`
}

type rxInfo struct {
	GatewayID string   `json:"gatewayId"`
	RSSI      *int     `json:"rssi"`
	SNR       *float64 `json:"snr"`
	Location  location `json:"location"`
}

type location struct {
	Latitude  *float64 `json:"latitude"`
	Longitude *float64 `json:"longitude"`
}

func getenv(name, fallback string) string {
	if value := strings.TrimSpace(os.Getenv(name)); value != "" {
		return value
	}
	return fallback
}

func requiredEnv(name string) (string, error) {
	value := strings.TrimSpace(os.Getenv(name))
	if value == "" {
		return "", fmt.Errorf("missing required environment variable %s", name)
	}
	return value, nil
}

func parseBoolSetting(value string, fallback bool) (bool, error) {
	if strings.TrimSpace(value) == "" {
		return fallback, nil
	}
	parsed, err := strconv.ParseBool(strings.TrimSpace(value))
	if err != nil {
		return false, fmt.Errorf("invalid boolean value %q", value)
	}
	return parsed, nil
}

func readNotificationConfig(path string) (map[string]string, error) {
	contents, err := os.ReadFile(path)
	if errors.Is(err, os.ErrNotExist) {
		return map[string]string{}, nil
	}
	if err != nil {
		return nil, fmt.Errorf("read notification config: %w", err)
	}
	values := make(map[string]string)
	for lineNumber, line := range strings.Split(string(contents), "\n") {
		line = strings.TrimSpace(line)
		if line == "" || strings.HasPrefix(line, "#") || strings.HasPrefix(line, ";") {
			continue
		}
		parts := strings.SplitN(line, "=", 2)
		if len(parts) != 2 {
			return nil, fmt.Errorf("invalid notification config line %d", lineNumber+1)
		}
		key := strings.TrimSpace(parts[0])
		value := strings.TrimSpace(parts[1])
		if len(value) >= 2 && ((value[0] == '"' && value[len(value)-1] == '"') || (value[0] == '\'' && value[len(value)-1] == '\'')) {
			value = value[1 : len(value)-1]
		}
		values[key] = value
	}
	return values, nil
}

func loadSMTPConfig() (smtpConfig, error) {
	path := getenv("ALERTCAT_NOTIFICATION_CONFIG", "/etc/alertcat/notification.conf")
	values, err := readNotificationConfig(path)
	if err != nil {
		return smtpConfig{}, err
	}
	get := func(key, envName, fallback string) string {
		if value := strings.TrimSpace(os.Getenv(envName)); value != "" {
			return value
		}
		if value := strings.TrimSpace(values[key]); value != "" {
			return value
		}
		return fallback
	}
	host := get("smtp_host", "SMTP_HOST", "")
	if host == "" && len(values) == 0 && strings.TrimSpace(os.Getenv("SMTP_HOST")) == "" && strings.TrimSpace(os.Getenv("SMTP_USERNAME")) == "" && strings.TrimSpace(os.Getenv("SMTP_PASSWORD")) == "" {
		return smtpConfig{}, nil
	}
	port, err := strconv.Atoi(get("smtp_port", "SMTP_PORT", "587"))
	if err != nil || port < 1 || port > 65535 {
		return smtpConfig{}, errors.New("SMTP port must be between 1 and 65535")
	}
	tls, err := parseBoolSetting(get("smtp_tls", "SMTP_TLS", "true"), true)
	if err != nil {
		return smtpConfig{}, fmt.Errorf("SMTP TLS: %w", err)
	}
	authentication, err := parseBoolSetting(get("smtp_authentication", "SMTP_AUTHENTICATION", "true"), true)
	if err != nil {
		return smtpConfig{}, fmt.Errorf("SMTP authentication: %w", err)
	}
	cfg := smtpConfig{
		Host:           host,
		Port:           port,
		TLS:            tls,
		Authentication: authentication,
		Username:       get("smtp_username", "SMTP_USERNAME", ""),
		Password:       get("smtp_password", "SMTP_PASSWORD", ""),
	}
	if cfg.Authentication && (cfg.Username == "" || cfg.Password == "") {
		return smtpConfig{}, errors.New("SMTP username and password are required when authentication is enabled")
	}
	return cfg, nil
}

func loadConfig() (config, error) {
	var cfg config
	var err error
	if cfg.SMTP, err = loadSMTPConfig(); err != nil {
		return cfg, err
	}
	if cfg.MQTTHost = getenv("MQTT_HOST", "mosquitto"); cfg.MQTTHost == "" {
		return cfg, errors.New("MQTT_HOST cannot be empty")
	}
	cfg.MQTTPort = getenv("MQTT_PORT", "1883")
	cfg.MQTTTopic = getenv("MQTT_TOPIC", "application/+/device/+/event/up")
	cfg.MQTTClientID = getenv("MQTT_CLIENT_ID", "alertcat-worker")
	cfg.MQTTUsername = strings.TrimSpace(os.Getenv("MQTT_USERNAME"))
	cfg.MQTTPassword = os.Getenv("MQTT_PASSWORD")
	if cfg.MQTTUsername != "" && cfg.MQTTPassword == "" {
		return cfg, errors.New("MQTT_PASSWORD is required when MQTT_USERNAME is set")
	}
	if cfg.DBHost = getenv("DB_HOST", "mysqldb_al3rtcat"); cfg.DBHost == "" {
		return cfg, errors.New("DB_HOST cannot be empty")
	}
	cfg.DBPort = getenv("DB_PORT", "3306")
	if cfg.DBName, err = requiredEnv("DB_NAME"); err != nil {
		return cfg, err
	}
	if cfg.DBUser, err = requiredEnv("DB_USER"); err != nil {
		return cfg, err
	}
	if cfg.DBPassword, err = requiredEnv("DB_PASSWORD"); err != nil {
		return cfg, err
	}
	return cfg, nil
}

func (c config) mysqlDSN() string {
	return fmt.Sprintf("%s:%s@tcp(%s:%s)/%s?parseTime=true&charset=utf8mb4&collation=utf8mb4_unicode_ci",
		c.DBUser, c.DBPassword, c.DBHost, c.DBPort, c.DBName)
}

func parseUplink(raw []byte) (uplink, error) {
	var message uplink
	if err := json.Unmarshal(raw, &message); err != nil {
		return message, fmt.Errorf("decode JSON: %w", err)
	}
	message.DeviceInfo.DevEUI = strings.ToLower(strings.TrimSpace(message.DeviceInfo.DevEUI))
	if message.DeviceInfo.DevEUI == "" {
		return message, errors.New("missing deviceInfo.devEui")
	}
	return message, nil
}

func parseTime(value string) *time.Time {
	if value == "" {
		return nil
	}
	parsed, err := time.Parse(time.RFC3339Nano, value)
	if err != nil {
		logger.Printf("ignoring invalid ChirpStack timestamp %q: %v", value, err)
		return nil
	}
	utc := parsed.UTC()
	return &utc
}

func firstRX(message uplink) rxInfo {
	if len(message.RXInfo) == 0 {
		return rxInfo{}
	}
	return message.RXInfo[0]
}

func persistUplink(ctx context.Context, db *sql.DB, message uplink, raw string) (int64, bool, error) {
	rx := firstRX(message)
	var deviceID int64
	err := db.QueryRowContext(ctx, `
		SELECT id
		FROM devices
		WHERE LOWER(dev_eui) = LOWER(?)
		  AND status <> 'Inactive'
		LIMIT 1`, message.DeviceInfo.DevEUI).Scan(&deviceID)
	if errors.Is(err, sql.ErrNoRows) {
		logger.Printf("ignoring uplink for unregistered DevEUI=%s", message.DeviceInfo.DevEUI)
		return 0, false, nil
	}
	if err != nil {
		return 0, false, fmt.Errorf("find device: %w", err)
	}

	var decoded any
	if len(message.Object) > 0 && string(message.Object) != "null" {
		decoded = string(message.Object)
	}
	chirpstackTime := parseTime(message.Time)
	connection, err := db.BeginTx(ctx, nil)
	if err != nil {
		return 0, false, fmt.Errorf("begin transaction: %w", err)
	}
	defer connection.Rollback()
	var previousStatus string
	if err := connection.QueryRowContext(ctx, `SELECT operational_status FROM devices WHERE id = ? FOR UPDATE`, deviceID).Scan(&previousStatus); err != nil {
		return 0, false, fmt.Errorf("read device status: %w", err)
	}
	justOnline := !strings.EqualFold(strings.TrimSpace(previousStatus), "Online") && !strings.EqualFold(strings.TrimSpace(previousStatus), "Manual")

	_, err = connection.ExecContext(ctx, `
		INSERT INTO device_telemetry
		  (device_id, chirpstack_time, deduplication_id, f_port,
		   raw_payload, decoded_payload_json, gateway_id, rssi, snr,
		   latitude, longitude)
		VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
		ON DUPLICATE KEY UPDATE id = id`,
		deviceID, chirpstackTime, nullableString(message.DeduplicationID), message.FPort,
		chooseRawPayload(message.Data, raw), decoded, rx.GatewayID, rx.RSSI, rx.SNR,
		rx.Location.Latitude, rx.Location.Longitude)
	if err != nil {
		return 0, false, fmt.Errorf("insert telemetry: %w", err)
	}

	_, err = connection.ExecContext(ctx, `
		UPDATE devices
		SET operational_status = CASE WHEN operational_status = 'Manual' THEN 'Manual' ELSE 'Online' END,
		    last_seen_at = COALESCE(?, UTC_TIMESTAMP()),
		    last_uplink_at = COALESCE(?, UTC_TIMESTAMP()),
		    last_rssi = ?,
		    last_snr = ?
		WHERE id = ?`, chirpstackTime, chirpstackTime, rx.RSSI, rx.SNR, deviceID)
	if err != nil {
		return 0, false, fmt.Errorf("update device: %w", err)
	}
	if err := connection.Commit(); err != nil {
		return 0, false, fmt.Errorf("commit telemetry: %w", err)
	}
	logger.Printf("stored uplink dev_eui=%s gateway=%s decoded=%s just_online=%t", message.DeviceInfo.DevEUI, displayOrDash(rx.GatewayID), displayOrEmpty(decoded), justOnline)
	return deviceID, justOnline, nil
}

func nullableString(value string) any {
	if value == "" {
		return nil
	}
	return value
}

func chooseRawPayload(data, raw string) string {
	if data != "" {
		return data
	}
	return raw
}

func displayOrDash(value string) string {
	if value == "" {
		return "-"
	}
	return value
}

func displayOrEmpty(value any) string {
	if value == nil {
		return "{}"
	}
	return fmt.Sprint(value)
}

type eventDatapoint struct {
	ID                    int64
	Name                  string
	TelemetryKey          string
	IndicatorID           sql.NullInt64
	NotificationProfileID sql.NullInt64
	LastIndicatorRange    sql.NullString
	EnableIndicator       int
	EnableNotification    int
}

func decodedValueAt(payload map[string]any, key string) (any, bool) {
	var current any = payload
	for _, segment := range strings.Split(key, ".") {
		object, ok := current.(map[string]any)
		if !ok {
			return nil, false
		}
		current, ok = object[segment]
		if !ok {
			return nil, false
		}
	}
	return current, true
}

func updateIndicatorState(ctx context.Context, db *sql.DB, datapointID int64, rangeName string) error {
	if _, err := db.ExecContext(ctx, `
		UPDATE datapoints
		SET last_indicator_range_name = ?,
		    last_indicator_update_at = UTC_TIMESTAMP()
		WHERE id = ?`, rangeName, datapointID); err != nil {
		return fmt.Errorf("update indicator state for datapoint %d: %w", datapointID, err)
	}
	return nil
}

func publishDatapointEvents(ctx context.Context, db *sql.DB, client mqtt.Client, deviceID int64, message uplink, justOnline bool) error {
	if len(message.Object) == 0 || string(message.Object) == "null" {
		return nil
	}
	var decoded map[string]any
	if err := json.Unmarshal(message.Object, &decoded); err != nil {
		return fmt.Errorf("decode datapoint payload: %w", err)
	}
	rows, err := db.QueryContext(ctx, `
		SELECT id, name, telemetry_key, indicator_id, notification_profile_id,
		       last_indicator_range_name, enable_indicator, enable_alert
		FROM datapoints
		WHERE device_id = ?
		  AND status = 'active'
		  AND indicator_id IS NOT NULL
		  AND enable_indicator = 1
		ORDER BY id`, deviceID)
	if err != nil {
		return fmt.Errorf("find event datapoints: %w", err)
	}
	defer rows.Close()

	eventTime := message.Time
	if eventTime == "" {
		eventTime = time.Now().UTC().Format(time.RFC3339Nano)
	}
	for rows.Next() {
		var datapoint eventDatapoint
		if err := rows.Scan(&datapoint.ID, &datapoint.Name, &datapoint.TelemetryKey,
			&datapoint.IndicatorID, &datapoint.NotificationProfileID,
			&datapoint.LastIndicatorRange,
			&datapoint.EnableIndicator, &datapoint.EnableNotification); err != nil {
			return fmt.Errorf("read event datapoint: %w", err)
		}
		value, found := decodedValueAt(decoded, datapoint.TelemetryKey)
		if !found {
			continue
		}
		valueText := fmt.Sprint(value)
		matchedRange, matched, err := findIndicatorRange(ctx, db, datapoint.IndicatorID, valueText)
		if err != nil {
			return fmt.Errorf("evaluate datapoint %d: %w", datapoint.ID, err)
		}
		if !matched {
			logger.Printf("no indicator range matched datapoint_id=%d value=%s", datapoint.ID, valueText)
			continue
		}
		oldRangeName := ""
		if datapoint.LastIndicatorRange.Valid {
			oldRangeName = datapoint.LastIndicatorRange.String
		}
		rangeChanged := oldRangeName != matchedRange.Name
		if err := updateIndicatorState(ctx, db, datapoint.ID, matchedRange.Name); err != nil {
			return err
		}
		var oldRange any
		if oldRangeName != "" {
			oldRange = oldRangeName
		}
		payload, err := json.Marshal(map[string]any{
			"value":                   value,
			"time":                    eventTime,
			"indicator_range_name":    matchedRange.Name,
			"old_indicator_range_name": oldRange,
		})
		if err != nil {
			return fmt.Errorf("encode datapoint event: %w", err)
		}
		if justOnline {
			topic := fmt.Sprintf("event/backend/device/%d/datapoint/%d/online", deviceID, datapoint.ID)
			token := client.Publish(topic, 1, false, payload)
			if token.Wait() && token.Error() != nil {
				return fmt.Errorf("publish online datapoint event %s: %w", topic, token.Error())
			}
			logger.Printf("published datapoint event topic=%s datapoint=%s", topic, datapoint.Name)
		}
		if datapoint.EnableNotification == 0 {
			logger.Printf("updated indicator state datapoint_id=%d range=%s event_published=false notifications_disabled=true", datapoint.ID, matchedRange.Name)
			continue
		}
		payload, err = json.Marshal(map[string]any{
			"value":                   value,
			"time":                    eventTime,
			"indicator_range_name":    matchedRange.Name,
			"old_indicator_range_name": oldRange,
		})
		if err != nil {
			return fmt.Errorf("encode datapoint event: %w", err)
		}
		topic := fmt.Sprintf("event/backend/device/%d/datapoint/%d/change", deviceID, datapoint.ID)
		token := client.Publish(topic, 1, false, payload)
		if token.Wait() && token.Error() != nil {
			return fmt.Errorf("publish datapoint event %s: %w", topic, token.Error())
		}
		logger.Printf("published datapoint event topic=%s datapoint=%s value=%s indicator_range=%s range_changed=%t", topic, datapoint.Name, valueText, matchedRange.Name, rangeChanged)
	}
	if err := rows.Err(); err != nil {
		return fmt.Errorf("read event datapoints: %w", err)
	}
	return nil
}

func usageNotification() error {
	return errors.New("usage: send_notification --reason <change|up|down> <datapoint name> <device name>")
}

func notificationArguments(args []string) (string, string, string, error) {
	if len(args) > 0 && args[0] == "send_notification" {
		args = args[1:]
	}
	if len(args) < 4 || args[0] != "--reason" {
		return "", "", "", usageNotification()
	}
	reason := strings.ToLower(strings.TrimSpace(args[1]))
	if reason != "change" && reason != "up" && reason != "down" {
		return "", "", "", fmt.Errorf("invalid reason %q: must be change, up, or down", reason)
	}
	datapoint := strings.TrimSpace(args[2])
	device := strings.TrimSpace(strings.Join(args[3:], " "))
	if datapoint == "" || device == "" {
		return "", "", "", usageNotification()
	}
	return reason, datapoint, device, nil
}

func lookupNotificationTarget(ctx context.Context, db *sql.DB, datapointName, deviceName string) (notificationTarget, error) {
	var target notificationTarget
	var decoded string
	err := db.QueryRowContext(ctx, `
		SELECT p.id, p.device_id, p.name, d.name, p.telemetry_key, p.indicator_id,
		       p.notification_profile_id, COALESCE(np.name, ''), p.enable_alert
		FROM datapoints p
		JOIN devices d ON d.id = p.device_id
		LEFT JOIN notification_profiles np ON np.id = p.notification_profile_id
		WHERE p.name = ? AND d.name = ?
		LIMIT 1`, datapointName, deviceName).Scan(&target.DatapointID, &target.DeviceID, &target.DatapointName, &target.DeviceName, &target.TelemetryKey, &target.IndicatorID, &target.NotificationProfileID, &target.NotificationProfileName, &target.EnableNotification)
	if errors.Is(err, sql.ErrNoRows) {
		return target, fmt.Errorf("datapoint %q on device %q was not found", datapointName, deviceName)
	}
	if err != nil {
		return target, fmt.Errorf("find datapoint: %w", err)
	}
	telemetry := db.QueryRowContext(ctx, `SELECT decoded_payload_json FROM device_telemetry WHERE device_id = ? AND decoded_payload_json IS NOT NULL ORDER BY received_at DESC, id DESC LIMIT 1`, target.DeviceID)
	if err := telemetry.Scan(&decoded); err != nil && !errors.Is(err, sql.ErrNoRows) {
		return target, fmt.Errorf("find latest telemetry: %w", err)
	}
	if strings.TrimSpace(decoded) == "" {
		return target, nil
	}
	var payload any
	if err := json.Unmarshal([]byte(decoded), &payload); err != nil {
		return target, fmt.Errorf("decode latest telemetry: %w", err)
	}
	value := payload
	for _, key := range strings.Split(target.TelemetryKey, ".") {
		object, ok := value.(map[string]any)
		if !ok {
			value = nil
			break
		}
		value, ok = object[key]
		if !ok {
			value = nil
			break
		}
	}
	if value == nil {
		target.Value = ""
	} else if text, ok := value.(string); ok {
		target.Value = text
	} else {
		target.Value = fmt.Sprint(value)
	}
	return target, nil
}

func lookupNotificationGroups(ctx context.Context, db *sql.DB, profileID int64) ([]notificationContactGroup, error) {
	rows, err := db.QueryContext(ctx, `
		SELECT cg.id, cg.group_name, c.fullname, c.email_address
		FROM notification_profile_contact_groups pcg
		JOIN contact_groups cg ON cg.id = pcg.contact_group_id
		LEFT JOIN contact_group_contacts cgc ON cgc.contact_group_id = cg.id
		LEFT JOIN contacts c ON c.id = cgc.contact_id AND c.status = 'active'
		WHERE pcg.notification_profile_id = ?
		ORDER BY cg.group_name, cg.id, c.fullname, c.id`, profileID)
	if err != nil {
		return nil, fmt.Errorf("find notification contacts: %w", err)
	}
	defer rows.Close()
	groups := make([]notificationContactGroup, 0)
	groupIndex := make(map[int64]int)
	for rows.Next() {
		var groupID int64
		var groupName string
		var contactName, contactEmail sql.NullString
		if err := rows.Scan(&groupID, &groupName, &contactName, &contactEmail); err != nil {
			return nil, fmt.Errorf("read notification contacts: %w", err)
		}
		index, exists := groupIndex[groupID]
		if !exists {
			groups = append(groups, notificationContactGroup{ID: groupID, Name: groupName})
			index = len(groups) - 1
			groupIndex[groupID] = index
		}
		if contactEmail.Valid && strings.TrimSpace(contactEmail.String) != "" {
			groups[index].Contacts = append(groups[index].Contacts, notificationContact{Name: contactName.String, Email: strings.TrimSpace(contactEmail.String)})
		}
	}
	if err := rows.Err(); err != nil {
		return nil, fmt.Errorf("read notification contacts: %w", err)
	}
	return groups, nil
}

func findIndicatorRange(ctx context.Context, db *sql.DB, indicatorID sql.NullInt64, value string) (indicatorRange, bool, error) {
	if !indicatorID.Valid {
		return indicatorRange{}, false, nil
	}
	rows, err := db.QueryContext(ctx, `SELECT name, type, high_value, low_value FROM indicator_ranges WHERE indicator_id = ? ORDER BY id ASC`, indicatorID.Int64)
	if err != nil {
		return indicatorRange{}, false, fmt.Errorf("find indicator ranges: %w", err)
	}
	defer rows.Close()
	for rows.Next() {
		var item indicatorRange
		if err := rows.Scan(&item.Name, &item.Type, &item.HighValue, &item.LowValue); err != nil {
			return indicatorRange{}, false, fmt.Errorf("read indicator range: %w", err)
		}
		if item.Type == "Numeric" {
			current, currentErr := strconv.ParseFloat(value, 64)
			high, highErr := strconv.ParseFloat(item.HighValue, 64)
			low, lowErr := strconv.ParseFloat(item.LowValue, 64)
			if currentErr == nil && highErr == nil && lowErr == nil && current >= low && current <= high {
				return item, true, nil
			}
		} else if value == item.LowValue || value == item.HighValue {
			return item, true, nil
		}
	}
	if err := rows.Err(); err != nil {
		return indicatorRange{}, false, fmt.Errorf("read indicator ranges: %w", err)
	}
	return indicatorRange{}, false, nil
}

func sendNotificationEmail(cfg smtpConfig, recipient, subject, body string) error {
	if cfg.Host == "" {
		return errors.New("SMTP host is not configured")
	}
	from := cfg.Username
	if from == "" {
		from = "alertcat@localhost"
	}
	address := net.JoinHostPort(cfg.Host, strconv.Itoa(cfg.Port))
	client, err := smtp.Dial(address)
	if err != nil {
		return fmt.Errorf("connect SMTP: %w", err)
	}
	defer client.Close()
	if cfg.TLS {
		if err := client.StartTLS(&tls.Config{ServerName: cfg.Host, MinVersion: tls.VersionTLS12}); err != nil {
			return fmt.Errorf("start SMTP TLS: %w", err)
		}
	}
	if cfg.Authentication {
		if err := client.Auth(smtp.PlainAuth("", cfg.Username, cfg.Password, cfg.Host)); err != nil {
			return fmt.Errorf("authenticate SMTP: %w", err)
		}
	}
	if err := client.Mail(from); err != nil {
		return fmt.Errorf("set SMTP sender: %w", err)
	}
	if err := client.Rcpt(recipient); err != nil {
		return fmt.Errorf("set SMTP recipient: %w", err)
	}
	writer, err := client.Data()
	if err != nil {
		return fmt.Errorf("open SMTP message: %w", err)
	}
	message := fmt.Sprintf("From: %s\r\nTo: %s\r\nSubject: %s\r\nMIME-Version: 1.0\r\nContent-Type: text/plain; charset=UTF-8\r\n\r\n%s\r\n", from, recipient, subject, body)
	if _, err := writer.Write([]byte(message)); err != nil {
		_ = writer.Close()
		return fmt.Errorf("write SMTP message: %w", err)
	}
	if err := writer.Close(); err != nil {
		return fmt.Errorf("finish SMTP message: %w", err)
	}
	return client.Quit()
}

func runNotificationCommand(args []string) error {
	reason, datapointName, deviceName, err := notificationArguments(args)
	if err != nil {
		return err
	}
	cfg, err := loadConfig()
	if err != nil {
		return err
	}
	db, err := sql.Open("mysql", cfg.mysqlDSN())
	if err != nil {
		return fmt.Errorf("open MySQL: %w", err)
	}
	defer db.Close()
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	target, err := lookupNotificationTarget(ctx, db, datapointName, deviceName)
	if err != nil {
		return err
	}
	fmt.Printf("- Datapoint ID: %d\n", target.DatapointID)
	fmt.Printf("- Device ID: %d\n", target.DeviceID)
	if target.NotificationProfileID.Valid {
		fmt.Printf("- Notification Profile ID: %d\n", target.NotificationProfileID.Int64)
		fmt.Printf("- Notification Profile Name: %s\n", target.NotificationProfileName)
	} else {
		fmt.Println("- Notification Profile ID: -")
		fmt.Println("- Notification Profile Name: -")
	}
	if target.EnableNotification == 0 {
		fmt.Println("- Enable Notification: disabled; sending skipped")
		return nil
	}
	fmt.Println("- Enable Notification: enabled")
	if !target.NotificationProfileID.Valid {
		fmt.Println("- No Notification Profile set; sending skipped")
		return nil
	}
	groups, err := lookupNotificationGroups(ctx, db, target.NotificationProfileID.Int64)
	if err != nil {
		return err
	}
	contacts := make([]notificationContact, 0)
	seenEmails := make(map[string]bool)
	for _, group := range groups {
		fmt.Printf("- Contact Group ID: %d\n", group.ID)
		fmt.Printf("- Contact Group Name: %s\n", group.Name)
		for _, contact := range group.Contacts {
			emailKey := strings.ToLower(contact.Email)
			if !seenEmails[emailKey] {
				seenEmails[emailKey] = true
				contacts = append(contacts, contact)
			}
		}
	}
	if len(contacts) == 0 {
		fmt.Println("- No contact email addresses found; sending skipped")
		return nil
	}
	rangeValue, matched, err := findIndicatorRange(ctx, db, target.IndicatorID, target.Value)
	if err != nil {
		return err
	}
	rangeName := "-"
	rangeValues := "-"
	if matched {
		rangeName = rangeValue.Name
		rangeValues = fmt.Sprintf("%s - %s", rangeValue.LowValue, rangeValue.HighValue)
	}
	var subject string
	switch reason {
	case "change":
		if !matched {
			return errors.New("no indicator range matched the current datapoint value")
		}
		subject = fmt.Sprintf("Alert: %s - %s has changed to %s", target.DeviceName, target.DatapointName, strings.ToUpper(rangeName))
	case "up", "down":
		subject = fmt.Sprintf("Alert: %s - %s is %s", target.DeviceName, target.DatapointName, strings.ToUpper(reason))
	}
	body := fmt.Sprintf("Datapoint Name: %s\nDatapoint Value: %s\nIndicator Range Name: %s\nIndicator Range Values: %s\nDevice Name: %s\nTime: %s", target.DatapointName, displayOrDash(target.Value), rangeName, rangeValues, target.DeviceName, time.Now().Format(time.RFC3339))
	for _, contact := range contacts {
		name := contact.Name
		if name == "" {
			name = contact.Email
		}
		fmt.Printf("-- Sending email notification to %s for %s\n", contact.Email, name)
		if err := sendNotificationEmail(cfg.SMTP, contact.Email, subject, body); err != nil {
			return err
		}
	}
	fmt.Println("notification email sent")
	return nil
}

func main() {
	if len(os.Args) > 1 && (os.Args[1] == "send_notification" || filepath.Base(os.Args[0]) == "send_notification") {
		if err := runNotificationCommand(os.Args[1:]); err != nil {
			fmt.Fprintln(os.Stderr, err)
			os.Exit(1)
		}
		return
	}
	cfg, err := loadConfig()
	if err != nil {
		logger.Fatal(err)
	}

	db, err := sql.Open("mysql", cfg.mysqlDSN())
	if err != nil {
		logger.Fatalf("open MySQL: %v", err)
	}
	defer db.Close()
	db.SetMaxOpenConns(5)
	db.SetMaxIdleConns(2)
	db.SetConnMaxLifetime(30 * time.Minute)

	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()

	clientOptions := mqtt.NewClientOptions()
	clientOptions.AddBroker(fmt.Sprintf("tcp://%s:%s", cfg.MQTTHost, cfg.MQTTPort))
	clientOptions.SetClientID(cfg.MQTTClientID)
	clientOptions.SetAutoReconnect(true)
	clientOptions.SetConnectRetry(true)
	clientOptions.SetConnectRetryInterval(5 * time.Second)
	clientOptions.SetKeepAlive(60)
	if cfg.MQTTUsername != "" {
		clientOptions.SetUsername(cfg.MQTTUsername)
		clientOptions.SetPassword(cfg.MQTTPassword)
	}
	clientOptions.OnConnect = func(client mqtt.Client) {
		token := client.Subscribe(cfg.MQTTTopic, 1, func(mqttClient mqtt.Client, message mqtt.Message) {
			parsed, parseErr := parseUplink(message.Payload())
			if parseErr != nil {
				logger.Printf("ignoring message on %s: %v", message.Topic(), parseErr)
				return
			}
			deviceID, justOnline, persistErr := persistUplink(ctx, db, parsed, string(message.Payload()))
			if persistErr != nil {
				logger.Printf("failed to persist uplink on %s: %v", message.Topic(), persistErr)
				return
			}
			if deviceID == 0 {
				return
			}
			if eventErr := publishDatapointEvents(ctx, db, mqttClient, deviceID, parsed, justOnline); eventErr != nil {
				logger.Printf("failed to publish datapoint events on %s: %v", message.Topic(), eventErr)
			}
		})
		if token.Wait() && token.Error() != nil {
			logger.Printf("MQTT subscribe failed: %v", token.Error())
			return
		}
		logger.Printf("connected to MQTT and subscribed to %s", cfg.MQTTTopic)
	}
	clientOptions.OnConnectionLost = func(_ mqtt.Client, reason error) {
		logger.Printf("MQTT connection lost: %v", reason)
	}

	client := mqtt.NewClient(clientOptions)
	logger.Printf("connecting to MQTT broker %s:%s", cfg.MQTTHost, cfg.MQTTPort)
	if token := client.Connect(); token.Wait() && token.Error() != nil {
		logger.Fatalf("connect to MQTT: %v", token.Error())
	}
	defer client.Disconnect(250)
	<-ctx.Done()
	logger.Println("shutting down")
}
