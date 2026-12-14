# SVWS-Test- und Schulungsumgebungen

Diese Sammlung enthält Anleitungen und Skripte, mit denen sich Test- und Schulungsumgebungen rund um den SVWS-Server, SchILD-NRW 3, WeNoM und WebLuPO aufbauen lassen – vom einzelnen Windows-Rechner über einen kompletten Linux-Testserver bis zu vielen Schulungsinstanzen auf Proxmox oder in Docker-Containern.

> **Hinweis:** Alle Inhalte sind für **Test- und Schulungszwecke** gedacht, nicht für den Produktivbetrieb.

## Alle Skripte herunterladen

Auf einem Debian-Server lädt `download_all_scripts.sh` die Ordner `Testserverskripte`, `Proxmoxskripte` und `Dockerskripte` vollständig in gleichnamige Unterordner herunter:

```bash
wget https://github.com/kleind-svws-nrw/SVWS-Testserver/raw/refs/heads/main/download_all_scripts.sh
bash download_all_scripts.sh
```

**Download** -> [download_all_scripts.sh](https://github.com/kleind-svws-nrw/SVWS-Testserver/raw/refs/heads/main/download_all_scripts.sh)

## Übersicht

| Ordner | Wofür | Plattform |
|-|-|-|
| [Windows_Testserver](#windows-testserver) | Testsystem auf einem einzelnen Windows-Rechner | Windows |
| [Testserverskripte](#testserverskripte) | Kompletter Test- oder Schulungsserver per Skript | Debian 13 |
| [Virtualisierungsplattformen](#virtualisierungsplattformen) | Proxmox bzw. VirtualBox einrichten und VMs vorbereiten | Debian 13 / Windows 11 |
| [Proxmoxskripte](#proxmoxskripte) | Viele Schulungsserver als LXC-Container auf Proxmox | Proxmox VE |
| [Dockerskripte](#dockerskripte) | Viele Schulungsserver als Docker-Container auf einem Host | Debian 13 mit Docker |

---

## Windows Testserver

Für ein Testsystem auf einem einzelnen Windows-Rechner. Der Ordner enthält keine Skripte, sondern verweist auf die Anleitungen der SVWS-Dokumentation ([doku.svws-nrw.de](https://doku.svws-nrw.de)):

+ Installation des SVWS-Basissystems mit dem Windows-Installer
+ Installation von SchILD-NRW 3
+ Installation der SVWS-Tools

-> [Windows_Testserver](Windows_Testserver/index.md)

## Testserverskripte

Der Kern der Sammlung: Bash-Skripte, die auf einem frisch installierten **Debian 13** einen vollständigen Test- oder Schulungsserver einrichten und aktuell halten.

+ **All-in-one-Installation** mit einem Aufruf: SVWS-Server, SVWS-Tools, WeNoM (Apache2, Port 443), WebLuPO (nginx, Port 80), Testdatenbanken, Kennwortlisten, Übersichtsseite und geschützter Testzugang
+ **Schulungsmodus** (`-sm`): ein gemeinsames Passwort für alle Zugänge; beim Systemstart werden Zertifikat und Adressen automatisch an eine neue IP angepasst (z. B. für geklonte VMs)
+ Optional **Samba-Freigaben** mit dem SchILD3-Setup und einem SVWS-Arbeitsverzeichnis
+ Variante aus dem **Quellcode** (`…_fromScratch.sh`), um den aktuellen Entwicklungsstand zu testen, inkl. nächtlichem Update per Cronjob
+ Einzelskripte für SVWS-Server, SVWS-Tools, WeNoM und WebLuPO sowie Hilfsskripte zum Importieren, Klonen und Löschen von Datenbanken und zum Setzen von Kennwörtern

Schnellstart für einen Schulungsserver:

```bash
wget https://github.com/kleind-svws-nrw/SVWS-Testserver/raw/refs/heads/main/download_all_scripts.sh
bash download_all_scripts.sh
cd Testserverskripte
bash install_all_in_one.sh -sm -v 1.5.1 -sv 3.6.1 -p SchulungsPasswort
```

-> [Testserverskripte](Testserverskripte/index.md)

## Virtualisierungsplattformen

Schritt-für-Schritt-Anleitungen mit Screenshots, um die Grundlage für Test- und Schulungsserver zu schaffen:

+ **Proxmox:** Proxmox VE auf einem Debian 13 installieren (feste IP, ifupdown2 statt NetworkManager), interne Netzwerkbrücke, LX-Container, Klonen und Snapshots; für Fortgeschrittene Software Defined Network (SDN), Portforwarding und Proxmox in Proxmox
  -> [Proxmox](Virtualisierungsplattformen/Proxmox/index.md)
+ **VirtualBox:** VirtualBox unter Windows 11 installieren und darin eine Debian-13-VM aufsetzen
  -> [VirtualBox-Installation](Virtualisierungsplattformen/VirtualBox/index.md)


## Proxmoxskripte

Für Schulungen mit vielen Teilnehmenden: Auf einem Proxmox-Server wird für jeden Teilnehmenden ein eigener SVWS-Server in einem LXC-Container bereitgestellt. Die Anleitung beschreibt das Aufsetzen des Proxmox-Servers (per ISO oder auf einem Debian-Grundsystem) sowie Präsenz- und Onlineschulungen.

Die Skripte legen LXC-Container an, installieren darin den SVWS-Server, klonen Container, setzen Datenbanken zurück und richten einen nginx-Reverse-Proxy mit Zertifikat ein.

-> [Proxmoxskripte](Proxmoxskripte/index.md)

## Dockerskripte

Für viele, schnell zurücksetzbare Schulungsserver auf einem einzigen Host: Jeder SVWS-Server läuft mit einer eigenen MariaDB (`mariadb:lts`) in Docker-Containern, die per Docker Compose erzeugt werden. Mehrere Server lassen sich über eine `conf.txt` mit Namen, Ports und Passwörtern auf einmal anlegen.

Die Skripte installieren Docker, legen SVWS-Container an, importieren und klonen Datenbanken und räumen Container wieder ab.

-> [Dockerskripte](Dockerskripte/index.md)

---

Copyright (c) 2026 Theo Richter & David Klein – Skripte unter MIT-Lizenz
