#!/usr/bin/env bash
# Runs an isolated Chromium session inside Xvfb + openbox, exposed via:
#   - 127.0.0.1:6080 (host-bound via opencode-egress-proxy): noVNC live view/manual login
#   - 172.30.242.4:9222 (internal-only): CDP proxy restricted strictly to opencode-workspace (172.30.242.3)
set -euo pipefail

SCREEN_W="${OPENCODE_BROWSER_WIDTH:-1440}"
SCREEN_H="${OPENCODE_BROWSER_HEIGHT:-900}"
PROFILE_DIR="${HOME}/.config/chromium"

mkdir -p \
	"${PROFILE_DIR}" \
	/tmp/downloads \
	/tmp/nginx/body /tmp/nginx/proxy /tmp/nginx/fastcgi /tmp/nginx/uwsgi /tmp/nginx/scgi

rm -f "${PROFILE_DIR}/SingletonLock" "${PROFILE_DIR}/SingletonSocket" "${PROFILE_DIR}/SingletonCookie"

cat >/tmp/nginx.conf <<'EOF'
worker_processes 1;
pid /tmp/nginx.pid;
error_log /dev/stderr warn;

events {
    worker_connections 256;
}

http {
    include /etc/nginx/mime.types;
    default_type application/octet-stream;
    access_log off;
    client_body_temp_path /tmp/nginx/body;
    proxy_temp_path /tmp/nginx/proxy;
    fastcgi_temp_path /tmp/nginx/fastcgi;
    uwsgi_temp_path /tmp/nginx/uwsgi;
    scgi_temp_path /tmp/nginx/scgi;

    map $http_upgrade $connection_upgrade {
        default upgrade;
        '' close;
    }

    server {
        listen 127.0.0.1:8888;
        location = /proxy.pac {
            alias /etc/opencode-browser/proxy.pac;
            default_type application/x-ns-proxy-autoconfig;
        }
        location / {
            return 404;
        }
    }

    server {
        listen 6080;
        allow 172.30.242.2;
        allow 127.0.0.1;
        deny all;

        if ($http_host !~* "^(127\.0\.0\.1|localhost):6080$") {
            return 403;
        }

        location = / {
            return 302 /vnc.html?autoconnect=1&resize=scale&reconnect=1&path=websockify;
        }

        location = /websockify {
            if ($http_origin !~* "^http://(127\.0\.0\.1|localhost):6080$") {
                return 403;
            }
            proxy_http_version 1.1;
            proxy_set_header Upgrade $http_upgrade;
            proxy_set_header Connection $connection_upgrade;
            proxy_set_header Host 127.0.0.1:6081;
            proxy_read_timeout 3600s;
            proxy_send_timeout 3600s;
            proxy_buffering off;
            proxy_pass http://127.0.0.1:6081;
        }

        location / {
            root /usr/share/novnc;
            index vnc.html;
        }
    }

    server {
        listen 9222;
        allow 172.30.242.3;
        allow 127.0.0.1;
        deny all;

        location / {
            proxy_http_version 1.1;
            proxy_set_header Upgrade $http_upgrade;
            proxy_set_header Connection $connection_upgrade;
            proxy_set_header Host 127.0.0.1:9223;
            proxy_set_header Accept-Encoding "";
            proxy_read_timeout 3600s;
            proxy_send_timeout 3600s;
            proxy_buffering off;
            sub_filter_types application/json text/plain;
            sub_filter_once off;
            sub_filter '127.0.0.1:9223' '172.30.242.4:9222';
            proxy_pass http://127.0.0.1:9223;
        }
    }
}
EOF

nginx -e /dev/stderr -t -c /tmp/nginx.conf
nginx -e /dev/stderr -c /tmp/nginx.conf

Xvfb :99 -screen 0 "${SCREEN_W}x${SCREEN_H}x24" -nolisten tcp -ac &
for _ in $(seq 1 30); do
	[ -S /tmp/.X11-unix/X99 ] && break
	sleep 0.1
done

openbox &
x11vnc -display :99 -localhost -rfbport 5900 -nopw -forever -shared -noxdamage -quiet &
websockify 127.0.0.1:6081 127.0.0.1:5900 >/dev/null 2>&1 &

exec chromium \
	--no-sandbox \
	--disable-gpu \
	--disable-dev-shm-usage \
	--disable-background-networking \
	--disable-sync \
	--disable-extensions \
	--disable-translate \
	--no-first-run \
	--no-default-browser-check \
	--password-store=basic \
	--user-data-dir="${PROFILE_DIR}" \
	--proxy-pac-url="http://127.0.0.1:8888/proxy.pac" \
	--remote-debugging-address=127.0.0.1 \
	--remote-debugging-port=9223 \
	--remote-allow-origins='*' \
	--window-position=0,0 \
	--window-size="${SCREEN_W},${SCREEN_H}" \
	about:blank
