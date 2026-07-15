const express = require('express');
const conn = require('./db');
const app = express();
app.use(express.json());
const cors = require('cors');
app.use(cors());

// ====== FAKE AUTH (insecure on purpose) ======
// We trust headers the client sends. An attacker can set X-Role: admin. (Broken Access Control!)
function getUser(req) {
  return {
    id: parseInt(req.headers['x-user-id'] || 0),
    role: req.headers['x-role'] || 'customer'
  };
}
// "admin only" check -- but it trusts the client's claimed role (VULNERABLE)
function adminOnly(req, res, next) {
  if (req.headers['x-role'] === 'admin') return next();
  res.status(403).json({ error: 'admins only' });
}

// ====== LOGIN (SQL INJECTION) ======
app.post('/api/login', (req, res) => {
  const { username, password } = req.body;
  const sql = "SELECT * FROM users WHERE username = '" + username + "' AND password = '" + password + "'";
  conn.query(sql, (err, rows) => {
    if (err) return res.json({ error: err.message });   // leaks SQL errors (info leak)
    if (rows.length === 0) return res.status(401).json({ error: 'Wrong username or password' });
    const u = rows[0];
    res.json({ message: 'login ok', user: { id: u.id, username: u.username, role: u.role } });
  });
});

// ====== REGISTER (create a new customer account) ======
app.post('/api/register', (req, res) => {
  const { username, password, email, full_name, phone, address } = req.body;
  if (!username || !password) return res.status(400).json({ error: 'Username and password are required' });
  conn.query('INSERT INTO users (username, password, full_name, email, phone, address, role) VALUES (?, ?, ?, ?, ?, ?, "customer")',
    [username, password, full_name || '', email || '', phone || '', address || ''], (err, r) => {
      if (err) return res.json({ error: 'That username is taken or invalid' });
      res.json({ message: 'registered', user: { id: r.insertId, username, role: 'customer' } });
    });
});

// ====== SEARCH (SQL INJECTION + info dump) ======
app.get('/api/search', (req, res) => {
  const q = req.query.q || '';
  const sql = "SELECT * FROM products WHERE name LIKE '%" + q + "%'";
  conn.query(sql, (err, rows) => {
    if (err) return res.json({ error: err.message, query: sql }); // leaks query (info leak)
    res.json(rows);
  });
});

// ====== PRODUCTS ======
app.get('/api/products', (req, res) => {
  conn.query('SELECT * FROM products', (err, rows) => res.json(rows));
});
app.get('/api/product/:id', (req, res) => {
  conn.query('SELECT * FROM products WHERE id = ?', [req.params.id], (err, rows) => {
    res.json(rows[0] || { error: 'not found' });
  });
});

// ====== CART ======
app.get('/api/cart', (req, res) => {
  const u = getUser(req);
  if (!u.id) return res.status(401).json({ error: 'login first' });
  const sql = `SELECT cart.id, products.name, products.price, cart.quantity
               FROM cart JOIN products ON cart.product_id = products.id
               WHERE cart.user_id = ${u.id}`;
  conn.query(sql, (err, rows) => err ? res.json({error:err.message}) : res.json(rows));
});
app.post('/api/cart/add', (req, res) => {
  const u = getUser(req);
  if (!u.id) return res.status(401).json({ error: 'login first' });
  const { product_id, quantity } = req.body;
  conn.query('INSERT INTO cart (user_id, product_id, quantity) VALUES (?, ?, ?)',
    [u.id, product_id, quantity || 1], (err) => err ? res.json({error:err.message}) : res.json({ok:true}));
});

// ====== WISHLIST ======
app.get('/api/wishlist', (req, res) => {
  const u = getUser(req);
  const sql = `SELECT products.* FROM wishlist JOIN products ON wishlist.product_id = products.id
               WHERE wishlist.user_id = ${u.id}`;
  conn.query(sql, (err, rows) => err ? res.json({error:err.message}) : res.json(rows));
});
app.post('/api/wishlist/add', (req, res) => {
  const u = getUser(req);
  conn.query('INSERT INTO wishlist (user_id, product_id) VALUES (?, ?)',
    [u.id, req.body.product_id], (err) => err ? res.json({error:err.message}) : res.json({ok:true}));
});

// ====== ORDERS (IDOR: /api/orders/:userId lets you read OTHER users' orders) ======
app.get('/api/orders/:userId', (req, res) => {
  const targetId = req.params.userId;
  const sql = `SELECT * FROM orders WHERE user_id = ${targetId}`;
  conn.query(sql, (err, rows) => err ? res.json({error:err.message}) : res.json(rows));
});
app.get('/api/orders', (req, res) => {
  const u = getUser(req);
  conn.query('SELECT * FROM orders WHERE user_id = ?', [u.id], (err, rows) => res.json(rows));
});

// ====== CHECKOUT ======
app.post('/api/checkout', (req, res) => {
  const u = getUser(req);
  const { address } = req.body;
  conn.query('SELECT cart.product_id, cart.quantity, products.price FROM cart JOIN products ON cart.product_id = products.id WHERE cart.user_id = ?',
    [u.id], (err, items) => {
      if (err) return res.json({ error: err.message });
      if (!items.length) return res.json({ error: 'cart empty' });
      const total = items.reduce((s, i) => s + i.price * i.quantity, 0);
      conn.query('INSERT INTO orders (user_id, total, status, address) VALUES (?,?,?,?)',
        [u.id, total, 'Processing', address], (e, r) => {
          conn.query('DELETE FROM cart WHERE user_id = ?', [u.id]);
          res.json({ message: 'order placed', orderId: r.insertId, total });
        });
    });
});

// ====== PROFILE (INFO LEAK: returns the password field) ======
app.get('/api/profile', (req, res) => {
  const u = getUser(req);
  conn.query('SELECT * FROM users WHERE id = ?', [u.id], (err, rows) => res.json(rows[0] || {error:'login'}));
});

// ====== ADMIN: list users (broken access control - trusts X-Role header) ======
app.get('/api/admin/users', adminOnly, (req, res) => {
  conn.query('SELECT * FROM users', (err, rows) => res.json(rows));
});

// ====== HIDDEN STAFF PANEL — USER PII DUMP (VULNERABILITY #9) ======
// A forgotten internal "staff" admin endpoint that returns EVERY user's full PII
// (real name, phone, email, home address) — and their plaintext password. It is
// "admin only" but the gate is the same broken-access-control pattern as the rest
// of the app: adminOnly trusts the client-supplied X-Role header. So any attacker
// who discovers the hidden /staff/ page (gobuster + SecLists) and sends
// `X-Role: admin` (or just flips the client-side check) gets the whole customer
// database. Sensitive PII + plaintext passwords exposed with no real auth.
app.get('/api/staff/users', adminOnly, (req, res) => {
  conn.query('SELECT id, username, full_name, email, phone, address, role, password FROM users',
    (err, rows) => err ? res.json({ error: err.message }) : res.json(rows));
});

app.listen(3000, () => console.log('Shop API running on http://localhost:3000'));