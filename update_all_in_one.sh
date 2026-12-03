#!/bin/bash
##############################################################################
# Aktualisiert einen mit install_all_in_one.sh eingerichteten Testserver (Releases)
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
Verwendung: bash $(basename "$0") -v <Version> [-sm]

Aktualisiert einen mit install_all_in_one.sh eingerichteten Testserver auf
die angegebene Release-Version:
  1. alle Datenbanken des SVWS-Servers löschen     (delete_all_svws_dbs.sh)
  2. SVWS-Server mit dem Linux-Installer aktualisieren (--update)
  3. SVWS-Tools derselben Version einspielen      (install_tools.sh)
  4. WeNoM neu einspielen, inkl. neuer WeNoM-Datenbank und neuem Secret
                                                  (update_wenom_testserver.sh)
  5. WebLuPO neu einspielen                       (update_weblupo_testserver.sh)
  6. Testdatenbanken neu importieren              (create_svws_testdbs.sh)
  7. Benutzerkennwörter neu setzen                (generate_svws_userpasswords.sh)
  8. Übersichtsseite und Testzugang aktualisieren

Alle Passwörter werden aus der .env im Ordner dieses Skripts gelesen
(MARIADB_ROOT_PASSWORD, TESTDB_ADMIN_PASSWORD, TESTDB_SCHEMA_USER,
TESTDB_SCHEMA_PASSWORD) und bleiben damit gleich.

ACHTUNG: Alle Datenbanken und alle WeNoM-Daten werden gelöscht!

Optionen:
  -v  Release-Version des SVWS-Servers, z. B. 1.5.1 (Pflicht)
  -sm Schulungsmodus: Alle Benutzer der Testdatenbanken (auch die Lehrkräfte)
      erhalten wieder das gemeinsame Passwort. Es wird aus der .env gelesen
      (TESTDB_ADMIN_PASSWORD, bei der Installation mit -sm = Passwort aus -p).
      Ohne -sm erhalten alle Benutzer außer Admin zufällige Kennwörter.
  -h  Diese Hilfe anzeigen (auch -help oder --help)

Beispiele:
  bash $(basename "$0") -v 1.5.1
  bash $(basename "$0") -v 1.5.1 -sm     # Schulungsserver
EOF
    exit "${1:-1}"
}

for arg in "$@"; do
    if [[ "$arg" == "-h" || "$arg" == "-help" || "$arg" == "--help" ]]; then
        usage 0
    fi
done

SVWSVERSION=""
TRAINING_MODE=false

# -sm besteht aus zwei Buchstaben: für getopts in -m umschreiben
ARGS=()
for arg in "$@"; do
    [ "$arg" = "-sm" ] && arg="-m"
    ARGS+=("$arg")
done
set -- "${ARGS[@]}"

while getopts "v:m" opt; do
    case $opt in
        v) SVWSVERSION="${OPTARG#v}" ;;
        m) TRAINING_MODE=true ;;
        *) usage ;;
    esac
done
if [ -z "$SVWSVERSION" ]; then
    echo "Fehler: Die Version (-v) muss angegeben werden."
    usage
fi

# --- Pfade (wie in install_all_in_one.sh) ---
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="${SCRIPT_DIR}/.env"
SVWS_APP_PATH="/opt/app/svws"
SVWS_CONFIG="${SVWS_APP_PATH}/svwsconfig.json"
WENOM_DIR="/var/www/html/wenom"
INDEX_FILE="/var/www/html/index.html"
TESTZUGANG_DIR="/var/www/html/Testzugang"
PASSWORD_DIR="${SCRIPT_DIR}/Kennwoerter"
RELEASE_URL="https://github.com/SVWS-NRW/SVWS-Server/releases/download/v${SVWSVERSION}"

# --- Voraussetzungen prüfen (vor jeder Änderung) ---
for s in delete_all_svws_dbs.sh install_tools.sh update_wenom_testserver.sh update_weblupo_testserver.sh \
         create_svws_testdbs.sh generate_svws_userpasswords.sh; do
    if [ ! -f "${SCRIPT_DIR}/${s}" ]; then
        echo "Fehler: ${s} wurde in ${SCRIPT_DIR} nicht gefunden."
        exit 1
    fi
done
for f in "$ENV_FILE" "$SVWS_CONFIG" "$WENOM_DIR"; do
    if [ ! -e "$f" ]; then
        echo "Fehler: $f nicht gefunden. Wurde der Server mit install_all_in_one.sh eingerichtet?"
        exit 1
    fi
done

# --- Passwörter aus der .env lesen ---
env_value() {
    grep -E "^$1=" "$ENV_FILE" | tail -n 1 | cut -d '=' -f2- | tr -d '"' | tr -d "'"
}
MARIADB_ROOT_PASSWORD=$(env_value MARIADB_ROOT_PASSWORD)
TESTDB_ADMIN_PASSWORD=$(env_value TESTDB_ADMIN_PASSWORD)
SCHEMA_USER=$(env_value TESTDB_SCHEMA_USER)
SCHEMA_USER="${SCHEMA_USER:-svwsadmin}"
SCHEMA_PASSWORD=$(env_value TESTDB_SCHEMA_PASSWORD)

for key in MARIADB_ROOT_PASSWORD TESTDB_ADMIN_PASSWORD TESTDB_SCHEMA_PASSWORD; do
    if [ -z "$(env_value "$key")" ]; then
        echo "Fehler: ${key} fehlt in ${ENV_FILE}."
        if [ "$key" = "TESTDB_SCHEMA_PASSWORD" ]; then
            echo "Das Passwort des Schema-Benutzers steht in ${TESTZUGANG_DIR}/MariaDB.txt"
            echo "und kann als Zeile TESTDB_SCHEMA_PASSWORD=... in die .env eingetragen werden."
        fi
        exit 1
    fi
done

# Schulungsmodus: alle übrigen Benutzer erhalten das gemeinsame Passwort,
# sonst zufällige Kennwörter
if [ "$TRAINING_MODE" = true ]; then
    USER_PASSWORD="$TESTDB_ADMIN_PASSWORD"
    if [ "$MARIADB_ROOT_PASSWORD" != "$TESTDB_ADMIN_PASSWORD" ]; then
        echo "Hinweis: In der .env unterscheiden sich MARIADB_ROOT_PASSWORD und TESTDB_ADMIN_PASSWORD."
        echo "Der Server wurde offenbar nicht mit -sm installiert. Alle Benutzer erhalten"
        echo "trotzdem das Admin-Kennwort aus TESTDB_ADMIN_PASSWORD."
    fi
else
    USER_PASSWORD=""
fi

# --- Für den Aufruf per cron ---
# cron setzt nur PATH=/usr/bin:/bin; dpkg, der Linux-Installer u. a. brauchen
# auch die sbin-Verzeichnisse
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin${PATH:+:$PATH}"

# Nur ein Lauf gleichzeitig (z. B. cron und ein Aufruf von Hand)
LOCK_FILE="/run/$(basename "$0" .sh).lock"
exec 9>"$LOCK_FILE"
if ! flock -n 9; then
    echo "Fehler: $(basename "$0") läuft bereits (Sperre ${LOCK_FILE})."
    exit 1
fi

# Keine Rückfragen von apt/dpkg, auch nicht bei geänderten Konfigurationsdateien:
# vorhandene Konfigurationen werden behalten. APT_CONFIG gilt auch für apt-Aufrufe
# in den aufgerufenen Skripten und im Linux-Installer.
export DEBIAN_FRONTEND=noninteractive
APT_CONF_FILE=$(mktemp)
cat > "$APT_CONF_FILE" <<'EOF'
Dpkg::Options { "--force-confdef"; "--force-confold"; };
EOF
export APT_CONFIG="$APT_CONF_FILE"
trap 'rm -f "$APT_CONF_FILE"' EXIT

# --- Gesamte Ausgabe zusätzlich in eine Logdatei schreiben ---
LOG_DIR="${SCRIPT_DIR}/log"
mkdir -p "$LOG_DIR"
chmod 700 "$LOG_DIR"
LOG_FILE="${LOG_DIR}/update_all_in_one_$(date '+%Y%m%d_%H%M%S').log"
touch "$LOG_FILE"
chmod 600 "$LOG_FILE"    # enthält Kennwörter, daher nur für root lesbar
exec > >(tee -a "$LOG_FILE") 2>&1
echo "Protokoll des Updates: $LOG_FILE"

shopt -s nullglob

# Setzt einen Eintrag in der svwsconfig.json (legt ihn an, falls er fehlt)
set_svws_config() {
    local key="$1" value="$2" tmp
    tmp=$(mktemp)
    if jq --arg k "$key" --arg v "$value" '.[$k] = $v' "$SVWS_CONFIG" > "$tmp"; then
        cat "$tmp" > "$SVWS_CONFIG"
        rm -f "$tmp"
        echo "${SVWS_CONFIG}: \"${key}\" : \"${value}\""
    else
        rm -f "$tmp"
        echo "Fehler: ${SVWS_CONFIG} konnte nicht gelesen werden."
        return 1
    fi
}

# Ersetzt den Inhalt des ersten <tbody> einer HTML-Datei durch neue Zeilen
replace_first_tbody() {
    local file="$1" rows="$2" tmp
    tmp=$(mktemp)
    if ROWS="$rows" awk '
        !done && /<tbody>/   { print; printf "%s", ENVIRON["ROWS"]; skip=1; next }
        skip && /<\/tbody>/  { skip=0; done=1 }
        !skip                { print }
        END { if (!done) exit 1 }
    ' "$file" > "$tmp"; then
        cat "$tmp" > "$file"
        rm -f "$tmp"
    else
        rm -f "$tmp"
        echo "Fehler: In ${file} wurde keine Tabelle gefunden."
        return 1
    fi
}

# Eine Tabellenzeile mit Link
table_row() {
    printf '                <tr>\n                    <td><a href="%s">%s</a></td>\n                </tr>\n' "$1" "$2"
}

# Einstellungen merken, die das Installer-Update evtl. zurücksetzt
SERVERMODE=$(jq -r '.ServerMode // empty' "$SVWS_CONFIG")
APPS_PATH=$(jq -r '.AppsPath // empty' "$SVWS_CONFIG")

echo "Aktualisiere All-in-one-Testserver auf Version ${SVWSVERSION}..."
if ! { apt-get update && apt-get upgrade -y && apt-get autoremove -y; }; then
    echo "WARNUNG: Das Update des Basissystems (apt) ist fehlgeschlagen. Das Update läuft trotzdem weiter."
fi

#############################################
# 1. Alle Datenbanken des SVWS-Servers löschen
#############################################
if ! bash "${SCRIPT_DIR}/delete_all_svws_dbs.sh" -Y; then
    echo "Fehler: delete_all_svws_dbs.sh wurde mit einem Fehler beendet."
    exit 1
fi

#############################################
# 2. SVWS-Server mit dem Linux-Installer aktualisieren
#############################################
# Der Installer liest seine Antworten aus der .env im aktuellen Verzeichnis
INSTALL_WORK_DIR=$(mktemp -d)
echo "Lade install-${SVWSVERSION}.sh und linux-installer-${SVWSVERSION}.tar.gz..."
if ! wget -q -O "${INSTALL_WORK_DIR}/install-${SVWSVERSION}.sh" "${RELEASE_URL}/install-${SVWSVERSION}.sh" \
   || ! wget -q -O "${INSTALL_WORK_DIR}/linux-installer-${SVWSVERSION}.tar.gz" "${RELEASE_URL}/linux-installer-${SVWSVERSION}.tar.gz"; then
    rm -rf "${INSTALL_WORK_DIR:?}"
    echo "Fehler: Der Linux-Installer ${SVWSVERSION} konnte nicht geladen werden (gibt es dieses Release?)."
    exit 1
fi
cp "$ENV_FILE" "$INSTALL_WORK_DIR"/

echo "Aktualisiere SVWS-Server mit install-${SVWSVERSION}.sh --update..."
( cd "$INSTALL_WORK_DIR" && bash "./install-${SVWSVERSION}.sh" --update )
INSTALLER_RC=$?
rm -rf "${INSTALL_WORK_DIR:?}"

# Der Linux-Installer liefert nicht immer einen verlässlichen Exit-Code.
# Maßgeblich ist daher, ob der Dienst svws danach läuft.
sleep 5
if systemctl is-active --quiet svws; then
    [ "$INSTALLER_RC" -ne 0 ] && echo "Hinweis: Der Installer meldete Exit-Code ${INSTALLER_RC}, der Dienst svws läuft aber."
else
    echo "Fehler: Das Update des SVWS-Servers ist fehlgeschlagen (Exit-Code ${INSTALLER_RC}, Dienst svws läuft nicht)."
    exit 1
fi

# ServerMode und AppsPath wiederherstellen, falls das Update sie zurückgesetzt hat
[ -n "$SERVERMODE" ] && set_svws_config "ServerMode" "$SERVERMODE"
[ -n "$APPS_PATH" ] && set_svws_config "AppsPath" "$APPS_PATH"
systemctl restart svws

#############################################
# 3. SVWS-Tools derselben Version einspielen
#############################################
if ! bash "${SCRIPT_DIR}/install_tools.sh" -v "$SVWSVERSION"; then
    echo "Hinweis: Die SVWS-Tools ${SVWSVERSION} konnten nicht installiert werden, das Update läuft weiter."
fi

#############################################
# 4. WeNoM neu einspielen
#############################################
# update_wenom_testserver.sh löscht die WeNoM-Installation inkl. Datenbank,
# spielt die neue Version ein, startet PHP-FPM neu und legt über api/setup
# eine neue app.sqlite und ein neues client.sec an (-y: ohne Rückfrage)
if ! bash "${SCRIPT_DIR}/update_wenom_testserver.sh" -v "$SVWSVERSION" -y; then
    echo "Fehler: update_wenom_testserver.sh wurde mit einem Fehler beendet."
    exit 1
fi
for f in app.sqlite client.sec; do
    if [ ! -f "${WENOM_DIR}/db/${f}" ]; then
        echo "Fehler: ${WENOM_DIR}/db/${f} wurde nicht angelegt."
        exit 1
    fi
done

#############################################
# 5. WebLuPO neu einspielen
#############################################
if ! bash "${SCRIPT_DIR}/update_weblupo_testserver.sh" -v "$SVWSVERSION"; then
    echo "Fehler: update_weblupo_testserver.sh wurde mit einem Fehler beendet."
    exit 1
fi

#############################################
# 6. Testdatenbanken neu importieren
#############################################
# Warten, bis der SVWS-Server nach dem Neustart antwortet (max. 5 Minuten)
echo "Warte auf den SVWS-Server..."
for i in $(seq 1 60); do
    curl -k -s -o /dev/null "https://localhost:8443/" && break
    sleep 5
done

if ! ( cd "$SCRIPT_DIR" \
        && bash ./create_svws_testdbs.sh -u "$SCHEMA_USER" -p "$SCHEMA_PASSWORD" ); then
    echo "Fehler: create_svws_testdbs.sh wurde mit einem Fehler beendet."
    exit 1
fi

#############################################
# 7. Benutzerkennwörter neu setzen
#############################################
mkdir -p "$PASSWORD_DIR"
chmod 700 "$PASSWORD_DIR"
rm -f "${PASSWORD_DIR:?}"/*

FAILED_DBS=()
for db_file in "${SCRIPT_DIR}/SVWS-TestSqlites"/*.sqlite; do
    DB_NAME=$(basename "$db_file" .sqlite)
    echo "Setze Kennwörter in Datenbank ${DB_NAME}..."
    # Admin hat in den frisch importierten Datenbanken noch kein Kennwort;
    # das neue Admin-Kennwort ist TESTDB_ADMIN_PASSWORD aus der .env
    if ! SCHEMA_NAME="$DB_NAME" \
         MARIADB_ROOT_PASSWORD="$MARIADB_ROOT_PASSWORD" \
         SVWS_ADMIN="Admin" \
         SVWS_ADMIN_PW="" \
         USER_PASSWORD="$USER_PASSWORD" \
         OUTPUT_FILE="${PASSWORD_DIR}/Kennwoerter_${DB_NAME}.txt" \
         bash "${SCRIPT_DIR}/generate_svws_userpasswords.sh" -np "$TESTDB_ADMIN_PASSWORD"; then
        FAILED_DBS+=("$DB_NAME")
    fi
done
chmod 600 "$PASSWORD_DIR"/*.txt 2>/dev/null || true
if [ ${#FAILED_DBS[@]} -gt 0 ]; then
    echo "Hinweis: Fehler beim Setzen der Kennwörter in: ${FAILED_DBS[*]}"
fi

#############################################
# 8. Übersichtsseite und Testzugang aktualisieren
#############################################
if [ -f "$INDEX_FILE" ]; then
    UPDATE_DATE=$(date '+%Y-%m-%d %H:%M')
    sed -i "s|<p><b>VERSION .*</b></p>|<p><b>VERSION ${SVWSVERSION} - AKTUALISIERT ${UPDATE_DATE}</b></p>|" "$INDEX_FILE"
    echo "Übersichtsseite aktualisiert: ${INDEX_FILE}"
fi

# Testzugang nur, wenn er eingerichtet ist (Installation mit -a)
if [ -f "${TESTZUGANG_DIR}/index.html" ]; then
    # Kennwortlisten und WeNoM-Secret austauschen
    rm -f "${TESTZUGANG_DIR:?}"/Kennwoerter_*.txt
    cp "$PASSWORD_DIR"/Kennwoerter_*.txt "$TESTZUGANG_DIR"/ 2>/dev/null || true
    cat "${WENOM_DIR}/db/client.sec" > "${TESTZUGANG_DIR}/wenom_credential.txt"

    # Alle txt-Dateien verlinken: MariaDB und WeNoM zuerst, dann die Kennwortlisten
    TESTZUGANG_ROWS=""
    for f in MariaDB.txt wenom_credential.txt; do
        [ -f "${TESTZUGANG_DIR}/${f}" ] && TESTZUGANG_ROWS+=$(table_row "$f" "$f")$'\n'
    done
    while IFS= read -r f; do
        TESTZUGANG_ROWS+=$(table_row "$f" "$f")$'\n'
    done < <(find "$TESTZUGANG_DIR" -maxdepth 1 -type f -name '*.txt' \
                  ! -name MariaDB.txt ! -name wenom_credential.txt -printf '%f\n' | sort)
    replace_first_tbody "${TESTZUGANG_DIR}/index.html" "$TESTZUGANG_ROWS" || exit 1

    # Admin-Kennwort im Text aktualisieren (ein evtl. Punkt dahinter entfällt)
    sed -i "s|dasselbe Kennwort: <b>[^<]*</b>\.\?|dasselbe Kennwort: <b>${TESTDB_ADMIN_PASSWORD}</b>|" \
        "${TESTZUGANG_DIR}/index.html"

    chown -R www-data:www-data "$TESTZUGANG_DIR"
    find "$TESTZUGANG_DIR" -type f -exec chmod 644 {} +
    echo "Testzugang aktualisiert: ${TESTZUGANG_DIR}"
fi

echo "------------------------------------------------"
echo "Update auf Version ${SVWSVERSION} abgeschlossen."
if [ "$TRAINING_MODE" = true ]; then
    echo "SCHULUNGSMODUS: Admin und alle übrigen Benutzer der Testdatenbanken haben das gemeinsame Passwort."
fi
echo "SVWS-Benutzer 'Admin' in allen Testdatenbanken, Passwort: $TESTDB_ADMIN_PASSWORD"
echo "Protokoll des Updates: $LOG_FILE"
echo "------------------------------------------------"
