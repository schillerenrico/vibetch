<p align="center">
  <img src="assets/logo.png" width="96" alt="Vibetch-Logo">
</p>

<h1 align="center">Vibetch</h1>

<p align="center">
  Bilder öffnen, darauf zeichnen, speichern. Für Windows und Android.<br>
  Komplett offline, ohne Konto und ohne Werbung.
</p>

<p align="center">
  <img src="docs/zeichnen.png" width="49%" alt="Zeichenfläche mit Pinsel- und Markerstrichen sowie sauberen Formen">
  <img src="docs/farbe.png" width="49%" alt="Geöffneter Farbwähler neben der Zeichnung">
</p>

## Installieren

Lade dir die passende Datei vom [neuesten Release](../../releases/latest):

- **Windows 10 und 11:** `vibetch-setup-….exe` herunterladen und starten. Administratorrechte sind nicht nötig. Warnt Windows vor einer unbekannten App, geht es über *Weitere Informationen* → *Trotzdem ausführen* weiter.
- **Android ab 10:** `vibetch-….apk` auf dem Handy öffnen und die Installation aus dieser Quelle erlauben.

Für ein Update installierst du einfach die neue Version darüber.

## Öffnen und speichern

Im Menü oben links öffnest und speicherst du Bilder, schneller speichert das Symbol oben rechts. Unter Windows fragt Vibetch beim ersten Speichern nach dem Ort und schreibt danach in dieselbe Datei, *Speichern unter* legt eine neue an. Unter Windows kannst du Bilder auch ins Fenster ziehen. Ohne Bild zeichnest du auf einer weißen Fläche.

*Zuletzt geöffnet* im Menü zeigt die letzten zwölf Bilder mit Vorschau.

Unter Android findest du Vibetch auch in der Galerie, wenn du bei einem Bild *Bearbeiten mit* oder *Öffnen mit* wählst.

Unter Android landet das Ergebnis direkt in der Galerie, im Album „Vibetch“. Das Original bleibt dort unverändert.

## Werkzeuge

- **Pinsel:** rund und deckend, die Härte der Kante ist einstellbar.
- **Formpinsel:** macht aus Freihändigem eine saubere Linie, einen Kreis, eine Ellipse, ein Dreieck, Viereck, Vieleck oder einen Stern. Alles andere wird geglättet.
- **Marker:** senkrechte Spitze, durchscheinend. Ein Strich deckt überall gleich, jeder weitere darüber stärker.
- **Pipette:** nimmt eine Farbe aus dem Bild und kehrt dann zum letzten Werkzeug zurück.
- **Zuschneiden:** Der Rahmen lässt sich an den Ecken ziehen, was wegfällt, ist abgedunkelt. Darunter verschiebst, zoomst und drehst du das Bild, bis der Ausschnitt passt. Der Haken übernimmt ihn, das X oder ein anderes Werkzeug bricht ab. Auch ein Zuschnitt lässt sich rückgängig machen.

Größe und Härte sowie die Farbe öffnest du in der Werkzeugleiste, den Zoom stellst du unten ein. Beim Marker ist die Härte fest. Ein Klick auf die Prozentzahl bietet feste Zoomstufen an.

Die Einstellungen findest du im Menü oben links. Dort wählst du, welche Werkzeuge in der Leiste stehen, ob die Werkzeugleiste sichtbar ist und an welchem Rand oder in welcher Ecke sie sitzt. Schneller geht es mit den beiden Symbolen unten rechts: Eins blendet sie aus und wieder ein, das andere versetzt sie im Uhrzeigersinn um einen Platz.

Offene Fenster lassen sich am linken Rand verschieben. Beim nächsten Start sind sie wieder da, wo sie waren, ebenso Werkzeug, Größe, Härte und Farbe.

## Bedienung

| | Finger | Maus |
| --- | --- | --- |
| **Zeichnen** | ein Finger oder Stift | linke Taste |
| **Verschieben** | zwei Finger | rechte oder mittlere Taste |
| **Zoomen** | zwei Finger | Rad oder Regler unten |
| **Ansicht drehen** | zwei Finger | Strg oder Umschalt + rechte Taste, Umschalt + Rad |

Gedreht wird nur die Ansicht, nicht das gespeicherte Bild. Eine Ausnahme ist das Zuschneiden, dort bewegt auch ein Finger oder die linke Taste das Bild. Der Knopf neben dem Zoomregler stellt sie wieder gerade, auf 100 % und in die Mitte.

Tasten am PC: **B** Pinsel, **F** Formpinsel, **M** Marker, **S** Größe und Härte, **Z** Zuschneiden (**Enter** übernimmt, **Esc** bricht ab), **I** Pipette, **C** Farbe, **Strg+O** öffnen, **Strg+S** speichern, **Strg+Umschalt+S** speichern unter, **Strg+Z** rückgängig, **Strg+Y** wiederholen, **Strg+0** Arbeitsfläche zurücksetzen.

## Deine Daten

Deine Bilder bleiben auf deinem Gerät. Vibetch sendet nichts ins Internet. Für *Zuletzt geöffnet* merkt es sich kleine Vorschaubilder, unter Android auch Kopien der geöffneten Bilder. *Liste leeren* löscht beides.

## Verwendetes

- Schriften [Nunito](https://github.com/googlefonts/nunito) ([Lizenz](assets/fonts/OFL.txt)) und [Caveat Brush](https://github.com/google/fonts/tree/main/ofl/caveatbrush) ([Lizenz](assets/fonts/OFL-CaveatBrush.txt)), beide SIL Open Font License

Gebaut mit [Flutter](https://flutter.dev).
