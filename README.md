<p align="center">
  <img src="docs/banner.png" alt="QuadDeck - your quad's dashboard and Betaflight remote, on the radio in your hands">
</p>

<p align="center">
  <b>A full-screen EdgeTX widget for FPV pilots.</b><br>
  See why the quad won't arm, change rates, PIDs, packet rate and VTX, and read every pack.<br>
  At the field, without a laptop, and never while the quad is armed.
</p>

<p align="center">
  <a href="#see-it-work">See it work</a> ·
  <a href="#install">Install</a> ·
  <a href="#safety">Safety</a> ·
  <a href="docs/GUIDE.md">User guide</a> ·
  <a href="CHANGELOG.md">Changelog</a>
</p>

<p align="center">
  <b>Public beta 0.13.0</b> · <a href="../../releases">Download the installer</a> · <a href="../../issues">Report a problem</a>
</p>

<p align="center">
  <img src="docs/anim/square.gif" width="480" alt="QuadDeck on a RadioMaster TX15: the five pages, flying, rates, ELRS and the simulator">
</p>

## One model for every quad

Most pilots keep one EdgeTX model per quad and switch between them in the menus. QuadDeck needs only one.
When a quad connects, it reads the flight controller's unique ID over the link you already fly on and opens
that quad's profile: its name, cells, packs, history and settings. Recognising a quad never writes to it.

From there, the things you do at the field are one or two taps away: the dashboard while you fly, Betaflight
and ELRS settings when something feels off, the pack summary when you land, and the simulator when it rains.

## See it work

Every animation is the real widget running in the EdgeTX simulator (TX15, 480 × 320). The white ring is the finger.

<table>
<tr>
<td width="50%" valign="top"><img src="docs/anim/flight.gif" alt="FLY page during a flight"><br>
<b>Fly.</b> The arm block names what is stopping the arm and how to fix it, then shows PREARM, ARMED,
low battery and lost link. Battery per cell with time left; sticks leave a short trail.</td>
<td width="50%" valign="top"><img src="docs/anim/preflight.gif" alt="Pre-flight card and props diagram"><br>
<b>Check before the first arm.</b> A short pre-flight card: pack full or not, pack number today,
frame and prop direction, profiles. CRAFT › Props draws the motor order and spin.</td>
</tr>
<tr>
<td valign="top"><img src="docs/anim/tune.gif" alt="Changing pitch rate"><br>
<b>Tune rates.</b> Tap a cell, press + three times, Save. It checks the quad is disarmed, backs up, writes
and reads back: <i>Saved and checked</i>. <b>Restore previous</b> is one tap away.</td>
<td valign="top"><img src="docs/anim/rates-type.gif" alt="Changing the rates type"><br>
<b>Switch rates type safely.</b> Actual to Betaflight in three steps: pick, compare the old and new curves,
then <b>Try</b> (runs, not saved) or <b>Save to FC</b>. Fly it, then Keep or Revert.</td>
</tr>
<tr>
<td valign="top"><img src="docs/anim/pid-numbers.gif" alt="Simplified PID sliders and the PIDs they give"><br>
<b>PIDs by slider.</b> Betaflight's simplified sliders (Damping, Tracking, Stick Response…). <b>Numbers</b>
shows the P, I, D and FF the flight controller works out from them, changes highlighted.</td>
<td valign="top"><img src="docs/anim/link.gif" alt="Changing ELRS packet rate"><br>
<b>ELRS without the ELRS script.</b> Packet rate and TX power, read from the module by name and checked
after each change. Link margin turns into <i>"Over 10x this distance left"</i>.</td>
</tr>
<tr>
<td valign="top"><img src="docs/anim/sim.gif" alt="Starting a wireless simulator"><br>
<b>Simulator in two taps.</b> WiFi or Bluetooth makes the ELRS module the joystick. USB turns the RF module
and gimbal lights off, with no extra model. <b>Stop</b> puts everything back.</td>
<td valign="top"><img src="docs/anim/pit-test.gif" alt="Testing Digital PIT Mode with goggles"><br>
<b>Digital PIT Mode, tested.</b> A three-step test with your goggles on proves which switch really turns
the video off. From then on, FLY shows <b>PIT ON</b> while it is off.</td>
</tr>
</table>

## Getting around

Five pages: **FLY**, **TUNE**, **LINK**, **SWITCHES** and **CRAFT**. Tap a tab or press **PAGE**.

- **Touch:** the tabs and every button. To open QuadDeck, hold the *Hold to open* screen.
- **Wheel:** turn to move between the page's buttons (a blue frame shows which), **ENTER** to press. Values
  change with their + and − buttons. The wheel never changes the page, so a bump can't either.
- **RTN** goes back. Long RTN, or a short MDL, SYS or TELE, returns to EdgeTX.
- **In flight:** turn on *Lock tabs while armed* (CRAFT › Settings) and only PAGE changes the page.

## What it works out for you

It puts a few numbers together and tells you what they mean. It only suggests; nothing changes by itself.

| It notices | How |
|---|---|
| **Why it won't arm** | Decodes Betaflight's arming flags with the table for that Betaflight version and turns each into a fix: *"THROTTLE: throttle not at zero, lower it"*. |
| **Which switch does what** | Matches Betaflight's mode ranges with your radio's mixer, so each mode shows its real switch (SA, SB…) and whether it is on now. |
| **Time left** | The last 30 s of current draw against the usable part of the pack: *~1:35 left*. |
| **Your packs' real capacity** | Resting voltage before arming and after landing, with the mAh used in between, shows what your packs really hold. |
| **Pack health** | After landing, from rest voltage, sag under load and the lowest cell: *"Flown deep: 3.45 V/cell at rest"*. |
| **Failsafe or landing** | A link drop while armed is a failsafe, not a landing. The summary records when and how good the link was; on a GPS quad the last fix and its distance stay on screen. |
| **Changed in Betaflight** | On every connect it compares rates, PIDs, modes, battery, VTX and firmware with last time, so an edit made on a computer shows up. |
| **Find my quad** | Turn on the spot with the radio at your chest: your body blocks the signal, so *"Strongest this way: walk"* shows when you face the quad. Then warmer or colder, and a beep that speeds up as you close in. It raises the radio's power when the link is weak and lowers it when you are close. |

## Safety

QuadDeck can change settings on a flight controller, so it keeps these rules:

1. **Never writes to the quad while it is armed.** The arm state is read again right before every write.
2. **Every write is checked.** It reads and validates the settings layout first (an unknown layout stays read-only),
   asks you to confirm, backs up the old values, writes, saves, reads back and shows the result.
3. **Recognising a quad never writes anything.**
4. **Nothing changes the screen by itself in flight.** In-flight warnings are EdgeTX's own voice alarms plus a battery buzz.
5. **It writes files only in its own folder** on the SD card. The installer backs up the whole card first.
6. **It hands back what it borrows.** Find, the USB simulator and the lights save the module's or model's
   settings before changing them and put them back, even after a power-off.

## How it talks to the quad

```mermaid
flowchart LR
  subgraph Radio["EdgeTX radio"]
    W["QuadDeck widget"]
    M["ELRS TX module"]
  end
  Q["Receiver"] --- FC["Betaflight FC"]
  W -- "MSP over CRSF (reads, checked writes)" --> M
  W -- "ELRS parameters (packet rate, power, joystick)" --> M
  M <-- "2.4 GHz link + telemetry" --> Q
```

No extra hardware and no setup on the quad. Betaflight's MSP messages travel inside the telemetry link you
already fly on, the same way Betaflight's own radio scripts work.

## Install

> **Beta.** QuadDeck is in beta testing. It never writes to the quad while it is armed, and every change is
> read back and checked, but please report anything odd: [GitHub issues](../../issues).

**You need**

| | |
|---|---|
| Radio | A **colour touch-screen** radio with EdgeTX **2.11 or newer** (2.12+ opens QuadDeck full screen by itself), 480 × 320 (RadioMaster TX15) or 480 × 272 (TX16S). Built and tested first on the TX15 Max. |
| Link | **ExpressLRS** with telemetry on. |
| Quad | **Betaflight 4.3, 4.4, 4.5, 2025.12 or 2026.12**. Each settings layout is checked against that version's source; any other version is read-only. |
| Computer | **Chrome or Edge** for the web installer (Windows, Mac, Linux, ChromeOS). |

**Steps**

1. Download `QuadDeck-installer.html` from [Releases](../../releases) and open it in Chrome or Edge.
2. Turn the radio on, plug it in by USB and choose *USB Storage (SD)*. In the installer, choose the radio's SD card.
3. Follow the five short steps. The installer:
   - checks your radio and EdgeTX version;
   - asks which of your models to start from (it suggests your ELRS model);
   - asks about the lights: gimbal rings fitted or not, and which of the six SW1–SW6 buttons you don't use, so
     QuadDeck can light them; it can also turn off the model's own LED script;
   - shows exactly what it will write, and waits for your OK;
   - backs up the whole card to a folder you choose, checks the copy, then installs the widget and makes a new
     model **QuadDeck**. Your own models are only read.
4. On the radio: eject the drive, select the model **QuadDeck**, hold *Hold to open*. To look around with no
   quad: widget settings › **Demo**.

No Chrome or Edge? The release zip has the same files and an `INSTALL.txt` for copying them by hand.
The [user guide](docs/GUIDE.md) walks through a full day at the field, with screenshots.

## Status

Version 0.13.0 is the first public beta. Every screen runs in the EdgeTX 2.12 simulator and on a TX15 Max;
bench tests with real quads are under way. Tried it? Tell us what worked and what didn't in
[GitHub issues](../../issues): your radio, EdgeTX version and Betaflight version help most.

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

## Author and licence

Made by **Eden Banim**. MIT licence, see [LICENSE](LICENSE).

<sub>Betaflight, ExpressLRS and EdgeTX are the work of their communities. QuadDeck is an independent project and
talks to them only through their published protocols.</sub>
