<p align="center">
  <img src="docs/banner.png" alt="TXLauncher - your quad's dashboard and Betaflight remote, on the radio in your hands">
</p>

<p align="center">
  <b>A full-screen, touch-first EdgeTX widget for FPV pilots.</b><br>
  See why it won't arm, change rates and PIDs, packet rate and VTX, and read every pack:
  from the field, without a laptop, and never while the quad is armed.
</p>

<p align="center">
  <img src="docs/anim/tour.gif" width="600" alt="Tapping through the five pages on a RadioMaster TX15">
</p>

---

## Why I built it

I fly a 1S whoop, a 5" freestyle quad and a lot of sim. At the field I kept hitting the same small
walls: the quad won't arm and the OSD only says "THROTTLE" or "RXLOSS", I want the rates a touch lower
and the laptop is in the car, or I just want to know how much of the pack that flight took. And for the
sim, getting the ELRS WiFi joystick going meant sitting inside the ELRS Lua menu the whole session.

My radio has a big touch screen, so I put all of that on it. TXLauncher reads the quad over the
ELRS link you already fly on, explains what it finds, and lets you change things safely.

## See it work

Every animation below is the real widget running in the EdgeTX simulator (TX15, 480 × 320); the white ring
is the finger.

<table>
<tr>
<td width="50%"><img src="docs/anim/flight.gif" alt="FLY page live"><br>
<b>FLY, live.</b> The arm block says what's wrong in plain words, then PREARM, ARMED, low battery,
lost link. Sticks leave a light trail; battery shows per cell with <i>time left</i>.</td>
<td width="50%"><img src="docs/anim/tune.gif" alt="Changing pitch rate"><br>
<b>Tune from the radio.</b> Tap a cell, + three times, Save. It checks the quad is disarmed, backs up,
writes, reads back: <i>Saved and checked</i>. <b>Restore previous</b> is one tap.</td>
</tr>
<tr>
<td><img src="docs/anim/link.gif" alt="Changing ELRS packet rate"><br>
<b>ELRS settings without the ELRS Lua.</b> Packet rate and TX power, read from the module by name and
verified after the change.</td>
<td><img src="docs/anim/sim.gif" alt="Starting a wireless simulator"><br>
<b>Simulator in two taps.</b> WiFi or Bluetooth: the ELRS module becomes the joystick and keeps
running while you use the radio. USB: the RF module and gimbal LEDs turn off, no extra model. Stop puts everything back.</td>
</tr>
<tr>
<td><img src="docs/anim/preflight.gif" alt="Pre-flight card and props diagram"><br>
<b>Pre-flight, then props.</b> Before the first arm the stick area shows a short check. CRAFT keeps the
day's packs, the worst link and the frame; tap Props for the motor order and spin.</td>
<td><img src="docs/hero.png" alt="FLY, TUNE and LINK pages"><br>
<b>Five pages, one tap or one PAGE press apart.</b> FLY, TUNE, LINK, SWITCHES, CRAFT. The wheel works
too: turn to move, ENTER to press.</td>
</tr>
</table>

## Your Betaflight settings, without a computer

Rates, simplified PIDs, rate and PID profiles, ELRS packet rate and power, analog VTX band, channel and
power: change them at the field, from the radio. Every change is checked against the quad's own settings
layout, confirmed, backed up, written, read back and verified, and **Restore previous** is one tap away.

## What it works out for you

Besides showing numbers, it puts a few of them together. It only ever suggests; nothing changes on its own.

| It notices | How |
|---|---|
| **Which quad is this?** | Reads the flight controller's unique ID over MSP and opens that craft's profile: name, cells, packs, history. Recognising a quad never writes to it. |
| **Ready to fly?** | Before the first arm of a pack, a pre-flight card replaces the sticks: pack full or not, pack number today and time flown, frame and prop direction (read from Betaflight), rate and PID profile, no beeper switch, blackbox nearly full. It steps aside on arm, on throttle up, with one tap, or by itself after 10 s when everything is green; a warning keeps it up. |
| **Your day** | Packs flown today, total air time and the worst link moment, kept on the SD card, so switching the radio off between packs loses nothing. |
| **Why it won't arm** | Decodes Betaflight's arming-disable flags with the table for that Betaflight version and turns each into a fix: *"THROTTLE: throttle not at zero, lower it"*. Tap to see the next reason. |
| **Which switch does what** | Matches Betaflight's mode ranges with your radio's mixer, so each mode shows the real switch (SA, SB…) and whether it's on now. |
| **Your pack's real capacity** | Resting voltage before arming and after landing tells how full the pack was; with the mAh used in between it measures what your packs really hold, and compares it with Betaflight's setting. |
| **Time left in the air** | From the last 30 s of current draw against the usable part of the pack: *~1:35 left*. |
| **Changed in Betaflight?** | On every connect it compares rates, PID sliders, modes, battery, VTX, frame and firmware with what it saw last time. An edit made on a computer (or a reset after flashing) shows up: *"Rates Pitch; Capacity 450 to 650 mAh"*. Its own writes don't count. |
| **Pack health** | After landing, from the rest voltage, sag under load and the minimum cell: *"Flown deep: 3.45 V/cell at rest"*. |
| **Failsafe vs landing** | A link drop while armed is a failsafe, not a landing: the summary records when and how good the link was (*"Failsafe at 2:41, LQ was 38%"*) and the lost-quad card keeps the last GPS fix and its distance from the arming spot. |
| **How far you can still go** | Link margin above the receiver's floor for the current packet rate, turned into *"About 2.5× this distance left"*. |
| **A timer that fits** | Learns how long your packs usually last on each quad and offers to set the radio's timer to it (optional). |
| **Sensor calibration** | Enter what your charger put back and what a multimeter reads; it computes the new current and voltage scales and writes them the safe way. |

## Touch or buttons

Everything works by touch, and the radio's own keys keep working too:

| Key | Does |
|---|---|
| **PAGE >** / **PAGE <** | Next / previous page. The fastest way around, even with gloves. |
| **Wheel** | Moves a ring over the buttons; **ENTER** presses. On a TUNE cell, ENTER starts editing: turn to change, ENTER to finish. |
| **RTN** | Cancels the open dialog (never writes). Long RTN leaves full screen. |
| **MDL**, **SYS**, **TELE** | A short press leaves full screen; press again (short or long) for EdgeTX's own menus. A long press inside full screen does nothing, so it never fires the wrong thing. |

## What's on each page

| Page | What you get |
|---|---|
| **FLY** | Link quality and margin, sticks, battery per cell with time left, the arm block with the reason in plain words, each switch with its mode and position. |
| **TUNE** | Rates in a grid like Betaflight's Rates tab, with the curve; simplified PID sliders; rate and PID profiles. |
| **LINK** | Link margin and range left; ELRS packet rate and TX power; analog VTX band, channel and power from the quad's own VTX table; the simulator (USB, WiFi or Bluetooth). |
| **SWITCHES** | Every Betaflight mode, its switch, range and state. With no quad: the radio's own switches and their AUX channels. |
| **CRAFT** | Today's packs and air time, worst link, frame and prop direction, trends, blackbox space, sensor calibration and quiet suggestions. |
| **Pack summary** | After landing: time, mAh, sag, min cell, link dips and a short health read. |


## Safety first

The widget can change settings on a flight controller, so it follows strict rules:

1. **Never writes to the quad while it's armed.** The armed state is read again right before every write.
2. **Every write is checked:** read and validate the layout first (unknown layout = read-only), confirm on
   screen, back up the old values, write, save, read back, verify, show the result.
3. **Recognising a quad never writes anything.**
4. **Nothing changes the screen by itself in flight.** In-flight warnings are EdgeTX's own voice alarms plus
   a battery buzz.
5. **It only writes files in its own folder** on the SD card. The installer backs up the whole card first.

## How it talks to the quad

```mermaid
flowchart LR
  subgraph Radio["EdgeTX radio"]
    W["TXLauncher widget"]
    M["ELRS TX module"]
  end
  Q["Receiver"] --- FC["Betaflight FC"]
  W -- "MSP over CRSF (read, checked writes)" --> M
  W -- "ELRS parameters (packet rate, power, joystick)" --> M
  M <-- "2.4 GHz link + telemetry" --> Q
```

No extra hardware, no setup on the quad: MSP travels inside the telemetry link that is already there,
the same way the Betaflight TX Lua works.

## Requirements

- An EdgeTX **2.11 or newer** colour touch radio, 480 × 320 (RadioMaster TX15, …) or 480 × 272 (TX16S, …).
  Built and tested first on the **RadioMaster TX15 Max**.
- An **ExpressLRS** (CRSF) link with telemetry on.
- **Betaflight** on the quad. Tuning writes are enabled only for MSP layouts the widget knows;
  any other version stays read-only.

## Install

Download **TXLauncher-0.5.zip** from [Releases](../../releases), then:

**Automatic (Windows):** plug the radio in by USB, choose *USB Storage (SD)*, run **`install.cmd`** and type
the radio's drive letter. It shows the plan, asks, backs up the whole SD card, installs the widget and adds a
new model **TXLauncher** copied from the model you use now (your models are not changed).

**Manual (any computer):** back up the SD card, copy the package's `SD/` folders to the card, then on the
radio add a full-screen, one-zone screen to your ELRS model and pick **TXLauncher**.

On the radio: touch and hold the widget to open it full screen (PAGE keys flip pages; a short MDL, SYS or TELE goes back to EdgeTX). Try every screen with no quad:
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
tests/                    self-tests, plain Lua
tools/                    installer, model creator, package builder
docs/                     user guide, screenshots, animations
```

Run the tests with Lua 5.3+: `for t in tests/test_*.lua; do lua $t; done`

## Status

Version 0.5. Every screen runs in the EdgeTX 2.12 simulator; bench tests with real quads are under way.
Planned: a Lite version for black-and-white radios.

## Author

**Eden Banim** · [edan107@gmail.com](mailto:edan107@gmail.com)

---

<sub>Betaflight, ExpressLRS and EdgeTX are the work of their communities. TXLauncher is an independent project
and talks to them only through their published protocols.</sub>
