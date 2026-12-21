<p align="center">
  <a href="https://edenbn.github.io/QuadDeck/"><img src="docs/site.png" width="720" alt="The QuadDeck website: a drawn TX15 showing the widget's real FLY screen, armed, with green gimbal rings. Opens the website"></a>
</p>

<p align="center">
  <b>A full-screen EdgeTX widget for FPV pilots.</b><br>
  See why the quad won't arm, change rates, PIDs, packet rate and VTX, and read every pack.<br>
  At the field, without a laptop, and never while the quad is armed.
</p>

<p align="center">
  <b>Public beta 0.14.0</b> · <a href="https://edenbn.github.io/QuadDeck/"><b>Website, install and guide</b></a> · <a href="../../releases">Download</a> · <a href="../../issues">Report a problem</a>
</p>

## What it does

- **Fly:** why the quad won't arm and how to fix it, battery per cell with time left, link, switches.
- **Tune from the radio:** rates, PIDs, ELRS packet rate and power, VTX. Every change is checked and can be undone.
- **One model for every quad:** it recognises each quad by its flight controller and opens its profile.
- **After landing:** a pack summary, pack health and real capacity. **Find my quad** by signal strength.

Screens, the full guide and how it works: **[edenbn.github.io/QuadDeck](https://edenbn.github.io/QuadDeck/)**

## Install

Open **[the installer](https://edenbn.github.io/QuadDeck/setup.html)** in Chrome or Edge, plug in the radio by USB
(*USB Storage (SD)*) and follow the steps. It backs up what it changes first (or the whole card, if you choose) and shows what it will write before it
writes. Needs a colour touch-screen radio with EdgeTX 2.11+, ExpressLRS with telemetry, and Betaflight 4.3 – 2026.12.
No Chrome or Edge? The [release zip](../../releases) has the same files and an `INSTALL.txt`.

Black-and-white radios (128x64 and 212x64 screens): a mono version, run by the keys and the wheel, is in the
installer, marked untested. It runs in the EdgeTX simulator but has not been tried on a real radio yet.

<img src="https://edenbn.github.io/QuadDeck/media/mono/fly-128.png" width="256" alt="QuadDeck mono on a 128x64 screen in the EdgeTX simulator: FLY, armed, LQ 86, 3.56 V a cell, 0:30">

## Safety

It never writes to the quad while it is armed, checks every write by reading it back, writes files only in its
own folder, and hands back every setting it borrows. The rules and how it talks to the quad:
[edenbn.github.io/QuadDeck](https://edenbn.github.io/QuadDeck/#how).

<details>
<summary><b>For developers</b></summary>

```
src/WIDGETS/QuadDeck/   the widget (Lua, EdgeTX LVGL API)
  main.lua                FLY, pack summary, tab bar, touch, the shared screen kit
  tab_*.lua               TUNE, LINK, SWITCHES, CRAFT: loaded when the tab opens, freed when left
  msp.lua  parse.lua      MSP over CRSF, reply parsers with layout checks
  state.lua flight.lua    connection and arm state, flight and pack records
  tune.lua                the checked write path, rates conversion
  elrs.lua                ELRS module parameters and wireless joystick
  find.lua  lights.lua    Find my quad, gimbal and button lights
  logs.lua  heat.lua  pit.lua   flight logs, heat heads-up, Digital PIT Mode
src/SCRIPTS/TOOLS/        QD_Find.lua: Find my quad from the Tools menu
tests/                    self-tests, plain Lua
tools/                    installer, model creator, package builder
docs/                     user guide, screenshots, animations
```

Run the tests with Lua 5.3+: `for t in tests/test_*.lua; do lua $t; done`. How it is built:
[`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).

</details>

## Disclaimer

QuadDeck is free software, provided as is, without warranty of any kind. You use it at your own risk: the author is not responsible for any damage or loss, to your radio, your quad, other property or anyone, that comes from using it. Check your radio and your quad before every flight, and fly by your local rules.

## Author and licence

Made by **Eden Banim**. MIT licence, see [LICENSE](LICENSE).

<sub>Betaflight, ExpressLRS and EdgeTX are the work of their communities. QuadDeck is an independent project and
talks to them only through their published protocols.</sub>
