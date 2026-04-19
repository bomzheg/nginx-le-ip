#!/bin/sh

# scripts is trying to renew certificate only if close (30 days) to expiration
# returns 0 only if certbot called.

# 30 days
renew_before=2592000

if [ "$LETSENCRYPT" != "true" ]; then
    echo "letsencrypt disabled"
    return 1
fi

# === Domain cert (unchanged) ===
if [ -f ${LE_SSL_CERT} ] && openssl x509 -checkend ${renew_before} -noout -in ${LE_SSL_CERT} >/dev/null; then
    CERT_FQDNS=$(openssl x509 -in ${LE_SSL_CERT} -text -noout | egrep -o 'DNS.*')
    set -- $(echo ${LE_FQDN} | tr ',' '\n')
    MISSING=false
    for element in "$@"; do
        if ! echo "${CERT_FQDNS}" | grep -Eq "DNS:${element}(,|$)"; then
            MISSING=true
            break
        fi
    done
    if $MISSING; then
        echo "domain cert missing expected domains"
        echo "letsencrypt certificate ${LE_SSL_CERT} is present, but doesn't contain expected domains"
        echo "expected: ${LE_FQDN}"
        echo "found:    ${CERT_FQDNS}"

    else
        echo "domain cert still valid"
    fi
else
    echo "renewing domain cert..."
    LE_ADDITIONAL_OPTIONS_TRIMMED=${LE_ADDITIONAL_OPTIONS}
    first_char="${LE_ADDITIONAL_OPTIONS:0:1}"
    last_char="${LE_ADDITIONAL_OPTIONS: -1}"
    if [ "$first_char" = "$last_char" ] && [ "$first_char" = "'" -o "$first_char" = '"' ]; then
        LE_ADDITIONAL_OPTIONS_TRIMMED="${LE_ADDITIONAL_OPTIONS:1:${#LE_ADDITIONAL_OPTIONS}-2}"
        echo "trimmed quotes from additional options: ${LE_ADDITIONAL_OPTIONS_TRIMMED}"
    fi

    # Use the trimmed string when calling the command
    eval "certbot certonly -t -n --agree-tos --renew-by-default --email \"${LE_EMAIL}\" --webroot -w /usr/share/nginx/html -d ${LE_FQDN} ${LE_ADDITIONAL_OPTIONS_TRIMMED}"
    le_result=$?
    if [ ${le_result} -ne 0 ]; then
        echo "failed to run certbot"
        return 1

    eval "certbot certonly -t -n --agree-tos --renew-by-default --email \"${LE_EMAIL}\" --webroot -w /usr/share/nginx/html -d ${LE_FQDN} ${LE_ADDITIONAL_OPTIONS_TRIMMED}"
    # existing cp for domain cert...
   le_result=$?
   if [ ${le_result} -ne 0 ]; then
       echo "failed to run certbot"
       return 1

fi

# === IP cert (always renew if < 3 days left or missing) ===
if [ -n "${LE_IP}" ]; then
    IP_CERT_DIR="/etc/letsencrypt/live/${LE_IP}"
    IP_CERT="${IP_CERT_DIR}/fullchain.pem"
    IP_KEY="${IP_CERT_DIR}/privkey.pem"

    if [ -f "${IP_CERT}" ] && openssl x509 -checkend 259200 -noout -in "${IP_CERT}" >/dev/null; then
        echo "IP cert still valid"
    else
        echo "renewing IP cert (shortlived)..."
        certbot certonly -t -n --agree-tos --renew-by-default --email "${LE_EMAIL}" \
            --webroot -w /usr/share/nginx/html \
            --ip-address "${LE_IP}" \
            --preferred-profile shortlived
        # Copy to your volume paths if needed, e.g.:
        # cp -fv "${IP_CERT}" ${LE_SSL_CERT_IP}   # define new env vars
        # cp -fv "${IP_KEY}" ${LE_SSL_KEY_IP}
    fi
fi

return 0
