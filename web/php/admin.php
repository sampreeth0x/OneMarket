<?php
require 'db.php';
header('Content-Type: application/json');
// VULNERABLE: trusts a cookie the client controls. Attacker sets document.cookie='role=admin'
if (($_COOKIE['role'] ?? '') !== 'admin') { http_response_code(403); echo json_encode(['error'=>'admins only']); exit; }
$action = $_GET['action'] ?? '';
if ($action === 'users') {
  $r = $conn->query('SELECT id,username,email,role FROM users');
  echo json_encode($r->fetch_all(MYSQLI_ASSOC));
} elseif ($action === 'orders') {
  $r = $conn->query('SELECT * FROM orders');
  echo json_encode($r->fetch_all(MYSQLI_ASSOC));
} elseif ($action === 'addproduct') {
  // VULNERABLE: glues input into SQL
  $n=$conn->real_escape_string($_POST['name']); $d=$conn->real_escape_string($_POST['description']);
  $p=$_POST['price']; $c=$_POST['category_id'];
  $conn->query("INSERT INTO products (name,description,price,category_id) VALUES ('$n','$d',$p,$c)");
  echo json_encode(['ok'=>true]);
} elseif ($action === 'del') {
  $id=$_GET['id']; $conn->query("DELETE FROM products WHERE id=$id"); echo json_encode(['ok'=>true]);
}