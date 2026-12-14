# Virtualisierungsplattformen

Test- und Schulungsserver laufen am besten in virtuellen Maschinen oder Containern: Sie lassen sich klonen, per Snapshot sichern und nach einer Schulung schnell zurücksetzen. Die Anleitungen in diesem Ordner beschreiben Schritt für Schritt und mit Screenshots, wie die dafür nötige Plattform eingerichtet wird.

| Plattform | Wofür | Grundlage |
|-|-|-|
| [Proxmox](#proxmox) | Server für viele Test- und Schulungsinstanzen (VMs und LXC-Container) | Debian 13 |
| [VirtualBox](#virtualbox) | Einzelne Test-VM auf einem Arbeitsplatzrechner | Windows 11 |

## Proxmox

Proxmox VE ist eine Virtualisierungsplattform für Server. Die Anleitung beschreibt:

+ die Installation von Proxmox VE auf einem Debian 13 (feste IP-Adresse, `ifupdown2` statt NetworkManager)
+ die Einrichtung einer internen, virtuellen Netzwerkbrücke
+ das Anlegen, Klonen und Sichern (Snapshots) von LX-Containern
+ für Fortgeschrittene: Software Defined Network (SDN), Portforwarding und Proxmox in Proxmox

Für Schulungen mit vielen Teilnehmenden gibt es passende Skripte in den [Proxmoxskripten](../Proxmoxskripte/index.md).

-> [Anleitung Proxmox](Proxmox/index.md)

## VirtualBox

VirtualBox eignet sich für eine einzelne Test-VM auf dem eigenen Rechner. Die Anleitung beschreibt:

+ die Installation von VirtualBox (inkl. Visual C++) unter Windows 11
+ das Anlegen einer virtuellen Maschine
+ die Installation von Debian 13 in dieser VM, im Text- oder im grafischen Installer

Auf der fertigen Debian-VM lässt sich anschließend mit den [Testserverskripten](../Testserverskripte/index.md) ein kompletter Test- oder Schulungsserver einrichten.

-> [Anleitung VirtualBox](VirtualBox/index.md)

---

<- [Zurück zur Startseite](../index.md)
