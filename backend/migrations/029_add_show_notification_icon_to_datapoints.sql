USE `al3rtcat`;

ALTER TABLE datapoints
  ADD COLUMN show_notification_icon TINYINT(1) NOT NULL DEFAULT 0 AFTER enable_alert;
