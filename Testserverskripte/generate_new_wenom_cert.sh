#!/bin/bash
##############################################################################
# Erzeugt ein neues selbstsigniertes Zertifikat für den WeNoM (Apache2)
##############################################################################
#
# Copyright (c) November 2026 Theo Richter & David Klein
#
# SPDX-License-Identifier: MIT
#
# MIT License
#
# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to deal
# in the Software without restriction, including without limitation the rights
# to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
# copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in all
# copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
# SOFTWARE.
##############################################################################

# --- Hilfe ---
usage() {
    cat <<EOF
Verwendung: bash $(basename "$0") [-d <Domain oder IP>]

Erzeugt für den WeNoM (Apache2, Port 443) ein neues selbstsigniertes
Zertifikat (10 Jahre gültig), setzt den ServerName in der
default-ssl.conf und startet Apache neu. Die WeNoM-Daten bleiben erhalten.

Ohne -d wird die IP-Adresse des Servers verwendet. Mit einer Domain enthält
das Zertifikat die Domain und zusätzlich die IP-Adresse des Servers.
Das bisherige Zertifikat wird erst ersetzt, wenn das neue erfolgreich
erzeugt wurde.

Optionen:
  -d  Domainname oder IP-Adresse für Zertifikat und ServerName (optional)
  -h  Diese Hilfe anzeigen

Beispiele:
  bash $(basename "$0")
  bash $(basename "$0") -d wenom.meineschule.de
EOF
    exit "${1:-1}"
}

# -h / --help auswerten, bevor am System etwas verändert wird
for arg in "$@"; do
    if [[ "$arg" == "-h" || "$arg" == "--help" ]]; then
        usage 0
    fi
done

set -e

# Vollständiger PATH, auch beim Aufruf per cron (dort nur /usr/bin:/bin),
# z. B. für apache2ctl und ip
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin${PATH:+:$PATH}"

# --- Parameter ---
DOMAIN=""
while getopts "d:" opt; do
    case $opt in
        d) DOMAIN="$OPTARG" ;;
        *) usage ;;
    esac
done

# --- Voraussetzungen prüfen ---
if [ "$(id -u)" -ne 0 ]; then
    echo "Fehler: Das Skript muss als root ausgeführt werden."
    exit 1
fi

SSL_CONF="/etc/apache2/sites-available/default-ssl.conf"
if [ ! -f "$SSL_CONF" ]; then
    echo "Fehler: ${SSL_CONF} nicht gefunden. Ist der WeNoM mit install_wenom_testserver.sh installiert?"
    exit 1
fi

for cmd in openssl apache2ctl; do
    if ! command -v "$cmd" &> /dev/null; then
        echo "Fehler: Der Befehl '${cmd}' wurde nicht gefunden."
        exit 1
    fi
done

# --- Name und IP-Adresse für das Zertifikat bestimmen ---
SERVER_IP=$(hostname -I | awk '{print $1}')

is_ip() {
    [[ "$1" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]]
}

if [ -z "$DOMAIN" ]; then
    if [ -z "$SERVER_IP" ]; then
        echo "Fehler: Die IP-Adresse des Servers konnte nicht ermittelt werden. Bitte mit -d angeben."
        exit 1
    fi
    DOMAIN="$SERVER_IP"
    echo "Keine Domain angegeben. Nutze IP-Adresse: ${DOMAIN}"
fi

if is_ip "$DOMAIN"; then
    # Nur eine IP-Adresse im Zertifikat (als IP-Eintrag, nicht als DNS-Name)
    SAN="IP:${DOMAIN}"
elif [ -n "$SERVER_IP" ]; then
    # Domain und IP-Adresse im Zertifikat
    SAN="DNS:${DOMAIN}, IP:${SERVER_IP}"
else
    echo "Hinweis: IP-Adresse des Servers nicht ermittelbar, das Zertifikat enthält nur die Domain."
    SAN="DNS:${DOMAIN}"
fi

# --- Zertifikat erzeugen ---
CERT_KEY="/etc/ssl/private/wenomtest-selfsigned.key"
CERT_CRT="/etc/ssl/certs/wenomtest-selfsigned.crt"

# Erst in temporäre Dateien schreiben, damit das alte Zertifikat bei einem
# Fehler erhalten bleibt
TMP_KEY=$(mktemp)
TMP_CRT=$(mktemp)
trap 'rm -f "$TMP_KEY" "$TMP_CRT"' EXIT

echo "Erzeuge selbstsigniertes Zertifikat für ${DOMAIN} (${SAN})..."
if ! openssl req -x509 -nodes -days 3650 -newkey rsa:4096 \
        -keyout "$TMP_KEY" -out "$TMP_CRT" \
        -subj "/C=DE/ST=NRW/L=NRW/O=NONE/CN=${DOMAIN}" \
        -addext "subjectAltName = ${SAN}"; then
    echo "Fehler: Das Zertifikat konnte nicht erzeugt werden. Das bisherige Zertifikat bleibt unverändert."
    exit 1
fi

# Sicherung der bisherigen Dateien (für den Fall, dass Apache sie nicht annimmt)
[ -f "$CERT_KEY" ] && cp -p "$CERT_KEY" "${CERT_KEY}.bak"
[ -f "$CERT_CRT" ] && cp -p "$CERT_CRT" "${CERT_CRT}.bak"
cp -p "$SSL_CONF" "${SSL_CONF}.bak"

install -m 600 -o root -g root "$TMP_KEY" "$CERT_KEY"
install -m 644 -o root -g root "$TMP_CRT" "$CERT_CRT"

# --- Apache-Konfiguration anpassen ---
# ServerName ersetzen oder, falls noch keiner gesetzt ist, nach DocumentRoot einfügen
if grep -qE '^\s*ServerName\b' "$SSL_CONF"; then
    sed -i -E "s|^(\s*)ServerName\b.*|\1ServerName ${DOMAIN}|" "$SSL_CONF"
else
    sed -i "/DocumentRoot/a \ \ \ \ ServerName ${DOMAIN}" "$SSL_CONF"
fi

# Apache auf die Zertifikatsdateien hinweisen
sed -i -E "s|^(\s*)SSLCertificateFile\b.*|\1SSLCertificateFile ${CERT_CRT}|" "$SSL_CONF"
sed -i -E "s|^(\s*)SSLCertificateKeyFile\b.*|\1SSLCertificateKeyFile ${CERT_KEY}|" "$SSL_CONF"

# --- Apache testen und neu starten ---
if ! apache2ctl configtest; then
    echo "Fehler: Die Apache-Konfiguration ist fehlerhaft. Stelle den vorherigen Stand wieder her..."
    cp -p "${SSL_CONF}.bak" "$SSL_CONF"
    [ -f "${CERT_KEY}.bak" ] && cp -p "${CERT_KEY}.bak" "$CERT_KEY"
    [ -f "${CERT_CRT}.bak" ] && cp -p "${CERT_CRT}.bak" "$CERT_CRT"
    echo "Apache wurde nicht neu gestartet, der WeNoM läuft mit dem bisherigen Zertifikat weiter."
    exit 1
fi

systemctl restart apache2
rm -f "${SSL_CONF}.bak" "${CERT_KEY}.bak" "${CERT_CRT}.bak"

echo
echo "################# Zertifikat für ${DOMAIN} neu generiert #################"
openssl x509 -in "$CERT_CRT" -noout -subject -enddate -ext subjectAltName
echo "WeNoM: https://${DOMAIN}/"
