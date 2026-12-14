#!/bin/bash
##############################################################################
# Lädt alle Skripte dieser Sammlung herunter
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

# Ordner im Repository, die vollständig heruntergeladen werden
FOLDERS=(Dockerskripte Proxmoxskripte Testserverskripte)

# --- Hilfe ---
usage() {
    cat <<EOF
Verwendung: bash $(basename "$0")

Lädt die Ordner ${FOLDERS[*]}
aus github.com/kleind-svws-nrw/SVWS-Testserver (Branch main) vollständig
in gleichnamige Unterordner des aktuellen Verzeichnisses herunter:

  ./Dockerskripte/      Skripte für SVWS-Server in Docker-Containern
  ./Proxmoxskripte/     Skripte für Proxmox (LXC-Container)
  ./Testserverskripte/  Installationsskripte für Test- und Schulungsserver

Vorhandene Dateien werden überschrieben. Vorher werden das System
aktualisiert und curl sowie jq installiert.

Optionen:
  -h  Diese Hilfe anzeigen

Beispiel:
  bash $(basename "$0")
  cd Testserverskripte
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

OWNER="kleind-svws-nrw"
REPO="SVWS-Testserver"
BRANCH="main"          # nur stabile Stände
API_BASE="https://api.github.com/repos/${OWNER}/${REPO}/contents"

apt update && apt upgrade -y && apt autoremove -y
apt install curl jq -y

BASE_DIR="$(pwd)"
FILE_COUNT=0

# Lädt einen Ordner des Repositorys samt Unterordnern herunter.
#   download_dir <Pfad im Repository> <lokaler Ordner>
download_dir() {
    local repo_path="$1" local_dir="$2" listing type name url
    mkdir -p "$local_dir"

    if ! listing=$(curl -fsSL "${API_BASE}/${repo_path}?ref=${BRANCH}"); then
        echo "Fehler: Dateiliste von ${repo_path} konnte nicht geladen werden."
        return 1
    fi
    # Die API liefert bei Fehlern (z. B. Ordner fehlt, Abruflimit) kein Array
    if [ "$(jq -r 'type' <<< "$listing")" != "array" ]; then
        echo "Fehler: ${repo_path}: $(jq -r '.message // "unerwartete Antwort"' <<< "$listing")"
        return 1
    fi

    while IFS=$'\t' read -r type name url; do
        case "$type" in
            file)
                echo "Lade ${repo_path}/${name} ..."
                curl -fsSL -o "${local_dir}/${name}" "$url"
                FILE_COUNT=$((FILE_COUNT + 1))
                ;;
            dir)
                download_dir "${repo_path}/${name}" "${local_dir}/${name}"
                ;;
        esac
    done < <(jq -r '.[] | [.type, .name, (.download_url // "")] | @tsv' <<< "$listing")
}

for folder in "${FOLDERS[@]}"; do
    echo "=== ${folder} ==="
    download_dir "$folder" "${BASE_DIR}/${folder}"
    # Skripte ausführbar machen
    find "${BASE_DIR}/${folder}" -name '*.sh' -exec chmod +x {} +
done

echo
echo "Fertig: ${FILE_COUNT} Dateien geladen nach:"
for folder in "${FOLDERS[@]}"; do
    echo "  ${BASE_DIR}/${folder}"
done
