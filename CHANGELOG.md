# Changelog

## 0.14.2
- **Find: three steps that look apart.** Find link, Get closer and Pinpoint are numbered steps: done ones get a
  check, the current one is in accent. A big arrow says which way (up: closer, keep going; down: farther, turn
  back), with the same in words.
- **Which one is current, at a glance, on every page:** PIT's picked USER mode, a TUNE rate changed from the FC's
  and the switch just moved in SWITCHES are marked in accent.
- **Fixes:** a Rates Type picked after the FC was read again no longer stays on "Working out the same feel"; a
  TXled pick keeps the looks of a quad that connects while the picker is open; FLY no longer shows a leftover chip
  for a moment after a page change.
- **New versions:** the installer says when a newer QuadDeck is out, or when your radio has an older one. On
  GitHub, Watch > Custom > Releases emails you; the releases feed works in any RSS reader.
- **Black-and-white radios (untested)** in the web installer, with a note; Find there shows CLOSER / FARTHER.
- New pictures on the QuadDeck page and in the guide, black-and-white screens included.

## 0.14.1
- **Flights are saved when you disarm.** A pack flown 10 s or more is kept as soon as it is disarmed, so turning the
  radio off right after landing loses nothing. More flights on the same pack update its one entry. A flight that
  ends in a failsafe is kept after 30 s without the link; a fresh pack after a failsafe is found again.
- **Turtle on FLY.** The switch row reads the channel as Betaflight does, so a switch past 100 % shows TURTLE (and
  the ARM switch reads right) instead of ACRO.
- **Steadier screen:** far less work per refresh, no screen rebuild every 15 s in a sim.
- **QuadDeck theme readable everywhere:** every text in EdgeTX's menus and dialogs reaches 4.5:1, OK / Cancel
  included.
- **LINK: Apply bind code.** Set the bind phrase on the setup page; the radio gets only its code, asks you first,
  and reads it back (ExpressLRS 4.x).
- **Setup: Radio settings** (battery, brightness, dim time, alarms, volume, vibration, units), listed before
  writing, with a copy of radio.yml kept first.
- **TXled:** every In flight choice plays on the ground for 8 s; your own look opens its editor; Remove is red and
  takes two taps; pictures in the choices; Looks for All quads or one quad; a new Police program.
- **Easier to use:** hold the logo to open, Save / Revert grey until something changed, bigger buttons, clearer words.
- **Safer writes:** each TUNE write and PIT Undo reads the FC again first and writes nothing if it changed; the
  installer and settings page re-read files before writing and read them back after.
- **Black-and-white radios (untested):** a mono version for 128x64 and 212x64 screens, as a separate download. Not
  yet tried on a real radio; reports welcome.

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
