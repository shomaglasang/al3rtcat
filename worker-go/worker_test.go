package main

import "testing"

func TestParseUplink(t *testing.T) {
	payload := []byte(`{"deduplicationId":"70a6585d-bc6a-4682-b669-a541492cc50a","time":"2026-11-26T08:51:25.535335152+00:00","deviceInfo":{"devEui":"A81758FFFE06AB49"},"fPort":5,"data":"AQEWAkEGA8AHDlc=","object":{"temperature":27.8},"rxInfo":[{"gatewayId":"0016c001ff1f0d9c","rssi":-52,"snr":13.5}]}`)
	message, err := parseUplink(payload)
	if err != nil {
		t.Fatalf("parseUplink returned error: %v", err)
	}
	if message.DeviceInfo.DevEUI != "a81758fffe06ab49" {
		t.Fatalf("unexpected DevEUI: %s", message.DeviceInfo.DevEUI)
	}
	if message.FPort == nil || *message.FPort != 5 {
		t.Fatalf("unexpected fPort: %v", message.FPort)
	}
}

func TestParseUplinkRequiresDevEUI(t *testing.T) {
	if _, err := parseUplink([]byte(`{"deviceInfo":{}}`)); err == nil {
		t.Fatal("expected missing DevEUI error")
	}
}
