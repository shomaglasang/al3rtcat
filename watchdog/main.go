package main

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"log"
	"os"
	"strconv"
	"strings"
	"time"

	"github.com/eclipse/paho.mqtt.golang"
	_ "github.com/go-sql-driver/mysql"
)

var logger = log.New(os.Stdout, "alertcat-watchdog ", log.LstdFlags|log.LUTC)

type config struct {
	MqttHost, MqttPort, MqttUsername, MqttPassword, MqttClientID string
	DbHost, DbPort, DbName, DbUser, DbPassword string
	Interval time.Duration
}

type staleDevice struct { ID int64 }
type datapoint struct { ID int64; OldRange string }

type offlineEvent struct {
	Value any `json:"value"`
	Time string `json:"time"`
	IndicatorRangeName string `json:"indicator_range_name"`
	OldIndicatorRangeName string `json:"old_indicator_range_name"`
}

func env(name, fallback string) string { if value := strings.TrimSpace(os.Getenv(name)); value != "" { return value }; return fallback }

func loadConfig() (config, error) {
	c := config{
		MqttHost: env("MQTT_HOST", "mosquitto"), MqttPort: env("MQTT_PORT", "1883"),
		MqttUsername: strings.TrimSpace(os.Getenv("MQTT_USERNAME")), MqttPassword: os.Getenv("MQTT_PASSWORD"),
		MqttClientID: env("MQTT_CLIENT_ID", "alertcat-watchdog"),
		DbHost: env("DB_HOST", "mysqldb_al3rtcat"), DbPort: env("DB_PORT", "3306"),
		DbName: strings.TrimSpace(os.Getenv("DB_NAME")), DbUser: strings.TrimSpace(os.Getenv("DB_USER")), DbPassword: os.Getenv("DB_PASSWORD"),
	}
	missing := []string{}
	if c.DbName == "" { missing = append(missing, "DB_NAME") }
	if c.DbUser == "" { missing = append(missing, "DB_USER") }
	if c.DbPassword == "" { missing = append(missing, "DB_PASSWORD") }
	if len(missing) > 0 { return c, fmt.Errorf("missing required environment variables: %s", strings.Join(missing, ", ")) }
	seconds, err := strconv.Atoi(env("WATCHDOG_INTERVAL_SECONDS", "30"))
	if err != nil || seconds < 5 { return c, errors.New("WATCHDOG_INTERVAL_SECONDS must be at least 5") }
	c.Interval = time.Duration(seconds) * time.Second
	return c, nil
}

func mysqlDSN(c config) string { return fmt.Sprintf("%s:%s@tcp(%s:%s)/%s?parseTime=true&charset=utf8mb4&collation=utf8mb4_unicode_ci", c.DbUser, c.DbPassword, c.DbHost, c.DbPort, c.DbName) }

func publishOffline(client mqtt.Client, deviceID, datapointID int64, oldRange string, now time.Time) error {
	payload, err := json.Marshal(offlineEvent{Value: nil, Time: now.UTC().Format(time.RFC3339), IndicatorRangeName: "Offline", OldIndicatorRangeName: oldRange})
	if err != nil { return err }
	topic := fmt.Sprintf("event/backend/device/%d/datapoint/%d/offline", deviceID, datapointID)
	token := client.Publish(topic, 0, false, payload)
	if token.Wait() && token.Error() != nil { return token.Error() }
	logger.Printf("published offline event topic=%s payload=%s", topic, payload)
	return nil
}

func sweep(ctx context.Context, db *sql.DB, client mqtt.Client) error {
	rows, err := db.QueryContext(ctx, `
		SELECT d.id
		FROM devices d
		JOIN device_profiles p ON p.id = d.alertcat_device_profile_id
		WHERE d.status = 'Active'
		  AND d.operational_status = 'Online'
		  AND (d.last_seen_at IS NULL OR TIMESTAMPDIFF(SECOND, d.last_seen_at, UTC_TIMESTAMP()) > p.operational_status_change_max_time * 60)`)
	if err != nil { return fmt.Errorf("find stale devices: %w", err) }
	defer rows.Close()
	devices := []staleDevice{}
	for rows.Next() { var d staleDevice; if err := rows.Scan(&d.ID); err != nil { return err }; devices = append(devices, d) }
	if err := rows.Err(); err != nil { return err }

	for _, device := range devices {
		result, err := db.ExecContext(ctx, `
			UPDATE devices d
			JOIN device_profiles p ON p.id = d.alertcat_device_profile_id
			SET d.operational_status = 'Offline'
			WHERE d.id = ? AND d.status = 'Active' AND d.operational_status = 'Online'
			  AND (d.last_seen_at IS NULL OR TIMESTAMPDIFF(SECOND, d.last_seen_at, UTC_TIMESTAMP()) > p.operational_status_change_max_time * 60)`, device.ID)
		if err != nil { return fmt.Errorf("mark device %d offline: %w", device.ID, err) }
		affected, err := result.RowsAffected(); if err != nil { return err }
		if affected != 1 { continue }
		logger.Printf("device id=%d marked Offline", device.ID)

		dpRows, err := db.QueryContext(ctx, `SELECT id, COALESCE(last_indicator_range_name, '') FROM datapoints WHERE device_id = ? AND status = 'active' ORDER BY id`, device.ID)
		if err != nil { return fmt.Errorf("find datapoints for device %d: %w", device.ID, err) }
		var datapoints []datapoint
		for dpRows.Next() { var dp datapoint; if err := dpRows.Scan(&dp.ID, &dp.OldRange); err != nil { dpRows.Close(); return err }; datapoints = append(datapoints, dp) }
		if err := dpRows.Err(); err != nil { dpRows.Close(); return err }; dpRows.Close()
		for _, dp := range datapoints { if err := publishOffline(client, device.ID, dp.ID, dp.OldRange, time.Now()); err != nil { return fmt.Errorf("publish offline event for device %d datapoint %d: %w", device.ID, dp.ID, err) } }
	}
	return nil
}

func main() {
	cfg, err := loadConfig(); if err != nil { logger.Fatal(err) }
	db, err := sql.Open("mysql", mysqlDSN(cfg)); if err != nil { logger.Fatal(err) }; defer db.Close()
	opts := mqtt.NewClientOptions().AddBroker(fmt.Sprintf("tcp://%s:%s", cfg.MqttHost, cfg.MqttPort)).SetClientID(cfg.MqttClientID).SetAutoReconnect(true).SetConnectRetry(true)
	if cfg.MqttUsername != "" { opts.SetUsername(cfg.MqttUsername); opts.SetPassword(cfg.MqttPassword) }
	client := mqtt.NewClient(opts)
	if token := client.Connect(); token.Wait() && token.Error() != nil { logger.Fatal(token.Error()) }
	defer client.Disconnect(250)
	logger.Printf("started interval=%s", cfg.Interval)
	ticker := time.NewTicker(cfg.Interval); defer ticker.Stop()
	for { ctx, cancel := context.WithTimeout(context.Background(), cfg.Interval); err := sweep(ctx, db, client); cancel(); if err != nil { logger.Printf("sweep failed: %v", err) }; <-ticker.C }
}
