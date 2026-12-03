#!/bin/bash
##############################################################################
# Importiert SQLite-Testdatenbanken in den SVWS-Server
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
Verwendung: bash $(basename "$0") [-u <Benutzer>] [-p <Passwort>] [-d <URL>]

Importiert SQLite-Testdatenbanken in den SVWS-Server (https://localhost:8443).
Ohne -d werden alle .sqlite-Dateien aus github.com/SVWS-NRW/SVWS-TestSqlites importiert.
Das MariaDB-Root-Passwort wird aus der .env neben dem Skript gelesen.

Optionen:
  -u  Benutzername für die neuen Schemata (Standard: svwsadmin)
  -p  Passwort dieses Benutzers (optional, sonst wird eins erzeugt und am Ende angezeigt)
  -d  URL einer einzelnen .sqlite-Datei
  -h  Diese Hilfe anzeigen

Beispiel:
  bash $(basename "$0") -u svwsadmin -p geheim
EOF
    exit "${1:-1}"
}

# -h / --help auswerten, bevor am System etwas verändert wird
for arg in "$@"; do
    if [[ "$arg" == "-h" || "$arg" == "--help" ]]; then
        usage 0
    fi
done

# Abbrechen, wenn ein Befehl mit Fehler beendet wird
set -e

# Speicherort des Skripts ermitteln
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="${SCRIPT_DIR}/.env"

MARIADB_ROOT_PASSWORD=""

# MariaDB-Root-Passwort aus der .env Datei lesen
if [ ! -f "$ENV_FILE" ]; then
    echo "Fehler: Die Datei '$ENV_FILE' wurde nicht gefunden!"
    echo "Sie muss die Zeile 'MARIADB_ROOT_PASSWORD=<Passwort>' enthalten."
    exit 1
fi

ENV_PASS=$(grep -E '^MARIADB_ROOT_PASSWORD=' "$ENV_FILE" | cut -d '=' -f2- | tr -d '"' | tr -d "'")
if [ -n "$ENV_PASS" ]; then
    MARIADB_ROOT_PASSWORD="$ENV_PASS"
    echo "✓ Passwort aus .env geladen."
else
    echo "Fehler: Kein Passwort gefunden!"
    echo "Es wurde kein 'MARIADB_ROOT_PASSWORD' in '$ENV_FILE' gefunden."
    exit 1
fi

# --- STANDARD-EINSTELLUNGEN ---
REPO_URL="https://github.com/SVWS-NRW/SVWS-TestSqlites"
FOLDER_NAME="SVWS-TestSqlites"
# Immer neben diesem Skript, unabhängig vom aktuellen Verzeichnis
TESTDB_DIR="${SCRIPT_DIR}/${FOLDER_NAME}"
USERNAME="svwsadmin"
PASSWORD=""
API_URL="https://localhost:8443/api/schema/root/import/sqlite/"
DOWNLOAD_URL=""

# --- PARAMETER VERARBEITUNG (getopts) ---
while getopts "u:p:d:" opt; do
  case $opt in
    u) USERNAME="$OPTARG" ;;
    p) PASSWORD="$OPTARG" ;;
    d) DOWNLOAD_URL="$OPTARG" ;;
    *) usage ;;
  esac
done

# Prüfen, ob es den Schema-Benutzer in MariaDB schon gibt
USER_EXISTS=false
if command -v mariadb &> /dev/null; then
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
    if [ "${MARIADB_PORT_CLOSED:-false}" = true ]; then
        echo "Hinweis: Weder Socket noch Port ${MARIADB_PORT} der MariaDB sind erreichbar."
    fi
    USER_COUNT=$(MYSQL_PWD="$MARIADB_ROOT_PASSWORD" mariadb "${MARIADB_CONN[@]}" -u root -N -B \
        -e "SELECT COUNT(*) FROM mysql.user WHERE User='${USERNAME//\'/\'\'}';" 2>/dev/null || echo "")
    if [ -z "$USER_COUNT" ]; then
        echo "Hinweis: Die Benutzer in MariaDB konnten nicht geprüft werden."
    elif [ "$USER_COUNT" -gt 0 ]; then
        USER_EXISTS=true
        echo "✓ Der Datenbankbenutzer '$USERNAME' existiert bereits."
    else
        echo "✓ Der Datenbankbenutzer '$USERNAME' existiert noch nicht und wird angelegt."
    fi
else
    echo "Hinweis: Kein mariadb-Client gefunden, die Prüfung auf vorhandene Benutzer entfällt."
fi

# Vorhandener Benutzer ohne -p: ein neues Zufallspasswort würde nicht zum
# bestehenden Passwort passen, daher abbrechen
if [ "$USER_EXISTS" = true ] && [ -z "$PASSWORD" ]; then
    echo "Fehler: Den Benutzer '$USERNAME' gibt es bereits."
    echo "Bitte sein vorhandenes Passwort mit -p angeben oder mit -u einen anderen Benutzer wählen."
    exit 1
fi

# Passwort generieren, falls nicht mit -p angegeben
if [ -z "$PASSWORD" ]; then
    PASSWORD=$(head /dev/urandom | tr -dc 'A-Za-z0-9' | head -c 16)
    PW_WAS_GENERATED=true
else
    PW_WAS_GENERATED=false
fi

echo "Schema-Benutzer: $USERNAME"

# Ordner erstellen, falls er nicht existiert
mkdir -p "$TESTDB_DIR"

# --- ZWEI PFADE: Einzel-Download ODER Git-Repo ---
if [ -n "$DOWNLOAD_URL" ]; then
    echo -e "\n=== Einzelne Datei herunterladen ==="
    echo "URL: $DOWNLOAD_URL"
    FILE_NAME=$(basename "$DOWNLOAD_URL")
    TARGET="${TESTDB_DIR}/${FILE_NAME}"

    # Nur herunterladen, wenn die Datei fehlt oder auf dem Server neuer ist
    if command -v curl &> /dev/null; then
        if [ -f "$TARGET" ]; then
            curl -sfL -z "$TARGET" -o "$TARGET" "$DOWNLOAD_URL"
        else
            curl -sfL -o "$TARGET" "$DOWNLOAD_URL"
        fi
    elif command -v wget &> /dev/null; then
        ( cd "$TESTDB_DIR" && wget -q -N "$DOWNLOAD_URL" )
    else
        echo "Fehler: Weder curl noch wget ist installiert, um die Datei herunterzuladen."
        exit 1
    fi
    echo "✓ Datei '$FILE_NAME' liegt in '$TESTDB_DIR/'."

    # Nur diese eine Datei importieren
    sqlite_files=("$TARGET")

else
    echo -e "\n=== 1. Prüfe Git-Installation ==="
    if ! command -v git &> /dev/null; then
        echo "Git ist nicht installiert. Installiere Git..."
        apt-get update && apt-get install -y git
    else
        echo "✓ Git ist bereits installiert."
    fi

    echo -e "\n=== 2. Testdatenbanken aktualisieren (nur Änderungen) ==="
    # Ist der Ordner noch kein Git-Repository (neu oder nur mit Einzel-Downloads),
    # wird er zu einem gemacht - vorhandene Dateien bleiben dabei erhalten.
    if [ ! -d "${TESTDB_DIR}/.git" ]; then
        git -C "$TESTDB_DIR" init -q
        git -C "$TESTDB_DIR" remote add origin "$REPO_URL"
    fi

    OLD_COMMIT=$(git -C "$TESTDB_DIR" rev-parse -q --verify HEAD || true)
    # Nur den aktuellen Stand holen (--depth 1); Git überträgt dabei nur
    # Dateien, die sich gegenüber dem vorhandenen Stand geändert haben.
    git -C "$TESTDB_DIR" fetch -q --depth 1 origin HEAD
    NEW_COMMIT=$(git -C "$TESTDB_DIR" rev-parse FETCH_HEAD)

    if [ "$OLD_COMMIT" = "$NEW_COMMIT" ]; then
        echo "✓ Testdatenbanken sind bereits aktuell, es wurde nichts heruntergeladen."
    else
        git -C "$TESTDB_DIR" reset -q --hard FETCH_HEAD
        if [ -n "$OLD_COMMIT" ]; then
            echo "✓ Testdatenbanken aktualisiert. Geänderte Dateien:"
            git -C "$TESTDB_DIR" diff --name-only "$OLD_COMMIT" "$NEW_COMMIT" 2>/dev/null | sed 's/^/   /' || true
        else
            echo "✓ Testdatenbanken heruntergeladen."
        fi
    fi

    echo -e "\n=== 3. Suche nach .sqlite Dateien im Ordner '$TESTDB_DIR' ==="
    shopt -s nullglob
    sqlite_files=("${TESTDB_DIR}"/*.sqlite)
fi

if [ ${#sqlite_files[@]} -eq 0 ]; then
    echo "Keine .sqlite-Dateien im Ordner '$TESTDB_DIR' gefunden."
    exit 0
fi

echo "Gefundene Dateien: ${#sqlite_files[@]}"


echo -e "\n=== 4. Führe Import via Curl für jede Datei aus ==="
for file in "${sqlite_files[@]}"; do
    # Dateinamen isolieren und Endung abschneiden für den Schema-Namen
    file_name=$(basename "$file")
    SCHEMA_NAME="${file_name%.sqlite}"

    echo "----------------------------------------"
    echo "Verarbeite Datei: $file"
    echo "Ziel-Schema:      $SCHEMA_NAME"
    
    curl -k -X POST "${API_URL}${SCHEMA_NAME}" \
      -u "root:${MARIADB_ROOT_PASSWORD}" \
      -H 'accept: application/json' \
      -H 'Content-Type: multipart/form-data' \
      -F "database=@${file}" \
      -F "schemaUsername=${USERNAME}" \
      -F "schemaUserPassword=${PASSWORD}"

    echo -e "\n"
done

echo "=== Fertig! ==="
echo "Schema-Benutzer für die importierten Datenbanken: $USERNAME"
if [ "$PW_WAS_GENERATED" = true ]; then
    echo "WICHTIG: Das generierte Passwort für '$USERNAME' lautet: $PASSWORD"
fi