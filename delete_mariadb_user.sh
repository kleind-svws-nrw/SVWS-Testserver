#!/bin/bash
##############################################################################
# Löscht einen Benutzer aus der MariaDB (Standard: svwsadmin)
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
Verwendung: bash $(basename "$0") [-u <Benutzer>] [-p <Passwort>] [-Y]

Löscht einen Benutzer aus der MariaDB, und zwar für alle Hosts,
unter denen er angelegt ist (z. B. 'svwsadmin'@'%' und 'svwsadmin'@'localhost').
Die Datenbanken (Schemata) selbst bleiben erhalten.

Das MariaDB-Root-Passwort wird in dieser Reihenfolge ermittelt:
  1. Option -p
  2. MARIADB_ROOT_PASSWORD aus der .env neben dem Skript
  3. Abfrage auf der Konsole

Optionen:
  -u  Zu löschender Benutzer (Standard: svwsadmin)
  -p  MariaDB-Root-Passwort
  -Y  Ohne Sicherheitsabfrage löschen
  -h  Diese Hilfe anzeigen

Beispiele:
  bash $(basename "$0")
  bash $(basename "$0") -u svwsadmin -p geheim -Y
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

# --- 1. Standardwerte und Konfiguration ---
DB_USER="svwsadmin"
MARIADB_ROOT_PASSWORD=""
MARIADB_PORT="${MARIADB_PORT:-3306}"
AUTO_CONFIRM=false

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="${SCRIPT_DIR}/.env"

if [[ -f "$ENV_FILE" ]]; then
    MARIADB_ROOT_PASSWORD=$(grep -E '^MARIADB_ROOT_PASSWORD=' "$ENV_FILE" | tail -n1 | cut -d= -f2- | sed -e 's/^"//' -e 's/"$//')
fi

while getopts "u:p:yYh" opt; do
    case $opt in
        u) DB_USER="$OPTARG" ;;
        p) MARIADB_ROOT_PASSWORD="$OPTARG" ;;
        y|Y) AUTO_CONFIRM=true ;;
        h) usage 0 ;;
        *) usage ;;
    esac
done

if ! command -v mariadb &> /dev/null; then
    echo "FEHLER: Der Befehl 'mariadb' wurde nicht gefunden."
    exit 1
fi

# Nur einfache Benutzernamen zulassen (schützt vor SQL-Injection)
if [[ ! "$DB_USER" =~ ^[A-Za-z0-9_.-]+$ ]]; then
    echo "FEHLER: Ungültiger Benutzername '${DB_USER}'."
    exit 1
fi

# Systembenutzer dürfen nicht gelöscht werden
case "$DB_USER" in
    root|mysql|mariadb.sys)
        echo "FEHLER: Der Systembenutzer '${DB_USER}' darf nicht gelöscht werden."
        exit 1
        ;;
esac

# Passwort auf der Konsole abfragen, wenn weder -p noch .env es liefern
if [[ -z "$MARIADB_ROOT_PASSWORD" ]]; then
    read -r -s -p "MariaDB-Root-Passwort: " MARIADB_ROOT_PASSWORD
    echo
    if [[ -z "$MARIADB_ROOT_PASSWORD" ]]; then
        echo "FEHLER: Kein Passwort angegeben."
        exit 1
    fi
fi

# Zugangsdaten in einer temporären Datei, damit das Passwort nicht in der Prozessliste erscheint
MYCNF=$(mktemp)
chmod 600 "$MYCNF"
trap 'rm -f "$MYCNF"' EXIT

# Zugangsdaten für einen Host schreiben: "localhost" nutzt den Unix-Socket,
# "127.0.0.1" eine TCP-Verbindung (z. B. MariaDB im Docker-Container)
write_conf() {
    printf '[client]\nuser=root\npassword="%s"\nhost=%s\n' "${MARIADB_ROOT_PASSWORD//\"/\\\"}" "$1" > "$MYCNF"
    [ "$1" = "localhost" ] || printf 'protocol=TCP\nport=%s\n' "$MARIADB_PORT" >> "$MYCNF"
}

db() {
    mariadb --defaults-extra-file="$MYCNF" -N -B -e "$1"
}

write_conf localhost
if ! db "SELECT 1;" > /dev/null 2>&1; then
    if ! timeout 3 bash -c "exec 3<>/dev/tcp/127.0.0.1/${MARIADB_PORT}" 2>/dev/null; then
        echo "[FEHLER] Port ${MARIADB_PORT} auf 127.0.0.1 ist nicht erreichbar."
        echo "Ohne diesen Port ist keine Verbindung zur MariaDB möglich."
        echo "Mögliche Ursachen:"
        echo "  - Die MariaDB läuft nicht:        systemctl status mariadb (bzw. docker ps)"
        echo "  - Sie lauscht auf anderem Port:   ss -ltnp | grep 3306"
        echo "    (dann z. B. MARIADB_PORT=3307 bash $(basename "$0") ...)"
        echo "  - Netzwerkzugriff ist abgeschaltet (skip-networking oder bind-address)"
        exit 1
    fi
    write_conf 127.0.0.1
    if ! DB_ERROR=$(db "SELECT 1;" 2>&1 >/dev/null); then
        echo "FEHLER: Anmeldung als root an der MariaDB fehlgeschlagen."
        echo "Meldung der MariaDB: ${DB_ERROR}"
        exit 1
    fi
    echo "Hinweis: Anmeldung per Socket nicht möglich, verbinde per TCP (127.0.0.1:${MARIADB_PORT})."
fi

# --- 2. Prüfen, ob der Benutzer existiert ---
HOSTS=$(db "SELECT Host FROM mysql.user WHERE User='${DB_USER}';")

if [[ -z "$HOSTS" ]]; then
    echo "Der Benutzer '${DB_USER}' existiert nicht. Nichts zu tun."
    exit 0
fi

echo "Gefunden: Benutzer '${DB_USER}' für folgende Hosts:"
while IFS= read -r h; do
    echo "  - '${DB_USER}'@'${h}'"
done <<< "$HOSTS"

# --- 3. Sicherheitsabfrage ---
if [ "$AUTO_CONFIRM" = false ]; then
    echo -ne "\n\033[1;31mWARNUNG: Der Benutzer '${DB_USER}' wird aus der MariaDB gelöscht!\033[0m\n"
    read -r -p "Wirklich löschen? (j/N): " CONFIRM
    case "$CONFIRM" in
        [jJ]|[jJ][aA]|[yY]|[yY][eE][sS]) ;;
        *) echo "Vorgang abgebrochen."; exit 0 ;;
    esac
fi

# --- 4. Benutzer für alle Hosts löschen ---
while IFS= read -r h; do
    HOST_ESC="${h//\'/\'\'}"
    db "DROP USER '${DB_USER}'@'${HOST_ESC}';"
    echo "[OK] '${DB_USER}'@'${h}' gelöscht."
done <<< "$HOSTS"

db "FLUSH PRIVILEGES;"

echo "Fertig: Der Benutzer '${DB_USER}' wurde gelöscht."
