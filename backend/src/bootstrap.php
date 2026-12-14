<?php
declare(strict_types=1);

function env(string $key, ?string $default = null): ?string
{
    static $loaded = false;
    static $values = [];
    if (!$loaded) {
        $file = dirname(__DIR__) . '/.env';
        if (is_readable($file)) {
            foreach (file($file, FILE_IGNORE_NEW_LINES | FILE_SKIP_EMPTY_LINES) as $line) {
                $line = trim($line);
                if ($line === '' || str_starts_with($line, '#') || !str_contains($line, '=')) continue;
                [$name, $value] = explode('=', $line, 2);
                $values[trim($name)] = trim($value, " \t\n\r\0\x0B\"");
            }
        }
        $loaded = true;
    }
    return $values[$key] ?? $_ENV[$key] ?? getenv($key) ?: $default;
}

function db(): PDO
{
    static $pdo;
    if ($pdo instanceof PDO) return $pdo;
    $dsn = sprintf('mysql:host=%s;port=%s;dbname=%s;charset=utf8mb4', env('DB_HOST', 'localhost'), env('DB_PORT', '3306'), env('DB_NAME', 'al3rtcat'));
    $pdo = new PDO($dsn, env('DB_USER', 'al3rtcat'), env('DB_PASSWORD', ''), [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
        PDO::ATTR_EMULATE_PREPARES => false,
    ]);
    return $pdo;
}

function json_response(array $body, int $status = 200): never
{
    http_response_code($status);
    header('Content-Type: application/json; charset=utf-8');
    echo json_encode($body, JSON_UNESCAPED_SLASHES);
    exit;
}

function input(): array
{
    $raw = file_get_contents('php://input') ?: '';
    $data = json_decode($raw, true);
    return is_array($data) ? $data : $_POST;
}

function user_payload(array $user): array
{
    unset($user['password_hash']);
    $user['role'] = $user['user_type'];
    return $user;
}

function current_user(): ?array
{
    if (session_status() !== PHP_SESSION_ACTIVE) session_start();
    $id = $_SESSION['user_id'] ?? null;
    if (!$id) return null;
    $stmt = db()->prepare('SELECT * FROM users WHERE id = ?');
    $stmt->execute([$id]);
    $user = $stmt->fetch();
    return $user ? user_payload($user) : null;
}

function require_admin(): array
{
    $user = current_user();
    if (!$user || $user['user_type'] !== 'administrator') json_response(['error' => 'Administrator access required.'], 403);
    return $user;
}

function system_setting_enabled(string $key, bool $default = false): bool
{
    try {
        $stmt = db()->prepare('SELECT setting_value FROM system_settings WHERE setting_key = ? LIMIT 1');
        $stmt->execute([$key]);
        $value = $stmt->fetchColumn();
        return $value === false ? $default : (int)$value === 1;
    } catch (Throwable $ignored) {
        return $default;
    }
}

function require_manage(): array
{
    $user = current_user();
    if (!$user || !in_array($user['user_type'], ['administrator', 'network_admin'], true)) {
        json_response(['error' => 'Administrator or Network Admin access required.'], 403);
    }
    return $user;
}

function owner_id_for(array $user): int
{
    return (int)(($user['user_type'] ?? '') === 'operator' && !empty($user['owner_id'])
        ? $user['owner_id']
        : ($user['id'] ?? 0));
}

function require_write_access(array $user): array
{
    if (($user['user_type'] ?? '') === 'operator' && ($user['operator_access'] ?? 'read_only') !== 'read_write') {
        json_response(['error' => 'Read-only operator accounts cannot add, edit, or delete entries.'], 403);
    }
    return $user;
}

function notification_config(): array
{
    static $config;
    if (is_array($config)) return $config;
    $path = env('ALERTCAT_NOTIFICATION_CONFIG', '/etc/alertcat/notification.conf');
    $fallback = dirname(__DIR__, 2) . '/configuration/alertcat/notification.conf';
    if (!is_readable($path) && is_readable($fallback)) $path = $fallback;
    $config = [];
    if (is_readable($path)) {
        foreach (file($path, FILE_IGNORE_NEW_LINES | FILE_SKIP_EMPTY_LINES) as $line) {
            $line = trim($line);
            if ($line === '' || str_starts_with($line, '#') || !str_contains($line, '=')) continue;
            [$key, $value] = explode('=', $line, 2);
            $config[trim($key)] = trim($value, " \t\n\r\0\x0B\"");
        }
    }
    foreach (['smtp_host', 'smtp_port', 'smtp_tls', 'smtp_authentication', 'smtp_username', 'smtp_password'] as $key) {
        $envKey = strtoupper($key);
        if (($value = getenv($envKey)) !== false && $value !== '') $config[$key] = $value;
    }
    return $config;
}

function smtp_read($socket): string
{
    $response = '';
    while (($line = fgets($socket, 515)) !== false) {
        $response .= $line;
        if (isset($line[3]) && $line[3] === ' ') break;
    }
    return $response;
}

function smtp_command($socket, string $command, int $expected): void
{
    fwrite($socket, $command . "\r\n");
    $response = smtp_read($socket);
    if ((int)substr($response, 0, 3) !== $expected) {
        throw new RuntimeException('SMTP command failed (' . trim($response) . ').');
    }
}

function send_email(string $to, string $subject, string $body): void
{
    $config = notification_config();
    $host = trim((string)($config['smtp_host'] ?? ''));
    $port = (int)($config['smtp_port'] ?? 587);
    $tls = filter_var($config['smtp_tls'] ?? true, FILTER_VALIDATE_BOOLEAN);
    $auth = filter_var($config['smtp_authentication'] ?? true, FILTER_VALIDATE_BOOLEAN);
    $username = (string)($config['smtp_username'] ?? '');
    $password = (string)($config['smtp_password'] ?? '');
    if ($host === '' || ($auth && $username === '')) throw new RuntimeException('SMTP is not configured.');
    $transport = ($tls && $port === 465 ? 'ssl://' : '') . $host;
    $socket = @stream_socket_client($transport . ':' . $port, $errno, $error, 15);
    if (!$socket) throw new RuntimeException('Unable to connect to SMTP server.');
    stream_set_timeout($socket, 15);
    try {
        smtp_read($socket);
        smtp_command($socket, 'EHLO alertcat', 250);
        if ($tls && $port !== 465) {
            smtp_command($socket, 'STARTTLS', 220);
            if (!stream_socket_enable_crypto($socket, true, STREAM_CRYPTO_METHOD_TLS_CLIENT)) throw new RuntimeException('Unable to start SMTP TLS.');
            smtp_command($socket, 'EHLO alertcat', 250);
        }
        if ($auth) {
            // Match the Go workers: SMTP AUTH PLAIN is supported by common
            // providers and avoids providers that reject AUTH LOGIN.
            smtp_command($socket, 'AUTH PLAIN ' . base64_encode("\0" . $username . "\0" . $password), 235);
        }
        smtp_command($socket, 'MAIL FROM:<' . $username . '>', 250);
        smtp_command($socket, 'RCPT TO:<' . $to . '>', 250);
        smtp_command($socket, 'DATA', 354);
        $headers = 'From: ' . $username . "\r\n" . 'To: ' . $to . "\r\n" . 'Subject: ' . str_replace(["\r", "\n"], '', $subject) . "\r\n" . 'Date: ' . date(DATE_RFC2822) . "\r\n" . 'Content-Type: text/plain; charset=UTF-8';
        $message = str_replace(["\r\n", "\r", "\n"], "\n", $headers . "\n\n" . $body);
        $message = preg_replace('/^\./m', '..', $message);
        fwrite($socket, str_replace("\n", "\r\n", $message) . "\r\n.\r\n");
        $response = smtp_read($socket);
        if ((int)substr($response, 0, 3) !== 250) throw new RuntimeException('SMTP message was rejected.');
        smtp_command($socket, 'QUIT', 221);
    } finally { fclose($socket); }
}

function html_response(string $title, string $message, int $status = 200): never
{
    http_response_code($status);
    header('Content-Type: text/html; charset=utf-8');
    echo '<!doctype html><meta charset="utf-8"><title>' . htmlspecialchars($title, ENT_QUOTES, 'UTF-8') . '</title><style>body{font:16px system-ui;max-width:680px;margin:12vh auto;padding:24px;color:#102a43}h1{font-size:28px}</style><h1>' . htmlspecialchars($title, ENT_QUOTES, 'UTF-8') . '</h1><p>' . nl2br(htmlspecialchars($message, ENT_QUOTES, 'UTF-8')) . '</p>';
    exit;
}
