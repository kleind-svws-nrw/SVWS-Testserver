#!/bin/bash
##############################################################################
# Klont eine Datenbank des SVWS-Servers n-mal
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
Verwendung: bash $(basename "$0") -d <Datenbank> -n <Anzahl> [-p <Passwort>]

Klont eine Datenbank des SVWS-Servers n-mal (<Datenbank>_1 bis <Datenbank>_n),
trägt die Klone in die svwsconfig.json ein und startet den Dienst svws neu.

Optionen:
  -d  Name der vorhandenen Datenbank (Pflicht)
  -n  Anzahl der Klone (Pflicht)
  -p  MariaDB-Root-Passwort (optional, sonst aus .env im aktuellen Verzeichnis)
  -h  Diese Hilfe anzeigen

Beispiel:
  bash $(basename "$0") -d svwsdb -n 15 -p svwsadmin
EOF
    exit "${1:-1}"
}

# -h / --help auswerten, bevor am System etwas verändert wird
for arg in "$@"; do
    if [[ "$arg" == "-h" || "$arg" == "--help" ]]; then
        usage 0
    fi
done

# Konfiguration
DB_NAME=""
COUNT=0
MARIADB_ROOT_PASSWORD=""

# Parameter verarbeiten (nur -d, -n, -p)
while getopts "d:n:p:" opt; do
    case $opt in
        d) DB_NAME="$OPTARG" ;;
        n) COUNT="$OPTARG" ;;
        p) MARIADB_ROOT_PASSWORD="$OPTARG" ;;
        *) usage ;;
    esac
done

# Validierung
if [[ -z "$DB_NAME" ]] || ! [[ "$COUNT" =~ ^[0-9]+$ ]] || [[ "$COUNT" -le 0 ]]; then
    usage
fi

# Passwort ermitteln (Priorität: Parameter -> .env Datei)
if [[ -z "$MARIADB_ROOT_PASSWORD" ]]; then
    if [[ -f .env ]]; then
        MARIADB_ROOT_PASSWORD=$(grep '^MARIADB_ROOT_PASSWORD=' .env | cut -d '=' -f2 | tr -d '"' | tr -d "'")
    fi
fi

if [[ -z "$MARIADB_ROOT_PASSWORD" ]]; then
    echo "Fehler: Kein MariaDB-Passwort gefunden (weder über -p noch in .env)."
    exit 1
fi

# --- Dynamische Konfiguration ---
# Liste möglicher Pfade für die svwsconfig.json
POSSIBLE_PATHS=(
    "/opt/app/svws/conf/svwsconfig.json"
    "/opt/app/svws/svwsconfig.json"
    "/etc/svws/svwsconfig.json"
    "/opt/app/SVWS-Server/svws-server-app/svwsconfig.json"   # install_svws_testserver_fromScratch.sh
)

CONFIG_FILE=""

# Suche nach der ersten existierenden Datei
for path in "${POSSIBLE_PATHS[@]}"; do
    if [[ -f "$path" ]]; then
        CONFIG_FILE="$path"
        break
    fi
done

# --- Validierung der Konfigurationsdatei ---
if [[ -z "$CONFIG_FILE" ]]; then
    echo "Fehler: svwsconfig.json wurde in keinem der Standardpfade gefunden!"
    exit 1
else
    echo "Info: Konfiguration gefunden unter: $CONFIG_FILE"
fi

export MYSQL_PWD="$MARIADB_ROOT_PASSWORD"

# --- Verbindung zur MariaDB ermitteln ---
# Erst über den Unix-Socket, sonst per TCP über 127.0.0.1 (z. B. MariaDB im
# Docker-Container mit Portweiterleitung 3306:3306 - dort gibt es keinen Socket)
MARIADB_PORT="${MARIADB_PORT:-3306}"
MARIADB_CONN=()
MARIADB_OK=false
if MYSQL_PWD="$MARIADB_ROOT_PASSWORD" mariadb -u root -e "SELECT 1;" > /dev/null 2>&1; then
    MARIADB_OK=true
elif timeout 3 bash -c "exec 3<>/dev/tcp/127.0.0.1/${MARIADB_PORT}" 2>/dev/null; then
    MARIADB_CONN=(-h 127.0.0.1 -P "$MARIADB_PORT" --protocol=TCP)
    if MARIADB_ERROR=$(MYSQL_PWD="$MARIADB_ROOT_PASSWORD" mariadb "${MARIADB_CONN[@]}" -u root -e "SELECT 1;" 2>&1 >/dev/null); then
        MARIADB_OK=true
        echo "Hinweis: Anmeldung per Socket nicht möglich, verbinde per TCP (127.0.0.1:${MARIADB_PORT})."
    fi
else
    MARIADB_PORT_CLOSED=true
fi
if [ "$MARIADB_OK" = false ]; then
    if [ "${MARIADB_PORT_CLOSED:-false}" = true ]; then
        echo "[FEHLER] Port ${MARIADB_PORT} auf 127.0.0.1 ist nicht erreichbar."
        echo "Ohne diesen Port ist keine Verbindung zur MariaDB möglich."
        echo "Mögliche Ursachen:"
        echo "  - Die MariaDB läuft nicht:        systemctl status mariadb (bzw. docker ps)"
        echo "  - Sie lauscht auf anderem Port:   ss -ltnp | grep 3306"
        echo "    (dann z. B. MARIADB_PORT=3307 bash $(basename "$0") ...)"
        echo "  - Netzwerkzugriff ist abgeschaltet (skip-networking oder bind-address)"
    else
        echo "[FEHLER] Anmeldung als root an der MariaDB fehlgeschlagen."
        echo "Meldung der MariaDB: ${MARIADB_ERROR:-}"
    fi
    exit 1
fi

# 1. Quelldaten aus JSON extrahieren
if [[ ! -f "$CONFIG_FILE" ]]; then
    echo "Fehler: Konfigurationsdatei $CONFIG_FILE nicht gefunden!"
    exit 1
fi

SOURCE_USER=$(jq -r ".DBKonfiguration.SchemaKonfiguration[] | select(.name==\"$DB_NAME\") | .username" "$CONFIG_FILE")
SOURCE_PW=$(jq -r ".DBKonfiguration.SchemaKonfiguration[] | select(.name==\"$DB_NAME\") | .password" "$CONFIG_FILE")

if [[ -z "$SOURCE_USER" || "$SOURCE_USER" == "null" ]]; then
    echo "Fehler: User für ${DB_NAME} nicht in $CONFIG_FILE gefunden. Abbruch!"
    exit 1
fi

# 2. Datenbank-Dump erstellen
DUMP_FILE="temp_${DB_NAME}.sql"
echo "Erstelle Dump von $DB_NAME..."
if mariadb-dump "${MARIADB_CONN[@]}" -u root "$DB_NAME" > "$DUMP_FILE"; then
    
    for i in $(seq 1 "$COUNT"); do
        NEW_DB="${DB_NAME}_$i"
        echo "--------------------------------------"
        echo "Erstelle Klon: $NEW_DB"
        
        # Datenbank in MariaDB anlegen
        mariadb "${MARIADB_CONN[@]}" -u root -e "CREATE DATABASE IF NOT EXISTS \`$NEW_DB\`;"
        
        # Daten importieren
        mariadb "${MARIADB_CONN[@]}" -u root "$NEW_DB" < "$DUMP_FILE"

        # Berechtigungen dynamisch für alle Hosts des Users setzen
        echo "Setze Berechtigungen für User '$SOURCE_USER' auf '$NEW_DB'..."
        USER_HOSTS=$(mariadb "${MARIADB_CONN[@]}" -u root -N -e "SELECT Host FROM mysql.user WHERE User='$SOURCE_USER';")
        
        if [[ -z "$USER_HOSTS" ]]; then
            echo "WARNUNG: User '$SOURCE_USER' wurde in der MariaDB user-Tabelle nicht gefunden!"
        else
            for U_HOST in $USER_HOSTS; do
                mariadb "${MARIADB_CONN[@]}" -u root -e "GRANT ALL PRIVILEGES ON \`$NEW_DB\`.* TO '$SOURCE_USER'@'$U_HOST';"
            done
            mariadb "${MARIADB_CONN[@]}" -u root -e "FLUSH PRIVILEGES;"
        fi

        # 3. JSON Eintrag in svwsconfig.json hinzufügen
        EXISTS=$(jq ".DBKonfiguration.SchemaKonfiguration | any(.name == \"$NEW_DB\")" "$CONFIG_FILE")
        
        if [[ "$EXISTS" == "false" ]]; then
            echo "Füge $NEW_DB zur JSON-Konfiguration hinzu..."
            NEW_ENTRY=$(jq -n --arg name "$NEW_DB" --arg user "$SOURCE_USER" --arg pw "$SOURCE_PW" \
                '{name: $name, svwslogin: false, username: $user, password: $pw}')
            
            jq ".DBKonfiguration.SchemaKonfiguration += [$NEW_ENTRY]" "$CONFIG_FILE" > "${CONFIG_FILE}.tmp" && mv "${CONFIG_FILE}.tmp" "$CONFIG_FILE"
        else
            echo "Eintrag für $NEW_DB existiert bereits in JSON."
        fi
    done
    
    # Aufräumen
    rm "$DUMP_FILE"
else
    echo "Fehler: Dump von $DB_NAME konnte nicht erstellt werden."
    exit 1
fi

chown -R svws:svws $CONFIG_FILE
unset MYSQL_PWD

echo "--------------------------------------"
echo "Restart SVWS-Server..."
if systemctl restart svws; then
    echo "Server erfolgreich neu gestartet."
else
    echo "Fehler beim Neustart des SVWS-Servers."
fi

echo "Vorgang abgeschlossen."