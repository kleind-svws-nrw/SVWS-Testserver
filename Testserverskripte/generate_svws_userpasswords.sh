#!/bin/bash
##############################################################################
# Setzt zufällige Kennwörter für alle Benutzer einer SVWS-Datenbank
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
Verwendung: bash $(basename "$0") -s <Schema> | -a  [-u <Admin>] [-ap <Admin-Kennwort>]
                                   [-rp <Root-Passwort>] [-o <Datei>] [-np <Neues Admin-Kennwort>]

Setzt für alle Benutzer einer SVWS-Datenbank außer Admin ein zufälliges Kennwort
und schreibt die Liste in eine Datei (Standard: Kennwoerter.txt).
Mit -a für alle SVWS-Datenbanken nacheinander.
Ohne -s und -a werden die vorhandenen SVWS-Datenbanken aufgelistet.

Optionen:
  -s   Name der SVWS-Datenbank (Schema)
  -a   Alle SVWS-Datenbanken bearbeiten. Je Datenbank entsteht eine Datei
       Kennwoerter_<Datenbank>.txt im Ordner aus -o (Standard: aktueller Ordner)
  -u   SVWS-Benutzer, mit dem die Kennwörter gesetzt werden (Standard: Admin)
  -ap  Aktuelles Kennwort dieses Benutzers (Standard: leer)
  -rp  MariaDB-Root-Passwort (Standard: MARIADB_ROOT_PASSWORD aus der .env,
       sonst Abfrage auf der Konsole)
  -o   Ausgabedatei (Standard: Kennwoerter.txt), mit -a ein Ordner
  -np  Neues Kennwort für den Benutzer Admin. Wird zum Schluss gesetzt,
       nachdem alle anderen Benutzer ein neues Kennwort erhalten haben.
       Ohne -np wird TESTDB_ADMIN_PASSWORD aus der .env neben dem Skript
       genommen; steht es dort nicht, bleibt das Kennwort von Admin unverändert.
  -up  Einheitliches Kennwort für alle Benutzer außer Admin (z. B. für einen
       Schulungsserver). Ohne -up erhält jeder Benutzer ein zufälliges Kennwort.
  -h   Diese Hilfe anzeigen

Die Werte können auch als Umgebungsvariablen übergeben werden:
SERVERNAME, APP_PORT, SCHEMA_NAME, MARIADB_ROOT_PASSWORD, MARIADB_PORT (Standard: 3306), SVWS_ADMIN,
SVWS_ADMIN_PW, USER_PASSWORD und OUTPUT_FILE. Optionen haben Vorrang.

Beispiele:
  bash $(basename "$0")
  bash $(basename "$0") -s gymabi
  bash $(basename "$0") -a -o Kennwoerter
  bash $(basename "$0") -s gymabi -ap AltesKennwort -np NeuesAdminKennwort
EOF
    exit "${1:-1}"
}

# -h / --help auswerten, bevor am System etwas verändert wird
for arg in "$@"; do
    if [[ "$arg" == "-h" || "$arg" == "--help" ]]; then
        usage 0
    fi
done

# --- Konfiguration ---
# Die Werte können als Umgebungsvariablen übergeben werden (z. B. vom
# All-in-one-Skript). Sind sie nicht gesetzt, gelten die Werte hier:
SERVERNAME="${SERVERNAME:-localhost}"
APP_PORT="${APP_PORT:-8443}"
SCHEMA_NAME="${SCHEMA_NAME:-}"
MARIADB_ROOT_PASSWORD="${MARIADB_ROOT_PASSWORD:-}"
SVWS_ADMIN="${SVWS_ADMIN:-Admin}"
MARIADB_PORT="${MARIADB_PORT:-3306}"
SVWS_ADMIN_PW="${SVWS_ADMIN_PW:-}"
USER_PASSWORD="${USER_PASSWORD:-}"      # einheitliches Kennwort für alle Benutzer (optional)      # darf leer sein (z. B. Admin ohne Kennwort)
OUTPUT_FILE="${OUTPUT_FILE:-Kennwoerter.txt}"

# Parameter auswerten (Optionen mit zwei Buchstaben, daher ohne getopts)
TESTDB_ADMIN_PASSWORD=""
ALL_DBS=false
OUTPUT_GIVEN=false
need_value() {
    if [ -z "${2:-}" ]; then
        echo "Fehler: $1 braucht einen Wert."
        usage
    fi
}
while [[ $# -gt 0 ]]; do
    case "$1" in
        -s)  need_value "$1" "${2:-}"; SCHEMA_NAME="$2";           shift 2 ;;
        -u)  need_value "$1" "${2:-}"; SVWS_ADMIN="$2";            shift 2 ;;
        -ap) need_value "$1" "${2:-}"; SVWS_ADMIN_PW="$2";         shift 2 ;;
        -rp) need_value "$1" "${2:-}"; MARIADB_ROOT_PASSWORD="$2"; shift 2 ;;
        -o)  need_value "$1" "${2:-}"; OUTPUT_FILE="$2"; OUTPUT_GIVEN=true; shift 2 ;;
        -a)  ALL_DBS=true; shift ;;
        -np) need_value "$1" "${2:-}"; TESTDB_ADMIN_PASSWORD="$2"; shift 2 ;;
        -up) need_value "$1" "${2:-}"; USER_PASSWORD="$2";         shift 2 ;;
        *)   usage ;;
    esac
done

# Fehlende Werte aus der .env neben dem Skript übernehmen
ENV_FILE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/.env"
env_value() {
    grep -E "^$1=" "$ENV_FILE" 2>/dev/null | tail -n 1 | cut -d '=' -f2- | tr -d '"' | tr -d "'" | tr -d '\r'
}
if [ -z "$TESTDB_ADMIN_PASSWORD" ] && [ -f "$ENV_FILE" ]; then
    TESTDB_ADMIN_PASSWORD=$(env_value TESTDB_ADMIN_PASSWORD)
    [ -n "$TESTDB_ADMIN_PASSWORD" ] && echo "Neues Admin-Kennwort aus $ENV_FILE übernommen (TESTDB_ADMIN_PASSWORD)."
fi
if [ -z "$MARIADB_ROOT_PASSWORD" ] && [ -f "$ENV_FILE" ]; then
    MARIADB_ROOT_PASSWORD=$(env_value MARIADB_ROOT_PASSWORD)
fi
if [ -z "$MARIADB_ROOT_PASSWORD" ]; then
    read -r -s -p "MariaDB-Root-Passwort: " MARIADB_ROOT_PASSWORD
    echo
fi

# Prüfen, ob die MariaDB auf dem Port erreichbar ist
if ! timeout 3 bash -c "exec 3<>/dev/tcp/127.0.0.1/${MARIADB_PORT}" 2>/dev/null; then
    echo "[FEHLER] Port ${MARIADB_PORT} auf 127.0.0.1 ist nicht erreichbar."
    echo "Ohne diesen Port ist keine Verbindung zur MariaDB möglich."
    echo "Mögliche Ursachen:"
    echo "  - Die MariaDB läuft nicht:        systemctl status mariadb"
    echo "  - Sie lauscht auf anderem Port:   ss -ltnp | grep mariadb"
    echo "    (dann z. B. MARIADB_PORT=3307 bash $(basename "$0") ...)"
    echo "  - Netzwerkzugriff ist abgeschaltet (skip-networking oder bind-address"
    echo "    in /etc/mysql/mariadb.conf.d/50-server.cnf)"
    exit 1
fi

# Temporäre Konfigurationsdatei mit dem Root-Passwort (beim Beenden immer löschen)
CONF_FILE=$(mktemp)
trap 'rm -f "$CONF_FILE"' EXIT
chmod 600 "$CONF_FILE"

# Zugangsdaten für einen Host schreiben: "localhost" nutzt den Unix-Socket,
# "127.0.0.1" eine TCP-Verbindung (wie der SVWS-Server bzw. die Anmeldemaske)
write_conf() {
    cat << EOF > "$CONF_FILE"
[client]
user=root
password="${MARIADB_ROOT_PASSWORD}"
host=$1
EOF
    [ "$1" = "localhost" ] || printf 'protocol=TCP\nport=%s\n' "$MARIADB_PORT" >> "$CONF_FILE"
}

DB_ERROR=""
DB_OK=false
for DB_HOST in localhost 127.0.0.1; do
    write_conf "$DB_HOST"
    if DB_ERROR=$(mariadb --defaults-extra-file="$CONF_FILE" -e "SELECT 1;" 2>&1 >/dev/null); then
        DB_OK=true
        [ "$DB_HOST" = "localhost" ] || echo "Hinweis: Anmeldung per Socket nicht möglich, verbinde per TCP (${DB_HOST})."
        break
    fi
done

if [ "$DB_OK" = false ]; then
    echo "[FEHLER] Anmeldung als root an der MariaDB fehlgeschlagen."
    echo "Meldung der MariaDB: ${DB_ERROR}"
    if [ -f "$ENV_FILE" ] && grep -q $'\r' "$ENV_FILE"; then
        echo "Hinweis: Die .env enthält Windows-Zeilenenden (CR). Abhilfe: sed -i 's/\r$//' \"$ENV_FILE\""
    fi
    exit 1
fi

SVWS_DBS=$(mariadb --defaults-extra-file="$CONF_FILE" -N -s -e \
    "SELECT TABLE_SCHEMA FROM information_schema.TABLES WHERE TABLE_NAME = 'Credentials' ORDER BY TABLE_SCHEMA;")

# -a: das Skript für jede SVWS-Datenbank einmal aufrufen
if [ "$ALL_DBS" = true ]; then
    if [ -n "$SCHEMA_NAME" ]; then
        echo "Fehler: -a und -s können nicht zusammen verwendet werden."
        usage
    fi
    if [ -z "$SVWS_DBS" ]; then
        echo "Keine SVWS-Datenbanken gefunden."
        exit 0
    fi
    OUT_DIR="."
    [ "$OUTPUT_GIVEN" = true ] && OUT_DIR="$OUTPUT_FILE"
    mkdir -p "$OUT_DIR"

    # Werte an die einzelnen Aufrufe weitergeben (SVWS_ADMIN_PW darf leer sein)
    export SERVERNAME APP_PORT MARIADB_ROOT_PASSWORD MARIADB_PORT SVWS_ADMIN SVWS_ADMIN_PW USER_PASSWORD
    NP_ARGS=()
    [ -n "$TESTDB_ADMIN_PASSWORD" ] && NP_ARGS=(-np "$TESTDB_ADMIN_PASSWORD")

    FAILED=()
    while IFS= read -r DB; do
        [ -z "$DB" ] && continue
        echo "=================================================="
        echo "Datenbank: ${DB}"
        echo "=================================================="
        if ! bash "${BASH_SOURCE[0]}" -s "$DB" -o "${OUT_DIR}/Kennwoerter_${DB}.txt" "${NP_ARGS[@]}"; then
            FAILED+=("$DB")
        fi
    done <<< "$SVWS_DBS"

    echo
    if [ ${#FAILED[@]} -eq 0 ]; then
        echo "Fertig: Kennwörter für alle Datenbanken gesetzt. Listen: ${OUT_DIR}/Kennwoerter_<Datenbank>.txt"
    else
        echo "Fertig mit Fehlern bei: ${FAILED[*]}"
        exit 1
    fi
    exit 0
fi

# Ohne -s: vorhandene SVWS-Datenbanken (mit Tabelle Credentials) auflisten
if [ -z "$SCHEMA_NAME" ]; then
    echo "Fehler: Keine Datenbank angegeben (-s)."
    echo "Vorhandene SVWS-Datenbanken:"
    [ -n "$SVWS_DBS" ] && printf '%s\n' "$SVWS_DBS" | sed 's/^/  - /'
    echo
    usage
fi

# Nur einfache Schemanamen zulassen (sie stehen direkt im SQL)
if [[ ! "$SCHEMA_NAME" =~ ^[A-Za-z0-9_]+$ ]]; then
    echo "Fehler: Ungültiger Datenbankname '${SCHEMA_NAME}'."
    exit 1
fi

# Falls die Datei existiert, leeren wir sie für einen sauberen Durchlauf
> "$OUTPUT_FILE"

echo "Starte Passwort-Update für Schema: ${SCHEMA_NAME}..."

# Auslesen der User
USERS=$(mariadb --defaults-extra-file="$CONF_FILE" -N -s -e "SELECT ID, Benutzername FROM ${SCHEMA_NAME}.Credentials WHERE Benutzername != 'Admin';")

# Prüfen ob der Befehl geklappt hat
if [ $? -ne 0 ]; then
    echo "[FEHLER] Die Benutzer der Datenbank ${SCHEMA_NAME} konnten nicht gelesen werden."
    exit 1
fi

# Falls keine User gefunden wurden
if [ -z "$USERS" ]; then
    echo "Keine passenden Benutzer gefunden."
    # Ohne -np gibt es nichts mehr zu tun
    [ -z "$TESTDB_ADMIN_PASSWORD" ] && exit 0
fi

# Schleife über alle gefundenen User
echo "$USERS" | while read -r ID USERNAME; do
    # leere Zeile (keine Benutzer gefunden) überspringen
    [ -z "$ID" ] && continue

    # Kennwort: einheitlich aus -up (Schulungsserver), sonst zufällig (12 Zeichen)
    if [ -n "$USER_PASSWORD" ]; then
        PASSWORD="$USER_PASSWORD"
    else
        PASSWORD=$(openssl rand -base64 12)
    fi

    # In Datei schreiben
    echo "User: $USERNAME | Passwort: $PASSWORD" >> "$OUTPUT_FILE"

    # Kennwort als JSON-String übergeben (Anführungszeichen und Backslashes maskieren)
    JSON_USER_PW=$(printf '%s' "$PASSWORD" | sed 's/\\/\\\\/g; s/"/\\"/g')
    HTTP_CODE=$(curl --user "${SVWS_ADMIN}:${SVWS_ADMIN_PW}" -k -s -o /dev/null -w "%{http_code}" -X POST \
        "https://${SERVERNAME}:${APP_PORT}/db/${SCHEMA_NAME}/benutzer/${ID}/password" \
        -H "accept: */*" \
        -H "Content-Type: application/json" \
        -d "\"${JSON_USER_PW}\"")

    if [[ "$HTTP_CODE" =~ ^20[0-4]$ ]]; then
        echo -e "[OK] ID ${ID} ($USERNAME): Password erfolgreich gesetzt (Status: $HTTP_CODE).\n"
    else
        echo -e "[FEHLER] ID ${ID} ($USERNAME): Fehlgeschlagen (Status: $HTTP_CODE).\n"
    fi

done

echo "Alle Passwörter außer für \"Admin\" gesetzt. Die Passwörter wurden in $OUTPUT_FILE gespeichert."

# Optional (-np): neues Kennwort für Admin ganz zum Schluss setzen,
# weil die Anmeldung danach evtl. nicht mehr mit dem alten Kennwort klappt
if [ -n "$TESTDB_ADMIN_PASSWORD" ]; then
    ADMIN_ID=$(mariadb --defaults-extra-file="$CONF_FILE" -N -s -e "SELECT ID FROM ${SCHEMA_NAME}.Credentials WHERE Benutzername = 'Admin';")
    if [ -z "$ADMIN_ID" ]; then
        echo "[FEHLER] Der Benutzer Admin wurde in ${SCHEMA_NAME} nicht gefunden."
        exit 1
    fi

    # Kennwort als JSON-String übergeben (Anführungszeichen und Backslashes maskieren)
    JSON_PW=$(printf '%s' "$TESTDB_ADMIN_PASSWORD" | sed 's/\\/\\\\/g; s/"/\\"/g')
    HTTP_CODE=$(curl --user "${SVWS_ADMIN}:${SVWS_ADMIN_PW}" -k -s -o /dev/null -w "%{http_code}" -X POST \
        "https://${SERVERNAME}:${APP_PORT}/db/${SCHEMA_NAME}/benutzer/${ADMIN_ID}/password" \
        -H "accept: */*" \
        -H "Content-Type: application/json" \
        -d "\"${JSON_PW}\"")

    if [[ "$HTTP_CODE" =~ ^20[0-4]$ ]]; then
        echo "User: Admin | Passwort: $TESTDB_ADMIN_PASSWORD" >> "$OUTPUT_FILE"
        echo "[OK] ID ${ADMIN_ID} (Admin): Neues Kennwort gesetzt (Status: $HTTP_CODE)."
    else
        echo "[FEHLER] ID ${ADMIN_ID} (Admin): Kennwort konnte nicht gesetzt werden (Status: $HTTP_CODE)."
        exit 1
    fi
fi
