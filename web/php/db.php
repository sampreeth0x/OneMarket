<?php
$conn = new mysqli('localhost', 'root', '', 'shop');  // XAMPP MySQL: empty password
if ($conn->connect_error) die('DB fail: ' . $conn->connect_error);