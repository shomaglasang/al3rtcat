<?php
declare(strict_types=1);
require __DIR__ . '/src/bootstrap.php';

$email = env('ADMIN_EMAIL', 'admin@alertcat.local');
$password = env('ADMIN_PASSWORD');
if (!$password || $password === 'provide-out-of-band') {
    fwrite(STDERR, "Set ADMIN_PASSWORD in backend/.env before seeding.\n");
    exit(1);
}
$stmt = db()->prepare('SELECT id FROM users WHERE email = ?');
$stmt->execute([$email]);
if ($stmt->fetchColumn()) { echo "Administrator already exists.\n"; exit; }
$stmt = db()->prepare("INSERT INTO users (email, fullname, password_hash, user_type, status, email_verified_at) VALUES (?, ?, ?, 'administrator', 'active', NOW())");
$stmt->execute([$email, 'Admin Alertcat', password_hash($password, PASSWORD_DEFAULT)]);
echo "Administrator seeded.\n";
