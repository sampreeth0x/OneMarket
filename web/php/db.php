<?php
// Works on XAMPP out of the box (root, empty pw). On Ubuntu, deploy/ubuntu-setup.sh
// sets DB_USER/DB_PASS via Apache SetEnv in the vhost (see deploy/onemarketstartup.conf).
$conn = new mysqli('127.0.0.1', getenv('DB_USER') ?: 'root', getenv('DB_PASS') ?: '', 'shop');
if ($conn->connect_error) die('DB fail: ' . $conn->connect_error);