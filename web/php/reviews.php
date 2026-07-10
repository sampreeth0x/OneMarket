<?php
require 'db.php';
header('Content-Type: application/json');
$raw = json_decode(file_get_contents('php://input'), true);
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
  $pid = $raw['product_id']; $user = $raw['username']; $rating = $raw['rating']; $comment = $raw['comment'];
  $s = $conn->prepare('INSERT INTO reviews (product_id,username,rating,comment) VALUES (?,?,?,?)');
  $s->bind_param('isis', $pid, $user, $rating, $comment);
  $s->execute(); echo json_encode(['ok'=>true]); exit;
}
$pid = $_GET['product_id'] ?? 0;
$r = $conn->query('SELECT * FROM reviews WHERE product_id='.intval($pid));
echo json_encode($r->fetch_all(MYSQLI_ASSOC));