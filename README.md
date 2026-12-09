<p align="center">
  <img src="docs/logo.png" width="96" alt="TXLauncher logo">
</p>

<h1 align="center">TXLauncher</h1>

<p align="center">
  <b>Your quad's dashboard and Betaflight remote, on the radio in your hands.</b><br>
  A full-screen EdgeTX widget for FPV pilots: see why it won't arm, change rates and PIDs,
  packet rate and VTX, read every pack, all from the field without a laptop.
</p>

<p align="center">
  <img src="docs/hero.png" alt="TXLauncher on a RadioMaster TX15: flight dashboard, rates, packet rate">
</p>

---

## Why

At the field the answers you need are buried: *why won't it arm?*, *which switch is angle mode?*,
*how much pack did that flight use?*, *can I drop the rates a little?* Today that means
menu diving on the radio, the Betaflight Lua, the ELRS Lua and a laptop.

TXLauncher puts it on one touch screen, reads it straight from the quad over the
ELRS link you already fly on, and never touches the quad while it's armed.

## What it does

| Page | What you get |
|---|---|
| **FLY** | Link quality and margin, stick view with a light trail, battery per cell with *time left*, and the arm block: **the real reason it won't arm, in plain words** (*"THROTTLE: throttle not at zero, lower it"*). Each switch shows its Betaflight mode and position. |
| **TUNE** | Rates in a grid like Betaflight's Rates tab, with the curve; simplified PID sliders; rate/PID profile switch. Save asks first, backs up, writes, reads back and verifies. **Restore previous** is one tap. |
| **LINK** | Link margin and *how much further you can go*; ELRS packet rate and TX power; analog VTX band, channel and power from the quad's own VTX table; one-tap **wireless simulator** (WiFi or Bluetooth joystick). |
| **SWITCHES** | Every Betaflight mode, the switch that drives it, its range and whether it's on now. With no quad: the radio's own switches and their AUX channels. |
| **CRAFT** | Each quad recognised by its flight controller ID: packs today, trends, blackbox space, sensor calibration from your charger's numbers, and quiet suggestions. |
| **Pack summary** | After landing: time, mAh, sag, min cell, link dips and a short health read: *"Failsafe at 2:41, link lost while armed (LQ was 38%)"*. |

Not a lab instrument: numbers are rounded and charts give the shape of the flight,
drawn light enough to keep the radio fast.

## Safety first

The widget can change settings on a flight controller, so it follows strict rules:

1. **Never writes to the quad while it's armed.** The armed state is read again right before every write.
2. **Every write is checked:** read and validate the layout first (unknown layout = read-only),
   confirm on screen, back up the old values, write, save, read back, verify, show the result.
3. **Recognising a quad never writes anything.**
4. **Nothing changes the screen by itself in flight.** In-flight warnings are EdgeTX's own voice
   alarms plus a battery buzz. A link drop while armed is a failsafe, not a landing.
5. **It only writes files in its own folder** on the SD card. The installer backs up the whole card first.

## Requirements

- An EdgeTX **2.11 or newer** colour touch radio: 480 × 320 (RadioMaster TX15, TX16S, …) or 480 × 272.
  Built and tested first on the **RadioMaster TX15 Max**.
- An **ExpressLRS** (CRSF) link with telemetry on.
- **Betaflight** on the quad. Tuning writes are enabled only for MSP layouts the widget knows;
  any other version stays read-only.

## Install

Download the latest package from **Releases**, then:

**Automatic (Windows):** plug the radio in by USB, choose *USB Storage (SD)*, run **`install.cmd`**
and type the radio's drive letter. It shows the plan, asks, backs up the whole SD card, installs the
widget and adds a new model **TXLauncher** copied from the model you use now (your models are not changed).

**Manual (any computer):** back up the SD card, copy the package's `SD/` folders to the card, then on the
radio add a full-screen, one-zone screen to your ELRS model and pick **TXLauncher**.

On the radio: touch and hold the widget, choose **Full screen**. Try every screen with no quad:
widget settings → **Demo**.

Full guide with screenshots: [`docs/guide.html`](docs/guide.html).

## Project layout

```
src/WIDGETS/TXLauncher/   the widget (Lua, EdgeTX LVGL API)
  main.lua                pages, layout, touch
  msp.lua  parse.lua      MSP over CRSF, reply parsers with layout checks
  state.lua flight.lua    connection / arm state, flight and pack records
  tune.lua                the checked write path
  elrs.lua                ELRS module parameters and wireless joystick
src/IMAGES/               model picture
tests/                    self-tests, plain Lua: lua tests/test_msp.lua
tools/                    installer, model creator, package builder
docs/                     user guide and screenshots
```

Run the tests with Lua 5.3+: `for t in tests/test_*.lua; do lua $t; done`

## Status

Version 0.5. Every screen runs in the EdgeTX 2.12 simulator (TX15 and TX16S profiles); first bench tests
with real quads are under way. Planned: a Lite version for black-and-white radios.

## Author

**Eden Banim** · [edan107@gmail.com](mailto:edan107@gmail.com)

Questions, bug reports and ideas are welcome: open an issue or send an email.

---

<sub>Betaflight, ExpressLRS and EdgeTX are the work of their communities. TXLauncher is an independent
project and talks to them only through their published protocols.</sub>
