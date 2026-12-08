#!/bin/bash
##############################################################################
# Ersetzt die IP-Adresse auf der Übersichtsseite und der Testzugang-Seite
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
Verwendung: bash $(basename "$0") [-i <neue IP>] [-o <alte IP>] [-w <Webverzeichnis>]

Ersetzt nach einem Wechsel der IP-Adresse die alte IP durch die neue auf der
Übersichtsseite (index.html) und der Testzugang-Seite (Testzugang/index.html),
die von install_all_in_one.sh bzw. install_all_in_one_fromScratch.sh erzeugt
wurden.

Ablauf:
  1. Die alte IP wird aus dem Link des SVWS-Servers auf der Übersichtsseite
     gelesen, z. B. https://192.168.11.68:8443/  ->  192.168.11.68
  2. Die neue IP ist die Adresse der Netzwerkkarte, über die der Server nach
     außen kommuniziert (oder die mit -i angegebene).
  3. In beiden Seiten wird nur die Zahlenfolge der alten IP ersetzt.
     Alles davor (http://, https://, \\\\) und danach (:8443/, /weblupo/ ...)
     bleibt erhalten. Von jeder Seite wird vorher eine Sicherung .bak angelegt.

Optionen:
  -i  Neue IP-Adresse (optional). Hinter NAT oder einem Reverse-Proxy die
      von außen erreichbare Adresse angeben.
  -o  Alte IP-Adresse (optional), falls sie nicht aus dem Link des
      SVWS-Servers gelesen werden kann
  -w  Webverzeichnis (optional, Standard: /var/www/html)
  -h  Diese Hilfe anzeigen

Beispiele:
  bash $(basename "$0")
  bash $(basename "$0") -i 192.168.11.70
EOF
    exit "${1:-1}"
}

# -h / --help auswerten, bevor am System etwas verändert wird
for arg in "$@"; do
    if [[ "$arg" == "-h" || "$arg" == "--help" ]]; then
        usage 0
    fi
done

set -euo pipefail

# Vollständiger PATH, auch beim Aufruf per cron (dort nur /usr/bin:/bin),
# z. B. für apache2ctl und ip
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin${PATH:+:$PATH}"

# --- Parameter ---
WEB_DIR="/var/www/html"
NEW_IP=""
OLD_IP=""

while getopts "i:o:w:" opt; do
    case $opt in
        i) NEW_IP="$OPTARG" ;;
        o) OLD_IP="$OPTARG" ;;
        w) WEB_DIR="${OPTARG%/}" ;;
        *) usage ;;
    esac
done

INDEX_FILE="${WEB_DIR}/index.html"
TESTZUGANG_FILE="${WEB_DIR}/Testzugang/index.html"

is_ip() {
    [[ "$1" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]]
}

if [[ ! -f "$INDEX_FILE" ]]; then
    echo "Fehler: Datei '${INDEX_FILE}' nicht gefunden." >&2
    exit 1
fi

# --- 1. Alte IP aus dem Link des SVWS-Servers lesen ---
if [[ -z "$OLD_IP" ]]; then
    OLD_IP=$(grep -oE 'https://[0-9]{1,3}(\.[0-9]{1,3}){3}:8443/' "$INDEX_FILE" \
        | head -n 1 | sed -E 's|^https://([0-9.]+):8443/$|\1|' || true)
    if [[ -z "$OLD_IP" ]]; then
        echo "Fehler: Auf der Übersichtsseite wurde kein Link der Form https://<IP>:8443/ gefunden." >&2
        echo "Wurde der Server mit einer Domain (-d) installiert? Dann die alte IP mit -o angeben." >&2
        exit 1
    fi
fi
if ! is_ip "$OLD_IP"; then
    echo "Fehler: '${OLD_IP}' ist keine gültige IPv4-Adresse." >&2
    exit 1
fi

# --- 2. Neue IP ermitteln ---
if [[ -z "$NEW_IP" ]]; then
    # Adresse der Netzwerkkarte, über die der Server nach außen kommuniziert.
    # (hostname -I listet auch Docker-Bridges wie 172.17.0.1, ggf. an erster Stelle.)
    NEW_IP=$(ip -4 route get 1.1.1.1 2>/dev/null \
        | awk '{for (i = 1; i <= NF; i++) if ($i == "src") { print $(i + 1); exit }}' || true)
fi
if [[ -z "$NEW_IP" ]]; then
    # Ohne Standardroute: erste IPv4-Adresse, die keine Loopback-Adresse ist
    NEW_IP=$(hostname -I 2>/dev/null | tr ' ' '\n' | grep -E '^[0-9]+(\.[0-9]+){3}$' \
        | grep -v '^127\.' | head -n 1 || true)
fi
if [[ -z "$NEW_IP" ]]; then
    echo "Fehler: Die neue IP-Adresse konnte nicht ermittelt werden. Bitte mit -i angeben." >&2
    exit 1
fi
if ! is_ip "$NEW_IP"; then
    echo "Fehler: '${NEW_IP}' ist keine gültige IPv4-Adresse." >&2
    exit 1
fi

echo "Alte IP: ${OLD_IP}"
echo "Neue IP: ${NEW_IP}"

if [[ "$OLD_IP" == "$NEW_IP" ]]; then
    echo "Die IP-Adresse hat sich nicht geändert, es ist nichts zu tun."
    exit 0
fi

# --- 3. IP in den Seiten ersetzen ---
# Ersetzt nur die vollständige alte IP: davor darf keine Ziffer und kein Punkt
# stehen, danach keine Ziffer und kein ".<Ziffer>" (192.168.11.6 trifft also
# nicht 192.168.11.68). Protokoll, Port und Pfad bleiben unverändert.
#   replace_ip <Datei>
replace_ip() {
    local file="$1" tmp count
    tmp=$(mktemp)
    count=$(OLD="$OLD_IP" NEW="$NEW_IP" perl -ne '
        BEGIN { $n = 0 }
        $n += s/(?<![0-9.])\Q$ENV{OLD}\E(?![0-9]|\.[0-9])/$ENV{NEW}/g;
        print STDOUT $_;
        END { print STDERR $n }
    ' "$file" 2>&1 >"$tmp")
    if [[ "$count" -gt 0 ]]; then
        cp -p "$file" "${file}.bak"
        # cat statt mv: Besitzer und Rechte der Seite bleiben erhalten
        cat "$tmp" > "$file"
        echo "${file}: ${count}x ersetzt (Sicherung: ${file}.bak)"
    else
        echo "${file}: alte IP nicht gefunden, unverändert"
    fi
    rm -f "$tmp"
}

replace_ip "$INDEX_FILE"

if [[ -f "$TESTZUGANG_FILE" ]]; then
    replace_ip "$TESTZUGANG_FILE"
else
    echo "${TESTZUGANG_FILE}: nicht vorhanden (kein Testzugang eingerichtet), übersprungen"
fi

echo
echo "Hinweis: Das WeNoM-Zertifikat enthält noch die alte IP. Anpassen mit:"
echo "  bash generate_new_wenom_cert.sh -d ${NEW_IP}"
