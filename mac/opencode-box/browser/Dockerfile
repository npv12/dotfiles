FROM debian:bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive \
    LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    DISPLAY=:99 \
    HOME=/home/browser

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        chromium \
        curl \
        fonts-dejavu-core \
        fonts-liberation \
        fonts-noto-color-emoji \
        nginx \
        novnc \
        openbox \
        procps \
        python3-websockify \
        x11vnc \
        xvfb \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --create-home --home-dir /home/browser --shell /bin/bash browser \
    && mkdir -p /home/browser/.config/chromium /tmp/nginx /var/log/nginx \
    && chown -R browser:browser /home/browser /var/log/nginx

COPY --chown=root:root proxy.pac /etc/opencode-browser/proxy.pac
COPY --chown=root:root entrypoint.sh /usr/local/bin/opencode-browser-entrypoint
RUN chmod 0644 /etc/opencode-browser/proxy.pac \
    && chmod 0755 /usr/local/bin/opencode-browser-entrypoint

USER browser
WORKDIR /home/browser

EXPOSE 6080 9222

ENTRYPOINT ["/usr/local/bin/opencode-browser-entrypoint"]
