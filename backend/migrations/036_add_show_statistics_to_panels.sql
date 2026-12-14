USE `al3rtcat`;

ALTER TABLE panels
  ADD COLUMN show_statistics TINYINT(1) NOT NULL DEFAULT 0 AFTER max_columns;
