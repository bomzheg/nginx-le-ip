#!/bin/sh
echo "start nginx"

#set TZ
if [[ ! -z "${TZ}" ]]; then
    cp /usr/share/zoneinfo/${TZ} /etc/localtime
    echo ${TZ} >/etc/timezone
fi

# SSL paths (keep for domain)
export LE_SSL_KEY=/etc/nginx/ssl/${SSL_KEY:=le-key.pem}
export LE_SSL_CERT=/etc/nginx/ssl/${SSL_CERT:=le-crt.pem}
export LE_SSL_CHAIN_CERT=/etc/nginx/ssl/${SSL_CHAIN_CERT:=le-chain-crt.pem}

# NEW: IP cert paths
export LE_SSL_KEY_IP=/etc/nginx/ssl/${SSL_KEY_IP:=le-ip-key.pem}
export LE_SSL_CERT_IP=/etc/nginx/ssl/${SSL_CERT_IP:=le-ip-crt.pem}

mkdir -p /etc/nginx/conf.d-le /etc/nginx/stream.conf.d-le
mkdir -p /etc/nginx/conf.d /etc/nginx/stream.d /etc/nginx/ssl

# run docker-entrypoint.d scripts (unchanged)
if /usr/bin/find "/docker-entrypoint.d/" -mindepth 1 -maxdepth 1 -type f -print -quit 2>/dev/null | read v; then
    find "/docker-entrypoint.d/" -follow -type f -print | sort -V | while read -r f; do
        case "$f" in
            *.envsh) [ -x "$f" ] && source "$f" ;;
            *.sh)    [ -x "$f" ] && "$f" ;;
        esac
    done
fi

# copy conf files (unchanged)
SERVICES_FILES=$(find "/etc/nginx/" -type f -maxdepth 1 -name "service*.conf")
STREAMS_FILES=$(find "/etc/nginx/" -type f -maxdepth 1 -name "stream*.conf")
[ ${#SERVICES_FILES} -ne 0 ] && cp -fv /etc/nginx/service*.conf /etc/nginx/conf.d/
[ ${#STREAMS_FILES} -ne 0 ] && cp -fv /etc/nginx/stream*.conf /etc/nginx/stream.d/
cp -fv /etc/nginx/conf.d-le/*.conf /etc/nginx/conf.d/
cp -fv /etc/nginx/stream.conf.d-le/*.conf /etc/nginx/stream.conf.d/

# replace placeholders (keep domain, add IP support)
sed -i "s|SSL_KEY|${LE_SSL_KEY}|g" /etc/nginx/conf.d/*.conf 2>/dev/null
sed -i "s|SSL_CERT|${LE_SSL_CERT}|g" /etc/nginx/conf.d/*.conf 2>/dev/null
sed -i "s|SSL_CHAIN_CERT|${LE_SSL_CHAIN_CERT}|g" /etc/nginx/conf.d/*.conf 2>/dev/null
sed -i "s|LE_FQDN|${LE_FQDN}|g" /etc/nginx/conf.d/*.conf 2>/dev/null

# NEW: replace IP placeholders if used
sed -i "s|SSL_KEY_IP|${LE_SSL_KEY_IP}|g" /etc/nginx/conf.d/*.conf 2>/dev/null
sed -i "s|SSL_CERT_IP|${LE_SSL_CERT_IP}|g" /etc/nginx/conf.d/*.conf 2>/dev/null

# dhparams (unchanged)
if [ ! -f /etc/nginx/ssl/dhparams.pem ]; then
    cd /etc/nginx/ssl && openssl dhparam -out dhparams.pem 2048 && chmod 600 dhparams.pem
fi

mv -v /etc/nginx/conf.d /etc/nginx/conf.d.disabled 2>/dev/null
mv -v /etc/nginx/stream.d /etc/nginx/stream.d.disabled 2>/dev/null

(
    sleep 5
    echo "start letsencrypt updater"
    while :; do
        echo "trying to update letsencrypt ..."
        /le.sh
        rm -f /etc/nginx/conf.d/default.conf 2>/dev/null
        mv -v /etc/nginx/conf.d.disabled /etc/nginx/conf.d 2>/dev/null
        mv -v /etc/nginx/stream.d.disabled /etc/nginx/stream.d 2>/dev/null
        nginx -s reload
        sleep 10d
    done
) &

exec nginx -g "daemon off;"
