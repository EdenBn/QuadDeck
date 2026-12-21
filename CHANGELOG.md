# Changelog

## 0.14.0
- **Nav: flight instruments for one quad.** Turn it on per quad (CRAFT › Settings › Screen), then tap the first tab
  again: artificial horizon, heading tape with the home mark, speed and altitude tapes, climb, and a home block with
  an arrow, distance and time. GPS rescue and failsafe get their own banners. Off by default; never opens by itself.
- **Instrument tiles.** TUNE and CRAFT tiles show their key figure large (roll max rate, PID mode, gyro filter,
  profiles, packs, logs); grids have no holes; long names are cut to one line.
- **Settings in three parts:** Screen, Alerts and About, plus a Connected now card with the quad's firmware, board,
  MSP API, ELRS and EdgeTX, and whether each is tested with QuadDeck.
- **Accent colour, chosen in setup:** yellow, ice, pink, violet or silver; the QuadDeck theme takes the same colour.
- **Defaults:** voltage at rest on FLY and lock tabs while armed are now on.
- **Web settings page** (`settings.html`): change QuadDeck's settings, Nav per quad and TXled from the card, with a
  drawn radio showing each value; old → new list, Undo, one Save that keeps a .bak of every file.
- **Versions and updates in setup:** your EdgeTX, ELRS and Betaflight next to the newest official releases and what
  QuadDeck is tested with, and the EdgeTX file for your radio picked out of the official zip. It never flashes.
- Checked in the EdgeTX 2.11 and 3.0 rc simulators; the guide has a versions table.

## 0.13.0 – first public beta
QuadDeck's first public release. What it does is in the [README](README.md) and the [user guide](docs/GUIDE.md);
new in this version:
- **The wheel works on every page.** In full screen the buttons inside a page are EdgeTX buttons: turn the wheel to
  move between them (blue frame), ENTER presses. The tab row stays touch and PAGE.
- **Web installer** (`QuadDeck-installer.html`, Chrome or Edge): checks the radio, asks which model to start from,
  asks about gimbal rings and frees the SW1–SW6 buttons you don't use for QuadDeck's lights, shows the plan, backs up
  the whole card and checks it, then installs and makes the QuadDeck model.
- **No rings fitted**: the installer tells QuadDeck, and TXled then lights the six buttons only.
- Colour touch-screen radios only, for now.

## Before 0.13.0
Versions 0.4 to 0.12 were private development builds, named TXLauncher until 0.12. Their work is all in 0.13.0:
the five pages, arm checks by Betaflight version, checked writes for rates, PIDs, modes and VTX, ELRS settings,
Find my quad, the simulator modes, pack and flight records, and TXled.
