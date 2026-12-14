<?php
declare(strict_types=1);
require dirname(__DIR__) . '/src/bootstrap.php';

$origin = $_SERVER['HTTP_ORIGIN'] ?? env('APP_ORIGIN', 'http://localhost:8080');
header('Access-Control-Allow-Origin: ' . $origin);
header('Access-Control-Allow-Credentials: true');
header('Access-Control-Allow-Headers: Content-Type');
header('Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS');
if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') exit;

$path = trim(parse_url($_SERVER['REQUEST_URI'] ?? '/', PHP_URL_PATH), '/');
$method = $_SERVER['REQUEST_METHOD'];

try {
    if ($path === 'api/system-settings') {
        require_admin();
        if ($method === 'GET') {
            $stmt = db()->prepare('SELECT setting_key, setting_value FROM system_settings ORDER BY setting_key');
            $stmt->execute();
            $settings = [];
            foreach ($stmt->fetchAll() as $setting) {
                $settings[(string)$setting['setting_key']] = (int)$setting['setting_value'] === 1;
            }
            $settings['enable_public_dashboard_search'] = $settings['enable_public_dashboard_search'] ?? true;
            json_response(['settings' => $settings]);
        }
        if ($method === 'PUT') {
            $data = input();
            if (!array_key_exists('enable_public_dashboard_search', $data)) {
                json_response(['error' => 'Enable Public Dashboard Search is required.'], 422);
            }
            $value = !empty($data['enable_public_dashboard_search']) ? 1 : 0;
            $stmt = db()->prepare("INSERT INTO system_settings (setting_key, setting_value) VALUES ('enable_public_dashboard_search', ?) ON DUPLICATE KEY UPDATE setting_value = VALUES(setting_value)");
            $stmt->execute([$value]);
            json_response(['ok' => true, 'enable_public_dashboard_search' => $value === 1]);
        }
        json_response(['error' => 'Method not allowed.'], 405);
    }
    if ($path === 'api/public-dashboard-search') {
        if ($method !== 'GET') json_response(['error' => 'Method not allowed.'], 405);
        if (!system_setting_enabled('enable_public_dashboard_search', true)) {
            json_response(['enabled' => false, 'items' => []]);
        }
        $query = trim((string)($_GET['q'] ?? ''));
        if ($query === '' || mb_strlen($query) > 100) json_response(['enabled' => true, 'items' => []]);
        $stmt = db()->prepare("SELECT id, name, slug FROM dashboards WHERE is_public = 1 AND status = 'active' AND slug IS NOT NULL AND slug <> '' AND name LIKE ? ORDER BY name ASC, id ASC LIMIT 20");
        $stmt->execute(['%' . $query . '%']);
        json_response(['enabled' => true, 'items' => $stmt->fetchAll()]);
    }
    if ($method === 'POST' && $path === 'api/register') {
        $data = input();
        $email = strtolower(trim((string)($data['email'] ?? '')));
        $fullname = trim((string)($data['fullname'] ?? ''));
        $password = (string)($data['password'] ?? '');
        $address = trim((string)($data['address'] ?? ''));
        $city = trim((string)($data['city'] ?? ''));
        $country = trim((string)($data['country'] ?? ''));
        $mobile = trim((string)($data['mobile_number'] ?? ''));
        $inviteToken = trim((string)($data['invite_token'] ?? ''));
        if ($fullname === '' || mb_strlen($fullname) > 50 || !preg_match('/^[A-Za-z0-9 ._-]+$/', $fullname)) json_response(['error' => 'Fullname is required, must not exceed 50 characters, and may contain only letters, numbers, spaces, periods, underscores, and hyphens.'], 422);
        if (!filter_var($email, FILTER_VALIDATE_EMAIL)) json_response(['error' => 'Enter a valid email address.'], 422);
        if ($password === '' || mb_strlen($password) > 50 || !preg_match('/^(?=.*[a-z])(?=.*[A-Z])(?=.*\d).{8,50}$/', $password)) json_response(['error' => 'Password must be 8-50 characters and contain a lowercase letter, uppercase letter, and digit.'], 422);
        if ($mobile !== '' && !preg_match('/^\+?[0-9][0-9 ()-]{5,30}$/', $mobile)) json_response(['error' => 'Enter a valid mobile number.'], 422);
        $invitation = null;
        if ($inviteToken !== '') {
            if (!preg_match('/^[a-f0-9]{64}$/', $inviteToken)) json_response(['error' => 'The invitation link is invalid or expired.'], 400);
            $inv = db()->prepare('SELECT * FROM operator_invitations WHERE token_hash = ? AND accepted_at IS NULL AND expires_at >= NOW() LIMIT 1');
            $inv->execute([hash('sha256', $inviteToken)]);
            $invitation = $inv->fetch();
            if (!$invitation || strcasecmp((string)$invitation['email'], $email) !== 0) json_response(['error' => 'The invitation link is invalid or the email does not match.'], 400);
        }
        $existing = db()->prepare('SELECT id FROM users WHERE email = ? LIMIT 1');
        $existing->execute([$email]);
        if ($existing->fetch()) json_response(['error' => 'An account with that email already exists.'], 409);
        $pdo = db();
        try {
            $pdo->beginTransaction();
            $stmt = $pdo->prepare("INSERT INTO users (email, fullname, password_hash, address, city, country, mobile_number, user_type, owner_id, operator_access, status) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 'read_only', 'pending')");
            $stmt->execute([$email, $fullname, password_hash($password, PASSWORD_DEFAULT), $address !== '' ? $address : null, $city !== '' ? $city : null, $country !== '' ? $country : null, $mobile !== '' ? $mobile : null, $invitation ? 'operator' : 'network_admin', $invitation ? (int)$invitation['invited_by'] : null]);
            $userId = (int)$pdo->lastInsertId();
            $token = bin2hex(random_bytes(32));
            $tokenStmt = $pdo->prepare('INSERT INTO user_email_verification_tokens (user_id, token_hash, expires_at) VALUES (?, ?, DATE_ADD(NOW(), INTERVAL 24 HOUR))');
            $tokenStmt->execute([$userId, hash('sha256', $token)]);
            $pdo->commit();
        } catch (Throwable $e) {
            if ($pdo->inTransaction()) $pdo->rollBack();
            throw $e;
        }
        $origin = rtrim((string)env('APP_ORIGIN', 'http://localhost:8080'), '/');
        $verifyUrl = $origin . '/api/verify?token=' . rawurlencode($token);
        $verifyBody = "Hello $fullname,\n\nPlease verify your AlertCat account by opening this link:\n$verifyUrl\n\nThis link expires in 24 hours.";
        try {
            send_email($email, 'Alertcat: Verify your account', $verifyBody);
        } catch (Throwable $e) {
            error_log('AlertCat signup verification email failed: ' . $e->getMessage());
            $cleanup = db()->prepare('DELETE FROM users WHERE id = ?'); $cleanup->execute([$userId]);
            throw new RuntimeException('Unable to send the verification email. Please try again later.');
        }
        json_response(['message' => 'Registration successful. Check your email to activate your account.'], 201);
    }
    if ($method === 'GET' && $path === 'api/operator-invitation') {
        $token = trim((string)($_GET['token'] ?? ''));
        if (!preg_match('/^[a-f0-9]{64}$/', $token)) {
            json_response(['error' => 'The invitation link is invalid or expired.'], 400);
        }
        $stmt = db()->prepare('SELECT email, expires_at FROM operator_invitations WHERE token_hash = ? AND accepted_at IS NULL AND expires_at >= NOW() LIMIT 1');
        $stmt->execute([hash('sha256', $token)]);
        $invitation = $stmt->fetch();
        if (!$invitation) {
            json_response(['error' => 'The invitation link is invalid or expired.'], 400);
        }
        json_response(['email' => $invitation['email']]);
    }
    if ($method === 'GET' && $path === 'api/verify') {
        $token = trim((string)($_GET['token'] ?? ''));
        if (!preg_match('/^[a-f0-9]{64}$/', $token)) html_response('Invalid verification link', 'The verification link is invalid.', 400);
        $stmt = db()->prepare('SELECT t.id AS token_id, t.user_id, u.email, u.fullname, u.address, u.country, i.id AS invitation_id FROM user_email_verification_tokens t JOIN users u ON u.id = t.user_id LEFT JOIN operator_invitations i ON i.email = u.email AND i.accepted_at IS NULL WHERE t.token_hash = ? AND t.verified_at IS NULL AND t.expires_at >= NOW() LIMIT 1');
        $stmt->execute([hash('sha256', $token)]);
        $verification = $stmt->fetch();
        if (!$verification) html_response('Verification link expired', 'This verification link is invalid or has expired.', 400);
        $pdo = db();
        $pdo->beginTransaction();
        $update = $pdo->prepare("UPDATE users SET status = 'active', email_verified_at = NOW() WHERE id = ? AND status = 'pending'");
        $update->execute([(int)$verification['user_id']]);
        $mark = $pdo->prepare('UPDATE user_email_verification_tokens SET verified_at = NOW() WHERE id = ?');
        $mark->execute([(int)$verification['token_id']]);
        if (!empty($verification['invitation_id'])) {
            $accept = $pdo->prepare('UPDATE operator_invitations SET accepted_at = NOW() WHERE id = ? AND accepted_at IS NULL');
            $accept->execute([(int)$verification['invitation_id']]);
        }
        $pdo->commit();
        $adminEmail = (string)(notification_config()['smtp_username'] ?? '');
        if ($adminEmail !== '') {
            $signupSubject = 'Alertcat: New user signup - Fullname: ' . $verification['fullname'] . '; Email: ' . $verification['email'] . '; Address: ' . ($verification['address'] ?: '-') . '; Country: ' . ($verification['country'] ?: '-') . '; Datetime: ' . date('Y-m-d H:i:s');
            $signupBody = "A new user account has been verified and activated.\n\nFullname: {$verification['fullname']}\nEmail: {$verification['email']}\nAddress: " . ($verification['address'] ?: '-') . "\nCountry: " . ($verification['country'] ?: '-') . "\nDatetime: " . date(DATE_RFC2822);
            try { send_email($adminEmail, $signupSubject, $signupBody); } catch (Throwable $ignored) { /* account activation is already complete */ }
        }
        html_response('Account activated', 'Your AlertCat account is now active. You can return to AlertCat and log in.');
    }
    if ($method === 'POST' && $path === 'api/login') {
        $data = input();
        $stmt = db()->prepare('SELECT * FROM users WHERE email = ? LIMIT 1');
        $stmt->execute([strtolower(trim((string)($data['email'] ?? '')))]);
        $user = $stmt->fetch();
        if (!$user || $user['status'] !== 'active' || !password_verify((string)($data['password'] ?? ''), $user['password_hash'])) json_response(['error' => 'Invalid credentials or inactive account.'], 401);
        db()->prepare('UPDATE users SET last_login = NOW() WHERE id = ?')->execute([(int)$user['id']]);
        $user['last_login'] = date('Y-m-d H:i:s');
        session_start();
        session_regenerate_id(true);
        $_SESSION['user_id'] = (int)$user['id'];
        json_response(['user' => user_payload($user)]);
    }
    if ($method === 'POST' && $path === 'api/forgot-password') {
        $email = strtolower(trim((string)(input()['email'] ?? '')));
        if (!filter_var($email, FILTER_VALIDATE_EMAIL)) {
            json_response(['message' => 'If an active account exists for that email, a password reset link has been sent.']);
        }
        $stmt = db()->prepare("SELECT id, fullname FROM users WHERE email = ? AND status = 'active' LIMIT 1");
        $stmt->execute([$email]);
        $user = $stmt->fetch();
        if ($user) {
            $pdo = db();
            $pdo->prepare('DELETE FROM user_password_reset_tokens WHERE user_id = ? AND used_at IS NULL')->execute([(int)$user['id']]);
            $token = bin2hex(random_bytes(32));
            $insert = $pdo->prepare('INSERT INTO user_password_reset_tokens (user_id, token_hash, expires_at) VALUES (?, ?, DATE_ADD(NOW(), INTERVAL 1 HOUR))');
            $insert->execute([(int)$user['id'], hash('sha256', $token)]);
            $origin = rtrim((string)env('APP_ORIGIN', 'http://localhost:8080'), '/');
            $resetUrl = $origin . '/?reset_token=' . rawurlencode($token);
            try {
                send_email($email, 'Alertcat: Reset your password', "Hello {$user['fullname']},\n\nReset your AlertCat password by opening this link:\n$resetUrl\n\nThis link expires in 1 hour.");
            } catch (Throwable $e) {
                error_log('AlertCat password reset email failed: ' . $e->getMessage());
            }
        }
        json_response(['message' => 'If an active account exists for that email, a password reset link has been sent.']);
    }
    if ($method === 'POST' && $path === 'api/reset-password') {
        $data = input();
        $token = trim((string)($data['token'] ?? ''));
        $password = (string)($data['password'] ?? '');
        if (!preg_match('/^[a-f0-9]{64}$/', $token)) json_response(['error' => 'The reset link is invalid or expired.'], 400);
        if (!preg_match('/^(?=.*[a-z])(?=.*[A-Z])(?=.*\d).{8,50}$/', $password)) json_response(['error' => 'Password must be 8-50 characters and contain a lowercase letter, uppercase letter, and digit.'], 422);
        $pdo = db();
        $stmt = $pdo->prepare('SELECT id, user_id FROM user_password_reset_tokens WHERE token_hash = ? AND used_at IS NULL AND expires_at >= NOW() LIMIT 1');
        $stmt->execute([hash('sha256', $token)]);
        $reset = $stmt->fetch();
        if (!$reset) json_response(['error' => 'The reset link is invalid or expired.'], 400);
        $pdo->beginTransaction();
        try {
            $update = $pdo->prepare("UPDATE users SET password_hash = ?, updated_at = NOW() WHERE id = ? AND status = 'active'");
            $update->execute([password_hash($password, PASSWORD_DEFAULT), (int)$reset['user_id']]);
            $mark = $pdo->prepare('UPDATE user_password_reset_tokens SET used_at = NOW() WHERE id = ? AND used_at IS NULL');
            $mark->execute([(int)$reset['id']]);
            if ($update->rowCount() !== 1 || $mark->rowCount() !== 1) throw new RuntimeException('Reset token could not be used.');
            $pdo->commit();
        } catch (Throwable $e) {
            if ($pdo->inTransaction()) $pdo->rollBack();
            throw $e;
        }
        json_response(['message' => 'Your password has been reset. You can now log in.']);
    }
    if ($method === 'POST' && $path === 'api/logout') { session_start(); session_destroy(); json_response(['ok' => true]); }
    if ($method === 'GET' && $path === 'api/me') { $user = current_user(); json_response(['user' => $user], $user ? 200 : 401); }
    if (in_array($method, ['POST', 'PUT', 'DELETE'], true) && str_starts_with($path, 'api/') && !in_array($path, ['api/login', 'api/register', 'api/logout', 'api/forgot-password', 'api/reset-password'], true)) {
        $actor = current_user();
        if ($actor) require_write_access($actor);
    }
    if ($path === 'api/operators' || preg_match('#^api/operators(?:/.*)?$#', $path)) {
        $manager = require_manage();
        if ($method === 'GET') {
            $registered = db()->query("SELECT id, fullname, email, created_at, last_login, status, operator_access FROM users WHERE user_type = 'operator' ORDER BY created_at DESC, id DESC")->fetchAll();
            $pending = db()->query("SELECT id, email, created_at, expires_at, token_value FROM operator_invitations WHERE accepted_at IS NULL AND expires_at >= NOW() ORDER BY created_at DESC, id DESC")->fetchAll();
            $origin = rtrim((string)env('APP_ORIGIN', 'http://localhost:8080'), '/');
            $pending = array_map(static function (array $row) use ($origin): array {
                $row['invitation_url'] = $origin . '/?invite_token=' . rawurlencode((string)$row['token_value']);
                unset($row['token_value']);
                return $row;
            }, $pending);
            json_response(['registered' => $registered, 'pending' => $pending]);
        }
        if ($method === 'POST' && $path === 'api/operators') {
            $email = strtolower(trim((string)(input()['email'] ?? '')));
            if (!filter_var($email, FILTER_VALIDATE_EMAIL)) json_response(['error' => 'Enter a valid email address.'], 422);
            $exists = db()->prepare('SELECT id FROM users WHERE email = ? UNION SELECT id FROM operator_invitations WHERE email = ? AND accepted_at IS NULL AND expires_at >= NOW() LIMIT 1');
            $exists->execute([$email, $email]);
            if ($exists->fetch()) json_response(['error' => 'That email address is already used or invited.'], 409);
            $token = bin2hex(random_bytes(32));
            $stmt = db()->prepare('INSERT INTO operator_invitations (email, token_hash, token_value, invited_by, expires_at) VALUES (?, ?, ?, ?, DATE_ADD(NOW(), INTERVAL 7 DAY))');
            $stmt->execute([$email, hash('sha256', $token), $token, (int)$manager['id']]);
            $url = rtrim((string)env('APP_ORIGIN', 'http://localhost:8080'), '/') . '/?invite_token=' . rawurlencode($token);
            try { send_email($email, 'Alertcat: Operator invitation', "You have been invited to join AlertCat as an operator.\n\nUse this link to sign up:\n$url\n\nThis invitation expires in 7 days."); }
            catch (Throwable $e) { db()->prepare('DELETE FROM operator_invitations WHERE token_hash = ?')->execute([hash('sha256', $token)]); throw new RuntimeException('Unable to send the invitation email. Please try again later.'); }
            json_response(['ok' => true], 201);
        }
        if (preg_match('#^api/operators/(\d+)$#', $path, $match)) {
            $id = (int)$match[1];
            if ($method === 'PUT') {
                $access = (string)(input()['operator_access'] ?? 'read_only');
                if (!in_array($access, ['read_only', 'read_write'], true)) json_response(['error' => 'Invalid operator access.'], 422);
                $stmt = db()->prepare("UPDATE users SET operator_access = ? WHERE id = ? AND user_type = 'operator'"); $stmt->execute([$access, $id]);
                if ($stmt->rowCount() === 0) json_response(['error' => 'Operator not found.'], 404);
                json_response(['ok' => true]);
            }
            if ($method === 'DELETE') {
                $stmt = db()->prepare("DELETE FROM users WHERE id = ? AND user_type = 'operator' AND status = 'inactive'"); $stmt->execute([$id]);
                if ($stmt->rowCount() === 0) json_response(['error' => 'Only disabled operators can be deleted.'], 422);
                json_response(['ok' => true]);
            }
        }
        if ($method === 'PUT' && preg_match('#^api/operators/(\d+)/disable$#', $path, $match)) {
            $stmt = db()->prepare("UPDATE users SET status = 'inactive' WHERE id = ? AND user_type = 'operator'"); $stmt->execute([(int)$match[1]]);
            if ($stmt->rowCount() === 0) json_response(['error' => 'Operator not found.'], 404);
            json_response(['ok' => true]);
        }
        if ($method === 'DELETE' && preg_match('#^api/operators/invitations/(\d+)$#', $path, $match)) {
            $stmt = db()->prepare('DELETE FROM operator_invitations WHERE id = ? AND accepted_at IS NULL'); $stmt->execute([(int)$match[1]]);
            if ($stmt->rowCount() === 0) json_response(['error' => 'Invitation not found.'], 404);
            json_response(['ok' => true]);
        }
    }
    if ($path === 'api/users' || preg_match('#^api/users/\d+$#', $path)) {
        require_admin();
        if ($method === 'GET') {
        $q = trim((string)($_GET['q'] ?? ''));
        $page = max(1, (int)($_GET['page'] ?? 1));
        $sorts = ['fullname' => 'fullname', 'email' => 'email', 'user_type' => 'user_type', 'created_at' => 'created_at', 'status' => 'status'];
        $sort = $sorts[strtolower((string)($_GET['sort'] ?? 'created_at'))] ?? 'created_at';
        $direction = strtolower((string)($_GET['direction'] ?? 'desc')) === 'asc' ? 'ASC' : 'DESC';
        $where = '';
        $params = [];
        if ($q !== '') { $where = 'WHERE fullname LIKE ? OR email LIKE ?'; $params = ["%$q%", "%$q%"]; }
        $count = db()->prepare("SELECT COUNT(*) FROM users $where"); $count->execute($params);
        $stmt = db()->prepare("SELECT id, email, fullname, user_type, status, created_at, address, city, country, mobile_number FROM users $where ORDER BY $sort $direction, id ASC LIMIT 50 OFFSET ?");
        $stmt->execute([...$params, ($page - 1) * 50]);
        json_response(['users' => array_map('user_payload', $stmt->fetchAll()), 'total' => (int)$count->fetchColumn(), 'page' => $page, 'per_page' => 50]);
        }
        if ($method === 'POST') {
            $data = input();
            $email = strtolower(trim((string)($data['email'] ?? '')));
            $fullname = trim((string)($data['fullname'] ?? ''));
            $password = (string)($data['password'] ?? '');
            $userType = (string)($data['user_type'] ?? 'network_admin');
            $status = (string)($data['status'] ?? 'pending');
            if (!filter_var($email, FILTER_VALIDATE_EMAIL) || $fullname === '' || !preg_match('/^(?=.*[A-Za-z])(?=.*\d)(?=.*[^A-Za-z\d]).{8,}$/', $password)) {
                json_response(['error' => 'Enter a valid email, fullname, and password with 8+ characters, letters, numbers, and a symbol.'], 422);
            }
            if (!in_array($userType, ['administrator', 'network_admin', 'operator'], true) || !in_array($status, ['active', 'pending', 'inactive'], true)) {
                json_response(['error' => 'Invalid user type or status.'], 422);
            }
            $stmt = db()->prepare('INSERT INTO users (email, fullname, password_hash, address, city, country, mobile_number, user_type, status, email_verified_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)');
            $stmt->execute([$email, $fullname, password_hash($password, PASSWORD_DEFAULT), $data['address'] ?? null, $data['city'] ?? null, $data['country'] ?? null, $data['mobile_number'] ?? null, $userType, $status, $status === 'active' ? date('Y-m-d H:i:s') : null]);
            $id = (int)db()->lastInsertId();
            $created = db()->prepare('SELECT * FROM users WHERE id = ?'); $created->execute([$id]);
            json_response(['user' => user_payload($created->fetch())], 201);
        }
        if (preg_match('#^api/users/(\d+)$#', $path, $match) && $method === 'PUT') {
            $id = (int)$match[1];
            $data = input();
            $fullname = trim((string)($data['fullname'] ?? ''));
            $userType = (string)($data['user_type'] ?? 'network_admin');
            $status = (string)($data['status'] ?? 'pending');
            if ($fullname === '' || !in_array($userType, ['administrator', 'network_admin', 'operator'], true) || !in_array($status, ['active', 'pending', 'inactive'], true)) json_response(['error' => 'Invalid user details.'], 422);
            $fields = 'fullname = ?, user_type = ?, status = ?, address = ?, city = ?, country = ?, mobile_number = ?';
            $params = [$fullname, $userType, $status, $data['address'] ?? null, $data['city'] ?? null, $data['country'] ?? null, $data['mobile_number'] ?? null];
            $password = (string)($data['password'] ?? '');
            if ($password !== '') {
                if (!preg_match('/^(?=.*[A-Za-z])(?=.*\d)(?=.*[^A-Za-z\d]).{8,}$/', $password)) json_response(['error' => 'Password must be 8+ characters with letters, numbers, and a symbol.'], 422);
                $fields .= ', password_hash = ?'; $params[] = password_hash($password, PASSWORD_DEFAULT);
            }
            $params[] = $id;
            $stmt = db()->prepare("UPDATE users SET $fields WHERE id = ?"); $stmt->execute($params);
            $updated = db()->prepare('SELECT * FROM users WHERE id = ?'); $updated->execute([$id]);
            $user = $updated->fetch();
            if (!$user) json_response(['error' => 'User not found.'], 404);
            json_response(['user' => user_payload($user)]);
        }
    if (preg_match('#^api/users/(\d+)$#', $path, $match) && $method === 'DELETE') {
            $id = (int)$match[1];
            $stmt = db()->prepare("DELETE FROM users WHERE id = ? AND status IN ('pending', 'inactive')"); $stmt->execute([$id]);
            if ($stmt->rowCount() === 0) json_response(['error' => 'Only pending or inactive users can be deleted.'], 422);
            json_response(['ok' => true]);
        }
    }
    if ($path === 'api/contacts' || preg_match('#^api/contacts/(\d+)$#', $path)) {
        $user = current_user();
        if (!$user) json_response(['error' => 'Login required.'], 401);
        $id = preg_match('#^api/contacts/(\d+)$#', $path, $contactMatch) ? (int)$contactMatch[1] : 0;
        $scope = $user['user_type'] === 'administrator' ? '' : ' AND owner_id = ?';
        $scopeParams = $user['user_type'] === 'administrator' ? [] : [owner_id_for($user)];
        $validate = static function (array $data): array {
            $shortname = trim((string)($data['shortname'] ?? ''));
            $fullname = trim((string)($data['fullname'] ?? ''));
            $email = strtolower(trim((string)($data['email_address'] ?? '')));
            $mobile = trim((string)($data['mobile_number'] ?? ''));
            $whatsapp = trim((string)($data['whatsapp_number'] ?? ''));
            $status = strtolower(trim((string)($data['status'] ?? 'active')));
            if ($shortname === '' || mb_strlen($shortname) > 100) json_response(['error' => 'Shortname is required and must not exceed 100 characters.'], 422);
            if ($fullname === '' || mb_strlen($fullname) > 200) json_response(['error' => 'Fullname is required and must not exceed 200 characters.'], 422);
            if (!filter_var($email, FILTER_VALIDATE_EMAIL)) json_response(['error' => 'A valid email address is required.'], 422);
            foreach ([$mobile, $whatsapp] as $number) if ($number !== '' && !preg_match('/^\+?[0-9][0-9 ()-]{5,30}$/', $number)) json_response(['error' => 'Mobile and WhatsApp numbers must be valid phone numbers.'], 422);
            if (!in_array($status, ['active', 'inactive'], true)) json_response(['error' => 'Invalid contact status.'], 422);
            return [$shortname, $fullname, $email, $mobile !== '' ? $mobile : null, $whatsapp !== '' ? $whatsapp : null, $status];
        };
        if ($method === 'GET' && !$id) {
            $q = trim((string)($_GET['q'] ?? ''));
            $where = $user['user_type'] === 'administrator' ? '1=1' : 'owner_id = ?';
            $params = $user['user_type'] === 'administrator' ? [] : [owner_id_for($user)];
            if ($q !== '') { $where .= ' AND (shortname LIKE ? OR fullname LIKE ? OR email_address LIKE ?)'; array_push($params, "%$q%", "%$q%", "%$q%"); }
            $stmt = db()->prepare("SELECT id, owner_id, shortname, fullname, email_address, mobile_number, whatsapp_number, status, created_at FROM contacts WHERE $where ORDER BY fullname, id");
            $stmt->execute($params); json_response(['items' => $stmt->fetchAll()]);
        }
        if ($method === 'POST' && !$id) {
            [$shortname, $fullname, $email, $mobile, $whatsapp, $status] = $validate(input());
            $stmt = db()->prepare('INSERT INTO contacts (owner_id, shortname, fullname, email_address, mobile_number, whatsapp_number, status) VALUES (?, ?, ?, ?, ?, ?, ?)');
            $stmt->execute([owner_id_for($user), $shortname, $fullname, $email, $mobile, $whatsapp, $status]);
            $id = (int)db()->lastInsertId();
            $created = db()->prepare('SELECT * FROM contacts WHERE id = ?'); $created->execute([$id]); json_response(['item' => $created->fetch()], 201);
        }
        if (!$id) json_response(['error' => 'Not found.'], 404);
        $lookup = db()->prepare("SELECT * FROM contacts WHERE id = ?$scope"); $lookup->execute(array_merge([$id], $scopeParams)); $existing = $lookup->fetch();
        if (!$existing) json_response(['error' => 'Contact not found or not owned by you.'], 404);
        if ($method === 'DELETE') {
            try { db()->prepare('DELETE FROM contacts WHERE id = ?')->execute([$id]); } catch (PDOException $e) { if ((int)$e->errorInfo[1] === 1451) json_response(['error' => 'This contact cannot be deleted because it belongs to a Contact Group.'], 422); throw $e; }
            json_response(['ok' => true]);
        }
        if ($method === 'PUT') {
            [$shortname, $fullname, $email, $mobile, $whatsapp, $status] = $validate(input());
            $stmt = db()->prepare('UPDATE contacts SET shortname = ?, fullname = ?, email_address = ?, mobile_number = ?, whatsapp_number = ?, status = ? WHERE id = ?');
            $stmt->execute([$shortname, $fullname, $email, $mobile, $whatsapp, $status, $id]);
            $updated = db()->prepare('SELECT * FROM contacts WHERE id = ?'); $updated->execute([$id]); json_response(['item' => $updated->fetch()]);
        }
    }
    if ($path === 'api/contact-groups' || preg_match('#^api/contact-groups/(\d+)(?:/contacts)?$#', $path) || preg_match('#^api/contact-group-contacts/(\d+)$#', $path)) {
        $user = current_user();
        if (!$user) json_response(['error' => 'Login required.'], 401);
        $groupId = preg_match('#^api/contact-groups/(\d+)#', $path, $groupMatch) ? (int)$groupMatch[1] : 0;
        $membershipId = preg_match('#^api/contact-group-contacts/(\d+)$#', $path, $membershipMatch) ? (int)$membershipMatch[1] : 0;
        $scope = $user['user_type'] === 'administrator' ? '' : ' AND owner_id = ?';
        $scopeParams = $user['user_type'] === 'administrator' ? [] : [owner_id_for($user)];
        if ($method === 'GET' && $groupId && str_ends_with($path, '/contacts')) {
            $group = db()->prepare("SELECT id FROM contact_groups WHERE id = ?$scope"); $group->execute(array_merge([$groupId], $scopeParams)); if (!$group->fetch()) json_response(['error' => 'Contact Group not found.'], 404);
            $stmt = db()->prepare('SELECT c.*, cgc.id AS membership_id FROM contacts c JOIN contact_group_contacts cgc ON cgc.contact_id = c.id WHERE cgc.contact_group_id = ? ORDER BY c.fullname, c.id'); $stmt->execute([$groupId]); json_response(['items' => $stmt->fetchAll()]);
        }
        if ($method === 'POST' && $groupId && str_ends_with($path, '/contacts')) {
            $group = db()->prepare("SELECT id FROM contact_groups WHERE id = ?$scope"); $group->execute(array_merge([$groupId], $scopeParams)); if (!$group->fetch()) json_response(['error' => 'Contact Group not found.'], 404);
            $contactId = (int)(input()['contact_id'] ?? 0); $contact = db()->prepare('SELECT id FROM contacts WHERE id = ? AND (owner_id = ? OR ? = \'administrator\')'); $contact->execute([$contactId, owner_id_for($user), $user['user_type']]); if (!$contact->fetch()) json_response(['error' => 'Contact not found or not owned by you.'], 422);
            try { db()->prepare('INSERT INTO contact_group_contacts (contact_group_id, contact_id) VALUES (?, ?)')->execute([$groupId, $contactId]); } catch (PDOException $e) { if ((int)$e->errorInfo[1] === 1062) json_response(['error' => 'This contact is already in the group.'], 422); throw $e; }
            json_response(['ok' => true], 201);
        }
        if ($method === 'DELETE' && $membershipId) {
            $stmt = db()->prepare("DELETE cgc FROM contact_group_contacts cgc JOIN contact_groups g ON g.id = cgc.contact_group_id WHERE cgc.id = ?$scope"); $stmt->execute(array_merge([$membershipId], $scopeParams)); if ($stmt->rowCount() === 0) json_response(['error' => 'Group contact entry not found.'], 404); json_response(['ok' => true]);
        }
        if ($method === 'GET' && !$groupId) {
            $where = $user['user_type'] === 'administrator' ? '1=1' : 'g.owner_id = ?'; $params = $user['user_type'] === 'administrator' ? [] : [owner_id_for($user)]; $q = trim((string)($_GET['q'] ?? '')); if ($q !== '') { $where .= ' AND (g.group_name LIKE ? OR g.description LIKE ?)'; array_push($params, "%$q%", "%$q%"); }
            $stmt = db()->prepare("SELECT g.id, g.owner_id, g.group_name, g.description, g.status, g.created_at, COUNT(cgc.id) AS contact_count FROM contact_groups g LEFT JOIN contact_group_contacts cgc ON cgc.contact_group_id = g.id WHERE $where GROUP BY g.id ORDER BY g.group_name, g.id"); $stmt->execute($params); $groups = $stmt->fetchAll(); foreach ($groups as &$group) { $contacts = db()->prepare('SELECT c.*, cgc.id AS membership_id FROM contacts c JOIN contact_group_contacts cgc ON cgc.contact_id = c.id WHERE cgc.contact_group_id = ? ORDER BY c.fullname, c.id'); $contacts->execute([(int)$group['id']]); $group['contacts'] = $contacts->fetchAll(); } json_response(['items' => $groups]);
        }
        if ($method === 'POST' && !$groupId) { $data = input(); $name = trim((string)($data['group_name'] ?? '')); $description = trim((string)($data['description'] ?? '')); $status = strtolower(trim((string)($data['status'] ?? 'active'))); if ($name === '' || mb_strlen($name) > 100 || mb_strlen($description) > 200 || !in_array($status, ['active', 'inactive'], true)) json_response(['error' => 'Enter a valid group name, description, and status.'], 422); $stmt = db()->prepare('INSERT INTO contact_groups (owner_id, group_name, description, status) VALUES (?, ?, ?, ?)'); $stmt->execute([owner_id_for($user), $name, $description !== '' ? $description : null, $status]); json_response(['item' => ['id' => (int)db()->lastInsertId(), 'group_name' => $name, 'description' => $description, 'status' => $status, 'contacts' => []]], 201); }
        if (!$groupId) json_response(['error' => 'Not found.'], 404);
        $lookup = db()->prepare("SELECT * FROM contact_groups WHERE id = ?$scope"); $lookup->execute(array_merge([$groupId], $scopeParams)); $existing = $lookup->fetch(); if (!$existing) json_response(['error' => 'Contact Group not found or not owned by you.'], 404);
        if ($method === 'DELETE') { db()->prepare('DELETE FROM contact_groups WHERE id = ?')->execute([$groupId]); json_response(['ok' => true]); }
        if ($method === 'PUT') { $data = input(); $name = trim((string)($data['group_name'] ?? '')); $description = trim((string)($data['description'] ?? '')); $status = strtolower(trim((string)($data['status'] ?? 'active'))); if ($name === '' || mb_strlen($name) > 100 || mb_strlen($description) > 200 || !in_array($status, ['active', 'inactive'], true)) json_response(['error' => 'Enter a valid group name, description, and status.'], 422); db()->prepare('UPDATE contact_groups SET group_name = ?, description = ?, status = ? WHERE id = ?')->execute([$name, $description !== '' ? $description : null, $status, $groupId]); json_response(['item' => ['id' => $groupId, 'group_name' => $name, 'description' => $description, 'status' => $status]]); }
    }
    if ($path === 'api/notification-profiles' || preg_match('#^api/notification-profiles/(\d+)$#', $path)) {
        $user = current_user();
        if (!$user) json_response(['error' => 'Login required.'], 401);
        $profileId = preg_match('#^api/notification-profiles/(\d+)$#', $path, $profileMatch) ? (int)$profileMatch[1] : 0;
        $scope = $user['user_type'] === 'administrator' ? '' : ' AND owner_id = ?';
        $scopeParams = $user['user_type'] === 'administrator' ? [] : [owner_id_for($user)];
        $validate = static function (array $data): array {
            $name = trim((string)($data['name'] ?? '')); $description = trim((string)($data['description'] ?? '')); $status = strtolower(trim((string)($data['status'] ?? 'active')));
            if ($name === '' || mb_strlen($name) > 100 || !preg_match('/^[A-Za-z0-9 _()\-]+$/', $name)) json_response(['error' => 'Name is required and may contain only letters, numbers, spaces, underscore, dash, and parentheses.'], 422);
            if (mb_strlen($description) > 200 || ($description !== '' && !preg_match('/^[A-Za-z0-9 _()\-.,:;]+$/', $description))) json_response(['error' => 'Description is invalid or exceeds 200 characters.'], 422);
            if (!in_array($status, ['active', 'inactive'], true)) json_response(['error' => 'Invalid notification profile status.'], 422);
            $colors = ['', 'Green', 'Red', 'Yellow', 'Orange', 'Blue', 'Grey', 'Black', 'White'];
            $icons = ['', 'Thumbsup', 'Thumbsdown', 'Fire', 'Rain', 'Sun', 'Happyface', 'Sadface', 'Normalface'];
            $flagColors = array_values(array_unique(array_map('strval', is_array($data['notify_flag_colors'] ?? null) ? $data['notify_flag_colors'] : [])));
            $dotColors = array_values(array_unique(array_map('strval', is_array($data['notify_dot_colors'] ?? null) ? $data['notify_dot_colors'] : [])));
            $iconsSelected = array_values(array_unique(array_map('strval', is_array($data['notify_icons'] ?? null) ? $data['notify_icons'] : [])));
            if (array_diff($flagColors, array_slice($colors, 1)) || array_diff($dotColors, array_slice($colors, 1)) || array_diff($iconsSelected, array_slice($icons, 1))) json_response(['error' => 'Invalid notification indicator selection.'], 422);
            $maxNotifications = filter_var($data['max_notifications'] ?? 1, FILTER_VALIDATE_INT); $notificationInterval = filter_var($data['notification_interval'] ?? 30, FILTER_VALIDATE_INT);
            if ($maxNotifications === false || $maxNotifications < 1 || $notificationInterval === false || $notificationInterval < 1) json_response(['error' => 'Max Notifications and Notification Interval must be positive numbers.'], 422);
            return [$name, $description !== '' ? $description : null, $status, !empty($data['notify_on_indicator_changes']) ? 1 : 0, !empty($data['notify_when_offline']) ? 1 : 0, !empty($data['notify_when_online']) ? 1 : 0, $flagColors, $dotColors, $iconsSelected, $maxNotifications, $notificationInterval];
        };
        $saveGroups = static function (int $profileId, array $groupIds, array $user): void {
            $groupIds = array_values(array_unique(array_map('intval', $groupIds)));
            if (!$groupIds) return;
            $placeholders = implode(',', array_fill(0, count($groupIds), '?'));
            $params = $groupIds; $where = "id IN ($placeholders)";
            if ($user['user_type'] !== 'administrator') { $where .= ' AND owner_id = ?'; $params[] = owner_id_for($user); }
            $check = db()->prepare("SELECT COUNT(*) FROM contact_groups WHERE $where"); $check->execute($params);
            if ((int)$check->fetchColumn() !== count($groupIds)) json_response(['error' => 'One or more contact groups are invalid or not owned by you.'], 422);
            $insert = db()->prepare('INSERT INTO notification_profile_contact_groups (notification_profile_id, contact_group_id) VALUES (?, ?)');
            foreach ($groupIds as $groupId) $insert->execute([$profileId, $groupId]);
        };
        $saveCriteria = static function (int $profileId, array $flagColors, array $dotColors, array $icons): void {
            $tables = [['notification_profile_flag_colors', $flagColors], ['notification_profile_dot_colors', $dotColors], ['notification_profile_icons', $icons]];
            foreach ($tables as [$table, $values]) { db()->prepare("DELETE FROM $table WHERE notification_profile_id = ?")->execute([$profileId]); if (!$values) continue; $insert = db()->prepare("INSERT INTO $table (notification_profile_id, value) VALUES (?, ?)"); foreach ($values as $value) $insert->execute([$profileId, $value]); }
        };
        $read = static function (int $id, string $scope, array $scopeParams): ?array {
            $stmt = db()->prepare("SELECT p.id, p.owner_id, p.name, p.description, p.period_id, p.status, p.notify_on_indicator_changes, p.notify_when_offline, p.notify_when_online, p.max_notifications, p.notification_interval, p.created_at, pe.name AS period_name FROM notification_profiles p LEFT JOIN periods pe ON pe.id = p.period_id WHERE p.id = ?$scope"); $stmt->execute(array_merge([$id], $scopeParams)); $profile = $stmt->fetch();
            if (!$profile) return null;
            $groups = db()->prepare('SELECT g.id, g.group_name, g.description, g.status FROM contact_groups g JOIN notification_profile_contact_groups pcg ON pcg.contact_group_id = g.id WHERE pcg.notification_profile_id = ? ORDER BY g.group_name, g.id'); $groups->execute([$id]); $profile['contact_groups'] = $groups->fetchAll();
            foreach (['notify_flag_colors' => 'notification_profile_flag_colors', 'notify_dot_colors' => 'notification_profile_dot_colors', 'notify_icons' => 'notification_profile_icons'] as $key => $table) { $values = db()->prepare("SELECT value FROM $table WHERE notification_profile_id = ? ORDER BY id"); $values->execute([$id]); $profile[$key] = array_column($values->fetchAll(), 'value'); }
            return $profile;
        };
        if ($method === 'GET' && !$profileId) {
            $where = $user['user_type'] === 'administrator' ? '1=1' : 'p.owner_id = ?'; $params = $user['user_type'] === 'administrator' ? [] : [owner_id_for($user)]; $q = trim((string)($_GET['q'] ?? '')); if ($q !== '') { $where .= ' AND (p.name LIKE ? OR p.description LIKE ?)'; array_push($params, "%$q%", "%$q%"); }
            $stmt = db()->prepare("SELECT p.id FROM notification_profiles p WHERE $where ORDER BY p.name, p.id"); $stmt->execute($params); $items = []; foreach ($stmt->fetchAll() as $row) $items[] = $read((int)$row['id'], '', []); json_response(['items' => $items]);
        }
        if ($method === 'POST' && !$profileId) {
            $data = input(); [$name, $description, $status, $notifyChanges, $notifyOffline, $notifyOnline, $flagColors, $dotColors, $iconsSelected, $maxNotifications, $notificationInterval] = $validate($data); $periodId = (int)($data['period_id'] ?? 0); $groupIds = is_array($data['contact_group_ids'] ?? null) ? $data['contact_group_ids'] : [];
            if ($periodId) { $period = db()->prepare("SELECT id FROM periods WHERE id = ?" . ($user['user_type'] === 'administrator' ? '' : ' AND owner_id = ?')); $period->execute($user['user_type'] === 'administrator' ? [$periodId] : [$periodId, owner_id_for($user)]); if (!$period->fetch()) json_response(['error' => 'Period is invalid or not owned by you.'], 422); }
            db()->beginTransaction(); try { $stmt = db()->prepare('INSERT INTO notification_profiles (owner_id, name, description, period_id, status, notify_on_indicator_changes, notify_when_offline, notify_when_online, max_notifications, notification_interval) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)'); $stmt->execute([owner_id_for($user), $name, $description, $periodId ?: null, $status, $notifyChanges, $notifyOffline, $notifyOnline, $maxNotifications, $notificationInterval]); $newId = (int)db()->lastInsertId(); $saveGroups($newId, $groupIds, $user); $saveCriteria($newId, $flagColors, $dotColors, $iconsSelected); db()->commit(); } catch (Throwable $e) { db()->rollBack(); throw $e; } json_response(['item' => $read($newId, '', [])], 201);
        }
        if (!$profileId) json_response(['error' => 'Not found.'], 404);
        if (!$read($profileId, $scope, $scopeParams)) json_response(['error' => 'Notification Profile not found or not owned by you.'], 404);
        if ($method === 'DELETE') { db()->prepare('DELETE FROM notification_profiles WHERE id = ?')->execute([$profileId]); json_response(['ok' => true]); }
        if ($method === 'PUT') {
            $data = input(); [$name, $description, $status, $notifyChanges, $notifyOffline, $notifyOnline, $flagColors, $dotColors, $iconsSelected, $maxNotifications, $notificationInterval] = $validate($data); $periodId = (int)($data['period_id'] ?? 0); $groupIds = is_array($data['contact_group_ids'] ?? null) ? $data['contact_group_ids'] : [];
            if ($periodId) { $period = db()->prepare("SELECT id FROM periods WHERE id = ?" . ($user['user_type'] === 'administrator' ? '' : ' AND owner_id = ?')); $period->execute($user['user_type'] === 'administrator' ? [$periodId] : [$periodId, owner_id_for($user)]); if (!$period->fetch()) json_response(['error' => 'Period is invalid or not owned by you.'], 422); }
            db()->beginTransaction(); try { db()->prepare('UPDATE notification_profiles SET name = ?, description = ?, period_id = ?, status = ?, notify_on_indicator_changes = ?, notify_when_offline = ?, notify_when_online = ?, max_notifications = ?, notification_interval = ? WHERE id = ?')->execute([$name, $description, $periodId ?: null, $status, $notifyChanges, $notifyOffline, $notifyOnline, $maxNotifications, $notificationInterval, $profileId]); db()->prepare('DELETE FROM notification_profile_contact_groups WHERE notification_profile_id = ?')->execute([$profileId]); $saveGroups($profileId, $groupIds, $user); $saveCriteria($profileId, $flagColors, $dotColors, $iconsSelected); db()->commit(); } catch (Throwable $e) { db()->rollBack(); throw $e; } json_response(['item' => $read($profileId, $scope, $scopeParams)]);
        }
    }
    if ($path === 'api/periods' || preg_match('#^api/periods/(\d+)(?:/day-times)?$#', $path) || preg_match('#^api/period-day-times/(\d+)$#', $path)) {
        $user = current_user();
        if (!$user) json_response(['error' => 'Login required.'], 401);
        $periodId = preg_match('#^api/periods/(\d+)#', $path, $periodMatch) ? (int)$periodMatch[1] : 0;
        $dayTimeId = preg_match('#^api/period-day-times/(\d+)$#', $path, $dayTimeMatch) ? (int)$dayTimeMatch[1] : 0;
        $scope = $user['user_type'] === 'administrator' ? '' : ' AND owner_id = ?';
        $scopeParams = $user['user_type'] === 'administrator' ? [] : [owner_id_for($user)];
        $validatePeriod = static function (array $data): array {
            $name = trim((string)($data['name'] ?? '')); $description = trim((string)($data['description'] ?? '')); $status = strtolower(trim((string)($data['status'] ?? 'active')));
            if ($name === '' || mb_strlen($name) > 100 || !preg_match('/^[A-Za-z0-9 _()\-]+$/', $name)) json_response(['error' => 'Name is required and may contain only letters, numbers, spaces, underscore, dash, and parentheses.'], 422);
            if (mb_strlen($description) > 200 || ($description !== '' && !preg_match('/^[A-Za-z0-9 _()\-.,:;]+$/', $description))) json_response(['error' => 'Description is invalid or exceeds 200 characters.'], 422);
            if (!in_array($status, ['active', 'inactive'], true)) json_response(['error' => 'Invalid period status.'], 422);
            return [$name, $description !== '' ? $description : null, $status];
        };
        $validateDayTime = static function (array $data): array {
            $days = ['Sunday','Monday','Tuesday','Wednesday','Thursday','Friday','Saturday']; $day = (string)($data['day'] ?? ''); $start = trim((string)($data['start_time'] ?? '')); $end = trim((string)($data['end_time'] ?? ''));
            if (!in_array($day, $days, true) || !preg_match('/^(?:[01]\d|2[0-3]):[0-5]\d$/', $start) || !preg_match('/^(?:[01]\d|2[0-3]):[0-5]\d$/', $end) || $start >= $end) json_response(['error' => 'Select a valid day and 24-hour start/end times. End time must be after start time.'], 422);
            return [$day, $start, $end];
        };
        if ($method === 'GET' && $periodId && str_ends_with($path, '/day-times')) {
            $period = db()->prepare("SELECT id FROM periods WHERE id = ?$scope"); $period->execute(array_merge([$periodId], $scopeParams)); if (!$period->fetch()) json_response(['error' => 'Period not found.'], 404);
            $stmt = db()->prepare('SELECT id, period_id, day, TIME_FORMAT(start_time, \'%H:%i\') AS start_time, TIME_FORMAT(end_time, \'%H:%i\') AS end_time FROM period_day_times WHERE period_id = ? ORDER BY FIELD(day, \'Sunday\',\'Monday\',\'Tuesday\',\'Wednesday\',\'Thursday\',\'Friday\',\'Saturday\'), start_time, id'); $stmt->execute([$periodId]); json_response(['items' => $stmt->fetchAll()]);
        }
        if ($method === 'POST' && $periodId && str_ends_with($path, '/day-times')) {
            $period = db()->prepare("SELECT id FROM periods WHERE id = ?$scope"); $period->execute(array_merge([$periodId], $scopeParams)); if (!$period->fetch()) json_response(['error' => 'Period not found.'], 404);
            [$day, $start, $end] = $validateDayTime(input()); $stmt = db()->prepare('INSERT INTO period_day_times (period_id, day, start_time, end_time) VALUES (?, ?, ?, ?)'); $stmt->execute([$periodId, $day, "$start:00", "$end:00"]); json_response(['item' => ['id' => (int)db()->lastInsertId(), 'period_id' => $periodId, 'day' => $day, 'start_time' => $start, 'end_time' => $end]], 201);
        }
        if ($method === 'GET' && !$periodId) {
            $q = trim((string)($_GET['q'] ?? '')); $where = $user['user_type'] === 'administrator' ? '1=1' : 'owner_id = ?'; $params = $user['user_type'] === 'administrator' ? [] : [owner_id_for($user)]; if ($q !== '') { $where .= ' AND (name LIKE ? OR description LIKE ?)'; array_push($params, "%$q%", "%$q%"); }
            $stmt = db()->prepare("SELECT id, owner_id, name, description, status, created_at FROM periods WHERE $where ORDER BY name, id"); $stmt->execute($params); $periods = $stmt->fetchAll(); foreach ($periods as &$period) { $times = db()->prepare("SELECT id, period_id, day, TIME_FORMAT(start_time, '%H:%i') AS start_time, TIME_FORMAT(end_time, '%H:%i') AS end_time FROM period_day_times WHERE period_id = ? ORDER BY FIELD(day, 'Sunday','Monday','Tuesday','Wednesday','Thursday','Friday','Saturday'), start_time, id"); $times->execute([(int)$period['id']]); $period['day_times'] = $times->fetchAll(); } json_response(['items' => $periods]);
        }
        if ($method === 'POST' && !$periodId) { [$name, $description, $status] = $validatePeriod(input()); $stmt = db()->prepare('INSERT INTO periods (owner_id, name, description, status) VALUES (?, ?, ?, ?)'); $stmt->execute([owner_id_for($user), $name, $description, $status]); json_response(['item' => ['id' => (int)db()->lastInsertId(), 'name' => $name, 'description' => $description, 'status' => $status, 'day_times' => []]], 201); }
        if ($dayTimeId) {
            $lookup = db()->prepare("SELECT dt.id, p.owner_id FROM period_day_times dt JOIN periods p ON p.id = dt.period_id WHERE dt.id = ?$scope"); $lookup->execute(array_merge([$dayTimeId], $scopeParams)); if (!$lookup->fetch()) json_response(['error' => 'Day-Time period not found.'], 404);
            if ($method === 'DELETE') { db()->prepare('DELETE FROM period_day_times WHERE id = ?')->execute([$dayTimeId]); json_response(['ok' => true]); }
            if ($method === 'PUT') { [$day, $start, $end] = $validateDayTime(input()); db()->prepare('UPDATE period_day_times SET day = ?, start_time = ?, end_time = ? WHERE id = ?')->execute([$day, "$start:00", "$end:00", $dayTimeId]); json_response(['ok' => true]); }
        }
        if (!$periodId) json_response(['error' => 'Not found.'], 404);
        $lookup = db()->prepare("SELECT * FROM periods WHERE id = ?$scope"); $lookup->execute(array_merge([$periodId], $scopeParams)); if (!$lookup->fetch()) json_response(['error' => 'Period not found or not owned by you.'], 404);
        if ($method === 'DELETE') { db()->prepare('DELETE FROM periods WHERE id = ?')->execute([$periodId]); json_response(['ok' => true]); }
        if ($method === 'PUT') { [$name, $description, $status] = $validatePeriod(input()); db()->prepare('UPDATE periods SET name = ?, description = ?, status = ? WHERE id = ?')->execute([$name, $description, $status, $periodId]); json_response(['ok' => true]); }
    }
    if ($method === 'GET' && preg_match('#^api/devices/(\d+)/last-telemetry$#', $path, $telemetryMatch)) {
        $user = current_user();
        if (!$user) json_response(['error' => 'Login required.'], 401);
        $deviceId = (int)$telemetryMatch[1];
        $device = db()->prepare('SELECT id, owner_id FROM devices WHERE id = ?');
        $device->execute([$deviceId]);
        $deviceRow = $device->fetch();
        if (!$deviceRow || ($user['user_type'] !== 'administrator' && (int)$deviceRow['owner_id'] !== owner_id_for($user))) json_response(['error' => 'Device not found or not owned by you.'], 404);
        $telemetry = db()->prepare("SELECT id, received_at, chirpstack_time, deduplication_id, f_port, raw_payload, decoded_payload_json, gateway_id, is_manual FROM device_telemetry WHERE device_id = ? ORDER BY received_at DESC, id DESC LIMIT 1");
        $telemetry->execute([$deviceId]);
        $item = $telemetry->fetch();
        if (!$item) json_response(['item' => null]);
        if ($item['decoded_payload_json'] !== null && $item['decoded_payload_json'] !== '') {
            $decoded = json_decode((string)$item['decoded_payload_json'], true);
            $item['decoded_payload_json'] = $decoded === null ? (string)$item['decoded_payload_json'] : $decoded;
        }
        json_response(['item' => $item]);
    }
    if ($method === 'POST' && preg_match('#^api/devices/(\d+)/telemetry$#', $path, $telemetryMatch)) {
        $user = current_user();
        if (!$user) json_response(['error' => 'Login required.'], 401);
        $deviceId = (int)$telemetryMatch[1];
        $device = db()->prepare('SELECT id, owner_id, enable_manual_telemetry FROM devices WHERE id = ?');
        $device->execute([$deviceId]);
        $deviceRow = $device->fetch();
        if (!$deviceRow || ($user['user_type'] !== 'administrator' && (int)$deviceRow['owner_id'] !== owner_id_for($user))) json_response(['error' => 'Device not found or not owned by you.'], 404);
        if (!(int)$deviceRow['enable_manual_telemetry']) json_response(['error' => 'Manual telemetry is not enabled for this device.'], 422);
        $data = input();
        $parseDate = static function ($value, string $label): string {
            $value = trim((string)$value);
            try { $date = new DateTimeImmutable($value === '' ? 'now' : $value); } catch (Throwable $e) { json_response(['error' => "$label must be a valid date and time."], 422); }
            return $date->setTimezone(new DateTimeZone('UTC'))->format('Y-m-d H:i:s');
        };
        $receivedAt = $parseDate($data['received_at'] ?? '', 'Received At');
        $chirpstackTime = $parseDate($data['chirpstack_time'] ?? '', 'ChirpStack Time');
        $deduplicationId = trim((string)($data['deduplication_id'] ?? ''));
        $fPort = filter_var($data['f_port'] ?? null, FILTER_VALIDATE_INT);
        $rawPayload = trim((string)($data['raw_payload'] ?? ''));
        $decodedPayload = (string)($data['decoded_payload_json'] ?? '');
        $gatewayId = trim((string)($data['gateway_id'] ?? ''));
        if (!preg_match('/^[a-fA-F0-9]{8}-[a-fA-F0-9]{4}-[1-5][a-fA-F0-9]{3}-[89abAB][a-fA-F0-9]{3}-[a-fA-F0-9]{12}$/', $deduplicationId)) json_response(['error' => 'Deduplication ID must be a valid UUID.'], 422);
        if ($fPort === false || $fPort < 1 || $fPort > 223) json_response(['error' => 'FPort must be between 1 and 223.'], 422);
        if ($rawPayload === '' || base64_decode($rawPayload, true) === false) json_response(['error' => 'Raw Payload must be valid Base64.'], 422);
        $decoded = json_decode($decodedPayload, true);
        if (json_last_error() !== JSON_ERROR_NONE || !is_array($decoded)) json_response(['error' => 'Decoded Payload must be valid JSON.'], 422);
        if (!preg_match('/^[a-fA-F0-9]{16}$/', $gatewayId)) json_response(['error' => 'Gateway ID must be 16 hexadecimal characters.'], 422);
        try {
            $stmt = db()->prepare('INSERT INTO device_telemetry (device_id, received_at, chirpstack_time, deduplication_id, f_port, raw_payload, decoded_payload_json, gateway_id, is_manual) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 1)');
            $stmt->execute([$deviceId, $receivedAt, $chirpstackTime, $deduplicationId, $fPort, $rawPayload, $decodedPayload, $gatewayId]);
        } catch (PDOException $e) {
            if ((int)$e->errorInfo[1] === 1062) json_response(['error' => 'That Deduplication ID already exists for this device.'], 422);
            throw $e;
        }
        $id = (int)db()->lastInsertId();
        json_response(['item' => ['id' => $id, 'received_at' => $receivedAt, 'chirpstack_time' => $chirpstackTime, 'deduplication_id' => $deduplicationId, 'f_port' => $fPort, 'raw_payload' => $rawPayload, 'decoded_payload_json' => $decoded, 'gateway_id' => $gatewayId, 'is_manual' => 1]], 201);
    }
    if ($method === 'PUT' && preg_match('#^api/devices/(\d+)/telemetry/(\d+)$#', $path, $telemetryMatch)) {
        $user = current_user();
        if (!$user) json_response(['error' => 'Login required.'], 401);
        $deviceId = (int)$telemetryMatch[1]; $telemetryId = (int)$telemetryMatch[2];
        $device = db()->prepare('SELECT d.id, d.owner_id, d.enable_manual_telemetry, t.is_manual FROM devices d JOIN device_telemetry t ON t.device_id = d.id WHERE d.id = ? AND t.id = ?');
        $device->execute([$deviceId, $telemetryId]); $deviceRow = $device->fetch();
        if (!$deviceRow || ($user['user_type'] !== 'administrator' && (int)$deviceRow['owner_id'] !== owner_id_for($user))) json_response(['error' => 'Telemetry not found or not owned by you.'], 404);
        if (!(int)$deviceRow['is_manual']) json_response(['error' => 'Only manually added telemetry can be edited.'], 422);
        if (!(int)$deviceRow['enable_manual_telemetry']) json_response(['error' => 'Manual telemetry is not enabled for this device.'], 422);
        $data = input();
        $parseDate = static function ($value, string $label): string {
            $value = trim((string)$value);
            try { $date = new DateTimeImmutable($value); } catch (Throwable $e) { json_response(['error' => "$label must be a valid date and time."], 422); }
            return $date->setTimezone(new DateTimeZone('UTC'))->format('Y-m-d H:i:s');
        };
        $receivedAt = $parseDate($data['received_at'] ?? '', 'Received At');
        $chirpstackTime = $parseDate($data['chirpstack_time'] ?? '', 'ChirpStack Time');
        $deduplicationId = trim((string)($data['deduplication_id'] ?? ''));
        $fPort = filter_var($data['f_port'] ?? null, FILTER_VALIDATE_INT);
        $rawPayload = trim((string)($data['raw_payload'] ?? ''));
        $decodedPayload = (string)($data['decoded_payload_json'] ?? '');
        $gatewayId = trim((string)($data['gateway_id'] ?? ''));
        if (!preg_match('/^[a-fA-F0-9]{8}-[a-fA-F0-9]{4}-[1-5][a-fA-F0-9]{3}-[89abAB][a-fA-F0-9]{3}-[a-fA-F0-9]{12}$/', $deduplicationId)) json_response(['error' => 'Deduplication ID must be a valid UUID.'], 422);
        if ($fPort === false || $fPort < 1 || $fPort > 223) json_response(['error' => 'FPort must be between 1 and 223.'], 422);
        if ($rawPayload === '' || base64_decode($rawPayload, true) === false) json_response(['error' => 'Raw Payload must be valid Base64.'], 422);
        $decoded = json_decode($decodedPayload, true);
        if (json_last_error() !== JSON_ERROR_NONE || !is_array($decoded)) json_response(['error' => 'Decoded Payload must be valid JSON.'], 422);
        if (!preg_match('/^[a-fA-F0-9]{16}$/', $gatewayId)) json_response(['error' => 'Gateway ID must be 16 hexadecimal characters.'], 422);
        try {
            $stmt = db()->prepare('UPDATE device_telemetry SET received_at = ?, chirpstack_time = ?, deduplication_id = ?, f_port = ?, raw_payload = ?, decoded_payload_json = ?, gateway_id = ? WHERE id = ? AND device_id = ? AND is_manual = 1');
            $stmt->execute([$receivedAt, $chirpstackTime, $deduplicationId, $fPort, $rawPayload, $decodedPayload, $gatewayId, $telemetryId, $deviceId]);
        } catch (PDOException $e) {
            if ((int)$e->errorInfo[1] === 1062) json_response(['error' => 'That Deduplication ID already exists for this device.'], 422);
            throw $e;
        }
        json_response(['item' => ['id' => $telemetryId, 'received_at' => $receivedAt, 'chirpstack_time' => $chirpstackTime, 'deduplication_id' => $deduplicationId, 'f_port' => $fPort, 'raw_payload' => $rawPayload, 'decoded_payload_json' => $decoded, 'gateway_id' => $gatewayId, 'is_manual' => 1]]);
    }
    if ($method === 'DELETE' && preg_match('#^api/devices/(\d+)/telemetry/(\d+)$#', $path, $telemetryMatch)) {
        $user = current_user();
        if (!$user) json_response(['error' => 'Login required.'], 401);
        $deviceId = (int)$telemetryMatch[1]; $telemetryId = (int)$telemetryMatch[2];
        $stmt = db()->prepare('SELECT d.owner_id, t.is_manual FROM devices d JOIN device_telemetry t ON t.device_id = d.id WHERE d.id = ? AND t.id = ?');
        $stmt->execute([$deviceId, $telemetryId]); $row = $stmt->fetch();
        if (!$row || ($user['user_type'] !== 'administrator' && (int)$row['owner_id'] !== owner_id_for($user))) json_response(['error' => 'Telemetry not found or not owned by you.'], 404);
        if (!(int)$row['is_manual']) json_response(['error' => 'Only manually added telemetry can be deleted.'], 422);
        db()->prepare('DELETE FROM device_telemetry WHERE id = ? AND device_id = ?')->execute([$telemetryId, $deviceId]);
        json_response(['ok' => true]);
    }
    if ($path === 'api/devices' || preg_match('#^api/devices/(\d+)$#', $path)) {
        $user = current_user();
        if (!$user) json_response(['error' => 'Login required.'], 401);
        $id = preg_match('#^api/devices/(\d+)$#', $path, $deviceMatch) ? (int)$deviceMatch[1] : 0;
        $allowedTypes = ['Sensor', 'Controller', 'Gateway', 'Probe', 'Network Device', 'Others'];
        $allowedStatuses = ['Active', 'Inactive', 'Pending'];
        $allowedOperationalStatuses = ['Online', 'Offline', 'Unknown', 'Manual'];
        $validate = static function (array $data, bool $creating = false) use ($allowedTypes, $allowedStatuses, $allowedOperationalStatuses): array {
            $name = trim((string)($data['name'] ?? ''));
            $type = (string)($data['type'] ?? 'Sensor');
            $status = (string)($data['status'] ?? 'Active');
            $operationalStatus = (string)($data['operational_status'] ?? 'Unknown');
            $description = trim((string)($data['description'] ?? ''));
            if ($name === '' || !preg_match('/^[A-Za-z0-9 _()\-]{1,100}$/', $name)) json_response(['error' => 'Name is required and may contain only letters, numbers, spaces, dash, underscore, and parentheses (max 100 characters).'], 422);
            if (mb_strlen($description) > 200) json_response(['error' => 'Description must not exceed 200 characters.'], 422);
            if (!in_array($type, $allowedTypes, true) || !in_array($status, $allowedStatuses, true) || !in_array($operationalStatus, $allowedOperationalStatuses, true)) json_response(['error' => 'Invalid device type or status.'], 422);
            $profileId = filter_var($data['device_profile_id'] ?? null, FILTER_VALIDATE_INT);
            if ($profileId === false || $profileId < 1) json_response(['error' => 'A Device Profile is required.'], 422);
            $enableManualTelemetry = !empty($data['enable_manual_telemetry']) ? 1 : 0;
            return [$name, $type, $description !== '' ? $description : null, $status, trim((string)($data['mac_address'] ?? '')) ?: null, trim((string)($data['dev_eui'] ?? '')) ?: null, trim((string)($data['dev_addr'] ?? '')) ?: null, $profileId, $operationalStatus, $enableManualTelemetry];
        };
        if ($method === 'GET') {
            $q = trim((string)($_GET['q'] ?? ''));
            $where = $user['user_type'] === 'administrator' ? '1=1' : 'd.owner_id = ?';
            $params = $user['user_type'] === 'administrator' ? [] : [owner_id_for($user)];
            if ($q !== '') { $where .= ' AND (d.name LIKE ? OR d.description LIKE ?)'; $params[] = "%$q%"; $params[] = "%$q%"; }
            $sorts = ['name' => 'd.name', 'type' => 'd.type', 'status' => 'd.status', 'operational_status' => 'operational_status'];
            $sort = $sorts[strtolower((string)($_GET['sort'] ?? 'name'))] ?? 'name';
            $direction = strtolower((string)($_GET['direction'] ?? 'asc')) === 'desc' ? 'DESC' : 'ASC';
            // Operational status is derived from the last uplink and the assigned
            // profile threshold. This keeps stale devices offline even when no new
            // MQTT message arrives to update the row.
            $operationalStatusSql = "CASE
                WHEN d.operational_status = 'Manual' THEN 'Manual'
                WHEN d.last_seen_at IS NULL THEN 'Unknown'
                WHEN p.id IS NULL THEN d.operational_status
                WHEN TIMESTAMPDIFF(MINUTE, d.last_seen_at, UTC_TIMESTAMP()) > p.operational_status_change_max_time THEN 'Offline'
                ELSE 'Online'
            END";
            $stmt = db()->prepare("SELECT d.id, d.owner_id, d.name, d.type, d.description, d.status, d.mac_address, d.dev_eui, d.dev_addr, d.alertcat_device_profile_id AS device_profile_id, d.enable_manual_telemetry, ($operationalStatusSql) AS operational_status, d.last_seen_at, d.created_at, EXISTS(SELECT 1 FROM device_telemetry dt WHERE dt.device_id = d.id) AS has_telemetry FROM devices d LEFT JOIN device_profiles p ON p.id = d.alertcat_device_profile_id WHERE $where ORDER BY $sort $direction, d.id ASC");
            $stmt->execute($params);
            json_response(['items' => $stmt->fetchAll()]);
        }
        if ($method === 'POST' && !$id) {
            [$name, $type, $description, $status, $mac, $devEui, $devAddr, $profileId, $operationalStatus, $enableManualTelemetry] = $validate(input(), true);
            $profile = db()->prepare("SELECT id FROM device_profiles WHERE id = ? AND (owner_id = ? OR ? = 'administrator')");
            $profile->execute([$profileId, owner_id_for($user), $user['user_type']]);
            if (!$profile->fetch()) json_response(['error' => 'Selected Device Profile was not found or is not available to you.'], 422);
            $stmt = db()->prepare('INSERT INTO devices (owner_id, name, type, description, status, mac_address, dev_eui, dev_addr, alertcat_device_profile_id, operational_status, enable_manual_telemetry) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)');
            $stmt->execute([owner_id_for($user), $name, $type, $description, $status, $mac, $devEui, $devAddr, $profileId, $operationalStatus, $enableManualTelemetry]);
            $id = (int)db()->lastInsertId();
            $created = db()->prepare('SELECT devices.*, alertcat_device_profile_id AS device_profile_id FROM devices WHERE id = ?'); $created->execute([$id]);
            json_response(['item' => $created->fetch()], 201);
        }
        if (!$id) json_response(['error' => 'Not found.'], 404);
        $lookup = db()->prepare('SELECT * FROM devices WHERE id = ?'); $lookup->execute([$id]); $existing = $lookup->fetch();
        if (!$existing || ($user['user_type'] !== 'administrator' && (int)$existing['owner_id'] !== owner_id_for($user))) json_response(['error' => 'Device not found or not owned by you.'], 404);
        if ($method === 'DELETE') {
            if (!in_array($existing['status'], ['Inactive', 'Pending'], true)) json_response(['error' => 'Only inactive or pending devices can be deleted.'], 422);
            $linkedDatapoints = db()->prepare('SELECT COUNT(*) FROM datapoints WHERE device_id = ?');
            $linkedDatapoints->execute([$id]);
            if ((int)$linkedDatapoints->fetchColumn() > 0) json_response(['error' => 'This device cannot be deleted because it has linked Datapoints. Delete or reassign the Datapoints first.'], 422);
            db()->prepare('DELETE FROM devices WHERE id = ?')->execute([$id]);
            json_response(['ok' => true]);
        }
        if ($method === 'PUT') {
            [$name, $type, $description, $status, $mac, $devEui, $devAddr, $profileId, $operationalStatus, $enableManualTelemetry] = $validate(input());
            $profile = db()->prepare("SELECT id FROM device_profiles WHERE id = ? AND (owner_id = ? OR ? = 'administrator')");
            $profile->execute([$profileId, owner_id_for($user), $user['user_type']]);
            if (!$profile->fetch()) json_response(['error' => 'Selected Device Profile was not found or is not available to you.'], 422);
            $stmt = db()->prepare('UPDATE devices SET name = ?, type = ?, description = ?, status = ?, mac_address = ?, dev_eui = ?, dev_addr = ?, alertcat_device_profile_id = ?, operational_status = ?, enable_manual_telemetry = ? WHERE id = ?');
            $stmt->execute([$name, $type, $description, $status, $mac, $devEui, $devAddr, $profileId, $operationalStatus, $enableManualTelemetry, $id]);
            $updated = db()->prepare('SELECT devices.*, alertcat_device_profile_id AS device_profile_id FROM devices WHERE id = ?'); $updated->execute([$id]);
            json_response(['item' => $updated->fetch()]);
        }
    }
    if ($method === 'GET' && preg_match('#^api/datapoints/(\d+)/history$#', $path, $historyMatch)) {
        $user = current_user();
        if (!$user) json_response(['error' => 'Login required.'], 401);
        $datapointId = (int)$historyMatch[1];
        $period = strtolower((string)($_GET['period'] ?? 'hour'));
        $intervalSql = ['hour' => '1 HOUR', '24h' => '24 HOUR', '7d' => '7 DAY'][$period] ?? '1 HOUR';
        $scope = $user['user_type'] === 'administrator' ? '' : ' AND p.owner_id = ?';
        $params = [$datapointId];
        if ($scope !== '') $params[] = owner_id_for($user);
        $lookup = db()->prepare("SELECT p.device_id, p.telemetry_key FROM datapoints p WHERE p.id = ?$scope");
        $lookup->execute($params);
        $point = $lookup->fetch();
        if (!$point) json_response(['error' => 'Datapoint not found or not owned by you.'], 404);
        $telemetry = db()->prepare("SELECT COALESCE(chirpstack_time, received_at) AS point_time, decoded_payload_json FROM device_telemetry WHERE device_id = ? AND received_at >= UTC_TIMESTAMP() - INTERVAL $intervalSql AND decoded_payload_json IS NOT NULL ORDER BY received_at ASC, id ASC");
        $telemetry->execute([(int)$point['device_id']]);
        $points = [];
        foreach ($telemetry->fetchAll() as $row) {
            $value = json_decode((string)$row['decoded_payload_json'], true);
            foreach (explode('.', (string)$point['telemetry_key']) as $key) {
                if (!is_array($value) || !array_key_exists($key, $value)) { $value = null; break; }
                $value = $value[$key];
            }
            if (is_numeric($value)) $points[] = ['time' => (string)$row['point_time'], 'value' => (float)$value];
        }
        json_response(['items' => $points]);
    }
    if ($path === 'api/datapoints' || preg_match('#^api/datapoints/(\d+)$#', $path, $datapointMatch)) {
        $user = current_user();
        if (!$user) json_response(['error' => 'Login required.'], 401);
        $id = isset($datapointMatch[1]) ? (int)$datapointMatch[1] : 0;
        $scope = $user['user_type'] === 'administrator' ? '' : ' AND d.owner_id = ?';
        $scopeParams = $user['user_type'] === 'administrator' ? [] : [owner_id_for($user)];

        $telemetryKeys = static function (int $deviceId) use ($user): array {
            $device = db()->prepare("SELECT id FROM devices WHERE id = ? AND status = 'Active' AND (owner_id = ? OR ? = 'administrator')");
            $device->execute([$deviceId, owner_id_for($user), $user['user_type']]);
            if (!$device->fetch()) json_response(['error' => 'The selected device is not active or is not available to you.'], 422);
            $latest = db()->prepare('SELECT decoded_payload_json, COALESCE(chirpstack_time, received_at) AS telemetry_timestamp FROM device_telemetry WHERE device_id = ? AND decoded_payload_json IS NOT NULL ORDER BY received_at DESC, id DESC LIMIT 1');
            $latest->execute([$deviceId]);
            $decoded = json_decode((string)$latest->fetchColumn(), true);
            $keys = [];
            $walk = static function (array $value, string $prefix = '') use (&$walk, &$keys): void {
                foreach ($value as $key => $child) {
                    $path = $prefix === '' ? (string)$key : "$prefix.$key";
                    $keys[] = $path;
                    if (is_array($child) && $child !== []) $walk($child, $path);
                }
            };
            if (is_array($decoded)) $walk($decoded);
            $keys = array_values(array_unique($keys));
            sort($keys, SORT_NATURAL | SORT_FLAG_CASE);
            return $keys;
        };
        if ($method === 'GET' && !$id) {
            $q = trim((string)($_GET['q'] ?? ''));
            $where = $user['user_type'] === 'administrator' ? '1=1' : 'd.owner_id = ?';
            $params = $scopeParams;
            if ($q !== '') { $where .= ' AND (p.name LIKE ? OR p.description LIKE ? OR d.name LIKE ?)'; $params[] = "%$q%"; $params[] = "%$q%"; $params[] = "%$q%"; }
            $sorts = ['name' => 'p.name', 'description' => 'p.description', 'device' => 'd.name', 'telemetry_key' => 'p.telemetry_key', 'status' => 'p.status'];
            $sort = $sorts[strtolower((string)($_GET['sort'] ?? 'name'))] ?? 'p.name';
            $direction = strtolower((string)($_GET['direction'] ?? 'asc')) === 'desc' ? 'DESC' : 'ASC';
            $stmt = db()->prepare("SELECT p.id, p.owner_id, p.device_id, d.name AS device_name, p.name, p.description, p.telemetry_key, p.unit, p.indicator_id, i.name AS indicator_profile_name, p.notification_profile_id, np.name AS notification_profile_name, p.status, p.enable_indicator, p.enable_alert, p.show_notification_icon, p.enable_graph_history, p.created_at FROM datapoints p JOIN devices d ON d.id = p.device_id LEFT JOIN indicators i ON i.id = p.indicator_id LEFT JOIN notification_profiles np ON np.id = p.notification_profile_id WHERE $where ORDER BY $sort $direction, p.id ASC");
            $stmt->execute($params);
            $items = $stmt->fetchAll();
            $latestTelemetry = db()->prepare('SELECT decoded_payload_json FROM device_telemetry WHERE device_id = ? AND decoded_payload_json IS NOT NULL ORDER BY received_at DESC, id DESC LIMIT 1');
            foreach ($items as &$item) {
                $latestTelemetry->execute([(int)$item['device_id']]);
                $decoded = json_decode((string)$latestTelemetry->fetchColumn(), true);
                $value = $decoded;
                foreach (explode('.', (string)$item['telemetry_key']) as $key) {
                    if (!is_array($value) || !array_key_exists($key, $value)) { $value = null; break; }
                    $value = $value[$key];
                }
                $item['current_value'] = is_scalar($value) ? (string)$value : ($value === null ? '' : (string)json_encode($value));
            }
            unset($item);
            json_response(['items' => $items]);
        }
        if ($method === 'GET' && $id) {
            $keys = $telemetryKeys($id);
            json_response(['keys' => $keys]);
        }
        $validate = static function (array $data) use ($telemetryKeys, $user): array {
            $name = trim((string)($data['name'] ?? ''));
            $description = trim((string)($data['description'] ?? ''));
            $deviceId = filter_var($data['device_id'] ?? null, FILTER_VALIDATE_INT);
            $telemetryKey = trim((string)($data['telemetry_key'] ?? ''));
            $unit = trim((string)($data['unit'] ?? ''));
            $indicatorId = filter_var($data['indicator_id'] ?? null, FILTER_VALIDATE_INT);
            $notificationProfileId = filter_var($data['notification_profile_id'] ?? null, FILTER_VALIDATE_INT);
            $status = strtolower((string)($data['status'] ?? 'active'));
            if ($name === '' || mb_strlen($name) > 100 || !preg_match('/^[A-Za-z0-9 _()\-]+$/', $name)) json_response(['error' => 'Name is required, max 100 characters, and may contain only letters, numbers, spaces, underscore, dash, and parentheses.'], 422);
            if ($description === '' || mb_strlen($description) > 200 || !preg_match('/^[A-Za-z0-9 _()\-.,:;]+$/', $description)) json_response(['error' => 'Description is required, max 200 characters, and may contain only letters, numbers, spaces, underscore, dash, parentheses, period, comma, colon, and semicolon.'], 422);
            if (mb_strlen($unit) > 50) json_response(['error' => 'Unit must not exceed 50 characters.'], 422);
            if ($deviceId === false || $deviceId < 1 || $telemetryKey === '' || !in_array($status, ['active', 'inactive'], true)) json_response(['error' => 'A device, telemetry key, and valid status are required.'], 422);
            $keys = $telemetryKeys((int)$deviceId);
            if (!in_array($telemetryKey, $keys, true)) json_response(['error' => 'The selected telemetry key is not available in the latest device telemetry.'], 422);
            if ($indicatorId !== false && $indicatorId !== null) {
                $indicator = db()->prepare("SELECT id FROM indicators WHERE id = ? AND (owner_id = ? OR ? = 'administrator')");
                $indicator->execute([(int)$indicatorId, owner_id_for($user), $user['user_type']]);
                if (!$indicator->fetch()) json_response(['error' => 'The selected Indicator Profile was not found or is not available to you.'], 422);
            } else {
                $indicatorId = null;
            }
            if ($notificationProfileId !== false && $notificationProfileId !== null) {
                $profile = db()->prepare("SELECT id FROM notification_profiles WHERE id = ? AND status = 'active' AND (owner_id = ? OR ? = 'administrator')");
                $profile->execute([(int)$notificationProfileId, owner_id_for($user), $user['user_type']]);
                if (!$profile->fetch()) json_response(['error' => 'The selected Notification Profile was not found or is not active or available to you.'], 422);
            } else {
                $notificationProfileId = null;
            }
            return [$name, $description, (int)$deviceId, $telemetryKey, $unit !== '' ? $unit : null, $indicatorId, $notificationProfileId, $status, !empty($data['enable_indicator']) ? 1 : 0, !empty($data['enable_alert']) ? 1 : 0, !empty($data['show_notification_icon']) ? 1 : 0, !empty($data['enable_graph_history']) ? 1 : 0];
        };
        if ($method === 'POST' && !$id) {
            [$name, $description, $deviceId, $telemetryKey, $unit, $indicatorId, $notificationProfileId, $status, $indicator, $alert, $showNotificationIcon, $enableGraphHistory] = $validate(input());
            $stmt = db()->prepare('INSERT INTO datapoints (owner_id, device_id, name, description, telemetry_key, unit, indicator_id, notification_profile_id, status, enable_indicator, enable_alert, show_notification_icon, enable_graph_history) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)');
            $stmt->execute([owner_id_for($user), $deviceId, $name, $description, $telemetryKey, $unit, $indicatorId, $notificationProfileId, $status, $indicator, $alert, $showNotificationIcon, $enableGraphHistory]);
            $id = (int)db()->lastInsertId();
            $created = db()->prepare('SELECT p.*, d.name AS device_name FROM datapoints p JOIN devices d ON d.id = p.device_id WHERE p.id = ?'); $created->execute([$id]);
            json_response(['item' => $created->fetch()], 201);
        }
        if (!$id) json_response(['error' => 'Not found.'], 404);
        $lookup = db()->prepare("SELECT p.*, d.name AS device_name FROM datapoints p JOIN devices d ON d.id = p.device_id WHERE p.id = ?$scope");
        $lookup->execute(array_merge([$id], $scopeParams));
        $existing = $lookup->fetch();
        if (!$existing) json_response(['error' => 'Datapoint not found or not owned by you.'], 404);
        if ($method === 'DELETE') { db()->prepare('DELETE FROM datapoints WHERE id = ?')->execute([$id]); json_response(['ok' => true]); }
        if ($method === 'PUT') {
            [$name, $description, $deviceId, $telemetryKey, $unit, $indicatorId, $notificationProfileId, $status, $indicator, $alert, $showNotificationIcon, $enableGraphHistory] = $validate(input());
            $stmt = db()->prepare('UPDATE datapoints SET device_id = ?, name = ?, description = ?, telemetry_key = ?, unit = ?, indicator_id = ?, notification_profile_id = ?, status = ?, enable_indicator = ?, enable_alert = ?, show_notification_icon = ?, enable_graph_history = ? WHERE id = ?');
            $stmt->execute([$deviceId, $name, $description, $telemetryKey, $unit, $indicatorId, $notificationProfileId, $status, $indicator, $alert, $showNotificationIcon, $enableGraphHistory, $id]);
            $updated = db()->prepare('SELECT p.*, d.name AS device_name FROM datapoints p JOIN devices d ON d.id = p.device_id WHERE p.id = ?'); $updated->execute([$id]);
            json_response(['item' => $updated->fetch()]);
        }
    }
    if ($path === 'api/indicators' || preg_match('#^api/indicators/(\d+)$#', $path, $indicatorMatch) || preg_match('#^api/indicators/(\d+)/ranges$#', $path, $indicatorRangesMatch) || preg_match('#^api/indicator-ranges/(\d+)$#', $path, $indicatorRangeMatch)) {
        $user = current_user();
        if (!$user) json_response(['error' => 'Login required.'], 401);
        $indicatorId = isset($indicatorMatch[1]) ? (int)$indicatorMatch[1] : 0;
        $parentIndicatorId = isset($indicatorRangesMatch[1]) ? (int)$indicatorRangesMatch[1] : 0;
        $rangeId = isset($indicatorRangeMatch[1]) ? (int)$indicatorRangeMatch[1] : 0;
        $ownerClause = $user['user_type'] === 'administrator' ? '' : ' AND i.owner_id = ?';
        $ownerParams = $user['user_type'] === 'administrator' ? [] : [owner_id_for($user)];
        $colors = ['', 'Green', 'Red', 'Yellow', 'Orange', 'Blue', 'Grey', 'Black', 'White'];
        $icons = ['', 'Thumbsup', 'Thumbsdown', 'Fire', 'Rain', 'Sun', 'Happyface', 'Sadface', 'Normalface'];
        $rangeValidate = static function (array $data) use ($colors, $icons): array {
            $name = trim((string)($data['name'] ?? ''));
            $type = (string)($data['type'] ?? 'Numeric');
            $high = trim((string)($data['high_value'] ?? ''));
            $low = trim((string)($data['low_value'] ?? ''));
            $flag = (string)($data['flag_color'] ?? '');
            $dot = (string)($data['dot_color'] ?? '');
            $icon = (string)($data['icon'] ?? '');
            if ($name === '' || mb_strlen($name) > 50 || !preg_match('/^[A-Za-z0-9 _\-]+$/', $name)) json_response(['error' => 'Range name is required, max 50 characters, and may contain only letters, numbers, spaces, underscore, and dash.'], 422);
            if (!in_array($type, ['Boolean', 'Numeric', 'List', 'Text'], true) || $high === '' || $low === '') json_response(['error' => 'Range type, high value, and low value are required.'], 422);
            if (!in_array($flag, $colors, true) || !in_array($dot, $colors, true) || !in_array($icon, $icons, true)) json_response(['error' => 'Invalid range color or icon.'], 422);
            return [$name, $type, $high, $low, $flag, $dot, $icon];
        };
        $indicatorLookup = static function (int $id) use ($ownerClause, $ownerParams): ?array {
            $stmt = db()->prepare("SELECT i.* FROM indicators i WHERE i.id = ?$ownerClause");
            $stmt->execute(array_merge([$id], $ownerParams));
            return $stmt->fetch() ?: null;
        };
        $withRanges = static function (array $item): array {
            $ranges = db()->prepare('SELECT id, indicator_id, name, type, high_value, low_value, flag_color, dot_color, icon FROM indicator_ranges WHERE indicator_id = ? ORDER BY id ASC');
            $ranges->execute([(int)$item['id']]);
            $item['ranges'] = $ranges->fetchAll();
            return $item;
        };
        if ($method === 'GET' && !$indicatorId && !$parentIndicatorId && !$rangeId) {
            $q = trim((string)($_GET['q'] ?? ''));
            $where = $user['user_type'] === 'administrator' ? '1=1' : 'i.owner_id = ?';
            $params = $user['user_type'] === 'administrator' ? [] : [owner_id_for($user)];
            if ($q !== '') { $where .= ' AND (i.name LIKE ? OR i.description LIKE ?)'; $params[] = "%$q%"; $params[] = "%$q%"; }
            $sort = strtolower((string)($_GET['sort'] ?? 'name')) === 'description' ? 'i.description' : 'i.name';
            $direction = strtolower((string)($_GET['direction'] ?? 'asc')) === 'desc' ? 'DESC' : 'ASC';
            $stmt = db()->prepare("SELECT i.id, i.owner_id, i.name, i.description, i.created_at FROM indicators i WHERE $where ORDER BY $sort $direction, i.id ASC");
            $stmt->execute($params);
            json_response(['items' => array_map($withRanges, $stmt->fetchAll())]);
        }
        if ($method === 'GET' && $indicatorId) {
            $item = $indicatorLookup($indicatorId);
            if (!$item) json_response(['error' => 'Indicator not found or not owned by you.'], 404);
            json_response(['item' => $withRanges($item)]);
        }
        if ($method === 'POST' && !$indicatorId && !$parentIndicatorId && !$rangeId) {
            $data = input();
            $name = trim((string)($data['name'] ?? '')); $description = trim((string)($data['description'] ?? ''));
            if ($name === '' || mb_strlen($name) > 100 || !preg_match('/^[A-Za-z0-9 _()\-]+$/', $name)) json_response(['error' => 'Name is required, max 100 characters, and may contain only letters, numbers, spaces, underscore, dash, and parentheses.'], 422);
            if ($description === '' || mb_strlen($description) > 200 || !preg_match('/^[A-Za-z0-9 _()\-.,:;]+$/', $description)) json_response(['error' => 'Description is required, max 200 characters, and may contain only letters, numbers, spaces, underscore, dash, parentheses, period, comma, colon, and semicolon.'], 422);
            $stmt = db()->prepare('INSERT INTO indicators (owner_id, name, description) VALUES (?, ?, ?)');
            $stmt->execute([owner_id_for($user), $name, $description]);
            $created = $indicatorLookup((int)db()->lastInsertId());
            json_response(['item' => $withRanges($created)], 201);
        }
        if ($method === 'PUT' && $indicatorId) {
            $existing = $indicatorLookup($indicatorId);
            if (!$existing) json_response(['error' => 'Indicator not found or not owned by you.'], 404);
            $data = input(); $name = trim((string)($data['name'] ?? '')); $description = trim((string)($data['description'] ?? ''));
            if ($name === '' || mb_strlen($name) > 100 || !preg_match('/^[A-Za-z0-9 _()\-]+$/', $name) || $description === '' || mb_strlen($description) > 200 || !preg_match('/^[A-Za-z0-9 _()\-.,:;]+$/', $description)) json_response(['error' => 'Enter a valid indicator name and description.'], 422);
            db()->prepare('UPDATE indicators SET name = ?, description = ? WHERE id = ?')->execute([$name, $description, $indicatorId]);
            $updated = $indicatorLookup($indicatorId);
            json_response(['item' => $withRanges($updated)]);
        }
        if ($method === 'DELETE' && $indicatorId) {
            if (!$indicatorLookup($indicatorId)) json_response(['error' => 'Indicator not found or not owned by you.'], 404);
            db()->prepare('DELETE FROM indicators WHERE id = ?')->execute([$indicatorId]);
            json_response(['ok' => true]);
        }
        if ($parentIndicatorId) {
            if (!$indicatorLookup($parentIndicatorId)) json_response(['error' => 'Indicator not found or not owned by you.'], 404);
            if ($method === 'POST') {
                [$name, $type, $high, $low, $flag, $dot, $icon] = $rangeValidate(input());
                $stmt = db()->prepare('INSERT INTO indicator_ranges (indicator_id, name, type, high_value, low_value, flag_color, dot_color, icon) VALUES (?, ?, ?, ?, ?, ?, ?, ?)');
                $stmt->execute([$parentIndicatorId, $name, $type, $high, $low, $flag, $dot, $icon]);
                $saved = db()->prepare('SELECT id, indicator_id, name, type, high_value, low_value, flag_color, dot_color, icon FROM indicator_ranges WHERE id = ?'); $saved->execute([(int)db()->lastInsertId()]);
                json_response(['item' => $saved->fetch()], 201);
            }
        }
        if ($rangeId) {
            $lookup = db()->prepare("SELECT r.* FROM indicator_ranges r JOIN indicators i ON i.id = r.indicator_id WHERE r.id = ?$ownerClause");
            $lookup->execute(array_merge([$rangeId], $ownerParams));
            $existing = $lookup->fetch();
            if (!$existing) json_response(['error' => 'Indicator range not found or not owned by you.'], 404);
            if ($method === 'PUT') {
                [$name, $type, $high, $low, $flag, $dot, $icon] = $rangeValidate(input());
                db()->prepare('UPDATE indicator_ranges SET name = ?, type = ?, high_value = ?, low_value = ?, flag_color = ?, dot_color = ?, icon = ? WHERE id = ?')->execute([$name, $type, $high, $low, $flag, $dot, $icon, $rangeId]);
                $saved = db()->prepare('SELECT id, indicator_id, name, type, high_value, low_value, flag_color, dot_color, icon FROM indicator_ranges WHERE id = ?'); $saved->execute([$rangeId]);
                json_response(['item' => $saved->fetch()]);
            }
            if ($method === 'DELETE') { db()->prepare('DELETE FROM indicator_ranges WHERE id = ?')->execute([$rangeId]); json_response(['ok' => true]); }
        }
    }
    if ($path === 'api/notes' || preg_match('#^api/notes/(\d+)$#', $path, $noteMatch)) {
        $user = current_user();
        if (!$user) json_response(['error' => 'Login required.'], 401);
        $noteId = isset($noteMatch[1]) ? (int)$noteMatch[1] : 0;
        $scope = $user['user_type'] === 'administrator' ? '' : ' AND owner_id = ?';
        $scopeParams = $user['user_type'] === 'administrator' ? [] : [owner_id_for($user)];
        $validate = static function (array $data): array {
            $name = trim((string)($data['name'] ?? ''));
            $text = (string)($data['note_text'] ?? '');
            $background = trim((string)($data['background_color'] ?? ''));
            $colspan = filter_var($data['colspan'] ?? 0, FILTER_VALIDATE_INT);
            $rowspan = filter_var($data['rowspan'] ?? 0, FILTER_VALIDATE_INT);
            if ($name === '' || !preg_match('/^[A-Za-z0-9 \-;]{1,50}$/', $name)) json_response(['error' => 'Name is required and may contain only letters, numbers, spaces, dashes, hyphens, and semicolons (max 50 characters).'], 422);
            if (mb_strlen($text) > 250) json_response(['error' => 'Text must not exceed 250 characters.'], 422);
            if (mb_strlen($background) > 25) json_response(['error' => 'Background Color must not exceed 25 characters.'], 422);
            if ($colspan === false || $colspan < 0 || $rowspan === false || $rowspan < 0) json_response(['error' => 'Colspan and Rowspan must be zero or greater.'], 422);
            return [$name, $text, $background, $colspan, $rowspan];
        };
        if ($method === 'GET' && !$noteId) {
            $q = trim((string)($_GET['q'] ?? '')); $where = $user['user_type'] === 'administrator' ? '1=1' : 'owner_id = ?'; $params = $user['user_type'] === 'administrator' ? [] : [owner_id_for($user)];
            if ($q !== '') { $where .= ' AND (name LIKE ? OR note_text LIKE ?)'; $params[] = "%$q%"; $params[] = "%$q%"; }
            $sort = strtolower((string)($_GET['sort'] ?? 'name')) === 'created_at' ? 'created_at' : 'name'; $direction = strtolower((string)($_GET['direction'] ?? 'asc')) === 'desc' ? 'DESC' : 'ASC';
            $stmt = db()->prepare("SELECT id, owner_id, name, note_text, background_color, colspan, rowspan, created_at FROM notes WHERE $where ORDER BY $sort $direction, id ASC"); $stmt->execute($params); json_response(['items' => $stmt->fetchAll()]);
        }
        if ($method === 'POST' && !$noteId) { [$name, $text, $background, $colspan, $rowspan] = $validate(input()); $stmt = db()->prepare('INSERT INTO notes (owner_id, name, note_text, background_color, colspan, rowspan) VALUES (?, ?, ?, ?, ?, ?)'); $stmt->execute([owner_id_for($user), $name, $text, $background, $colspan, $rowspan]); json_response(['item' => ['id' => (int)db()->lastInsertId(), 'name' => $name, 'note_text' => $text, 'background_color' => $background, 'colspan' => $colspan, 'rowspan' => $rowspan]], 201); }
        if (!$noteId) json_response(['error' => 'Not found.'], 404);
        $lookup = db()->prepare("SELECT * FROM notes WHERE id = ?$scope"); $lookup->execute(array_merge([$noteId], $scopeParams)); if (!$lookup->fetch()) json_response(['error' => 'Note not found or not owned by you.'], 404);
        if ($method === 'PUT') { [$name, $text, $background, $colspan, $rowspan] = $validate(input()); db()->prepare('UPDATE notes SET name = ?, note_text = ?, background_color = ?, colspan = ?, rowspan = ? WHERE id = ?')->execute([$name, $text, $background, $colspan, $rowspan, $noteId]); json_response(['ok' => true]); }
        if ($method === 'DELETE') { db()->prepare('DELETE FROM notes WHERE id = ?')->execute([$noteId]); json_response(['ok' => true]); }
    }
    if (preg_match('#^api/panels/(\d+)/datapoints$#', $path, $panelDatapointsMatch) || preg_match('#^api/panel-datapoints/(\d+)$#', $path, $panelDatapointDeleteMatch)) {
        $user = current_user();
        if (!$user) json_response(['error' => 'Login required.'], 401);
        $panelId = isset($panelDatapointsMatch[1]) ? (int)$panelDatapointsMatch[1] : 0;
        $slotId = isset($panelDatapointDeleteMatch[1]) ? (int)$panelDatapointDeleteMatch[1] : 0;
        if ($slotId > 0) {
            $slot = db()->prepare('SELECT pd.id, p.owner_id FROM panel_elements pd JOIN panels p ON p.id = pd.panel_id WHERE pd.id = ?');
            $slot->execute([$slotId]);
            $existingSlot = $slot->fetch();
            if (!$existingSlot || ($user['user_type'] !== 'administrator' && (int)$existingSlot['owner_id'] !== owner_id_for($user))) json_response(['error' => 'Panel datapoint not found or not owned by you.'], 404);
            if ($method !== 'DELETE') json_response(['error' => 'Method not allowed.'], 405);
            db()->prepare('DELETE FROM panel_elements WHERE id = ?')->execute([$slotId]);
            json_response(['ok' => true]);
        }
        $panel = db()->prepare('SELECT * FROM panels WHERE id = ?');
        $panel->execute([$panelId]);
        $panelRow = $panel->fetch();
        if (!$panelRow || ($user['user_type'] !== 'administrator' && (int)$panelRow['owner_id'] !== owner_id_for($user))) json_response(['error' => 'Panel not found or not owned by you.'], 404);
        if ($method === 'GET') {
            $stmt = db()->prepare("SELECT pd.id, pd.panel_id, pd.`row_number`, pd.`column_number`, pd.datapoint_id, pd.note_id, d.name AS datapoint_name, n.note_text, n.background_color AS note_background_color, d.unit, pd.display_name, pd.show_value, pd.show_indicators, pd.colspan, pd.rowspan, CASE WHEN pd.note_id IS NOT NULL THEN 'Note' ELSE 'Datapoint' END AS element_type FROM panel_elements pd LEFT JOIN datapoints d ON d.id = pd.datapoint_id LEFT JOIN notes n ON n.id = pd.note_id WHERE pd.panel_id = ? ORDER BY pd.`row_number`, pd.`column_number`");
            $stmt->execute([$panelId]);
            json_response(['items' => $stmt->fetchAll()]);
        }
        if ($method === 'POST') {
            $data = input();
            $row = filter_var($data['row_number'] ?? null, FILTER_VALIDATE_INT);
            $column = filter_var($data['column_number'] ?? null, FILTER_VALIDATE_INT);
            $datapointId = filter_var($data['datapoint_id'] ?? null, FILTER_VALIDATE_INT);
            $noteId = filter_var($data['note_id'] ?? null, FILTER_VALIDATE_INT);
            $displayName = trim((string)($data['display_name'] ?? ''));
            if ($row === false || $row < 1 || $row > (int)$panelRow['max_rows'] || $column === false || $column < 1 || $column > (int)$panelRow['max_columns']) json_response(['error' => 'The selected tile is outside the panel dimensions.'], 422);
            if (($datapointId === false || $datapointId < 1) && ($noteId === false || $noteId < 1)) json_response(['error' => 'An active Datapoint or Note is required.'], 422);
            if ($datapointId !== false && $datapointId > 0 && $noteId !== false && $noteId > 0) json_response(['error' => 'Select either a Datapoint or a Note, not both.'], 422);
            if ($displayName === '' || mb_strlen($displayName) > 100 || !preg_match('/^[A-Za-z0-9 _()\-]+$/', $displayName)) json_response(['error' => 'Name is required, max 100 characters, and may contain only letters, numbers, spaces, underscore, dash, and parentheses.'], 422);
            $colspan = max(1, (int)($data['colspan'] ?? 1)); $rowspan = max(1, (int)($data['rowspan'] ?? 1));
            if ($datapointId !== false && $datapointId > 0) {
                $datapoint = db()->prepare("SELECT id, name FROM datapoints WHERE id = ? AND status = 'active' AND (owner_id = ? OR ? = 'administrator')");
                $datapoint->execute([$datapointId, owner_id_for($user), $user['user_type']]);
                if (!$datapoint->fetch()) json_response(['error' => 'The selected Datapoint is not active or is not available to you.'], 422);
                $noteId = null; $colspan = 1; $rowspan = 1;
            } else {
                $note = db()->prepare("SELECT id, name, colspan, rowspan FROM notes WHERE id = ? AND (owner_id = ? OR ? = 'administrator')");
                $note->execute([$noteId, owner_id_for($user), $user['user_type']]); $noteRow = $note->fetch();
                if (!$noteRow) json_response(['error' => 'The selected Note is not available to you.'], 422);
                $datapointId = null; $colspan = max(1, (int)$noteRow['colspan']); $rowspan = max(1, (int)$noteRow['rowspan']);
            }
            if ($column + $colspan - 1 > (int)$panelRow['max_columns'] || $row + $rowspan - 1 > (int)$panelRow['max_rows']) json_response(['error' => 'The element span exceeds the panel dimensions.'], 422);
            $stmt = db()->prepare('INSERT INTO panel_elements (panel_id, datapoint_id, note_id, `row_number`, `column_number`, display_name, show_value, show_indicators, colspan, rowspan) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?) ON DUPLICATE KEY UPDATE datapoint_id = VALUES(datapoint_id), note_id = VALUES(note_id), display_name = VALUES(display_name), show_value = VALUES(show_value), show_indicators = VALUES(show_indicators), colspan = VALUES(colspan), rowspan = VALUES(rowspan)');
            $stmt->execute([$panelId, $datapointId, $noteId, $row, $column, $displayName, !empty($data['show_value']) ? 1 : 0, !empty($data['show_indicators']) ? 1 : 0, $colspan, $rowspan]);
            $saved = db()->prepare("SELECT pe.id, pe.panel_id, pe.`row_number`, pe.`column_number`, pe.datapoint_id, pe.note_id, d.name AS datapoint_name, n.note_text, n.background_color AS note_background_color, d.unit, pe.display_name, pe.show_value, pe.show_indicators, pe.colspan, pe.rowspan, CASE WHEN pe.note_id IS NOT NULL THEN 'Note' ELSE 'Datapoint' END AS element_type FROM panel_elements pe LEFT JOIN datapoints d ON d.id = pe.datapoint_id LEFT JOIN notes n ON n.id = pe.note_id WHERE pe.panel_id = ? AND pe.`row_number` = ? AND pe.`column_number` = ?");
            $saved->execute([$panelId, $row, $column]);
            json_response(['item' => $saved->fetch()]);
        }
    }
    if ($path === 'api/dashboards' || preg_match('#^api/dashboards/(\d+)$#', $path, $dashboardMatch) || $path === 'api/public-dashboard') {
        $isPublicDashboardRequest = $path === 'api/public-dashboard';
        $user = $isPublicDashboardRequest ? null : current_user();
        if (!$isPublicDashboardRequest && !$user) json_response(['error' => 'Login required.'], 401);
        $dashboardId = isset($dashboardMatch[1]) ? (int)$dashboardMatch[1] : 0;
        $scope = $isPublicDashboardRequest ? '' : ($user['user_type'] === 'administrator' ? '' : ' AND d.owner_id = ?');
        $scopeParams = $isPublicDashboardRequest ? [] : ($user['user_type'] === 'administrator' ? [] : [owner_id_for($user)]);

        $panelView = static function (int $panelId, ?int $publicOwnerId = null) use ($user): ?array {
            $panel = db()->prepare('SELECT id, owner_id, name, description, status, max_rows, max_columns, show_statistics FROM panels WHERE id = ?');
            $panel->execute([$panelId]);
            $panelRow = $panel->fetch();
            if (!$panelRow || ($publicOwnerId !== null && (int)$panelRow['owner_id'] !== $publicOwnerId) || ($publicOwnerId === null && $user['user_type'] !== 'administrator' && (int)$panelRow['owner_id'] !== owner_id_for($user))) return null;
            $slots = db()->prepare("SELECT pe.id, pe.panel_id, pe.`row_number`, pe.`column_number`, pe.datapoint_id, pe.note_id, pe.display_name, pe.show_value, pe.show_indicators, pe.colspan, pe.rowspan, d.name AS datapoint_name, d.unit, d.device_id, d.telemetry_key, d.indicator_id, d.enable_indicator, d.enable_graph_history, d.last_indicator_range_name, CAST(d.notification_count AS UNSIGNED) AS notification_count, CAST(d.show_notification_icon AS UNSIGNED) AS show_notification_icon, n.note_text, n.background_color AS note_background_color, CASE WHEN pe.note_id IS NOT NULL THEN 'Note' ELSE 'Datapoint' END AS element_type, CASE WHEN pe.note_id IS NOT NULL THEN 'Note' WHEN dev.operational_status = 'Manual' THEN 'Manual' WHEN dp.id IS NULL OR dev.last_seen_at IS NULL THEN 'Unknown' WHEN TIMESTAMPDIFF(MINUTE, dev.last_seen_at, UTC_TIMESTAMP()) > dp.operational_status_change_max_time THEN 'Offline' ELSE 'Online' END AS device_operational_status FROM panel_elements pe LEFT JOIN datapoints d ON d.id = pe.datapoint_id LEFT JOIN devices dev ON dev.id = d.device_id LEFT JOIN notes n ON n.id = pe.note_id LEFT JOIN device_profiles dp ON dp.id = dev.alertcat_device_profile_id WHERE pe.panel_id = ? ORDER BY pe.`row_number`, pe.`column_number`");
            $slots->execute([$panelId]);
            $latest = db()->prepare('SELECT decoded_payload_json, COALESCE(chirpstack_time, received_at) AS telemetry_timestamp FROM device_telemetry WHERE device_id = ? AND decoded_payload_json IS NOT NULL ORDER BY received_at DESC, id DESC LIMIT 1');
            $ranges = db()->prepare('SELECT name, type, high_value, low_value, flag_color, dot_color, icon FROM indicator_ranges WHERE indicator_id = ? ORDER BY id ASC');
            $items = [];
            foreach ($slots->fetchAll() as $slot) {
                if (!empty($slot['note_id'])) {
                    $slot['current_value'] = (string)($slot['note_text'] ?? '');
                    $slot['telemetry_timestamp'] = '';
                    $slot['indicator_flag_color'] = '';
                    $slot['indicator_dot_color'] = '';
                    $slot['indicator_icon'] = '';
                    $slot['indicator_range_name'] = '';
                    $slot['device_operational_status'] = 'Note';
                    $items[] = $slot;
                    continue;
                }
                $latest->execute([(int)$slot['device_id']]);
                $latestRow = $latest->fetch() ?: [];
                $decoded = json_decode((string)($latestRow['decoded_payload_json'] ?? ''), true);
                $value = $decoded;
                foreach (explode('.', (string)$slot['telemetry_key']) as $key) {
                    if (!is_array($value) || !array_key_exists($key, $value)) { $value = null; break; }
                    $value = $value[$key];
                }
                $slot['current_value'] = is_scalar($value) ? (string)$value : ($value === null ? '' : (string)json_encode($value));
                $slot['telemetry_timestamp'] = (string)($latestRow['telemetry_timestamp'] ?? '');
                $slot['device_operational_status'] = (string)($slot['device_operational_status'] ?? 'Unknown');
                $slot['indicator_flag_color'] = '';
                $slot['indicator_dot_color'] = '';
                $slot['indicator_icon'] = '';
                $slot['indicator_range_name'] = '';
                if (!empty($slot['enable_indicator']) && !empty($slot['indicator_id'])) {
                    $ranges->execute([(int)$slot['indicator_id']]);
                    $indicatorRanges = $ranges->fetchAll();
                    $status = strtolower(trim((string)$slot['device_operational_status']));
                    $statusRangeName = $status === 'offline' ? 'Offline' : ($status === 'unknown' ? 'Unknown' : null);
                    $selectedRange = null;
                    if ($statusRangeName !== null) {
                        foreach ($indicatorRanges as $range) {
                            if (strcasecmp((string)$range['name'], $statusRangeName) === 0) {
                                $selectedRange = $range;
                                break;
                            }
                        }
                    }
                    if ($selectedRange === null && $slot['current_value'] !== '') foreach ($indicatorRanges as $range) {
                        $current = trim((string)$slot['current_value']);
                        $low = trim((string)$range['low_value']);
                        $high = trim((string)$range['high_value']);
                        $matches = false;
                        if ($range['type'] === 'Numeric' && is_numeric($current) && is_numeric($low) && is_numeric($high)) {
                            $number = (float)$current;
                            $lower = min((float)$low, (float)$high);
                            $upper = max((float)$low, (float)$high);
                            $matches = $number >= $lower && $number <= $upper;
                        } else {
                            $matches = strcasecmp($current, $low) === 0 || strcasecmp($current, $high) === 0;
                        }
                        if ($matches) {
                            $selectedRange = $range;
                            break;
                        }
                    }
                    if ($selectedRange !== null) {
                        $slot['indicator_range_name'] = (string)$selectedRange['name'];
                        $slot['indicator_flag_color'] = (string)$selectedRange['flag_color'];
                        $slot['indicator_dot_color'] = (string)$selectedRange['dot_color'];
                        $slot['indicator_icon'] = (string)$selectedRange['icon'];
                    }
                }
                unset($slot['device_id'], $slot['telemetry_key']);
                $items[] = $slot;
            }
            $panelRow['datapoints'] = $items;
            return $panelRow;
        };

        if ($isPublicDashboardRequest) {
            if ($method !== 'GET') json_response(['error' => 'Method not allowed.'], 405);
            $slug = trim((string)($_GET['slug'] ?? ''));
            if ($slug === '' || !preg_match('/^[A-Za-z0-9-]{1,50}$/', $slug)) json_response(['error' => 'Invalid dashboard slug.'], 422);
            $public = db()->prepare("SELECT d.id, d.owner_id, d.name, d.is_default, d.status, d.update_interval, d.hide_panel_description, d.show_datapoint_timestamp, d.show_indicators, d.show_datapoint_value, d.show_datapoint_indicator_range_name, d.is_public, d.slug, d.created_at FROM dashboards d WHERE d.slug = ? AND d.is_public = 1 AND d.status = 'active' LIMIT 1");
            $public->execute([$slug]);
            $dashboard = $public->fetch();
            if (!$dashboard) json_response(['error' => 'Public dashboard not found.'], 404);
            $panelStmt = db()->prepare('SELECT dp.panel_id, dp.display_order FROM dashboard_panels dp WHERE dp.dashboard_id = ? ORDER BY dp.display_order, dp.id');
            $panelStmt->execute([(int)$dashboard['id']]);
            $panels = [];
            foreach ($panelStmt->fetchAll() as $assignment) {
                $panel = $panelView((int)$assignment['panel_id'], (int)$dashboard['owner_id']);
                if ($panel !== null) { $panel['display_order'] = (int)$assignment['display_order']; $panels[] = $panel; }
            }
            $dashboard['panels'] = $panels;
            json_response(['item' => $dashboard]);
        }

        if ($method === 'GET') {
            $where = $user['user_type'] === 'administrator' ? '1=1' : 'd.owner_id = ?';
            $params = $scopeParams;
            if ($dashboardId > 0) { $where .= ' AND d.id = ?'; $params[] = $dashboardId; }
            $stmt = db()->prepare("SELECT d.id, d.owner_id, d.name, d.is_default, d.status, d.update_interval, d.hide_panel_description, d.show_datapoint_timestamp, d.show_indicators, d.show_datapoint_value, d.show_datapoint_indicator_range_name, d.is_public, d.slug, d.created_at FROM dashboards d WHERE $where ORDER BY d.is_default DESC, d.created_at ASC, d.id ASC");
            $stmt->execute($params);
            $dashboards = [];
            $panelStmt = db()->prepare('SELECT dp.panel_id, dp.display_order FROM dashboard_panels dp WHERE dp.dashboard_id = ? ORDER BY dp.display_order, dp.id');
            foreach ($stmt->fetchAll() as $dashboard) {
                $panelStmt->execute([(int)$dashboard['id']]);
                $panels = [];
                foreach ($panelStmt->fetchAll() as $assignment) {
                    $panel = $panelView((int)$assignment['panel_id']);
                    if ($panel !== null) { $panel['display_order'] = (int)$assignment['display_order']; $panels[] = $panel; }
                }
                $dashboard['panels'] = $panels;
                $dashboards[] = $dashboard;
            }
            json_response(['items' => $dashboards]);
        }

        if ($method === 'POST' && !$dashboardId) {
            $data = input();
            $name = trim((string)($data['name'] ?? ''));
            $status = strtolower((string)($data['status'] ?? 'active'));
            $isDefault = !empty($data['is_default']) ? 1 : 0;
            $updateInterval = filter_var($data['update_interval'] ?? 180, FILTER_VALIDATE_INT);
            $hidePanelDescription = array_key_exists('hide_panel_description', $data) ? (!empty($data['hide_panel_description']) ? 1 : 0) : 1;
            $showDatapointTimestamp = array_key_exists('show_datapoint_timestamp', $data) ? (!empty($data['show_datapoint_timestamp']) ? 1 : 0) : 1;
            $showIndicators = array_key_exists('show_indicators', $data) ? (!empty($data['show_indicators']) ? 1 : 0) : 1;
            $showDatapointValue = array_key_exists('show_datapoint_value', $data) ? (!empty($data['show_datapoint_value']) ? 1 : 0) : 1;
            $showDatapointIndicatorRangeName = array_key_exists('show_datapoint_indicator_range_name', $data) ? (!empty($data['show_datapoint_indicator_range_name']) ? 1 : 0) : 0;
            $isPublic = !empty($data['is_public']) ? 1 : 0;
            $slug = strtolower(trim((string)($data['slug'] ?? '')));
            $panelIds = is_array($data['panel_ids'] ?? null) ? array_values(array_unique(array_map('intval', $data['panel_ids']))) : [];
            if ($name === '' || mb_strlen($name) > 100 || !preg_match('/^[A-Za-z0-9 _()\-]+$/', $name)) json_response(['error' => 'Name is required, max 100 characters, and may contain only letters, numbers, spaces, underscore, dash, and parentheses.'], 422);
            if (!in_array($status, ['active', 'inactive'], true)) json_response(['error' => 'Invalid dashboard status.'], 422);
            if ($updateInterval === false || $updateInterval < 60) json_response(['error' => 'Update Interval is required and must be at least 60 seconds.'], 422);
            if ($isPublic && ($slug === '' || mb_strlen($slug) > 50 || !preg_match('/^[a-z0-9-]+$/', $slug))) json_response(['error' => 'Slug is required when Public is enabled and may contain only letters, numbers, and hyphens, up to 50 characters.'], 422);
            if (!$isPublic) $slug = $slug !== '' ? $slug : null;
            if ($panelIds !== []) {
                $placeholders = implode(',', array_fill(0, count($panelIds), '?'));
                $panelParams = $panelIds;
                $panelWhere = "id IN ($placeholders) AND status = 'Active'";
                if ($user['user_type'] !== 'administrator') { $panelWhere .= ' AND owner_id = ?'; $panelParams[] = owner_id_for($user); }
                $check = db()->prepare("SELECT id FROM panels WHERE $panelWhere");
                $check->execute($panelParams);
                $validIds = array_map('intval', array_column($check->fetchAll(), 'id'));
                if (count($validIds) !== count($panelIds)) json_response(['error' => 'Each selected Panel must be active and available to you.'], 422);
            }
            $pdo = db();
            $pdo->beginTransaction();
            try {
                if ($isDefault) {
                    $clear = $pdo->prepare('UPDATE dashboards SET is_default = 0 WHERE owner_id = ?');
                    $clear->execute([owner_id_for($user)]);
                }
                $insert = $pdo->prepare('INSERT INTO dashboards (owner_id, name, is_default, status, update_interval, hide_panel_description, show_datapoint_timestamp, show_indicators, show_datapoint_value, show_datapoint_indicator_range_name, is_public, slug) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)');
                $insert->execute([owner_id_for($user), $name, $isDefault, $status, $updateInterval, $hidePanelDescription, $showDatapointTimestamp, $showIndicators, $showDatapointValue, $showDatapointIndicatorRangeName, $isPublic, $slug]);
                $newId = (int)$pdo->lastInsertId();
                $assign = $pdo->prepare('INSERT INTO dashboard_panels (dashboard_id, panel_id, display_order) VALUES (?, ?, ?)');
                foreach ($panelIds as $index => $panelId) $assign->execute([$newId, $panelId, $index + 1]);
                $pdo->commit();
            } catch (Throwable $e) {
                if ($pdo->inTransaction()) $pdo->rollBack();
                throw $e;
            }
            json_response(['ok' => true, 'id' => $newId], 201);
        }
        if ($method === 'PUT' && $dashboardId > 0) {
            $lookup = db()->prepare('SELECT * FROM dashboards WHERE id = ?');
            $lookup->execute([$dashboardId]);
            $existingDashboard = $lookup->fetch();
            if (!$existingDashboard || ($user['user_type'] !== 'administrator' && (int)$existingDashboard['owner_id'] !== owner_id_for($user))) json_response(['error' => 'Dashboard not found or not owned by you.'], 404);
            $data = input();
            $name = trim((string)($data['name'] ?? ''));
            $status = strtolower((string)($data['status'] ?? 'active'));
            $isDefault = !empty($data['is_default']) ? 1 : 0;
            $updateInterval = filter_var($data['update_interval'] ?? 180, FILTER_VALIDATE_INT);
            $hidePanelDescription = array_key_exists('hide_panel_description', $data) ? (!empty($data['hide_panel_description']) ? 1 : 0) : 1;
            $showDatapointTimestamp = array_key_exists('show_datapoint_timestamp', $data) ? (!empty($data['show_datapoint_timestamp']) ? 1 : 0) : 1;
            $showIndicators = array_key_exists('show_indicators', $data) ? (!empty($data['show_indicators']) ? 1 : 0) : 1;
            $showDatapointValue = array_key_exists('show_datapoint_value', $data) ? (!empty($data['show_datapoint_value']) ? 1 : 0) : 1;
            $showDatapointIndicatorRangeName = array_key_exists('show_datapoint_indicator_range_name', $data) ? (!empty($data['show_datapoint_indicator_range_name']) ? 1 : 0) : 0;
            $isPublic = !empty($data['is_public']) ? 1 : 0;
            $slug = strtolower(trim((string)($data['slug'] ?? '')));
            $panelIds = is_array($data['panel_ids'] ?? null) ? array_values(array_unique(array_map('intval', $data['panel_ids']))) : [];
            if ($name === '' || mb_strlen($name) > 100 || !preg_match('/^[A-Za-z0-9 _()\-]+$/', $name)) json_response(['error' => 'Name is required, max 100 characters, and may contain only letters, numbers, spaces, underscore, dash, and parentheses.'], 422);
            if (!in_array($status, ['active', 'inactive'], true)) json_response(['error' => 'Invalid dashboard status.'], 422);
            if ($updateInterval === false || $updateInterval < 60) json_response(['error' => 'Update Interval is required and must be at least 60 seconds.'], 422);
            if ($isPublic && ($slug === '' || mb_strlen($slug) > 50 || !preg_match('/^[a-z0-9-]+$/', $slug))) json_response(['error' => 'Slug is required when Public is enabled and may contain only letters, numbers, and hyphens, up to 50 characters.'], 422);
            if (!$isPublic) $slug = $slug !== '' ? $slug : null;
            if ($panelIds !== []) {
                $placeholders = implode(',', array_fill(0, count($panelIds), '?'));
                $panelParams = $panelIds;
                $panelWhere = "id IN ($placeholders) AND status = 'Active'";
                if ($user['user_type'] !== 'administrator') { $panelWhere .= ' AND owner_id = ?'; $panelParams[] = owner_id_for($user); }
                $check = db()->prepare("SELECT id FROM panels WHERE $panelWhere");
                $check->execute($panelParams);
                if (count(array_column($check->fetchAll(), 'id')) !== count($panelIds)) json_response(['error' => 'Each selected Panel must be active and available to you.'], 422);
            }
            $pdo = db();
            $pdo->beginTransaction();
            try {
                if ($isDefault) {
                    $clear = $pdo->prepare('UPDATE dashboards SET is_default = 0 WHERE owner_id = ?');
                    $clear->execute([(int)$existingDashboard['owner_id']]);
                }
                $update = $pdo->prepare('UPDATE dashboards SET name = ?, is_default = ?, status = ?, update_interval = ?, hide_panel_description = ?, show_datapoint_timestamp = ?, show_indicators = ?, show_datapoint_value = ?, show_datapoint_indicator_range_name = ?, is_public = ?, slug = ? WHERE id = ?');
                $update->execute([$name, $isDefault, $status, $updateInterval, $hidePanelDescription, $showDatapointTimestamp, $showIndicators, $showDatapointValue, $showDatapointIndicatorRangeName, $isPublic, $slug, $dashboardId]);
                $pdo->prepare('DELETE FROM dashboard_panels WHERE dashboard_id = ?')->execute([$dashboardId]);
                $assign = $pdo->prepare('INSERT INTO dashboard_panels (dashboard_id, panel_id, display_order) VALUES (?, ?, ?)');
                foreach ($panelIds as $index => $panelId) $assign->execute([$dashboardId, $panelId, $index + 1]);
                $pdo->commit();
            } catch (Throwable $e) {
                if ($pdo->inTransaction()) $pdo->rollBack();
                throw $e;
            }
            json_response(['ok' => true, 'id' => $dashboardId]);
        }
        if ($method === 'DELETE' && $dashboardId > 0) {
            $lookup = db()->prepare('SELECT owner_id FROM dashboards WHERE id = ?');
            $lookup->execute([$dashboardId]);
            $existingDashboard = $lookup->fetch();
            if (!$existingDashboard || ($user['user_type'] !== 'administrator' && (int)$existingDashboard['owner_id'] !== owner_id_for($user))) json_response(['error' => 'Dashboard not found or not owned by you.'], 404);
            db()->prepare('DELETE FROM dashboards WHERE id = ?')->execute([$dashboardId]);
            json_response(['ok' => true]);
        }
        json_response(['error' => 'Method not allowed.'], 405);
    }
    if ($path === 'api/device-profiles' || preg_match('#^api/device-profiles/(\d+)$#', $path, $profileMatch)) {
        $user = current_user();
        if (!$user) json_response(['error' => 'Login required.'], 401);
        $id = isset($profileMatch[1]) ? (int)$profileMatch[1] : 0;
        $validate = static function (array $data): array {
            $name = trim((string)($data['name'] ?? ''));
            $description = trim((string)($data['description'] ?? ''));
            $retention = filter_var($data['telemetry_retention_period'] ?? 7, FILTER_VALIDATE_INT);
            $maxTime = filter_var($data['operational_status_change_max_time'] ?? 30, FILTER_VALIDATE_INT);
            if ($name === '' || mb_strlen($name) > 160) json_response(['error' => 'Name is required and must not exceed 160 characters.'], 422);
            if (mb_strlen($description) > 2000) json_response(['error' => 'Description must not exceed 2000 characters.'], 422);
            if ($retention === false || $retention < 1) json_response(['error' => 'Telemetry Retention Period must be a positive whole number.'], 422);
            if ($maxTime === false || $maxTime < 1) json_response(['error' => 'Oper Status Change Max Time must be a positive whole number.'], 422);
            return [$name, $description !== '' ? $description : null, $retention, $maxTime];
        };
        if ($method === 'GET') {
            $q = trim((string)($_GET['q'] ?? ''));
            $where = $user['user_type'] === 'administrator' ? '1=1' : 'owner_id = ?';
            $params = $user['user_type'] === 'administrator' ? [] : [owner_id_for($user)];
            if ($q !== '') {
                $where .= ' AND (name LIKE ? OR description LIKE ?)';
                $params[] = "%$q%";
                $params[] = "%$q%";
            }
            $sorts = [
                'name' => 'name',
                'description' => 'description',
                'telemetry_retention_period' => 'telemetry_retention_period',
                'operational_status_change_max_time' => 'operational_status_change_max_time',
                'created_at' => 'created_at',
            ];
            $sort = $sorts[strtolower((string)($_GET['sort'] ?? 'name'))] ?? 'name';
            $direction = strtolower((string)($_GET['direction'] ?? 'asc')) === 'desc' ? 'DESC' : 'ASC';
            $stmt = db()->prepare("SELECT id, owner_id, name, description, telemetry_retention_period, operational_status_change_max_time, created_at FROM device_profiles WHERE $where ORDER BY $sort $direction, id ASC");
            $stmt->execute($params);
            json_response(['items' => $stmt->fetchAll()]);
        }
        if ($method === 'POST' && !$id) {
            [$name, $description, $retention, $maxTime] = $validate(input());
            $stmt = db()->prepare('INSERT INTO device_profiles (owner_id, name, description, telemetry_retention_period, operational_status_change_max_time) VALUES (?, ?, ?, ?, ?)');
            $stmt->execute([owner_id_for($user), $name, $description, $retention, $maxTime]);
            $id = (int)db()->lastInsertId();
            $created = db()->prepare('SELECT * FROM device_profiles WHERE id = ?');
            $created->execute([$id]);
            json_response(['item' => $created->fetch()], 201);
        }
        if (!$id) json_response(['error' => 'Not found.'], 404);
        $lookup = db()->prepare('SELECT * FROM device_profiles WHERE id = ?');
        $lookup->execute([$id]);
        $existing = $lookup->fetch();
        if (!$existing || ($user['user_type'] !== 'administrator' && (int)$existing['owner_id'] !== owner_id_for($user))) json_response(['error' => 'Device profile not found or not owned by you.'], 404);
        if ($method === 'DELETE') {
            $assigned = db()->prepare('SELECT COUNT(*) FROM devices WHERE alertcat_device_profile_id = ?');
            $assigned->execute([$id]);
            if ((int)$assigned->fetchColumn() > 0) json_response(['error' => 'This Device Profile cannot be deleted because it is assigned to one or more Devices.'], 422);
            db()->prepare('DELETE FROM device_profiles WHERE id = ?')->execute([$id]);
            json_response(['ok' => true]);
        }
        if ($method === 'PUT') {
            [$name, $description, $retention, $maxTime] = $validate(input());
            $stmt = db()->prepare('UPDATE device_profiles SET name = ?, description = ?, telemetry_retention_period = ?, operational_status_change_max_time = ? WHERE id = ?');
            $stmt->execute([$name, $description, $retention, $maxTime, $id]);
            $updated = db()->prepare('SELECT * FROM device_profiles WHERE id = ?');
            $updated->execute([$id]);
            json_response(['item' => $updated->fetch()]);
        }
    }
    if ($path === 'api/panels' || preg_match('#^api/panels/(\d+)$#', $path, $panelMatch)) {
        $user = current_user();
        if (!$user) json_response(['error' => 'Login required.'], 401);
        $id = isset($panelMatch[1]) ? (int)$panelMatch[1] : 0;
        $validate = static function (array $data): array {
            $name = trim((string)($data['name'] ?? ''));
            $description = trim((string)($data['description'] ?? ''));
            $status = (string)($data['status'] ?? 'Active');
            $maxRows = filter_var($data['max_rows'] ?? 1, FILTER_VALIDATE_INT);
            $maxColumns = filter_var($data['max_columns'] ?? 1, FILTER_VALIDATE_INT);
            $showStatistics = !empty($data['show_statistics']) ? 1 : 0;
            if ($name === '' || mb_strlen($name) > 100 || !preg_match('/^[A-Za-z0-9 _()\-]+$/', $name)) json_response(['error' => 'Name is required, max 100 characters, and may contain only letters, numbers, spaces, underscore, dash, and parentheses.'], 422);
            if (mb_strlen($description) > 200) json_response(['error' => 'Description must not exceed 200 characters.'], 422);
            if (!in_array($status, ['Active', 'Inactive'], true)) json_response(['error' => 'Invalid panel status.'], 422);
            if ($maxRows === false || $maxRows < 1 || $maxColumns === false || $maxColumns < 1) json_response(['error' => 'Max Rows and Max Columns must be positive whole numbers.'], 422);
            return [$name, $description !== '' ? $description : null, $status, $maxRows, $maxColumns, $showStatistics];
        };
        if ($method === 'GET' && !$id) {
            $q = trim((string)($_GET['q'] ?? ''));
            $where = $user['user_type'] === 'administrator' ? '1=1' : 'owner_id = ?';
            $params = $user['user_type'] === 'administrator' ? [] : [owner_id_for($user)];
            if ($q !== '') { $where .= ' AND (name LIKE ? OR description LIKE ?)'; $params[] = "%$q%"; $params[] = "%$q%"; }
            $sorts = ['name' => 'name', 'description' => 'description', 'status' => 'status', 'max_rows' => 'max_rows', 'max_columns' => 'max_columns'];
            $sort = $sorts[strtolower((string)($_GET['sort'] ?? 'name'))] ?? 'name';
            $direction = strtolower((string)($_GET['direction'] ?? 'asc')) === 'desc' ? 'DESC' : 'ASC';
            $stmt = db()->prepare("SELECT id, owner_id, name, description, status, max_rows, max_columns, show_statistics, created_at FROM panels WHERE $where ORDER BY $sort $direction, id ASC");
            $stmt->execute($params);
            json_response(['items' => $stmt->fetchAll()]);
        }
        if ($method === 'POST' && !$id) {
            [$name, $description, $status, $maxRows, $maxColumns, $showStatistics] = $validate(input());
            $stmt = db()->prepare('INSERT INTO panels (owner_id, name, description, status, max_rows, max_columns, show_statistics) VALUES (?, ?, ?, ?, ?, ?, ?)');
            $stmt->execute([owner_id_for($user), $name, $description, $status, $maxRows, $maxColumns, $showStatistics]);
            $id = (int)db()->lastInsertId();
            $created = db()->prepare('SELECT * FROM panels WHERE id = ?');
            $created->execute([$id]);
            json_response(['item' => $created->fetch()], 201);
        }
        if (!$id) json_response(['error' => 'Not found.'], 404);
        $lookup = db()->prepare('SELECT * FROM panels WHERE id = ?');
        $lookup->execute([$id]);
        $existing = $lookup->fetch();
        if (!$existing || ($user['user_type'] !== 'administrator' && (int)$existing['owner_id'] !== owner_id_for($user))) json_response(['error' => 'Panel not found or not owned by you.'], 404);
        if ($method === 'DELETE') {
            db()->prepare('DELETE FROM panels WHERE id = ?')->execute([$id]);
            json_response(['ok' => true]);
        }
        if ($method === 'PUT') {
            [$name, $description, $status, $maxRows, $maxColumns, $showStatistics] = $validate(input());
            $stmt = db()->prepare('UPDATE panels SET name = ?, description = ?, status = ?, max_rows = ?, max_columns = ?, show_statistics = ? WHERE id = ?');
            $stmt->execute([$name, $description, $status, $maxRows, $maxColumns, $showStatistics, $id]);
            $updated = db()->prepare('SELECT * FROM panels WHERE id = ?');
            $updated->execute([$id]);
            json_response(['item' => $updated->fetch()]);
        }
    }
    if (preg_match('#^api/(groups|locations|networks)/(\d+)/(devices|groups|locations)$#', $path, $match) && in_array($method, ['GET', 'POST'], true)) {
        $user = current_user();
        if (!$user) json_response(['error' => 'Login required.'], 401);
        $kind = $match[1]; $parentId = (int)$match[2]; $childKind = $match[3];
        $relations = [
            'groups:devices' => ['parent_table' => 'device_groups', 'parent_col' => 'device_group_id', 'child_table' => 'devices', 'child_col' => 'device_id', 'membership_table' => 'device_group_devices', 'membership_path' => 'group-devices'],
            'locations:groups' => ['parent_table' => 'locations', 'parent_col' => 'location_id', 'child_table' => 'device_groups', 'child_col' => 'device_group_id', 'membership_table' => 'location_device_groups', 'membership_path' => 'location-groups'],
            'networks:locations' => ['parent_table' => 'networks', 'parent_col' => 'network_id', 'child_table' => 'locations', 'child_col' => 'location_id', 'membership_table' => 'network_locations', 'membership_path' => 'network-locations'],
        ];
        $relation = $relations["$kind:$childKind"] ?? null;
        if (!$relation) json_response(['error' => 'Invalid relationship.'], 404);
        $ownerScope = $user['user_type'] === 'administrator' ? '' : ' AND owner_id = ?';
        $ownerParams = $user['user_type'] === 'administrator' ? [] : [owner_id_for($user)];
        $parent = db()->prepare("SELECT id FROM {$relation['parent_table']} WHERE id = ?$ownerScope");
        $parent->execute(array_merge([$parentId], $ownerParams));
        if (!$parent->fetch()) json_response(['error' => 'Parent entry not found or not owned by you.'], 404);
        if ($method === 'GET') {
            $members = db()->prepare("SELECT c.id, c.name, c.description, m.id AS membership_id FROM {$relation['child_table']} c JOIN {$relation['membership_table']} m ON m.{$relation['child_col']} = c.id WHERE m.{$relation['parent_col']} = ?$ownerScope ORDER BY c.name, c.id");
            $members->execute(array_merge([$parentId], $ownerParams));
            $available = db()->prepare("SELECT c.id, c.name, c.description FROM {$relation['child_table']} c WHERE 1=1$ownerScope AND NOT EXISTS (SELECT 1 FROM {$relation['membership_table']} m WHERE m.{$relation['parent_col']} = ? AND m.{$relation['child_col']} = c.id) ORDER BY c.name, c.id");
            $available->execute(array_merge($ownerParams, [$parentId]));
            json_response(['items' => $members->fetchAll(), 'available' => $available->fetchAll(), 'membership_path' => $relation['membership_path']]);
        }
        $childId = filter_var(input()['id'] ?? null, FILTER_VALIDATE_INT);
        if ($childId === false || $childId < 1) json_response(['error' => 'A valid entry is required.'], 422);
        $child = db()->prepare("SELECT id FROM {$relation['child_table']} WHERE id = ?$ownerScope");
        $child->execute(array_merge([$childId], $ownerParams));
        if (!$child->fetch()) json_response(['error' => 'Selected entry not found or not owned by you.'], 422);
        try {
            $insert = db()->prepare("INSERT INTO {$relation['membership_table']} ({$relation['parent_col']}, {$relation['child_col']}) VALUES (?, ?)");
            $insert->execute([$parentId, $childId]);
        } catch (PDOException $e) {
            if ((int)($e->errorInfo[1] ?? 0) === 1062) json_response(['error' => 'This entry is already assigned.'], 422);
            throw $e;
        }
        json_response(['ok' => true], 201);
    }
    if ($method === 'DELETE' && preg_match('#^api/(group-devices|location-groups|network-locations)/(\d+)$#', $path, $match)) {
        $user = current_user();
        if (!$user) json_response(['error' => 'Login required.'], 401);
        $relations = [
            'group-devices' => ['table' => 'device_group_devices', 'parent_table' => 'device_groups', 'parent_col' => 'device_group_id'],
            'location-groups' => ['table' => 'location_device_groups', 'parent_table' => 'locations', 'parent_col' => 'location_id'],
            'network-locations' => ['table' => 'network_locations', 'parent_table' => 'networks', 'parent_col' => 'network_id'],
        ];
        $relation = $relations[$match[1]];
        $scope = $user['user_type'] === 'administrator' ? '' : ' AND p.owner_id = ?';
        $params = [(int)$match[2]];
        if ($scope !== '') $params[] = owner_id_for($user);
        $stmt = db()->prepare("DELETE m FROM {$relation['table']} m JOIN {$relation['parent_table']} p ON p.id = m.{$relation['parent_col']} WHERE m.id = ?$scope");
        $stmt->execute($params);
        if ($stmt->rowCount() === 0) json_response(['error' => 'Relationship not found or not owned by you.'], 404);
        json_response(['ok' => true]);
    }
    if ($method === 'GET' && preg_match('#^api/(groups|locations|networks)$#', $path, $match)) {
        $user = current_user();
        if (!$user) json_response(['error' => 'Login required.'], 401);
        $table = ['groups' => 'device_groups', 'locations' => 'locations', 'networks' => 'networks'][$match[1]];
        $q = trim((string)($_GET['q'] ?? ''));
        $where = $user['user_type'] === 'administrator' ? '1=1' : 'owner_id = ?';
        $params = $user['user_type'] === 'administrator' ? [] : [owner_id_for($user)];
        if ($q !== '') { $where .= ' AND (name LIKE ? OR description LIKE ?)'; $params[] = "%$q%"; $params[] = "%$q%"; }
        $sort = strtolower((string)($_GET['sort'] ?? 'name')) === 'description' ? 'description' : 'name';
        $direction = strtolower((string)($_GET['direction'] ?? 'asc')) === 'desc' ? 'DESC' : 'ASC';
        $countSql = ['groups' => '(SELECT COUNT(*) FROM device_group_devices r WHERE r.device_group_id = t.id)', 'locations' => '(SELECT COUNT(*) FROM location_device_groups r WHERE r.location_id = t.id)', 'networks' => '(SELECT COUNT(*) FROM network_locations r WHERE r.network_id = t.id)'][$match[1]];
        $countAlias = ['groups' => 'device_count', 'locations' => 'device_group_count', 'networks' => 'device_location_count'][$match[1]];
        $stmt = db()->prepare("SELECT t.id, t.owner_id, t.name, t.description, t.created_at, $countSql AS $countAlias FROM $table t WHERE " . str_replace('owner_id', 't.owner_id', $where) . " ORDER BY t.$sort $direction, t.id ASC");
        $stmt->execute($params);
        json_response(['items' => $stmt->fetchAll()]);
    }
    if (preg_match('#^api/(groups|locations|networks)(?:/(\\d+))?$#', $path, $match) && in_array($method, ['POST', 'PUT', 'DELETE'], true)) {
        $user = current_user();
        if (!$user) json_response(['error' => 'Login required.'], 401);
        $table = ['groups' => 'device_groups', 'locations' => 'locations', 'networks' => 'networks'][$match[1]];
        $id = isset($match[2]) ? (int)$match[2] : 0;
        if ($method === 'POST' && !$id) {
            $data = input(); $name = trim((string)($data['name'] ?? ''));
            if ($name === '') json_response(['error' => 'Name is required.'], 422);
            $stmt = db()->prepare("INSERT INTO $table (owner_id, name, description) VALUES (?, ?, ?)");
            $stmt->execute([owner_id_for($user), $name, trim((string)($data['description'] ?? '')) ?: null]);
            json_response(['item' => ['id' => (int)db()->lastInsertId(), 'owner_id' => owner_id_for($user), 'name' => $name, 'description' => trim((string)($data['description'] ?? ''))]], 201);
        }
        $lookup = db()->prepare("SELECT * FROM $table WHERE id = ?"); $lookup->execute([$id]); $existing = $lookup->fetch();
        if (!$existing || ($user['user_type'] !== 'administrator' && (int)$existing['owner_id'] !== owner_id_for($user))) json_response(['error' => 'Entry not found or not owned by you.'], 404);
        if ($method === 'DELETE') { db()->prepare("DELETE FROM $table WHERE id = ?")->execute([$id]); json_response(['ok' => true]); }
        $data = input(); $name = trim((string)($data['name'] ?? ''));
        if ($name === '') json_response(['error' => 'Name is required.'], 422);
        $stmt = db()->prepare("UPDATE $table SET name = ?, description = ? WHERE id = ?");
        $stmt->execute([$name, trim((string)($data['description'] ?? '')) ?: null, $id]);
        json_response(['item' => ['id' => $id, 'owner_id' => (int)$existing['owner_id'], 'name' => $name, 'description' => trim((string)($data['description'] ?? ''))]]);
    }
    if ($path === 'api/alerts') {
        $user = current_user();
        if (!$user) json_response(['error' => 'Login required.'], 401);
        $where = $user['user_type'] === 'administrator' ? '1=1' : 'a.owner_id = ?';
        $params = $user['user_type'] === 'administrator' ? [] : [owner_id_for($user)];
        $q = trim((string)($_GET['q'] ?? ''));
        if ($method === 'GET') {
            if ($q !== '') {
                $where .= ' AND (a.device_name LIKE ? OR a.datapoint_name LIKE ?)';
                $params[] = "%$q%";
                $params[] = "%$q%";
            }
            $count = db()->prepare("SELECT COUNT(*) FROM alerts a WHERE $where");
            $count->execute($params);
            $total = (int)$count->fetchColumn();
            $perPage = 25;
            $page = max(1, (int)($_GET['page'] ?? 1));
            $offset = ($page - 1) * $perPage;
            $stmt = db()->prepare("SELECT a.id, a.triggered_at, a.device_name, CASE WHEN LOWER(a.event_name) = 'offline' THEN 'Offline' WHEN LOWER(a.event_name) = 'online' THEN 'Online' ELSE a.device_operational_status END AS device_operational_status, a.datapoint_name, a.datapoint_value, a.event_name, a.indicator_range_name, COALESCE(ir.flag_color, '') AS indicator_flag_color, COALESCE(ir.dot_color, '') AS indicator_dot_color, COALESCE(a.contact_group_names, '') AS contact_group_names FROM alerts a LEFT JOIN datapoints adp ON adp.id = a.datapoint_id LEFT JOIN indicator_ranges ir ON ir.indicator_id = adp.indicator_id AND ir.name = a.indicator_range_name WHERE $where ORDER BY a.triggered_at DESC, a.id DESC LIMIT $perPage OFFSET $offset");
            $stmt->execute($params);
            json_response(['items' => $stmt->fetchAll(), 'total' => $total, 'page' => $page, 'per_page' => $perPage, 'total_pages' => max(1, (int)ceil($total / $perPage))]);
        }
        if ($method === 'DELETE') {
            db()->prepare("DELETE a FROM alerts a WHERE $where")->execute($params);
            json_response(['ok' => true]);
        }
        json_response(['error' => 'Method not allowed.'], 405);
    }
    json_response(['error' => 'Not found.'], 404);
} catch (PDOException $e) {
    error_log($e->getMessage());
    json_response(['error' => 'Database operation failed.'], 500);
}
