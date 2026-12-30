FROM alpine:3.21

RUN apk add --no-cache squid nginx nginx-mod-stream ca-certificates \
    && mkdir -p /var/spool/squid /var/log/squid /etc/squid \
    && chown -R squid:squid /var/spool/squid /var/log/squid

COPY squid.conf /etc/squid/squid.conf
COPY entrypoint.sh /usr/local/bin/proxy-entrypoint
RUN chmod 0755 /usr/local/bin/proxy-entrypoint

USER squid

EXPOSE 3128 4096 5037 6080 8080

ENTRYPOINT ["/usr/local/bin/proxy-entrypoint"]
