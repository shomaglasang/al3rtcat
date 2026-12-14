USE `al3rtcat`;

ALTER TABLE datapoints
  ADD COLUMN acked_at DATETIME NULL AFTER notification_on,
  ADD COLUMN acked_by BIGINT UNSIGNED NULL AFTER acked_at,
  ADD KEY idx_datapoints_acked_by (acked_by),
  ADD CONSTRAINT fk_datapoints_acked_by
    FOREIGN KEY (acked_by) REFERENCES users(id) ON DELETE SET NULL;
