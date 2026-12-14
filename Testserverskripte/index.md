# Installationsskripte für Test- und Schulungsserver

Diese Sammlung enthält Bash-Skripte, mit denen sich Test- und Schulungsserver rund um den SVWS-Server schnell aufsetzen, befüllen und aktualisieren lassen:

+ **All-in-one-Server** mit einem einzigen Aufruf: SVWS-Server, SVWS-Tools, WeNoM, WebLuPO, Testdatenbanken, Kennwortlisten, Übersichtsseite, geschützter Testzugang und auf Wunsch Samba-Freigaben mit dem SchILD3-Setup
+ **Schulungsmodus**, in dem alle Zugänge dasselbe Passwort bekommen
+ SVWS-Server über den offiziellen Linux-Installer oder direkt aus einem GitHub-Branch gebaut
+ WeNoM (auch als Multi-Instanz) und WebLuPO einzeln installieren und aktualisieren
+ Hilfsskripte zum Anlegen, Klonen und Löschen von Datenbanken, zum Löschen von MariaDB-Benutzern und zum Setzen von Benutzerkennwörtern

> **Hinweis:** Die Skripte sind für **Test- und Schulungszwecke** gedacht, nicht für den Produktivbetrieb. Sie arbeiten mit selbstsignierten Zertifikaten, teils weit geöffneten Dateirechten und geben Kennwörter auf der Konsole aus.

## Voraussetzungen

+ Alle Skripte sind mit **Debian 13** getestet und laufen auf einer einfachen Basisinstallation durch.
+ Die Skripte werden als **root** ausgeführt (sie installieren Pakete, legen Dienste an und ändern Systemeinstellungen).
+ Die Installationsskripte prüfen die Systemsprache `de_DE.UTF-8` und die Zeitzone `Europe/Berlin` und richten beides nur bei Bedarf ein (inkl. der Pakete `locales` und `tzdata`). Danach führen sie ein vollständiges `apt upgrade` aus.
+ Jedes Skript zeigt mit `-h` (oder `--help`) eine Hilfe mit allen Optionen und Beispielen an, ohne am System etwas zu verändern.
+ Versionsnummern werden ohne führendes `v` angegeben, also z. B. `1.5.1`. Die passenden Versionen stehen unter [SVWS-Server Releases](https://github.com/SVWS-NRW/SVWS-Server/releases).
+ Für den Build aus dem Quellcode (`…_fromScratch.sh`) braucht der Server genug Arbeitsspeicher, empfohlen sind mindestens **8 GB**. Bricht der Gradle-Build mit Exit-Code `137` ab, war der Speicher zu knapp.

## Schnellanleitung All-in-One-Schulungsserver

Um einen All-in-one-Schulungsserver im aktuellen Release zu erstellen, bitte folgende Befehle als root auf einem frisch installierten Debian ausführen:

```bash
wget https://github.com/kleind-svws-nrw/SVWS-Testserver/raw/refs/heads/main/download_all_scripts.sh
bash download_all_scripts.sh
cd Testserverskripte
bash install_all_in_one.sh -sm -v 1.5.1 -sv 3.6.1 -p SchulungsPasswort
```

`SchulungsPasswort` durch ein eigenes Passwort (mindestens 6 Zeichen) ersetzen. Es gilt im Schulungsmodus (`-sm`) für alle Zugänge. Mit `-v` wird die Version des SVWS-Servers, mit `-sv` die Version von SchILD3 angegeben. Details stehen unter [install_all_in_one.sh](#install_all_in_onesh).

## Übersicht

| Skript | Zweck |
|-|-|
| [download_all_scripts.sh](#download_all_scriptssh) | Lädt alle Skripte herunter (Docker-, Proxmox- und Testserverskripte) |
| **All-in-one** | |
| [install_all_in_one.sh](#install_all_in_onesh) | Kompletter Test- oder Schulungsserver aus den veröffentlichten Releases |
| [update_all_in_one.sh](#update_all_in_onesh) | All-in-one-Server auf eine neue Release-Version bringen |
| [install_all_in_one_fromScratch.sh](#install_all_in_one_fromscratchsh) | Kompletter Testserver, SVWS-Server aus einem GitHub-Branch gebaut |
| [update_all_in_one_fromScratch.sh](#update_all_in_one_fromscratchsh) | Aus dem Branch gebauten All-in-one-Server neu bauen und aktualisieren |
| [update_index_IPs.sh](#update_index_ipssh) | Nach einem IP-Wechsel die IP auf Übersichts- und Testzugang-Seite ersetzen |
| **SVWS-Server** | |
| [install_svws_testserver.sh](#install_svws_testserversh) | SVWS-Server mit dem offiziellen Linux-Installer |
| [install_svws_testserver_fromScratch.sh](#install_svws_testserver_fromscratchsh) | SVWS-Server aus einem GitHub-Branch bauen |
| [update_testserver_fromScratch.sh](#update_testserver_fromscratchsh) | Aus dem Branch gebauten SVWS-Server aktualisieren |
| [install_tools.sh](#install_toolssh) | SVWS-Tools installieren bzw. aktualisieren |
| **WeNoM und WebLuPO** | |
| [install_wenom_testserver.sh](#install_wenom_testserversh) | WeNoM unter Apache2 einrichten |
| [update_wenom_testserver.sh](#update_wenom_testserversh) | WeNoM neu einspielen oder Zertifikat erneuern |
| [generate_new_wenom_cert.sh](#generate_new_wenom_certsh) | Nur das Zertifikat des WeNoM neu erzeugen |
| [wenom_to_multiwenom.sh](#wenom_to_multiwenomsh) | Mehrere WeNoM-Instanzen über eigene Subdomains |
| [install_weblupo_testserver.sh](#install_weblupo_testserversh) | WebLuPO unter nginx einrichten |
| [update_weblupo_testserver.sh](#update_weblupo_testserversh) | WebLuPO auf eine andere Version bringen |
| **Datenbanken** | |
| [create_svws_testdbs.sh](#create_svws_testdbssh) | Testdatenbanken (SQLite) in den SVWS-Server importieren |
| [clone_db.sh](#clone_dbsh) | Eine Datenbank n-mal klonen |
| [delete_all_svws_dbs.sh](#delete_all_svws_dbssh) | Alle Datenbanken des SVWS-Servers löschen |
| [delete_mariadb_user.sh](#delete_mariadb_usersh) | Einen Benutzer aus der MariaDB löschen |
| [generate_svws_userpasswords.sh](#generate_svws_userpasswordssh) | Kennwörter für alle Benutzer einer oder aller Datenbanken setzen |

---

## Skripte herunterladen

### download_all_scripts.sh

Das Skript liegt im Hauptverzeichnis des Repositorys. Es lädt über die GitHub-API (Branch `main`) die Ordner des Repositorys **vollständig** in gleichnamige Unterordner des aktuellen Verzeichnisses herunter:

| Ordner | Inhalt |
|-|-|
| `Dockerskripte/` | Skripte für SVWS-Server in Docker-Containern |
| `Proxmoxskripte/` | Skripte für Proxmox (LXC-Container) |
| `Testserverskripte/` | Installationsskripte für Test- und Schulungsserver (diese Seite) |

Unterordner werden mitgeladen, vorhandene Dateien überschrieben und alle `.sh`-Dateien ausführbar gemacht. Vorab werden das System aktualisiert und `curl` sowie `jq` installiert.

**Beispiel:**

```bash
wget https://github.com/kleind-svws-nrw/SVWS-Testserver/raw/refs/heads/main/download_all_scripts.sh
bash download_all_scripts.sh
cd Testserverskripte
```

> **Tipp:** Die All-in-one-Skripte erwarten die übrigen Skripte im selben Ordner. Am einfachsten lädt man daher immer die ganze Sammlung herunter.

**Download** -> [download_all_scripts.sh](https://github.com/kleind-svws-nrw/SVWS-Testserver/raw/refs/heads/main/download_all_scripts.sh)

---

## All-in-one-Server

Die All-in-one-Skripte richten mit einem Aufruf einen vollständigen Test- oder Schulungsserver ein. Sie rufen dafür die übrigen Skripte dieser Sammlung auf, die deshalb im selben Ordner liegen müssen.

Ergebnis einer All-in-one-Installation:

| Dienst | Adresse |
|-|-|
| SVWS-Server | `https://<Adresse>:8443` |
| SVWS-WeNoM | `https://<Adresse>` (Apache2, nur Port 443) |
| SVWS-WebLuPO | `http://<Adresse>/weblupo/` (nginx, Port 80) |
| SVWS-Tools | `https://<Adresse>:8443/app/start` |
| Übersichtsseite | `http://<Adresse>/` |
| Testzugang | `http://<Adresse>/Testzugang/` (mit Benutzer und Passwort geschützt) |
| Samba-Freigaben (nur mit `-sv`) | `\\<Adresse>\Schild3` und `\\<Adresse>\SVWS-Arbeitsverzeichnis` |

`<Adresse>` ist der mit `-d` angegebene Domainname, sonst die IP-Adresse des Servers.

**Übersichtsseite** (`/var/www/html/index.html`): Section *Testserver* mit Namen und Links zu SVWS-Server, WeNoM, WebLuPO und SVWS-Tools sowie Version und Datum der Installation. Bei der fromScratch-Variante folgen darunter:

+ *Testzugänge* mit dem Link auf den geschützten Ordner `/Testzugang/` (nur wenn ein Testzugang angelegt wurde)
+ *Download Files* mit dem Link auf die Unterseite `http://<Adresse>/Downloads/`. Diese Seite listet die selbst gebauten Dateien (Linux-Installer, WeNoM, WebLuPO) zum Herunterladen.

**Testzugang** (`/var/www/html/Testzugang/`): Der Ordner ist per nginx mit dem Benutzer `svwsadmin` und einem Passwort geschützt (Basic Auth). Die Verschlüsselung übernimmt ein vorgeschalteter Reverse-Proxy. Er enthält:

+ das gemeinsame Kennwort von `Admin` in allen Testdatenbanken
+ `MariaDB.txt` mit dem Root-Passwort und dem Schema-Benutzer der Testdatenbanken
+ `wenom_credential.txt` mit dem Client-Secret des WeNoM für die Synchronisation
+ die Kennwortlisten `Kennwoerter_<Datenbank>.txt` aller Testdatenbanken
+ mit `-sv` zusätzlich die Samba-Freigaben mit Benutzer und Passwort

Ohne Passwort für den Testzugang wird kein Testzugang angelegt, Reste eines früheren Laufs werden entfernt.

**Dateien im Skriptordner** (nach der Installation):

| Datei / Ordner | Inhalt |
|-|-|
| `.env` | Alle Zugangsdaten (nur für root lesbar), siehe [Die Datei .env](#die-datei-env) |
| `log/` | Protokolle aller Installationen und Updates (nur für root lesbar) |
| `Kennwoerter/` | Kennwortlisten `Kennwoerter_<Datenbank>.txt` (nur für root lesbar) |
| `SVWS-TestSqlites/` | Lokale Kopie der Testdatenbanken |

### install_all_in_one.sh

Installiert einen kompletten Test- oder Schulungsserver aus den veröffentlichten Releases. Die Schritte:

1. SVWS-Server mit dem Linux-Installer (`install_svws_testserver.sh`)
2. WeNoM unter Apache2, nur Port 443 (`install_wenom_testserver.sh`)
3. WebLuPO unter nginx, Port 80 (`install_weblupo_testserver.sh`)
4. SVWS-Tools derselben Version nach `/opt/app/svws/tools`, als `AppsPath` in der `svwsconfig.json` eingetragen. Gibt es die SVWS-Tools in dieser Version nicht, wird Version 1.5.1 geladen; klappt auch das nicht, läuft die Installation mit einer Warnung ohne Tools weiter.
5. Testdatenbanken aus [SVWS-NRW/SVWS-TestSqlites](https://github.com/SVWS-NRW/SVWS-TestSqlites) importieren (`create_svws_testdbs.sh`)
6. Benutzerkennwörter in allen Testdatenbanken setzen (`generate_svws_userpasswords.sh`): `Admin` bekommt in allen Datenbanken dasselbe Kennwort, alle übrigen Benutzer ein eigenes
7. Übersichtsseite `http://<Adresse>/`
8. Samba-Freigaben (nur mit `-sv`), siehe unten
9. Geschützter Testzugang `http://<Adresse>/Testzugang/` (nur mit `-a` oder `-sm`)
10. Cronjob beim Systemstart (nur mit `-sm`), siehe Schulungsmodus

**Optionen:**

| Parameter | Info |
|-|-|
| -v | Pflicht: Version des SVWS-Servers. WeNoM, WebLuPO und SVWS-Tools werden in derselben Version geladen. |
| -p | Optional: Passwort für MariaDB-Root und Keystore. Ohne Angabe wird ein Passwort mit 12 bis 16 Zeichen erzeugt, in der `.env` gespeichert und am Ende angezeigt. |
| -d | Optional: Domainname für Übersichtsseite und WeNoM-Zertifikat. Ohne Angabe wird die IP-Adresse verwendet. |
| -a | Optional: Passwort für den Testzugang (Benutzer `svwsadmin`). Ohne `-a` wird kein Testzugang angelegt. |
| -sv | Optional: Version von SchILD3, z. B. `3.6.1`. Nur dann werden Samba und die Freigaben eingerichtet. |
| -sm | Optional: Schulungsmodus, siehe unten. Verlangt `-p`. |

**Samba-Freigaben (`-sv`):**

Mit `-sv` installiert das Skript Samba und richtet zwei Freigaben ein:

| Freigabe | Ordner auf dem Server | Zugriff |
|-|-|-|
| `\\<Adresse>\Schild3` | `/srv/Schild3` | nur lesen |
| `\\<Adresse>\SVWS-Arbeitsverzeichnis` | `/srv/SVWS-Arbeitsverzeichnis` | lesen und schreiben |

+ In `/srv/Schild3` wird `Setup_SchILD3_v<Version>.zip` aus den [SchILD-NRW-3-Releases](https://github.com/SVWS-NRW/Schild-NRW-3/releases) geladen und dort entpackt. Das ZIP bleibt erhalten.
+ Beide Freigaben sind nur für den Benutzer `svwsadmin` zugänglich. Sein Passwort kommt aus `-a`, ohne `-a` wird eins erzeugt. Benutzer und Passwort stehen als `SAMBA_USER` und `SAMBA_PASSWORD` in der `.env`.
+ Einen Gastzugang gibt es bewusst nicht, weil Windows 10 und 11 Gastzugriffe auf SMB-Freigaben standardmäßig blockieren.
+ Gibt es die angegebene SchILD3-Version nicht, bricht das Skript mit der verwendeten URL ab.

**Schulungsmodus (`-sm`):**

Für Schulungsserver bekommen im Schulungsmodus **alle** Zugänge das Passwort aus `-p`:

+ MariaDB-Root und Keystore
+ Schema-Benutzer `svwsadmin` der Testdatenbanken
+ `Admin` und **alle übrigen Benutzer** (z. B. Lehrkräfte) in allen Testdatenbanken
+ Testzugang. Er wird im Schulungsmodus immer angelegt; ein abweichendes `-a` wird ignoriert.
+ Samba (mit `-sv`)

Ohne `-p` oder mit einem Passwort unter 6 Zeichen (Mindestlänge des Keystores) bricht das Skript vor jeder Änderung ab.

Außerdem richtet der Schulungsmodus in der crontab von root einen Eintrag ein, der **beim Systemstart** (nach 60 Sekunden) alles auf die aktuelle IP-Adresse umstellt. Das ist z. B. für geklonte Schulungs-VMs gedacht, die beim Start eine neue IP bekommen:

```
@reboot sleep 60 && /bin/bash <Skriptordner>/generate_new_wenom_cert.sh >> /var/log/cert-boot.log 2>&1 && /bin/bash <Skriptordner>/update_index_IPs.sh >> /var/log/cert-boot.log 2>&1
```

+ [generate_new_wenom_cert.sh](#generate_new_wenom_certsh) erzeugt das WeNoM-Zertifikat für die neue IP.
+ [update_index_IPs.sh](#update_index_ipssh) ersetzt die alte IP auf der Übersichtsseite und der Testzugang-Seite.
+ Wurde mit `-d` eine Domain angegeben, wird nur das Zertifikat erneuert (mit Domain und neuer IP); die Links nutzen dann die Domain und bleiben unverändert.
+ Die Ausgabe steht in `/var/log/cert-boot.log`. Bei einer erneuten Installation wird der Eintrag ersetzt, nicht doppelt angelegt. Andere Einträge der crontab bleiben erhalten.
+ Die beiden Skripte müssen deshalb im Skriptordner liegen bleiben.

**Beispiele:**

```bash
# Testserver, Passwörter werden erzeugt
bash install_all_in_one.sh -v 1.5.1

# Testserver mit Domain, Testzugang und SchILD3-Freigabe
bash install_all_in_one.sh -v 1.5.1 -d testserver.meineschule.de -a Testzugang -sv 3.6.1

# Schulungsserver: überall dasselbe Passwort
bash install_all_in_one.sh -v 1.5.1 -sm -p Schulung2026 -sv 3.6.1
```

Am Ende zeigt das Skript eine Zusammenfassung aller Adressen und Zugangsdaten an.

**Download** -> [install_all_in_one.sh](https://github.com/kleind-svws-nrw/SVWS-Testserver/raw/refs/heads/main/Testserverskripte/install_all_in_one.sh)

### update_all_in_one.sh

Aktualisiert einen mit `install_all_in_one.sh` eingerichteten Server auf eine neue Release-Version. Alle Passwörter werden aus der `.env` im Skriptordner gelesen und bleiben gleich.

1. alle Datenbanken des SVWS-Servers löschen (`delete_all_svws_dbs.sh`)
2. SVWS-Server mit dem Linux-Installer der neuen Version aktualisieren (`--update`), `ServerMode` und `AppsPath` in der `svwsconfig.json` wiederherstellen
3. SVWS-Tools derselben Version einspielen (`install_tools.sh`)
4. WeNoM neu einspielen, inkl. neuer WeNoM-Datenbank und neuem Client-Secret (`update_wenom_testserver.sh`)
5. WebLuPO neu einspielen (`update_weblupo_testserver.sh`)
6. Testdatenbanken neu importieren (`create_svws_testdbs.sh`)
7. Benutzerkennwörter neu setzen (`generate_svws_userpasswords.sh`, Admin-Kennwort aus der `.env`; die übrigen Benutzer erhalten zufällige Kennwörter, mit `-sm` das gemeinsame Passwort)
8. Versionszeile der Übersichtsseite und Testzugang aktualisieren

> **Achtung:** Alle Datenbanken und alle WeNoM-Daten werden gelöscht!

**Optionen:**

| Parameter | Info |
|-|-|
| -v | Pflicht: neue Release-Version des SVWS-Servers |
| -sm | Optional: Schulungsmodus für einen mit `-sm` installierten Server. Alle Benutzer der Testdatenbanken, auch die Lehrkräfte, erhalten wieder das gemeinsame Passwort (aus `TESTDB_ADMIN_PASSWORD` in der `.env`). |

**Beispiele:**

```bash
bash update_all_in_one.sh -v 1.5.2          # Testserver
bash update_all_in_one.sh -v 1.5.2 -sm      # Schulungsserver
```

**Download** -> [update_all_in_one.sh](https://github.com/kleind-svws-nrw/SVWS-Testserver/raw/refs/heads/main/Testserverskripte/update_all_in_one.sh)

### install_all_in_one_fromScratch.sh

Wie `install_all_in_one.sh`, aber der SVWS-Server wird aus einem GitHub-Branch gebaut, z. B. um den aktuellen Entwicklungsstand zu testen:

+ Fehlen Skripte der Sammlung im Skriptordner, werden sie vorab mit `download_all_scripts.sh` geladen.
+ Das Repository [SVWS-NRW/SVWS-Server](https://github.com/SVWS-NRW/SVWS-Server) wird in den Ordner `SVWS-Server` **neben** dem Skriptordner geklont und mit Gradle gebaut (ohne Tests), inkl. Linux-Installer, WeNoM und WebLuPO.
+ Der SVWS-Server wird mit dem selbst gebauten Linux-Installer nach `/opt/app/svws` installiert (Port 8443).
+ WeNoM und WebLuPO werden zuerst aus dem Release installiert und dann durch die selbst gebauten Dateien ersetzt.
+ Die gebauten Dateien liegen in `/var/www/html/Downloads`. Die Unterseite `http://<Adresse>/Downloads/` listet sie zum Herunterladen; die Übersichtsseite verlinkt darauf in der Section *Download Files*.
+ SVWS-Tools (mit Rückfall auf Version 1.5.1), Testdatenbanken, Kennwörter, Übersichtsseite und Testzugang wie bei `install_all_in_one.sh`. Samba-Freigaben und Schulungsmodus gibt es nur bei `install_all_in_one.sh`.

**Optionen:**

| Parameter | Info |
|-|-|
| -m | Optional: ServerMode für die `svwsconfig.json`, z. B. `dev`, `alpha`, `beta`, `stable`. Standard `dev`. |
| -b | Optional: Git-Branch, z. B. `dev` oder `master`. Standard `dev`. |
| -p | Optional: Passwort für MariaDB-Root und Keystore. Ohne Angabe wird eins erzeugt. |
| -v | Optional: Release-Version für WeNoM, WebLuPO und SVWS-Tools. Standard: neueste Version. |
| -d | Optional: Domainname für Übersichtsseite und WeNoM-Zertifikat |
| -a | Optional: Passwort für den Testzugang (Benutzer `svwsadmin`) |

**Beispiele:**

```bash
bash install_all_in_one_fromScratch.sh -p svwsadmin
bash install_all_in_one_fromScratch.sh -b dev -m dev -d testserver.meineschule.de -a Testzugang
```

**Download** -> [install_all_in_one_fromScratch.sh](https://github.com/kleind-svws-nrw/SVWS-Testserver/raw/refs/heads/main/Testserverskripte/install_all_in_one_fromScratch.sh)

### update_all_in_one_fromScratch.sh

Bringt einen mit `install_all_in_one_fromScratch.sh` eingerichteten Server auf den aktuellen Stand seines Git-Branches. Das Skript hat außer `-h` keine Parameter und eignet sich z. B. für einen nächtlichen Cronjob.

1. alte Build-Dateien löschen
2. Quellen holen (`git pull`) und SVWS-Server, Linux-Installer, WeNoM und WebLuPO neu bauen
3. alle Datenbanken des SVWS-Servers löschen
4. WeNoM-Datenbank löschen
5. SVWS-Server mit dem neuen Linux-Installer aktualisieren (`--update`)
6. neues WeNoM einspielen und WeNoM-Datenbank neu einrichten
7. neue WebLuPO einspielen
8. Testdatenbanken neu importieren
9. Benutzerkennwörter neu setzen (Admin-Kennwort aus der `.env`)
10. Download-Seite `http://<Adresse>/Downloads/` mit den neuen Build-Dateien neu aufbauen. Auf der Übersichtsseite ändern sich nur die Build-Zeile und der Link in *Download Files*; die Sections *Testserver* und *Testzugänge* bleiben unverändert.
11. Testzugang aktualisieren (Kennwortlisten, Admin-Kennwort, Links)

> **Achtung:** Alle Datenbanken und alle WeNoM-Daten werden gelöscht!

**Beispiel:**

```bash
bash update_all_in_one_fromScratch.sh
```

**Als nächtlicher Cronjob** (`crontab -e`), z. B. täglich um 3:03 Uhr:

```
3 3 * * * bash /root/Testserverskripte/update_all_in_one_fromScratch.sh >/dev/null 2>&1
```

Das Skript ist dafür vorbereitet: Es setzt einen vollständigen `PATH` (cron kennt nur `/usr/bin:/bin`), lässt `apt`/`dpkg` ohne Rückfragen laufen und behält dabei geänderte Konfigurationsdateien, und es startet nicht, solange ein anderer Lauf noch aktiv ist. `>/dev/null 2>&1` verhindert die tägliche Mail von cron; das Protokoll steht ohnehin im Ordner `log/`. Dasselbe gilt für `update_all_in_one.sh`.

**Download** -> [update_all_in_one_fromScratch.sh](https://github.com/kleind-svws-nrw/SVWS-Testserver/raw/refs/heads/main/Testserverskripte/update_all_in_one_fromScratch.sh)

### update_index_IPs.sh

Passt nach einem Wechsel der IP-Adresse des Servers die Links auf der Übersichtsseite (`/var/www/html/index.html`) und der Testzugang-Seite (`/var/www/html/Testzugang/index.html`) an. Die Seiten müssen von `install_all_in_one.sh` oder `install_all_in_one_fromScratch.sh` erzeugt worden sein.

1. Die **alte IP** wird aus dem Link des SVWS-Servers auf der Übersichtsseite gelesen, z. B. `https://192.168.11.68:8443/` → `192.168.11.68`.
2. Die **neue IP** ist die Adresse der Netzwerkkarte, über die der Server nach außen kommuniziert (Docker-Bridges wie `172.17.0.1` werden so nicht erwischt), oder die mit `-i` angegebene.
3. In beiden Seiten wird **nur die Zahlenfolge** der alten IP ersetzt. Was davor steht (`http://`, `https://`, `\\` bei Samba-Freigaben) und danach (`:8443/`, `/weblupo/`, `/app/start` …), bleibt erhalten. Ähnliche Adressen wie `192.168.11.6` oder `10.192.168.11.68` werden nicht verändert.

Von jeder geänderten Seite wird vorher eine Sicherung `index.html.bak` angelegt. Hat sich die IP nicht geändert, tut das Skript nichts. Fehlt die Testzugang-Seite, wird sie übersprungen.

**Optionen:**

| Parameter | Info |
|-|-|
| -i | Optional: neue IP-Adresse. Hinter NAT oder einem Reverse-Proxy die von außen erreichbare Adresse angeben. |
| -o | Optional: alte IP-Adresse, falls sie nicht aus dem Link des SVWS-Servers gelesen werden kann (z. B. bei einer Installation mit Domain) |
| -w | Optional: Webverzeichnis, Standard `/var/www/html` |

**Beispiele:**

```bash
bash update_index_IPs.sh
bash update_index_IPs.sh -i 192.168.11.70
```

> **Hinweis:** Das WeNoM-Zertifikat enthält die alte IP-Adresse. Das Skript zeigt am Ende den passenden Aufruf von `generate_new_wenom_cert.sh -d <neue IP>` an.

**Download** -> [update_index_IPs.sh](https://github.com/kleind-svws-nrw/SVWS-Testserver/raw/refs/heads/main/Testserverskripte/update_index_IPs.sh)

---

## SVWS-Server installieren

### install_svws_testserver.sh

Installiert den SVWS-Server mit dem auf GitHub veröffentlichten Linux-Installer. Das Skript lädt Installer und Server-Paket der angegebenen Version herunter und schreibt vorab alle Antworten in eine `.env`-Datei im aktuellen Verzeichnis, sodass die Installation ohne Rückfragen durchläuft.

Ergebnis:

+ lokale MariaDB, Root-Passwort = angegebenes oder erzeugtes Passwort
+ SVWS-Server unter `/opt/app/svws`, Konfiguration unter `/etc/app/svws/conf`
+ Keystore mit demselben Passwort, Port `8443`
+ SVWS-Tools derselben Version über `install_tools.sh` (muss neben dem Skript liegen). Schlägt das fehl, läuft der SVWS-Server trotzdem.

Ob die Installation geklappt hat, prüft das Skript am laufenden Dienst `svws`, weil der Exit-Code des Installers nicht zuverlässig ist.

**Optionen:**

| Parameter | Info |
|-|-|
| -v | Pflicht: Version des SVWS-Servers |
| -p | Optional: Passwort für MariaDB-Root und Keystore. Ohne Angabe wird ein Passwort mit 12 bis 16 Zeichen erzeugt, am Ende angezeigt und in der `.env` gespeichert. |

**Beispiel:**

```bash
bash install_svws_testserver.sh -v 1.5.1 -p svwsadmin
```

Der SVWS-Server ist danach unter `https://<Server-IP>:8443` erreichbar.

**Download** -> [install_svws_testserver.sh](https://github.com/kleind-svws-nrw/SVWS-Testserver/raw/refs/heads/main/Testserverskripte/install_svws_testserver.sh)

### install_svws_testserver_fromScratch.sh

Baut den SVWS-Server direkt aus den Quellen eines GitHub-Branches, z. B. um den aktuellen Entwicklungsstand zu testen.

Das Skript:

+ installiert MariaDB, Java (Temurin 21) und `libatomic1` (für den Node.js-Teil des Builds)
+ legt den Benutzer `svws` an
+ klont das Repository nach `/opt/app/SVWS-Server` und baut es mit Gradle (ohne Tests); bricht der Build ab, beendet sich das Skript
+ erzeugt Keystore und `svwsconfig.json` (Port `8443`)
+ richtet den systemd-Dienst `svws` ein und startet ihn
+ schreibt das MariaDB-Root-Passwort als `MARIADB_ROOT_PASSWORD` in eine `.env` neben dem Skript (nur für root lesbar)
+ installiert zum Schluss die SVWS-Tools mit `install_tools.sh`

**Optionen:**

| Parameter | Info |
|-|-|
| -m | Optional: ServerMode, der in die `svwsconfig.json` eingetragen wird, z. B. `stable`. Ohne Angabe wird `dev` verwendet. |
| -b | Optional: Git-Branch, z. B. `master`. Ohne Angabe wird `dev` verwendet. |
| -p | Optional: Passwort für MariaDB-Root. Ohne Angabe wird ein Passwort erzeugt und am Ende angezeigt. |
| -t | Optional: Version der SVWS-Tools. Ohne Angabe wird das neueste Release geladen. |

**Beispiel:**

```bash
bash install_svws_testserver_fromScratch.sh -p svwsadmin                    # Branch und ServerMode dev (Standard)
bash install_svws_testserver_fromScratch.sh -m stable -b master -p svwsadmin -t 1.5.1
```

Der Dienst lässt sich mit `systemctl status svws` prüfen.

**Download** -> [install_svws_testserver_fromScratch.sh](https://github.com/kleind-svws-nrw/SVWS-Testserver/raw/refs/heads/main/Testserverskripte/install_svws_testserver_fromScratch.sh)

### update_testserver_fromScratch.sh

Aktualisiert einen mit `install_svws_testserver_fromScratch.sh` installierten Server: Dienst stoppen, lokale Änderungen in `/opt/app/SVWS-Server` verwerfen, `git pull`, mit Gradle neu bauen (`clean`, `wipe`, `assemble`) und Dienst wieder starten. Zum Schluss prüft das Skript, ob der Dienst `svws` läuft. Der Verlauf wird in `~/svws-update.log` protokolliert.

Das Skript hat außer `-h` keine Parameter und eignet sich z. B. für einen nächtlichen Cronjob.

**Beispiel:**

```bash
bash update_testserver_fromScratch.sh
```

**Download** -> [update_testserver_fromScratch.sh](https://github.com/kleind-svws-nrw/SVWS-Testserver/raw/refs/heads/main/Testserverskripte/update_testserver_fromScratch.sh)

### install_tools.sh

Lädt die [SVWS-Tools](https://github.com/SVWS-NRW/SVWS-Tools/releases) herunter und entpackt das ZIP unverändert in das Installationsverzeichnis. Vorhandene Dateien werden überschrieben. Danach trägt das Skript das Verzeichnis als `AppsPath` in die `svwsconfig.json` ein (der Eintrag wird bei Bedarf angelegt) und startet den SVWS-Server neu.

Die `svwsconfig.json` wird an den üblichen Orten gesucht: `/opt/app/svws` (Linux-Installer), `/opt/app/svws/conf`, `/etc/app/svws/conf` und `/opt/app/SVWS-Server/svws-server-app` (fromScratch).

**Optionen:**

| Parameter | Info |
|-|-|
| -v | Optional: Version der SVWS-Tools. Ohne Angabe wird das neueste Release geladen. |
| -d | Optional: Installationsverzeichnis (absoluter Pfad), Standard `/opt/app/svws/tools` |

**Beispiele:**

```bash
bash install_tools.sh
bash install_tools.sh -v 1.5.1
```

Die SVWS-Tools sind danach unter `https://<Server-IP>:8443/app/start` erreichbar.

**Download** -> [install_tools.sh](https://github.com/kleind-svws-nrw/SVWS-Testserver/raw/refs/heads/main/Testserverskripte/install_tools.sh)

---

## WeNoM und WebLuPO

### install_wenom_testserver.sh

Installiert Apache2 mit PHP 8.4 und richtet den WeNoM unter `/var/www/html/wenom` ein:

+ Apache lauscht nur auf HTTPS (Port 443): `Listen 80` wird in der `/etc/apache2/ports.conf` auskommentiert und die Standard-Site `000-default` gelöscht. Port 80 ist damit frei, z. B. für die WebLuPO unter nginx.
+ ein selbstsigniertes Zertifikat (10 Jahre gültig) wird erzeugt, mit Domain und IP oder nur mit der IP
+ `mod_security2` wird aktiviert
+ nach dem Entpacken wird PHP-FPM neu gestartet
+ zum Schluss wird das Client-Secret für die Synchronisation mit dem SVWS-Server erzeugt und angezeigt

**Optionen:**

| Parameter | Info |
|-|-|
| -v | Pflicht: Version des SVWS-Servers (WeNoM wird passend dazu geladen) |
| -d | Optional: Domainname für Zertifikat und VirtualHost, ohne Angabe wird nur die IP verwendet |

**Beispiel:**

```bash
bash install_wenom_testserver.sh -v 1.5.1 -d wenom.meineschule.de
```

**Download** -> [install_wenom_testserver.sh](https://github.com/kleind-svws-nrw/SVWS-Testserver/raw/refs/heads/main/Testserverskripte/install_wenom_testserver.sh)

### update_wenom_testserver.sh

Spielt den WeNoM unter `/var/www/html/wenom` neu ein, setzt die Rechte, startet PHP-FPM neu, erzeugt ein neues Client-Secret und zeigt es an.

> **Achtung:** Das Update löscht die bestehende Installation einschließlich aller WeNoM-Datenbankeinträge. Vorher ein Backup anlegen. Im Skript steht dafür eine auskommentierte Zeile bereit.

Optional kann das Secret zu Testzwecken unter `https://<Server>/secret/secret.html` veröffentlicht werden (auskommentierter Block im Skript).

**Optionen:**

| Parameter | Info |
|-|-|
| -v | Pflicht: Version des SVWS-Servers (WeNoM wird passend dazu geladen). Entfällt, wenn nur mit `-c` das Zertifikat erneuert werden soll. |
| -y | Optional: ohne Sicherheitsabfrage ausführen |
| -c | Optional: selbstsigniertes Zertifikat neu erzeugen (10 Jahre gültig) und Apache neu starten |
| -d | Optional, nur mit `-c`: Domainname für Zertifikat und `ServerName`, ohne Angabe wird nur die IP verwendet |

**Beispiele:**

```bash
bash update_wenom_testserver.sh -v 1.5.1 -y
bash update_wenom_testserver.sh -v 1.5.1 -y -c -d wenom.meineschule.de
bash update_wenom_testserver.sh -c -d wenom.meineschule.de   # nur Zertifikat, WeNoM-Daten bleiben erhalten
```

**Download** -> [update_wenom_testserver.sh](https://github.com/kleind-svws-nrw/SVWS-Testserver/raw/refs/heads/main/Testserverskripte/update_wenom_testserver.sh)

### generate_new_wenom_cert.sh

Erzeugt für den WeNoM ein neues selbstsigniertes Zertifikat (10 Jahre gültig), z. B. nach einem Wechsel der Domain oder der IP-Adresse. Der WeNoM selbst und seine Daten bleiben unverändert.

Das Skript:

+ trägt die Domain bzw. IP als `ServerName` in die `/etc/apache2/sites-available/default-ssl.conf` ein (ein vorhandener `ServerName` wird ersetzt)
+ erzeugt das Zertifikat unter `/etc/ssl/certs/wenomtest-selfsigned.crt` mit dem Schlüssel unter `/etc/ssl/private/wenomtest-selfsigned.key`. Mit einer Domain enthält es die Domain und zusätzlich die IP-Adresse des Servers, ohne Domain bzw. mit einer IP-Adresse bei `-d` nur die IP.
+ prüft die Apache-Konfiguration (`apache2ctl configtest`) und startet Apache erst dann neu
+ zeigt zum Schluss Name, Ablaufdatum und alle Namen im Zertifikat an

Das bisherige Zertifikat wird erst ersetzt, wenn das neue erfolgreich erzeugt wurde. Ist die Apache-Konfiguration danach fehlerhaft, stellt das Skript den vorherigen Stand wieder her und startet Apache nicht neu; der WeNoM läuft dann mit dem alten Zertifikat weiter.

Voraussetzung ist ein mit `install_wenom_testserver.sh` eingerichteter WeNoM.

**Optionen:**

| Parameter | Info |
|-|-|
| -d | Optional: Domainname oder IP-Adresse für Zertifikat und `ServerName`. Ohne Angabe wird die IP-Adresse des Servers verwendet. |

**Beispiele:**

```bash
bash generate_new_wenom_cert.sh
bash generate_new_wenom_cert.sh -d wenom.meineschule.de
```

> **Hinweis:** Dasselbe erledigt `update_wenom_testserver.sh -c -d <Domain>`. `generate_new_wenom_cert.sh` ist die eigenständige Variante mit Prüfung der Apache-Konfiguration und Rückfall auf das alte Zertifikat.

**Download** -> [generate_new_wenom_cert.sh](https://github.com/kleind-svws-nrw/SVWS-Testserver/raw/refs/heads/main/Testserverskripte/generate_new_wenom_cert.sh)

### wenom_to_multiwenom.sh

Macht aus einer WeNoM-Installation mehrere voneinander getrennte Instanzen, z. B. eine pro Schulungsteilnehmer. Für jede Instanz `i` werden angelegt:

+ ein eigener Datenbankordner `/var/www/html/db/wenom<i>`
+ ein Apache-VirtualHost `wenom<i>.<Domain>` auf Port 443, der über `ENM_DB_DIR` auf diesen Ordner zeigt

Danach wird Apache neu geladen.

Voraussetzungen:

+ Für jede Subdomain (`wenom1.<Domain>`, `wenom2.<Domain>`, …) muss ein DNS-Eintrag auf den Server zeigen.
+ Das Skript erwartet die WeNoM-Dateien unter `/var/www/html/public` und das Zertifikat aus `install_wenom_testserver.sh`. Abweichende Pfade werden oben im Skript angepasst (`DB_FOLDER`, `WEBROOT`, `SSL_CERT`, `SSL_KEY`).

**Optionen:**

| Parameter | Info |
|-|-|
| -n | Pflicht: Anzahl der Instanzen |
| -url | Pflicht: Domain, an die `wenom<i>.` vorangestellt wird |

**Beispiel:**

```bash
bash wenom_to_multiwenom.sh -n 15 -url meineschule.de
```

Erzeugt `wenom1.meineschule.de` bis `wenom15.meineschule.de`.

**Download** -> [wenom_to_multiwenom.sh](https://github.com/kleind-svws-nrw/SVWS-Testserver/raw/refs/heads/main/Testserverskripte/wenom_to_multiwenom.sh)

### install_weblupo_testserver.sh

Installiert nginx und richtet die WebLuPO (Laufbahnplanung) der angegebenen Version unter `/var/www/html/weblupo` ein. nginx bleibt in der Standardkonfiguration (Port 80, Wurzelverzeichnis `/var/www/html`), die WebLuPO ist damit unter `http://<Server-IP>/weblupo/` erreichbar.

Ist Port 80 bereits durch einen anderen Dienst belegt, bricht das Skript mit einem Hinweis ab. Zusammen mit `install_wenom_testserver.sh` auf einem Server funktioniert es, weil Apache dort nur auf Port 443 lauscht. Wichtig ist die Reihenfolge: erst WeNoM, dann WebLuPO.

**Optionen:**

| Parameter | Info |
|-|-|
| -v | Pflicht: Version des SVWS-Servers (WebLuPO wird passend dazu geladen) |

**Beispiel:**

```bash
bash install_weblupo_testserver.sh -v 1.5.1
```

**Download** -> [install_weblupo_testserver.sh](https://github.com/kleind-svws-nrw/SVWS-Testserver/raw/refs/heads/main/Testserverskripte/install_weblupo_testserver.sh)

### update_weblupo_testserver.sh

Lädt die WebLuPO der angegebenen Version herunter und entpackt sie nach `/var/www/html/weblupo`. Eine vorhandene Installation wird **ohne Rückfrage** überschrieben; die WebLuPO speichert keine Daten auf dem Server, deshalb geht dabei nichts verloren. Die nginx-Konfiguration bleibt unverändert.

Die alte Installation wird erst nach einem erfolgreichen Download ersetzt. Schlägt der Download fehl, z. B. wegen einer falschen Versionsnummer, bleibt die bisherige WebLuPO erhalten.

**Optionen:**

| Parameter | Info |
|-|-|
| -v | Pflicht: Version des SVWS-Servers (WebLuPO wird passend dazu geladen) |

**Beispiel:**

```bash
bash update_weblupo_testserver.sh -v 1.5.1
```

**Download** -> [update_weblupo_testserver.sh](https://github.com/kleind-svws-nrw/SVWS-Testserver/raw/refs/heads/main/Testserverskripte/update_weblupo_testserver.sh)

---

## Datenbanken verwalten

> **MariaDB im Docker-Container:** Die Datenbank-Skripte verbinden sich zuerst über den Unix-Socket. Gibt es keinen (z. B. weil die MariaDB in einem Docker-Container mit Portweiterleitung `3306:3306` läuft), prüfen sie, ob Port 3306 auf `127.0.0.1` erreichbar ist, und verbinden sich per TCP. Ist der Port zu, brechen sie mit einer Meldung zu möglichen Ursachen ab. Ein abweichender Port wird mit der Umgebungsvariable `MARIADB_PORT` angegeben, z. B. `MARIADB_PORT=3307 bash clone_db.sh …`. Von Hand verbindet man sich in diesem Fall mit `mariadb -h 127.0.0.1 -P 3306 -u root -p`.

### create_svws_testdbs.sh

Importiert SQLite-Testdatenbanken über die API in einen laufenden SVWS-Server (`https://localhost:8443`). Jede Datei wird als eigenes Schema angelegt; der Schemaname ist der Dateiname ohne `.sqlite`.

+ Ohne `-d` wird das Repository [SVWS-NRW/SVWS-TestSqlites](https://github.com/SVWS-NRW/SVWS-TestSqlites) im Ordner `SVWS-TestSqlites` neben dem Skript angelegt bzw. aktualisiert, und alle enthaltenen `.sqlite`-Dateien werden importiert. Beim Aktualisieren lädt Git nur geänderte Dateien herunter; das Skript zeigt an, welche das sind, oder meldet, dass alles aktuell ist.
+ Mit `-d` wird nur die angegebene Datei heruntergeladen (nur wenn sie fehlt oder auf dem Server neuer ist) und importiert.

Das MariaDB-Root-Passwort wird aus der Zeile `MARIADB_ROOT_PASSWORD=` einer `.env`-Datei im selben Ordner wie das Skript gelesen. Diese Datei muss vorhanden sein.

Vor dem Import prüft das Skript, ob es den Schema-Benutzer in MariaDB schon gibt. Existiert er bereits, muss sein Passwort mit `-p` angegeben werden; sonst bricht das Skript ab, weil ein neu erzeugtes Passwort nicht zum vorhandenen Benutzer passen würde. Ist die MariaDB dafür nicht erreichbar, entfällt nur diese Prüfung, der Import über die API läuft trotzdem.

**Optionen:**

| Parameter | Info |
|-|-|
| -u | Optional: Benutzername für die neuen Schemata, Standard `svwsadmin` |
| -p | Optional: Passwort dieses Benutzers. Ohne Angabe wird ein zufälliges Passwort erzeugt und am Ende angezeigt. |
| -d | Optional: URL einer einzelnen `.sqlite`-Datei |

**Beispiele:**

```bash
# alle Testdatenbanken aus dem Repository importieren
bash create_svws_testdbs.sh -u svwsadmin -p geheim

# eine einzelne Datenbank importieren
bash create_svws_testdbs.sh -d https://github.com/SVWS-NRW/SVWS-TestMDBs/raw/refs/heads/main/Testserverskripte/Grundschule/Grundschule_JB-2025.sqlite
```

**Download** -> [create_svws_testdbs.sh](https://github.com/kleind-svws-nrw/SVWS-Testserver/raw/refs/heads/main/Testserverskripte/create_svws_testdbs.sh)

### clone_db.sh

Klont eine vorhandene Datenbank des SVWS-Servers n-mal, z. B. um jedem Schulungsteilnehmer eine eigene Kopie zu geben. Die Klone heißen `<Name>_1` bis `<Name>_n`.

Das Skript:

+ erstellt mit `mariadb-dump` einen Dump der Quelldatenbank und spielt ihn in jeden Klon ein
+ gibt dem Datenbankbenutzer der Quelle Rechte auf die Klone
+ trägt die Klone mit denselben Zugangsdaten in die `svwsconfig.json` ein
+ startet den Dienst `svws` neu

Voraussetzungen:

+ Der Server wurde mit `install_svws_testserver.sh` (Linux-Installer) oder `install_svws_testserver_fromScratch.sh` installiert und läuft als systemd-Dienst `svws`.
+ Die `svwsconfig.json` liegt unter `/opt/app/svws/conf`, `/opt/app/svws` oder `/etc/svws` (Linux-Installer) bzw. unter `/opt/app/SVWS-Server/svws-server-app` (`install_svws_testserver_fromScratch.sh`).
+ `jq` ist installiert.

**Optionen:**

| Parameter | Info |
|-|-|
| -d | Pflicht: Name der vorhandenen Datenbank (Schema) |
| -n | Pflicht: Anzahl der Klone |
| -p | Optional: MariaDB-Root-Passwort. Ohne Angabe wird `MARIADB_ROOT_PASSWORD` aus einer `.env` im aktuellen Verzeichnis gelesen. |

**Beispiel:**

```bash
bash clone_db.sh -d svwsdb -n 15 -p svwsadmin
```

**Download** -> [clone_db.sh](https://github.com/kleind-svws-nrw/SVWS-Testserver/raw/refs/heads/main/Testserverskripte/clone_db.sh)

### delete_all_svws_dbs.sh

Löscht **alle** Datenbanken (Schemata) eines SVWS-Servers über die API, z. B. um einen Schulungsserver zurückzusetzen. Vorher fragt das Skript nach einer Bestätigung. Jeder Schritt wird in `svws-delete.log` protokolliert. Fehlt `jq`, wird es installiert.

Liegt neben dem Skript eine `.env`-Datei, werden die Werte daraus übernommen (z. B. `MARIADB_ROOT_PASSWORD`, `APP_PORT`). Parameter haben Vorrang. Ohne `.env` wird Port `8443` verwendet.

**Optionen:**

| Parameter | Info |
|-|-|
| -p | Optional: MariaDB-Root-Passwort (Pflicht, wenn keine `.env` vorhanden ist) |
| -s | Optional: Servername, Standard `localhost` |
| -Y | Optional: ohne Sicherheitsabfrage löschen |

**Beispiel:**

```bash
bash delete_all_svws_dbs.sh -p svwsadmin
```

**Download** -> [delete_all_svws_dbs.sh](https://github.com/kleind-svws-nrw/SVWS-Testserver/raw/refs/heads/main/Testserverskripte/delete_all_svws_dbs.sh)

### delete_mariadb_user.sh

Löscht einen Benutzer aus der MariaDB, und zwar für alle Hosts, unter denen er angelegt ist (z. B. `'svwsadmin'@'%'` und `'svwsadmin'@'localhost'`). Die Datenbanken selbst bleiben erhalten. Das ist z. B. nötig, wenn Testdatenbanken mit einem neuen Passwort für den Schema-Benutzer importiert werden sollen.

+ Vor dem Löschen zeigt das Skript die gefundenen Einträge an und fragt nach (`j/N`).
+ Gibt es den Benutzer nicht, meldet es das und beendet sich ohne Fehler.
+ Die Systembenutzer `root`, `mysql` und `mariadb.sys` lassen sich nicht löschen.

Das MariaDB-Root-Passwort wird in dieser Reihenfolge ermittelt: Option `-p`, dann `MARIADB_ROOT_PASSWORD` aus der `.env` neben dem Skript, sonst eine verdeckte Abfrage auf der Konsole.

**Optionen:**

| Parameter | Info |
|-|-|
| -u | Optional: zu löschender Benutzer, Standard `svwsadmin` |
| -p | Optional: MariaDB-Root-Passwort |
| -Y | Optional: ohne Sicherheitsabfrage löschen |

**Beispiele:**

```bash
bash delete_mariadb_user.sh
bash delete_mariadb_user.sh -u svwsadmin -p geheim -Y
```

**Download** -> [delete_mariadb_user.sh](https://github.com/kleind-svws-nrw/SVWS-Testserver/raw/refs/heads/main/Testserverskripte/delete_mariadb_user.sh)

### generate_svws_userpasswords.sh

Setzt für alle Benutzer einer SVWS-Datenbank außer `Admin` ein neues Kennwort und schreibt die Liste `User: <Benutzer> | Passwort: <Kennwort>` in eine Datei. Das ist praktisch, um Schulungsteilnehmern eigene Zugänge zu geben.

+ Standardmäßig bekommt jeder Benutzer ein zufälliges Kennwort. Mit `-up` bekommen alle dasselbe Kennwort (z. B. für einen Schulungsserver).
+ Mit `-np` bekommt zusätzlich `Admin` ein neues Kennwort. Es wird zum Schluss gesetzt, nachdem alle anderen Benutzer ihr Kennwort erhalten haben, und ebenfalls in die Liste eingetragen. Ohne `-np` nimmt das Skript `TESTDB_ADMIN_PASSWORD` aus der `.env` neben dem Skript, falls es dort steht; sonst bleibt das Kennwort von `Admin` unverändert.
+ Mit `-a` werden alle SVWS-Datenbanken nacheinander bearbeitet (alle Datenbanken mit einer Tabelle `Credentials`). Für jede entsteht eine Datei `Kennwoerter_<Datenbank>.txt`. Schlägt eine Datenbank fehl, macht das Skript mit den übrigen weiter und nennt am Ende die fehlerhaften.
+ Ohne `-s` und `-a` listet das Skript die vorhandenen SVWS-Datenbanken auf.

Das MariaDB-Root-Passwort (zum Auslesen der Benutzer) kommt aus `-rp`, sonst aus `MARIADB_ROOT_PASSWORD` in der `.env`, sonst aus einer Abfrage auf der Konsole. Die Kennwörter selbst werden über die API des SVWS-Servers gesetzt.

**Optionen:**

| Parameter | Info |
|-|-|
| -s | Name der Datenbank (Schema) |
| -a | Alle SVWS-Datenbanken bearbeiten (nicht zusammen mit `-s`) |
| -u | Optional: SVWS-Benutzer, mit dem die Kennwörter gesetzt werden, Standard `Admin` |
| -ap | Optional: aktuelles Kennwort dieses Benutzers, Standard leer |
| -rp | Optional: MariaDB-Root-Passwort |
| -o | Optional: Ausgabedatei, Standard `Kennwoerter.txt`. Mit `-a` ein Ordner, Standard aktueller Ordner. |
| -np | Optional: neues Kennwort für `Admin` |
| -up | Optional: einheitliches Kennwort für alle Benutzer außer `Admin` |

Alternativ können die Werte als Umgebungsvariablen übergeben werden (so rufen die All-in-one-Skripte das Skript auf); Optionen haben Vorrang:
`SERVERNAME` (Standard `localhost`), `APP_PORT` (Standard `8443`), `SCHEMA_NAME`, `MARIADB_ROOT_PASSWORD`, `MARIADB_PORT` (Standard `3306`), `SVWS_ADMIN`, `SVWS_ADMIN_PW`, `USER_PASSWORD`, `OUTPUT_FILE`.

> **Hinweis:** Hat `Admin` bereits ein Kennwort (z. B. nach einer All-in-one-Installation), muss es mit `-ap` angegeben werden. Sonst schlägt die Anmeldung fehl und jeder Benutzer meldet `Status: 401`.

**Beispiele:**

```bash
bash generate_svws_userpasswords.sh                                  # vorhandene Datenbanken auflisten
bash generate_svws_userpasswords.sh -s gymabi                        # zufällige Kennwörter in einer Datenbank
bash generate_svws_userpasswords.sh -s gymabi -ap AltesKennwort -np NeuesAdminKennwort
bash generate_svws_userpasswords.sh -a -o Kennwoerter                # alle Datenbanken, Listen im Ordner Kennwoerter/
bash generate_svws_userpasswords.sh -a -ap AdminKennwort -up Schulung2026   # alle Benutzer aller Datenbanken gleich
```

**Download** -> [generate_svws_userpasswords.sh](https://github.com/kleind-svws-nrw/SVWS-Testserver/raw/refs/heads/main/Testserverskripte/generate_svws_userpasswords.sh)

---

## Die Datei .env

Die Installationsskripte legen im Skriptordner eine Datei `.env` an (nur für root lesbar). Sie enthält die Antworten für den Linux-Installer und alle Zugangsdaten, damit die Update- und Hilfsskripte sie später wiederverwenden können.

| Eintrag | Inhalt | Geschrieben von |
|-|-|-|
| `MARIADB_ROOT_PASSWORD` | MariaDB-Root-Passwort | allen Installationsskripten für den SVWS-Server |
| `SVWS_TLS_KEYSTORE_PASSWORD` | Passwort des Keystores (= Root-Passwort) | Installation mit dem Linux-Installer |
| `CREATE_MARIADB`, `APP_PATH`, `APP_PORT`, … | weitere Antworten für den Linux-Installer | Installation mit dem Linux-Installer |
| `TESTDB_SCHEMA_USER`, `TESTDB_SCHEMA_PASSWORD` | Schema-Benutzer der Testdatenbanken | All-in-one-Skripte |
| `TESTDB_ADMIN_PASSWORD` | Kennwort von `Admin` in allen Testdatenbanken | All-in-one-Skripte |
| `SAMBA_USER`, `SAMBA_PASSWORD` | Zugang zu den Samba-Freigaben | `install_all_in_one.sh` mit `-sv` |

Die Datei steht in der `.gitignore` und darf nicht weitergegeben werden.

---

## Typische Abläufe

**Testserver mit allem in einem Schritt**

```bash
wget https://github.com/kleind-svws-nrw/SVWS-Testserver/raw/refs/heads/main/download_all_scripts.sh
bash download_all_scripts.sh
cd Testserverskripte
bash install_all_in_one.sh -v 1.5.1 -d testserver.meineschule.de -a Testzugang -sv 3.6.1
```

Danach sind alle Dienste über die Übersichtsseite `http://testserver.meineschule.de/` erreichbar; Kennwortlisten und Zugangsdaten stehen im Testzugang.

**Schulungsserver: überall dasselbe Passwort**

```bash
bash install_all_in_one.sh -v 1.5.1 -sm -p Schulung2026 -sv 3.6.1
```

Alle Teilnehmenden melden sich mit ihrem Benutzernamen und dem Passwort `Schulung2026` an, in allen Testdatenbanken, im Testzugang und auf den Samba-Freigaben.

Beim Update eines Schulungsservers `-sm` nicht vergessen, sonst erhalten die Lehrkräfte wieder zufällige Kennwörter:

```bash
bash update_all_in_one.sh -v 1.5.2 -sm
```

**Testserver mit dem aktuellen Entwicklungsstand (Branch `dev`)**

```bash
bash install_all_in_one_fromScratch.sh -a Testzugang
# später, z. B. nächtlich per Cronjob:
bash update_all_in_one_fromScratch.sh
```

**Schulungsserver mit eigener Datenbank für jeden Teilnehmer**

```bash
bash install_svws_testserver.sh -v 1.5.1 -p svwsadmin
bash create_svws_testdbs.sh -d <URL einer Testdatenbank>
bash clone_db.sh -d <Schemaname> -n 15 -p svwsadmin
```

`create_svws_testdbs.sh` braucht dafür eine `.env` mit `MARIADB_ROOT_PASSWORD` im Skriptordner. Die `.env` aus dem ersten Schritt erfüllt das.

**Datenbanken zurücksetzen und neue Kennwörter vergeben**

```bash
bash delete_all_svws_dbs.sh -Y
bash create_svws_testdbs.sh -p <Passwort des Schema-Benutzers>
bash generate_svws_userpasswords.sh -a -o Kennwoerter
```

Soll der Schema-Benutzer ein neues Passwort bekommen, vorher `bash delete_mariadb_user.sh` ausführen; dann kann `create_svws_testdbs.sh` ohne `-p` aufgerufen werden. Frisch importierte Datenbanken haben für `Admin` noch kein Kennwort, deshalb ist hier kein `-ap` nötig.
