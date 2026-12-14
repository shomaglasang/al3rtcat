USE `al3rtcat`;

CREATE TABLE IF NOT EXISTS panel_datapoints (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  panel_id BIGINT UNSIGNED NOT NULL,
  datapoint_id BIGINT UNSIGNED NOT NULL,
  `row_number` INT UNSIGNED NOT NULL,
  `column_number` INT UNSIGNED NOT NULL,
  display_name VARCHAR(100) NOT NULL,
  show_value TINYINT(1) NOT NULL DEFAULT 1,
  show_indicators TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_panel_datapoints_position (panel_id, `row_number`, `column_number`),
  KEY idx_panel_datapoints_datapoint (datapoint_id),
  CONSTRAINT fk_panel_datapoints_panel FOREIGN KEY (panel_id) REFERENCES panels(id) ON DELETE CASCADE,
  CONSTRAINT fk_panel_datapoints_datapoint FOREIGN KEY (datapoint_id) REFERENCES datapoints(id) ON DELETE RESTRICT
) ENGINE=InnoDB;
