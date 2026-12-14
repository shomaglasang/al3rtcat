ALTER TABLE datapoints
  ADD COLUMN indicator_id BIGINT UNSIGNED NULL AFTER unit,
  ADD KEY idx_datapoints_indicator (indicator_id),
  ADD CONSTRAINT fk_datapoints_indicator FOREIGN KEY (indicator_id) REFERENCES indicators(id) ON DELETE SET NULL;
