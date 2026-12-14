USE `al3rtcat`;

RENAME TABLE panel_datapoints TO panel_elements;

ALTER TABLE panel_elements
  DROP FOREIGN KEY fk_panel_datapoints_panel,
  DROP FOREIGN KEY fk_panel_datapoints_datapoint,
  DROP INDEX uq_panel_datapoints_position,
  DROP INDEX idx_panel_datapoints_datapoint,
  MODIFY COLUMN datapoint_id BIGINT UNSIGNED NULL,
  ADD COLUMN note_id BIGINT UNSIGNED NULL AFTER datapoint_id,
  ADD COLUMN colspan INT UNSIGNED NOT NULL DEFAULT 1 AFTER show_indicators,
  ADD COLUMN rowspan INT UNSIGNED NOT NULL DEFAULT 1 AFTER colspan,
  ADD UNIQUE KEY uq_panel_elements_position (panel_id, `row_number`, `column_number`),
  ADD KEY idx_panel_elements_datapoint (datapoint_id),
  ADD KEY idx_panel_elements_note (note_id),
  ADD CONSTRAINT fk_panel_elements_panel FOREIGN KEY (panel_id) REFERENCES panels(id) ON DELETE CASCADE,
  ADD CONSTRAINT fk_panel_elements_datapoint FOREIGN KEY (datapoint_id) REFERENCES datapoints(id) ON DELETE RESTRICT,
  ADD CONSTRAINT fk_panel_elements_note FOREIGN KEY (note_id) REFERENCES notes(id) ON DELETE RESTRICT;
