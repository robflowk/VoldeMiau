# VoldeMiau

<img src="release/icon.png" width="128" alt="VoldeMiau – Katze mit Brille und rotem Bart">

Bei einem kritischen Treffer miaut Voldork und sein Kopf ploppt auf dem Bildschirm auf. Für **WoW Forever 1.60.1** (Interface 16001). Die Einstellungen sind auf Deutsch.

## Installation

Kopiere den inneren Ordner `VoldeMiau` nach `_forever_/Interface/AddOns/`. Die Datei `VoldeMiau.toc` muss direkt darin liegen. Starte WoW anschließend neu.

## Bedienung

| Befehl | Funktion |
| --- | --- |
| `/miau` | Lautstärke, einzelne Miaus, Chance, Mindestabstand und Anzeige einstellen |
| `/miau test` | Ein Miau mit Vorschau abspielen |
| `/miau bewegen` | Kopf verschieben und mit demselben Befehl wieder fixieren |
| `/miau an` oder `/miau aus` | Automatische Miaus ein- oder ausschalten |
| `/miau debug` | Erkennung im Chat mitverfolgen |

Die Lautstärke startet bei 150 %. Oberhalb von 100 % laufen zwei Kopien desselben Sounds gleichzeitig. Bei Verzerrungen hilft eine Einstellung von 100 % oder weniger.

## Grenzen der Erkennung

`UNIT_COMBAT` nennt den Angreifer nicht. VoldeMiau gleicht Treffer mit eigenen Zaubern und Schlägen ab. Dadurch können fremde Crits mitzählen und regelmäßiger Schaden oder Begleitertreffer fehlen. Nebenziele brauchen sichtbare gegnerische Namensplaketten. Die optionale Todesstoß-Schätzung vergleicht den Schaden mit vorherigen Treffern derselben Schule.

## Entwicklung

Im Projektverzeichnis mit Lua 5.1 oder LuaJIT und Python 3 ausführen.

```sh
lua5.1 tests/run.lua
python3 tools/package.py
```

Die Tests simulieren die WoW-API. Prüfe vor dem Veröffentlichen zusätzlich im Spiel die Vorschau, einen echten Crit und die gespeicherten Einstellungen nach einem Reload.

Das Skript erzeugt die Installationsdatei in `release/`. Das Repository enthält die fertigen Spielmedien. Die Rohaufnahmen und Bildmasken bleiben lokal.

[Projektbeschreibung auf Englisch und Deutsch](release/description.md) · [Änderungen](release/changelog.md)
