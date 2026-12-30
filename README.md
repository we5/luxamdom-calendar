# Lux am Dom als iCal-Feed

GitHub Actions liest viermal täglich das Programm von [luxamdom.de](https://www.luxamdom.de/programm)
und veröffentlicht es über GitHub Pages als `programm.ics`. Kein Server, keine Gems.

## Einrichten

1. *Settings → Pages → Source*: **GitHub Actions** wählen.
2. *Actions → Feed → Run workflow* starten.

Der Feed liegt danach unter `https://we5.github.io/luxamdom-calendar/programm.ics`.

## Entwickeln

```bash
ruby test/lux_am_dom_test.rb
```

```bash
bin/build
```

Ändert die Website ihre Struktur, schlägt der Workflow fehl und der letzte Feed bleibt online.
