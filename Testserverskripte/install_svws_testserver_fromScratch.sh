#!/bin/bash
##############################################################################
# Installiert den SVWS-Server auf Basis eines GitHub-Branches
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
Verwendung: bash $(basename "$0") [-m <ServerMode>] [-b <Branch>] [-p <Passwort>] [-t <Tools-Version>]

Baut den SVWS-Server aus einem GitHub-Branch nach /opt/app/SVWS-Server
und richtet ihn als systemd-Dienst svws ein (Port 8443).
Das MariaDB-Root-Passwort wird in die Datei .env neben diesem Skript
geschrieben (MARIADB_ROOT_PASSWORD=...). Danach werden die SVWS-Tools mit
install_tools.sh installiert (muss neben diesem Skript liegen).

Optionen:
  -m  ServerMode, z. B. dev, alpha, beta, stable (optional, Standard: dev)
  -b  Git-Branch, z. B. dev oder master (optional, Standard: dev)
  -p  Passwort für den MariaDB-Root-User (optional, sonst Zufallsgenerierung)
  -t  Version der SVWS-Tools, z. B. 1.5.1
      (optional, sonst lädt install_tools.sh das neueste Release)
  -h  Diese Hilfe anzeigen

Beispiel:
  bash $(basename "$0") -p svwsadmin
EOF
    exit "${1:-1}"
}

# -h / --help auswerten, bevor am System etwas verändert wird
for arg in "$@"; do
    if [[ "$arg" == "-h" || "$arg" == "--help" ]]; then
        usage 0
    fi
done

# Ordner dieses Skripts (hier wird die .env abgelegt)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="${SCRIPT_DIR}/.env"

# Standardwerte
BRANCH="dev"
SERVERMODE="dev"
MARIADB_ROOT_PASSWORD=""
TOOLSVERSION=""

# Parameter mit getopts einlesen
while getopts "p:b:m:t:" opt; do
  case $opt in
    t) TOOLSVERSION="${OPTARG#v}" ;;
    p) MARIADB_ROOT_PASSWORD="$OPTARG" ;;
    b) BRANCH="$OPTARG" ;;
    m) SERVERMODE="$OPTARG" ;;
    *) usage ;;
  esac
done

# Fallback, falls -b oder -m mit leerem Wert übergeben wurden
[ -z "$BRANCH" ] && BRANCH="dev"
[ -z "$SERVERMODE" ] && SERVERMODE="dev"
echo "Verwende Branch: $BRANCH, ServerMode: $SERVERMODE"

# Passwort generieren, falls nicht angegeben
if [ -z "$MARIADB_ROOT_PASSWORD" ]; then
    MARIADB_ROOT_PASSWORD=$(head /dev/urandom | tr -dc 'A-Za-z0-9' | head -c 16)
    PW_WAS_GENERATED=true
else
    PW_WAS_GENERATED=false
fi

TEMURINVERSION=temurin-21-jdk
PORT=8443

#############################################
# Sprache: de_DE.UTF-8 prüfen und bei Bedarf einrichten
if ! locale -a 2>/dev/null | grep -qi '^de_DE\.utf-\?8$'; then
    echo "de_DE.UTF-8 fehlt, wird eingerichtet..."
    apt-get update
    DEBIAN_FRONTEND=noninteractive apt-get install -y locales
    sed -i '/^# *de_DE.UTF-8 UTF-8/s/^# *//' /etc/locale.gen
    grep -q '^de_DE.UTF-8 UTF-8' /etc/locale.gen || echo 'de_DE.UTF-8 UTF-8' >> /etc/locale.gen
    locale-gen
fi
update-locale LANG=de_DE.UTF-8
export LANG=de_DE.UTF-8
export LC_ALL=de_DE.UTF-8

# Zeitzone: Europe/Berlin prüfen und bei Bedarf setzen
if [ "$(cat /etc/timezone 2>/dev/null)" != "Europe/Berlin" ] || \
   [ "$(readlink -f /etc/localtime)" != "/usr/share/zoneinfo/Europe/Berlin" ]; then
    echo "Setze Zeitzone auf Europe/Berlin..."
    [ -f /usr/share/zoneinfo/Europe/Berlin ] || DEBIAN_FRONTEND=noninteractive apt-get install -y tzdata
    # timedatectl braucht systemd; ohne (z. B. in manchen Containern) direkt setzen
    timedatectl set-timezone Europe/Berlin 2>/dev/null || ln -sf /usr/share/zoneinfo/Europe/Berlin /etc/localtime
    echo "Europe/Berlin" > /etc/timezone
fi

############################################
# Softwarequellen einbinden & Softwareupdate
apt update && apt upgrade -y
# libatomic1 wird von dem Node.js benötigt, das Gradle für den Webclient-Build lädt
apt install -y sudo wget apt-transport-https gpg git zip libatomic1 mariadb-server

# Java (Adoptium) Setup
wget -qO - https://packages.adoptium.net/artifactory/api/gpg/key/public | gpg --dearmor | tee /etc/apt/trusted.gpg.d/adoptium.gpg > /dev/null
echo "deb https://packages.adoptium.net/artifactory/deb $(awk -F= '/^VERSION_CODENAME/{print$2}' /etc/os-release) main" | tee /etc/apt/sources.list.d/adoptium.list
apt update
apt install -y ${TEMURINVERSION}

# MariaDB Server konfigurieren
echo "
ALTER USER 'root'@'localhost' IDENTIFIED BY '${MARIADB_ROOT_PASSWORD}';
DELETE FROM mysql.user WHERE User='';
DROP DATABASE IF EXISTS test;
DELETE FROM mysql.db WHERE Db='test' OR Db='test\\_%';
FLUSH PRIVILEGES;
" > mysql_secure_installation.sql
mariadb < mysql_secure_installation.sql
rm mysql_secure_installation.sql

# MariaDB-Root-Passwort in die .env schreiben (wird z. B. von
# create_svws_testdbs.sh und delete_all_svws_dbs.sh ausgelesen).
# Eine vorhandene .env bleibt erhalten, nur die Passwortzeile wird ersetzt.
touch "$ENV_FILE"
grep -v '^MARIADB_ROOT_PASSWORD=' "$ENV_FILE" > "${ENV_FILE}.tmp" || true
echo "MARIADB_ROOT_PASSWORD=${MARIADB_ROOT_PASSWORD}" >> "${ENV_FILE}.tmp"
mv "${ENV_FILE}.tmp" "$ENV_FILE"
chmod 600 "$ENV_FILE"

# user svws einrichten
if ! id "svws" &>/dev/null; then
    useradd -m -G users -s /bin/bash svws
fi

# SVWS-Server Quellen einrichten und Server bauen
mkdir -p /opt/app/
chown svws:svws /opt/app
cd /opt/app/
sudo -u svws git clone https://github.com/SVWS-NRW/SVWS-Server
cd /opt/app/SVWS-Server
sudo -u svws git switch ${BRANCH}

# Build ohne Tests, inklusive explizitem OpenAPI-Schritt für Stabilität
if ! sudo -u svws ./gradlew :svws-openapi:assembleTranspiled assemble -x test; then
    echo "Fehler: Der Gradle-Build des SVWS-Servers ist fehlgeschlagen."
    exit 1
fi

## Server einrichten
# keystore PW generieren
PASSWORD1=$(head /dev/urandom | tr -dc 'A-Za-z0-9' | head -c 12)
sudo -u svws keytool -genkey -noprompt -alias svws -dname "CN=test, OU=svws, O=svws, L=svws, S=NRW, C=DE" -keystore /opt/app/SVWS-Server/svws-server-app/keystore -storepass ${PASSWORD1} -keypass ${PASSWORD1} -keyalg RSA -validity 1000

# svwsconfig.json erstellen
cp /opt/app/SVWS-Server/svws-server-app/src/main/resources/svwsconfig.json.example /opt/app/SVWS-Server/svws-server-app/svwsconfig.json

# svwsconfig Eintragungen anpassen
sed -i \
  -e '/"PrivilegedDatabaseUser"[[:space:]]*:[[:space:]]*"root",/d' \
  -e 's|"PortHTTPS"[[:space:]]*:[[:space:]]*null|"PortHTTPS" : '"$PORT"'|' \
  -e 's|"ServerMode"[[:space:]]*:[[:space:]]*"[^"]*"|"ServerMode" : "'"${SERVERMODE}"'"|' \
  -e 's|"TLSKeystorePassword"[[:space:]]*:[[:space:]]*"[^"]*"|"TLSKeystorePassword" : "'"${PASSWORD1}"'"|' \
  -e 's|"TLSKeyAlias"[[:space:]]*:[[:space:]]*null|"TLSKeyAlias" : "svws"|' \
  -e 's|"defaultschema"[[:space:]]*:[[:space:]]*"[^"]*"|"defaultschema" : null|' \
  -e 's|"ClientPath"[[:space:]]*:[[:space:]]*"[^"]*"|"ClientPath" : "/opt/app/SVWS-Server/svws-webclient/client/build/output"|' \
  -e 's|"AdminClientPath"[[:space:]]*:[[:space:]]*"[^"]*"|"AdminClientPath" : "/opt/app/SVWS-Server/svws-webclient/admin/build/output"|' \
  -e '/"SchemaKonfiguration"[[:space:]]*:/,/]/c\    "SchemaKonfiguration" : [],' \
  /opt/app/SVWS-Server/svws-server-app/svwsconfig.json
  
# SVWS-Server als Dienst einrichten
chown -R svws:svws /opt/app/SVWS-Server
git config --global --add safe.directory /opt/app/SVWS-Server

echo "[Unit]
Description=SVWS Server
After=network.target mariadb.service

[Service]
User=svws
Type=simple
WorkingDirectory=/opt/app/SVWS-Server/svws-server-app
ExecStart=/bin/bash /opt/app/SVWS-Server/svws-server-app/start_server.sh
Restart=on-failure
RestartSec=5s

[Install]
WantedBy=multi-user.target" > /etc/systemd/system/svws.service

systemctl daemon-reload
systemctl enable svws
systemctl start svws

# SVWS-Tools installieren (install_tools.sh neben diesem Skript)
TOOLS_SCRIPT="${SCRIPT_DIR}/install_tools.sh"
if [ -f "$TOOLS_SCRIPT" ]; then
    # -v nur mit -t übergeben, sonst lädt install_tools.sh das neueste Release
    TOOLS_ARGS=()
    [ -n "$TOOLSVERSION" ] && TOOLS_ARGS=(-v "$TOOLSVERSION")
    if ! bash "$TOOLS_SCRIPT" "${TOOLS_ARGS[@]}"; then
        echo "Hinweis: Die SVWS-Tools konnten nicht installiert werden, der SVWS-Server läuft trotzdem."
    fi
else
    echo "Hinweis: ${TOOLS_SCRIPT} nicht gefunden, die SVWS-Tools werden nicht installiert."
fi

echo "------------------------------------------------"
echo "Installation abgeschlossen."
if [ "$PW_WAS_GENERATED" = true ]; then
    echo "WICHTIG: Das generierte MariaDB-Root-Passwort lautet: $MARIADB_ROOT_PASSWORD"
fi
echo "Das MariaDB-Root-Passwort wurde gespeichert in: $ENV_FILE"
echo "  (Eintrag: MARIADB_ROOT_PASSWORD, nur für root lesbar)"
echo "------------------------------------------------"
