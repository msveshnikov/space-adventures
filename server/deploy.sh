#!/usr/bin/env bash
# Deploy the Space Adventures multiplayer server to severance.lol:
#   - copies relay.js + stats.js + galaxy.json + ws to ~/space-relay
#   - runs it as the systemd service "space-relay" on 127.0.0.1:8092
#   - proxies wss://severance.lol/space-ws to it through nginx (backs up the config, reloads only if `nginx -t` passes)
# Re-running updates the code and restarts the service; ~/space-relay/data (accounts, prices, sessions.jsonl) is kept.
# Usage summary: ssh ubuntu@severance.lol 'node ~/space-relay/stats.js 7'
set -euo pipefail
cd "$(dirname "$0")"
SERVER=ubuntu@severance.lol
cp ../assets/levels/galaxy.json galaxy.json

ssh "$SERVER" 'mkdir -p ~/space-relay'
[ -d node_modules/ws ] || npm install --omit=dev --no-audit --no-fund
scp -q -r relay.js stats.js galaxy.json package.json package-lock.json node_modules "$SERVER":~/space-relay/

ssh "$SERVER" 'bash -s' <<'REMOTE'
set -euo pipefail
cd ~/space-relay
sudo tee /etc/systemd/system/space-relay.service >/dev/null <<'UNIT'
[Unit]
Description=Space Adventures multiplayer server
After=network.target

[Service]
User=ubuntu
WorkingDirectory=/home/ubuntu/space-relay
Environment=PORT=8092
Environment=HOST=127.0.0.1
ExecStart=/usr/bin/node relay.js
Restart=always
RestartSec=2

[Install]
WantedBy=multi-user.target
UNIT
sudo systemctl daemon-reload
sudo systemctl enable space-relay >/dev/null
sudo systemctl restart space-relay
systemctl is-active space-relay

CONF=/etc/nginx/sites-available/default
if ! grep -q 'location /space-ws' "$CONF"; then
  sudo cp "$CONF" "$CONF.bak-space-ws"
  sudo python3 - "$CONF" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
anchor = "    location /village-ws {"
assert s.count(anchor) == 1, "village-ws block not found (expected in the severance.lol server)"
block = """    location /space-ws {
        proxy_pass http://127.0.0.1:8092;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection $connection_upgrade;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Country-Code $geoip2_data_country_iso_code;
        proxy_set_header X-Country-Name $geoip2_data_country_name;
        proxy_read_timeout 3600s;
        proxy_send_timeout 3600s;
    }

"""
s = s.replace(anchor, block + anchor)
open(p, "w").write(s)
PY
  if sudo nginx -t; then
    sudo systemctl reload nginx
  else
    sudo cp "$CONF.bak-space-ws" "$CONF"
    echo "nginx config test failed, restored backup" >&2
    exit 1
  fi
fi
# older deploys: pass the country name too (for the usage log)
if ! awk '/location \/space-ws/,/}/' "$CONF" | grep -q 'X-Country-Name'; then
  sudo cp "$CONF" "$CONF.bak-space-ws-name"
  sudo python3 - "$CONF" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
start = s.index("location /space-ws {")
code = "        proxy_set_header X-Country-Code $geoip2_data_country_iso_code;\n"
at = s.index(code, start) + len(code)
assert at < s.index("}", start), "unexpected /space-ws block"
s = s[:at] + "        proxy_set_header X-Country-Name $geoip2_data_country_name;\n" + s[at:]
open(p, "w").write(s)
PY
  if sudo nginx -t; then
    sudo systemctl reload nginx
  else
    sudo cp "$CONF.bak-space-ws-name" "$CONF"
    echo "nginx config test failed, restored backup" >&2
    exit 1
  fi
fi
echo "space relay deployed: wss://severance.lol/space-ws"
REMOTE
