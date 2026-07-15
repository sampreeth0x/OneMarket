const mysql = require('mysql2');
// Portable config: set DB_PASS etc. in your environment, or edit the defaults below.
// On Windows PowerShell:  $env:DB_PASS="toor"; node app.js
// On Linux/macOS:          DB_PASS=toor node app.js
//
// A POOL (not a single connection) is intentional here: mysql2's single
// createConnection NEVER auto-reconnects, so a dropped connection (MySQL
// wait_timeout idle close, a MySQL restart, or a network blip) raises an
// unhandled 'error' event and crashes the process — leaving Apache's
// /api proxy returning 503 while systemd restarts it. A pool acquires a
// fresh connection per query and reconnects transparently, so the API
// stays up across DB bounces. app.js only ever calls conn.query(...), which
// works identically against a pool.
const conn = mysql.createPool({
  connectionLimit: 10,
  host: process.env.DB_HOST || 'localhost',
  user: process.env.DB_USER || 'root',
  password: process.env.DB_PASS || '',            // XAMPP default = empty; change if your MySQL has a password
  database: process.env.DB_NAME || 'shop',
  multipleStatements: true                        // makes SQL injection more powerful (on purpose)
});
// Probe once at boot so the log confirms the DB is reachable (matches what
// the systemd journal shows). A pool connects lazily, so without this the
// "Connected to MySQL" line would never print.
conn.getConnection(err => {
  if (err) console.error('DB ERROR:', err.message, '\n  -> Check MySQL is running and credentials in db.js / DB_PASS env var.');
  else console.log('Connected to MySQL database:', process.env.DB_NAME || 'shop');
});
module.exports = conn;