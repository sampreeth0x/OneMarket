const mysql = require('mysql2');
// Portable config: set DB_PASS etc. in your environment, or edit the defaults below.
// On Windows PowerShell:  $env:DB_PASS="toor"; node app.js
// On Linux/macOS:          DB_PASS=toor node app.js
const conn = mysql.createConnection({
  host: process.env.DB_HOST || 'localhost',
  user: process.env.DB_USER || 'root',
  password: process.env.DB_PASS || '',            // XAMPP default = empty; change if your MySQL has a password
  database: process.env.DB_NAME || 'shop',
  multipleStatements: true                        // makes SQL injection more powerful (on purpose)
});
conn.connect(err => {
  if (err) console.error('DB ERROR:', err.message, '\n  -> Check MySQL is running and credentials in db.js / DB_PASS env var.');
  else console.log('Connected to MySQL database:', process.env.DB_NAME || 'shop');
});
module.exports = conn;