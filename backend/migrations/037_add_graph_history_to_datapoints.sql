USE `al3rtcat`;

ALTER TABLE datapoints
  ADD COLUMN enable_graph_history TINYINT(1) NOT NULL DEFAULT 0 AFTER show_notification_icon;
