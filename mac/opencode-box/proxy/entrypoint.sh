#!/bin/sh
# Runs Squid (default-deny HTTPS egress on :3128) + nginx:
#   - :8080 internal-only credential broker for Exa/Brevo/Fireworks/Grafana/OpenSearch/GitHub
#           (strictly opencode-workspace 172.30.242.3; opencode-browser is denied)
#   - :4096 OpenCode server reverse proxy (Host + Origin checked, relays to 172.30.242.3:4096)
#   - :6080 loopback-only noVNC relay to isolated opencode-browser (172.30.242.4:6080)
# Secrets live ONLY in this container's env — never inside opencode-workspace or on host disk.
set -eu

mkdir -p /tmp/nginx/body /tmp/nginx/proxy /tmp/nginx/fastcgi /tmp/nginx/uwsgi /tmp/nginx/scgi

escape_nginx() {
	printf '%s' "${1:-}" | tr -d '\r\n' | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/\$/\\$/g'
}

sanitize_host() {
	printf '%s' "${1:-}" | tr -d '\r\n' | sed -e 's#^https\?://##' -e 's#/.*$##' | tr -cd 'A-Za-z0-9.:-'
}

EXA_ESC="$(escape_nginx "${EXA_API_KEY:-}")"
BREVO_ESC="$(escape_nginx "${BREVO_API_KEY:-}")"
FIREWORKS_ESC="$(escape_nginx "${FIREWORKS_API_KEY:-}")"
GRAFANA_HOST_CLEAN="$(sanitize_host "${GRAFANA_HOST:-}")"
GRAFANA_ESC="$(escape_nginx "${GRAFANA_SERVICE_ACCOUNT_TOKEN:-}")"
GH_RAW="$(printf '%s' "${GH_TOKEN:-}" | tr -d '\r\n')"
GH_ESC="$(escape_nginx "$GH_RAW")"
GH_BASIC=""
if [ -n "$GH_RAW" ]; then
	GH_BASIC="$(printf 'x-access-token:%s' "$GH_RAW" | base64 | tr -d '\r\n')"
fi
OPENSEARCH_HOST_CLEAN="$(sanitize_host "${OPENSEARCH_HOST:-}")"
OS_USER="$(printf '%s' "${OPENSEARCH_USERNAME:-}" | tr -d '\r\n')"
OS_PASS="$(printf '%s' "${OPENSEARCH_PASSWORD:-}" | tr -d '\r\n')"
OPENSEARCH_BASIC=""
if [ -n "$OS_PASS" ]; then
	OPENSEARCH_BASIC="$(printf '%s:%s' "$OS_USER" "$OS_PASS" | base64 | tr -d '\r\n')"
fi

OPTIONAL_LOCATIONS=""
if [ -n "$GRAFANA_HOST_CLEAN" ]; then
	OPTIONAL_LOCATIONS="${OPTIONAL_LOCATIONS}
        location /grafana/ {
            set \$grafana_upstream \"https://${GRAFANA_HOST_CLEAN}\";
            rewrite ^/grafana/(.*)\$ /\$1 break;
            proxy_set_header Host ${GRAFANA_HOST_CLEAN};
            proxy_set_header Authorization \"Bearer ${GRAFANA_ESC}\";
            proxy_pass \$grafana_upstream;
        }
"
fi
if [ -n "$OPENSEARCH_HOST_CLEAN" ]; then
	OPTIONAL_LOCATIONS="${OPTIONAL_LOCATIONS}
        location /opensearch/ {
            set \$opensearch_upstream \"https://${OPENSEARCH_HOST_CLEAN}\";
            rewrite ^/opensearch/(.*)\$ /\$1 break;
            proxy_set_header Host ${OPENSEARCH_HOST_CLEAN};
            proxy_set_header Authorization \"Basic ${OPENSEARCH_BASIC}\";
            proxy_pass \$opensearch_upstream;
        }
"
fi

umask 077
cat >/tmp/nginx.conf <<EOF
load_module /usr/lib/nginx/modules/ngx_stream_module.so;
worker_processes 1;
pid /tmp/nginx.pid;
error_log /dev/stderr warn;

events {
    worker_connections 256;
}

stream {
    # Surgical ADB server bridge strictly for opencode-workspace (172.30.242.3).
    # Forwards ONLY macOS host adb daemon :5037; all other host ports remain blocked.
    server {
        listen 5037;
        allow 172.30.242.3;
        allow 127.0.0.1;
        deny all;
        proxy_connect_timeout 5s;
        proxy_timeout 3600s;
        proxy_pass host.docker.internal:5037;
    }
}

http {
    access_log off;
    resolver 127.0.0.11 valid=30s ipv6=off;
    client_body_temp_path /tmp/nginx/body;
    proxy_temp_path /tmp/nginx/proxy;
    fastcgi_temp_path /tmp/nginx/fastcgi;
    uwsgi_temp_path /tmp/nginx/uwsgi;
    scgi_temp_path /tmp/nginx/scgi;
    client_max_body_size 50m;

    map \$http_upgrade \$connection_upgrade {
        default upgrade;
        '' close;
    }

    # Allow empty Origin (CLI/non-browser clients) or Origin matching loopback / Meshnet CGNAT / *.nord.
    map \$http_origin \$oc_origin_ok {
        default 0;
        "" 1;
        "~*^https?://(127\\.0\\.0\\.1|localhost|100\\.(6[4-9]|[7-9][0-9]|1[0-1][0-9]|12[0-7])\\.[0-9]{1,3}\\.[0-9]{1,3}|[a-z0-9-]+\\.nord)(:4096)?\$" 1;
    }

    # Credential-injecting broker for approved upstream APIs (opencode-workspace ONLY;
    # opencode-browser at 172.30.242.4 is explicitly denied).
    server {
        listen 8080;
        allow 172.30.242.3;
        allow 127.0.0.1;
        deny all;

        proxy_http_version 1.1;
        proxy_buffering off;
        proxy_request_buffering off;
        proxy_read_timeout 300s;
        proxy_ssl_server_name on;
        proxy_ssl_verify on;
        proxy_ssl_trusted_certificate /etc/ssl/certs/ca-certificates.crt;
        proxy_ssl_verify_depth 3;
        proxy_set_header Connection "";

        location /exa/ {
            proxy_set_header Host mcp.exa.ai;
            proxy_set_header Authorization "";
            proxy_set_header x-api-key "${EXA_ESC}";
            proxy_pass https://mcp.exa.ai/;
        }

        location /brevo/ {
            proxy_set_header Host mcp.brevo.com;
            proxy_set_header Authorization "Bearer ${BREVO_ESC}";
            proxy_pass https://mcp.brevo.com/;
        }

        location /github/ {
            proxy_set_header Host github.com;
            proxy_set_header Authorization "Basic ${GH_BASIC}";
            proxy_pass https://github.com/;
        }

        location /github-api/ {
            proxy_set_header Host api.github.com;
            proxy_set_header Authorization "Bearer ${GH_ESC}";
            proxy_pass https://api.github.com/;
        }

        location /fireworks/v1/messages {
            proxy_set_header Host api.fireworks.ai;
            proxy_set_header Authorization "";
            proxy_set_header x-api-key "${FIREWORKS_ESC}";
            proxy_pass https://api.fireworks.ai/inference/v1/messages;
        }

        location /fireworks/v1/ {
            proxy_set_header Host api.fireworks.ai;
            proxy_set_header x-api-key "";
            proxy_set_header Authorization "Bearer ${FIREWORKS_ESC}";
            proxy_pass https://api.fireworks.ai/inference/v1/;
        }

        location /fireworks/ {
            proxy_set_header Host api.fireworks.ai;
            proxy_set_header x-api-key "";
            proxy_set_header Authorization "Bearer ${FIREWORKS_ESC}";
            proxy_pass https://api.fireworks.ai/inference/v1/;
        }
${OPTIONAL_LOCATIONS}
        location / {
            return 403;
        }
    }

    # Plain-HTTP GitHub broker on :80 for gh CLI (GH_HOST=github.localhost) and git
    # (url.http://github.localhost/.insteadOf). Strictly opencode-workspace ONLY;
    # opencode-browser at 172.30.242.4 is explicitly denied.
    server {
        listen 80;
        server_name api.github.localhost;
        allow 172.30.242.3;
        allow 127.0.0.1;
        deny all;

        proxy_http_version 1.1;
        proxy_buffering off;
        proxy_request_buffering off;
        proxy_read_timeout 300s;
        proxy_ssl_server_name on;
        proxy_ssl_verify on;
        proxy_ssl_trusted_certificate /etc/ssl/certs/ca-certificates.crt;
        proxy_ssl_verify_depth 3;
        proxy_set_header Connection "";

        location / {
            proxy_set_header Host api.github.com;
            proxy_set_header Authorization "Bearer ${GH_ESC}";
            proxy_pass https://api.github.com;
        }
    }

    server {
        listen 80;
        server_name uploads.github.localhost;
        allow 172.30.242.3;
        allow 127.0.0.1;
        deny all;

        proxy_http_version 1.1;
        proxy_buffering off;
        proxy_request_buffering off;
        proxy_read_timeout 300s;
        proxy_ssl_server_name on;
        proxy_ssl_verify on;
        proxy_ssl_trusted_certificate /etc/ssl/certs/ca-certificates.crt;
        proxy_ssl_verify_depth 3;
        proxy_set_header Connection "";

        location / {
            proxy_set_header Host uploads.github.com;
            proxy_set_header Authorization "Bearer ${GH_ESC}";
            proxy_pass https://uploads.github.com;
        }
    }

    server {
        listen 80;
        server_name github.localhost;
        allow 172.30.242.3;
        allow 127.0.0.1;
        deny all;

        proxy_http_version 1.1;
        proxy_buffering off;
        proxy_request_buffering off;
        proxy_read_timeout 300s;
        proxy_ssl_server_name on;
        proxy_ssl_verify on;
        proxy_ssl_trusted_certificate /etc/ssl/certs/ca-certificates.crt;
        proxy_ssl_verify_depth 3;
        proxy_set_header Connection "";

        location / {
            proxy_set_header Host github.com;
            proxy_set_header Authorization "Basic ${GH_BASIC}";
            proxy_pass https://github.com;
        }
    }

    # OpenCode server reverse proxy (loopback by default, Meshnet IP via opencode-box remote start).
    # Enforces Host (anti-DNS-rebinding) and Origin (anti-CSWSH) on top of OPENCODE_PASSWORD auth.
    server {
        listen 4096;

        if (\$http_host !~* "^(127\\.0\\.0\\.1|localhost|100\\.(6[4-9]|[7-9][0-9]|1[0-1][0-9]|12[0-7])\\.[0-9]{1,3}\\.[0-9]{1,3}|[a-z0-9-]+\\.nord)(:4096)?\$") {
            return 403;
        }

        if (\$oc_origin_ok = 0) {
            return 403;
        }

        location / {
            proxy_http_version 1.1;
            proxy_set_header Upgrade \$http_upgrade;
            proxy_set_header Connection \$connection_upgrade;
            proxy_set_header Host \$http_host;
            proxy_read_timeout 3600s;
            proxy_send_timeout 3600s;
            proxy_buffering off;
            proxy_request_buffering off;
            proxy_pass http://172.30.242.3:4096;
        }
    }

    # Loopback-only noVNC relay to on-demand isolated opencode-browser (172.30.242.4:6080).
    # Enforces Host (anti-DNS-rebinding) and Origin (anti-CSWSH from host browser tabs).
    server {
        listen 6080;

        if (\$http_host !~* "^(127\\.0\\.0\\.1|localhost):6080\$") {
            return 403;
        }

        location = /websockify {
            if (\$http_origin !~* "^http://(127\\.0\\.0\\.1|localhost):6080\$") {
                return 403;
            }
            proxy_http_version 1.1;
            proxy_set_header Upgrade \$http_upgrade;
            proxy_set_header Connection \$connection_upgrade;
            proxy_set_header Host \$http_host;
            proxy_set_header Origin \$http_origin;
            proxy_read_timeout 3600s;
            proxy_send_timeout 3600s;
            proxy_buffering off;
            proxy_pass http://172.30.242.4:6080;
        }

        location / {
            proxy_http_version 1.1;
            proxy_set_header Host \$http_host;
            proxy_buffering off;
            proxy_pass http://172.30.242.4:6080;
        }
    }
}
EOF

nginx -t -c /tmp/nginx.conf
nginx -c /tmp/nginx.conf

exec squid -N -f /etc/squid/squid.conf
