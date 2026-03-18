# =============================================================================
# EC2 User Data Script - Node.js Web Application Bootstrap
# OS: Ubuntu 22.04 LTS
#Variables injected by Terraform as TF_APP_PORT, TF_DB_HOST etc.
# =============================================================================

set -euo pipefail # Exit on error, treat unset variables as errors, and fail on pipeline errors 
exec > >(tee /var/log/user-data.log | logger -t user-data -s 2>/dev/console) 2>&1

echo "=== Starting EC2 bootstrap at $(date) ==="

# Update system packages
apt-get update -y
apt-get upgrade -y

# Install essential tools
apt-get install -y \
  curl \
  git \
  unzip \
  htop \
  mysql-client \
  nginx

# =============================================================================
# Install Node.js 20 LTS via NodeSource
# =============================================================================
echo "--- Installing Node.js 20 LTS ---"
curl -fsSL https://deb.nodesource.com/setup_20.x | bash -
apt-get install -y nodejs

node --version
npm --version

# Install PM2 globally (process manager for Node.js)
npm install -g pm2

# =============================================================================
# Create application directory and user
# =============================================================================
# useradd -m -s /bin/bash nodeapp || true
mkdir -p /opt/webapp #Create optional application directory
# chown -R nodeapp:nodeapp /opt/webapp

# =============================================================================
# Write environment configuration
# =============================================================================
cat > /opt/webapp/.env << ENVEOF
NODE_ENV=production
PORT=${TF_APP_PORT}
DB_HOST=${TF_DB_HOST}
DB_PORT=3306
DB_NAME=${TF_DB_NAME}
DB_USER=${TF_DB_USER}
DB_PASSWORD=${TF_DB_PASSWORD}
ENVEOF

# chown nodeapp:nodeapp /opt/webapp/.env
chmod 644 /opt/webapp/.env

# =============================================================================
# Create the Node.js application
# =============================================================================
cat > /opt/webapp/package.json << 'PKGEOF'
{
  "name": "webapp",
  "version": "1.0.0",
  "description": "Node.js web application on AWS",
  "main": "app.js",
  "scripts": {
    "start": "node app.js",
    "dev": "node app.js"
  },
  "dependencies": {
    "express": "^4.18.2",
    "mysql2": "^3.6.1",
    "dotenv": "^16.3.1"
  }
}
PKGEOF

cat > /opt/webapp/app.js << 'APPEOF'
require('dotenv').config();
const express = require('express');
const mysql = require('mysql2/promise');

const app = express();
const PORT = process.env.PORT || 3000;

app.use(express.json());
app.use(express.urlencoded({ extended: true }));

// Database connection pool
const dbConfig = {
  host: process.env.DB_HOST,
  port: parseInt(process.env.DB_PORT) || 3306,
  database: process.env.DB_NAME,
  user: process.env.DB_USER,
  password: process.env.DB_PASSWORD,
  waitForConnections: true,
  connectionLimit: 10,
  queueLimit: 0,
};

let pool;

async function getDbPool() {
  if (!pool) {
    pool = mysql.createPool(dbConfig);
  }
  return pool;
}

// ── Routes ──────────────────────────────────────────────────────────────────

// Health check endpoint
app.get('/health', (req, res) => {
  res.json({
    status: 'healthy',
    timestamp: new Date().toISOString(),
    environment: process.env.NODE_ENV,
  });
});

// Homepage
app.get('/', (req, res) => {
  res.send(`
    <!DOCTYPE html>
    <html>
    <head>
      <title>AWS Node.js App</title>
      <style>
        body { font-family: Arial, sans-serif; max-width: 800px; margin: 50px auto; padding: 20px; }
        .card { background: #f5f5f5; border-radius: 8px; padding: 20px; margin: 20px 0; }
        .success { color: #27ae60; } .error { color: #e74c3c; }
        pre { background: #2c3e50; color: #ecf0f1; padding: 15px; border-radius: 5px; }
      </style>
    </head>
    <body>
      <h1>🚀 Node.js App on AWS</h1>
      <div class="card">
        <h2>Infrastructure Info</h2>
        <pre>
Environment : ${process.env.NODE_ENV}
Node.js     : ${process.version}
Port        : ${PORT}
DB Host     : ${process.env.DB_HOST || 'not configured'}
        </pre>
      </div>
      <div class="card">
        <h2>Endpoints</h2>
        <ul>
          <li><a href="/health">GET /health</a> - Health check</li>
          <li><a href="/db-check">GET /db-check</a> - Database connectivity</li>
          <li><a href="/items">GET /items</a> - List items (from DB)</li>
          <li>POST /items - Create item</li>
        </ul>
      </div>
    </body>
    </html>
  `);
});

// Database connectivity check
app.get('/db-check', async (req, res) => {
  try {
    const db = await getDbPool();
    const [rows] = await db.execute('SELECT NOW() as server_time, VERSION() as version');
    res.json({
      status: 'connected',
      db_host: process.env.DB_HOST,
      server_time: rows[0].server_time,
      mysql_version: rows[0].version,
    });
  } catch (err) {
    res.status(500).json({ status: 'error', message: err.message });
  }
});

// Initialize DB schema and seed data
app.get('/init-db', async (req, res) => {
  try {
    const db = await getDbPool();
    await db.execute(`
      CREATE TABLE IF NOT EXISTS items (
        id INT AUTO_INCREMENT PRIMARY KEY,
        name VARCHAR(255) NOT NULL,
        description TEXT,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
      )
    `);
    res.json({ status: 'success', message: 'Database initialized' });
  } catch (err) {
    res.status(500).json({ status: 'error', message: err.message });
  }
});

// Get all items
app.get('/items', async (req, res) => {
  try {
    const db = await getDbPool();
    const [rows] = await db.execute('SELECT * FROM items ORDER BY created_at DESC');
    res.json({ items: rows, count: rows.length });
  } catch (err) {
    res.status(500).json({ status: 'error', message: err.message });
  }
});

// Create item
app.post('/items', async (req, res) => {
  const { name, description } = req.body;
  if (!name) return res.status(400).json({ error: 'name is required' });
  try {
    const db = await getDbPool();
    const [result] = await db.execute(
      'INSERT INTO items (name, description) VALUES (?, ?)',
      [name, description || '']
    );
    res.status(201).json({ id: result.insertId, name, description });
  } catch (err) {
    res.status(500).json({ status: 'error', message: err.message });
  }
});

// ── Start server ─────────────────────────────────────────────────────────────

app.listen(PORT, '0.0.0.0', () => {
  console.log(`Server running on port ${PORT}`);
  console.log(`Environment: ${process.env.NODE_ENV}`);
  console.log(`DB Host: ${process.env.DB_HOST}`);
});

module.exports = app;
APPEOF

# =============================================================================
# Install npm dependencies
# =============================================================================
echo "--- Installing npm dependencies ---"
cd /opt/webapp
npm install --production
chown -R nodeapp:nodeapp /opt/webapp

# =============================================================================
# Configure PM2 to manage the Node.js process
# =============================================================================
cat > /opt/webapp/ecosystem.config.js << 'PM2EOF'
module.exports = {
  apps: [{
    name: 'webapp',
    script: './app.js',
    instances: 1,
    autorestart: true,
    watch: false,
    max_memory_restart: '256M',
    env: {
      NODE_ENV: 'production'
    },
    error_file: '/home/ubuntu/.pm2/logs/webapp-error.log',
    out_file: '/home/ubuntu/.pm2/logs/webapp-out.log',
  }]
};
PM2EOF

chown nodeapp:nodeapp /opt/webapp/ecosystem.config.js
su - nodeapp -c "cd /opt/webapp && pm2 start ecosystem.config.js"
su - nodeapp -c "pm2 save"

# Enable PM2 startup on boot
env PATH=$PATH:/usr/bin pm2 startup systemd -u nodeapp --hp /home/nodeapp
systemctl enable pm2-nodeapp

# =============================================================================
# Configure Nginx as reverse proxy
# =============================================================================
cat > /etc/nginx/sites-available/webapp << 'NGINXEOF'
server {
    listen 80;
    server_name _;

    location / {
        proxy_pass http://127.0.0.1:3000;
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection 'upgrade';
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_cache_bypass \$http_upgrade;
    }

}
NGINXEOF

# Enable the site
ln -sf /etc/nginx/sites-available/webapp /etc/nginx/sites-enabled/webapp #Use symbolic link to enable the site
rm -f /etc/nginx/sites-enabled/default 
nginx -t && systemctl restart nginx
systemctl enable nginx

echo "=== Bootstrap complete at $(date) ==="
echo "App running at http://0.0.0.0:${app_port}"
