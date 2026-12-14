USE `al3rtcat`;

ALTER TABLE users
  ADD COLUMN owner_id BIGINT UNSIGNED NULL AFTER user_type,
  ADD KEY idx_users_owner_id (owner_id),
  ADD CONSTRAINT fk_users_owner_id FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE SET NULL;

UPDATE users u
JOIN operator_invitations i ON i.email = u.email AND i.accepted_at IS NOT NULL
SET u.owner_id = i.invited_by
WHERE u.user_type = 'operator' AND u.owner_id IS NULL;
