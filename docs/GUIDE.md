# QuadDeck

A widget for Betaflight quads on EdgeTX colour radios. It recognises the quad you plug in, tells you why it won't arm, keeps quiet while you fly, explains each pack when you land, and lets you change the few settings you change in the field, without a laptop.

> Every screen below is a real screenshot of the widget running in the EdgeTX 2.12 simulator (RadioMaster TX15, 480 × 320), fed with its built-in Demo data. Your screens follow your own quads, switches and Betaflight setup. Guide version 0.13.0.

[What it is](#what-it-is) · [Install](#install) · [A day at the field](#a-day-at-the-field) · [The screens](#the-screens) · [Smart features](#smart-features) · [Try, Find, TXled, PIT](#try-find-txled-and-pit-mode) · [Simulator](#simulator) · [Arming messages](#arming-messages) · [Settings](#settings) · [Radios](#radios) · [How it works](#how-it-works) · [Safety rules](#safety-rules) · [Questions](#questions)

## What it is

Normally each quad gets its own EdgeTX model. With QuadDeck you keep **one radio model for all your quads**. When a quad connects, QuadDeck reads its flight controller (FC) over the ELRS link and recognises it by the FC's unique ID: its name, video type, battery settings and what it has learned from earlier packs.

Everything it shows comes from Betaflight, ExpressLRS and EdgeTX themselves, with their own names (THROTTLE, Packet Rate, Center Sensitivity, Master Multiplier, FLIP OVER AFTER CRASH…), so the radio matches your goggles and Configurator.

## Install

| You need |  |
|---|---|
| Radio | An EdgeTX colour touch-screen radio with EdgeTX 2.11 or newer (2.12+ opens it full screen by itself). Checked: RadioMaster TX15 (480 × 320) and TX16S (480 × 272). |
| Link | ExpressLRS with telemetry on (the default Telem Ratio, Std, works). "Off" sends none; "Race" sends none while armed, so in flight there is no LQ, voltage or arm state (QuadDeck knows this and doesn't call it a failsafe). |
| Quad | Betaflight 4.3, 4.4, 4.5, 2025.12 and 2026.12 (every MSP layout checked against their source). Older or newer versions are shown read-only. |

### Versions

| Version | Status |
|---|---|
| EdgeTX 2.10 and older | Not supported: they lack the screen functions QuadDeck is built with. |
| EdgeTX 2.11 | Works in the 2.11.9 simulator (Jumper T15, 480 × 320): FLY, TUNE, LINK, SWITCH, CRAFT, Settings and Nav open full screen with no errors. Not tried on a radio. The TX15 needs 2.12 or newer. |
| EdgeTX 2.12 | Tested: the version QuadDeck is built and tested on, on the TX15 and in the simulator. |
| EdgeTX 3.0 (release candidate) | Works in the 3.0.0-rc1 TX15 simulator: FLY, TUNE, LINK, SWITCH, CRAFT, Settings and Nav open full screen with no errors. Not tried on a radio. CRAFT › Settings marks it "newer than tested". |
| ExpressLRS 3.x and 4.x | LINK finds each setting by name, checked against the 3.6 and 4.1 sources. Module and receivers must share a major version. |
| Betaflight 4.3 to 2026.12 | Read and write, every layout checked against its source. Any other version, or a layout QuadDeck doesn't know: read-only. |

### 1. Back up the SD card

Copy the whole SD card to your computer first. Then, if anything looks wrong, you can put it back exactly as it was. (From the project folder, `tools\install.ps1 -Sd E: -Go` does steps 1 and 2 in one go: full backup, file count checked, then only the widget folder is copied.)

### 2. Copy the widget

Copy the folder `QuadDeck` into `/WIDGETS/` on the SD card, so you get `/WIDGETS/QuadDeck/main.lua`. Updating later: copy it again over the old one; your quads' logs inside it are kept. Put the card back and switch the radio on.

### 3. Put it on a screen

1. Select your ELRS model (the one model you will use for every quad).
1. Open the model's screen setup: press **TELE** (or **PAGE** on some radios) from the main view, or **MDL → Screens**.
1. Choose a screen (or **Add main view**), set **Layout** to the single full zone, and turn off top bar, sliders and trims for that screen.
1. **Setup widgets** → tap the zone → choose **QuadDeck**.
1. Back on the main view, touch and hold the QuadDeck logo. On the QuadDeck model (App mode, EdgeTX 2.12+) it opens full screen at once; on other layouts choose **Full screen**. Touch works only in full screen. EdgeTX does not keep full screen across power cycles, so hold once after switching on. A short **MDL**, **SYS** or **TELE**, or a long **RTN**, goes back to EdgeTX (then press again for its menu; long presses inside full screen do nothing, since a widget cannot hand a key on to EdgeTX); **PAGE** keys flip the pages; the **wheel** moves between the page's buttons (a blue frame shows which), never the tabs (so a bump in flight can't change the page: PAGE does), and **ENTER** presses; values change with their − / + buttons; **RTN** goes back: it closes a dialog or picker, takes a sub-page up to its tiles, and a tab back to the one before (it never writes); **TELE** steps through a tab's pages.

### 4. Telemetry sensors

With a quad powered and linked, open **MDL → Telemetry → Discover new** once. QuadDeck reads the standard ELRS sensors (RQly, 1RSS, RxBt, Curr, Capa, FM, GPS…). Most radios add them by themselves.

### 5. Try it

Turn on the **Demo** option (Settings below) to see every screen with sample data and hear nothing sent anywhere; turn it off to fly. Then plug in a quad: FLY shows "Reading FC", then the craft name, its arming state and its mode switches.

### 6. More quads

Bind every quad to this same model with the same bind phrase. Each one is recognised by its flight controller the moment it connects; there is nothing to pick.

### Versions and updates

On the setup page, after you connect the radio, **Versions and updates** shows your EdgeTX version, the ELRS module's major version and each quad's Betaflight (QuadDeck saves those when it sees them), next to the newest official releases and what QuadDeck is tested with. It suggests the newest tested version, and says so when something newer is out but not tested yet. It never flashes anything.

- **EdgeTX**: download the official firmware zip from the link it gives, and drop it on the page. The page opens it, finds your radio's file and checks it was built for your radio. On radios with an STM32H7 chip (TX15, TX16S MK3, GX15 and others) EdgeTX updates from the radio's own `EDGETX_UF2` USB drive in bootloader mode, so the page lets you save the file and lists the steps. On other radios it can copy the file into the card's `FIRMWARE` folder, after a checked backup and only when you press the button; you then write it from the radio's bootloader.
- **ExpressLRS**: use the official ExpressLRS Web Flasher or Configurator, with the version the page names. The radio module and every receiver must run the same major version: 4.x doesn't link with 3.x.

### Remove it

Delete `/WIDGETS/QuadDeck/` and pick another widget for that screen. What it may have changed in the model, each only after you asked: Timer 1 (the timer tip), the RGB LED special functions (paused while TXled runs; switch TXled off first and they come back) and the internal module during a USB sim session (Stop puts it back). The setup page sets the **QuadDeck theme** (EdgeTX's menus in QuadDeck's colours, grey outlines and a yellow frame where the wheel is; without it every control gets EdgeTX's blue outline): pick another in **SYS → Themes**, or open the setup page again and use **Back to how it was**, which puts your theme back, or puts a whole backup it made back on the card.

**Nothing to set up on the quad for tuning.** Reading and changing Betaflight settings travels over the same ELRS telemetry link (the way the Betaflight TX Lua does). If FLY says **No FC data** while the receiver is linked: turn on Telemetry in Betaflight's Receiver tab, and check the radio model is the one this receiver is bound to (Model Match).

QuadDeck writes only inside `/WIDGETS/QuadDeck/`: one small file per quad and a backup of every value it changes.

## A day at the field

### 1. Plug in a pack

The quad is recognised in a few seconds. The big block tells you the one thing to do next and names the switch from your radio's mixer (SA, SB…, or AUX when it can't tell). A quad seen for the first time shows **New craft**; on CRAFT, the **Set up** tip opens four short steps that end in **Save craft**, and from then on its history is kept.

<p><img src="sim/fly-prearm.png" alt="PREARM: the next step, with the switch" width="380"> <img src="sim/craft.png" alt="CRAFT: this quad and its suggestions" width="380"><br>
<em>PREARM: the next step, with the switch · CRAFT: this quad and its suggestions</em></p>

### 2. If it won't arm

The block turns red with Betaflight's own reason and the fix, so you don't have to count beeps.

<img src="sim/fly-throttle.png" alt="THROTTLE: throttle not at zero" width="480">

*THROTTLE: throttle not at zero*

### 3. Fly

Once armed, the screen stays as it is (unless you chose the armed picture). A tap on the tabs does nothing while armed, so a brushed screen never changes the page; PAGE still does (turn it off in CRAFT › Settings › Screen › Lock tabs while armed). You're in the goggles, so QuadDeck never talks over EdgeTX: the radio's own voice alarms (telemetry lost, RSSI low) stay as they are. It adds only a buzz for the battery, which EdgeTX doesn't watch per cell: a short buzz at **low**, a long one at **land now**. Battery thresholds come from Betaflight, so the radio and your OSD agree. A 3-second grace ignores punch-out sag. If the link drops, the last values stay on screen and the block says when the quad was last seen armed and to turn on the beeper.

<p><img src="sim/fly-armed-trail.png" alt="Armed: sticks with a light trail" width="380"> <img src="sim/fly-lost.png" alt="Telemetry lost" width="380"><br>
<em>Armed: sticks with a light trail · Telemetry lost</em></p>

### 4. Land: the pack summary

30 seconds after you disarm (or when you unplug the pack after landing) the summary opens, if the pack was armed for 10 seconds or more (a shorter arm is a bench check): armed time (and timer 1 when the model has one), mAh used, lowest voltage under load and at rest, current, a voltage chart and an LQ chart sharing one time line, and up to three findings, worst first. Arm again or tap Close. A link drop while armed is a failsafe, not a landing: no summary opens. Fly the same pack again after its summary and it stays one pack: the day adds only the new air time, and Logs gets the new part as its own line.

<img src="sim/summary.png" alt="Pack summary" width="480">

*Pack summary*

### 5. Between packs: a quick tune

Open TUNE. Rates sit in one grid like Betaflight's Rates tab: tap a cell, then − / +. The curve shows the selected axis. PIDs uses Betaflight's simplified tuning sliders. **Save** asks first, checks the quad is disarmed, backs up the old values, writes, saves on the FC, reads back and says **Saved and checked**. Didn't like it? **Restore previous**.

<p><img src="sim/tune-rates.png" alt="Rates grid with the curve" width="380"> <img src="sim/tune-confirm.png" alt="Confirm before any write" width="380"><br>
<em>Rates grid with the curve · Confirm before any write</em></p>

## The screens

Five tabs in one bar at the bottom (or the PAGE keys) and the pack summary after landing. The first tab says FLY until a quad is known, then carries its name (CRAFT › Settings › Screen can keep FLY); the end of the bar shows the radio battery, or a heat or PIT ON chip when it matters. TUNE and CRAFT open on tiles; **< Tune** / **< Craft** goes back, TELE steps through their views. Colours mean the same everywhere: **grey** normal, **yellow** next step or selected, **green** armed or done, **orange** warning, **red** blocked or critical, always with a word as well.

| Screen | What it's for |
|---|---|
| FLY | Link (LQ, dBm, packet rate, margin) left, both sticks with a light trail centre, battery right; the arm block and your mode switches below. The arm block shows the model's timer 1, or the pack's armed time when the model has no timer. |
| TUNE | Tiles: Rates (grid, curve, Betaflight ⇄ Actual), PIDs (simplified sliders with the PIDs they give), Profiles, History (dated backups, Restore: only on the same firmware and profile the backup came from, and what it replaces is backed up first, so Restore again undoes it). Every write takes the safe path; **Try** runs new values without saving them. |
| LINK | Link margin and range left, LQ, RSSI of both antennas, SNR. Right: three tiles. **Settings now** (the ELRS module's packet rate, TX power and Telem Ratio, each changed from here, disarmed), **Presets** (ready-made, Custom and This quad), and **VTX on the quad** (digital: set in the goggles; analog: band, channel and power). While the module and the VTX are read, the 6POS button LEDs run a loading sweep. The analog VTX uses Betaflight's words: Band, Channel, Power 3 (200 mW), Pit Mode. **Find my quad** below, with **Apply bind code** beside it when the setup page left one. Other ELRS settings stay in the ELRS Lua; a digital VTX is set in the goggles. |
| SWITCHES | Every Betaflight mode on a switch: which switch, its range, where the switch is now and whether the mode is on. Move a switch and its rows light up. Radio switches: each switch and its AUX channel. Sim (after a sim session): channels 1–8 and your quads' rates. |
| CRAFT | Tiles: the quad (as the FC reports it, trends, sensors, props, suggestions; when they don't all fit, **+N more suggestions** opens the rest), **Packs** (sag and capacity trend per numbered pack), **Logs** (every pack by day; tap one for its summary; a finger slide scrolls), **TXled**, **Digital PIT Mode** (when the FC has it), **Settings** (versions, memory, errors, options). The last quad stays shown after you unplug it. |

<p><img src="sim/link.png" alt="LINK" width="380"> <img src="sim/switches.png" alt="SWITCHES" width="380"><br>
<em>LINK · SWITCHES</em></p>

<p><img src="sim/link-rate.png" alt="LINK: choose a packet rate" width="380"> <img src="sim/tune-profile.png" alt="TUNE: switch rate profile" width="380"><br>
<em>LINK: choose a packet rate · TUNE: switch rate profile</em></p>

<p><img src="sim/link-vtx.png" alt="LINK: analog VTX from the FC's VTX table" width="380"> <img src="sim/craft-trends.png" alt="CRAFT: trends over the last packs" width="380"><br>
<em>LINK: analog VTX from the FC&#x27;s VTX table · CRAFT: trends over the last packs</em></p>

<p><img src="sim/craft-tiles.png" alt="CRAFT opens on tiles" width="380"> <img src="sim/tune-pid-preview.png" alt="TUNE: PID sliders and the PIDs they give" width="380"><br>
<em>CRAFT opens on tiles · TUNE: PID sliders and the PIDs they give</em></p>

<p><img src="sim/tune-pids.png" alt="TUNE: PIDs" width="380"> <img src="sim/tx16s-tune.png" alt="Same widget on a TX16S (480 × 272)" width="380"><br>
<em>TUNE: PIDs · Same widget on a TX16S (480 × 272)</em></p>

## Smart features

QuadDeck learns from your own packs, per quad, and turns that into short hints. It never changes anything by itself: a suggestion has a button and **Not now**, and lives in the pack summary or on CRAFT (a small yellow dot on the tab), never on FLY in flight.

### Pack capacity, measured

**You see:** "Pack holds ~520 mAh (from voltage)" in the summary, and on CRAFT "Packs measure about 520 mAh; the FC says 450".  
**How:** a rested LiPo's voltage tells how full it is (4.20 V/cell full, about 3.84 V half). QuadDeck reads the resting voltage before you arm and 10–30 s after landing, takes the mAh used in between and divides: 400 mAh ÷ (95 % − 25 %) ≈ 570 mAh. Only with a real current sensor and when more than 30 % of the pack was used; CRAFT compares the median of your packs with Betaflight's Battery capacity.

### Cell count

**You see:** volts per cell on FLY, and the LOW / LAND buzz.  
**How:** the cell count you set for the craft (new-craft step 2). Without one, the count Betaflight detected when the pack was plugged in. Without either, it is worked out once per pack, from the voltage at rest before the first arm: pack volts ÷ 4.4, rounded down, + 1 (16.8 V → 4S). It is kept for the whole pack and never guessed again under load, because a 6S sagging to 3.55 V/cell would look like a full 5S and the LOW buzz would never come. Set the count for any craft above 4S or with HV packs.

### LiHV packs

**You see:** on CRAFT, "LiHV packs: Betaflight's Max Cell Voltage is 4.30 V, so a full pack can count one cell too many and warn at once. Set it to 4.40 V?"  
**How:** Betaflight counts cells as pack volts ÷ Max Cell Voltage, rounded down, + 1. A full 4S LiHV is 17.4 V: at 4.30 that is 5S, and the low battery warning (5 × 3.50 = 17.5 V) sounds at once. A whoop gets it too: a full 1S LiHV (4.35 V) counts as 2S, so a tiny whoop warns as soon as it is plugged in. At 4.40 they count 4S and 1S, and a LiPo still counts right. The warning and minimum cell voltages stay as they are (per cell, the same for LiHV). Also changed: Betaflight's voltage-based battery % (used when no capacity is set) reads a little lower. Betaflight counts again at the next plug-in. On 5S and up a deep-flat pack can count one cell short at 4.40 V: set Force Cell Count there. Betaflight 2026.12 writes the active battery profile only. The tip comes first on the quad's page, and shows when the craft is set to LiHV (new-craft step 2) or a pack rested over 4.22 V a cell before the first arm. **Change** opens the confirm; the write goes the checked way (disarmed, backup, save, read back). LiHV also switches the pack charge estimate to the LiHV curve.

The pre-flight check shows it too: "BF counts 2S, not 1S" when the cell count Betaflight found differs from the one set for the quad.

A 1S LiHV whoop: the tip, with Change.

### Timer that fits your packs (optional)

**You see:** on CRAFT, "Packs last about 3:10 (median of 5). Set timer 1 to count down from it?"  
**How:** the median air time of this quad's last packs. Off by default (option **TimerTip**): many pilots fly without a timer. Shown only when timer 1 is in use (its mode is not OFF in the model); **Set timer** changes its start time only.

### Hover throttle and stick use

**You see:** "Hover 41% - stick used: roll 72%, pitch 81%, yaw 45%" in the summary.  
**How:** hover is the throttle held steady (±2 %) with roll and pitch centred for 2 s. Stick use is how far you pushed each stick, ignoring the top 1 % of moments. Never using full roll stick usually means more rate than you need.

### Link margin and packet rate

**You see:** "+47 dB" next to the packet rate, and in the summary "Margin fell to +7 dB: a lower packet rate reaches further".  
**How:** margin is how many dB the signal was above what this packet rate needs. Every 6 dB doubles the range left.

### Time left

**You see:** "~1:35 left" under the battery while armed.  
**How:** mAh used over the last 30 s, against 80 % of the pack's capacity from Betaflight. Needs a real current sensor; hidden otherwise.

### Changed in Betaflight

**You see:** "Changed: Rates +1" on the pre-flight card, and on CRAFT "Changed in Betaflight since last time: Rates Pitch; Capacity 450 to 650 mAh" with OK.  
**How:** each connect reads rates and PID sliders (per profile), modes, battery settings, VTX, frame and the firmware version, and compares them with what it saw last time on this quad. Changes made with QuadDeck itself are not reported. It only reads; nothing is written to the quad.

### Lost quad: last GPS fix

**You see:** when telemetry is lost on a GPS quad, the last position, its age and how far it was from where you armed, in place of the switch rows.  
**How:** QuadDeck keeps the last fix it received; nothing is guessed.

### Failsafe explained

**You see:** in the summary, "Failsafe at 2:05 - link lost while armed (LQ was 41%)".  
**How:** a link drop while armed is recorded with the flight time and the last LQ, so you know whether it was range or something else.

### Changing packet rate or power

**How it works:** the same module messages the ELRS Lua uses. Settings are found by name and their choices read from the module each time, so a new ELRS version keeps working; if a name changes, LINK says so and points to the ELRS Lua. Only while disarmed; the short link drop after a rate change is expected and is not taken as a landing.

### Sensor calibration with your charger and a multimeter

**You see:** CRAFT → the quad → **Calibrate**: "FC counted 455 mAh", you enter what the charger put back (480), and it shows "Scale 400 to 379" before anything is written. Same for voltage with a multimeter on the pack.  
**How:** Betaflight's current reading scales with 1 / scale, voltage with scale, so the new scale is the old one times the ratio. Over 30 % (current) or 15 % (voltage) off is refused: that is a wrong number, not a calibration. Only the battery meter, only with a real current sensor, disarmed, backed up first and read back after.

<img src="sim/craft-sensors.png" alt="CRAFT: Calibrate" width="480">

*CRAFT: Calibrate*

### Trends

**You see:** CRAFT → Trends: dots per pack and the median for air time, hover throttle and measured pack capacity.  
**How:** from the craft log (last 20 packs). Hover creeping up over weeks usually means props or motors wearing; capacity creeping down means the packs are ageing.

### Pack health after landing

**You see:** at most three lines, worst first, such as "Flown deep: 3.42 V/cell at rest" or "96 % of the pack used".  
**How:** resting voltage after landing (under 3.6, 3.5, 3.3, 3.0 V/cell), time under 3.3 V/cell under load, and mAh against capacity (over 80 % and 90 %).

### Storage-charged packs

**You see:** "Storage charge 3.85 V/cell - charge before flying" under the battery on FLY.  
**How:** a pack plugged in at 3.75–3.90 V/cell at rest was left at storage charge.

### Voltage at rest while flying

**You see:** "3.52 V/cell - rest ~3.71" under the battery while armed.  
**How:** from this flight's own voltage drop per amp. On by default; turn it off in CRAFT › Settings › Screen. The raw voltage stays the main number, because you want to see the dips.

## Try, Find, TXled and PIT Mode

### Try new values before saving them

Change rates or PID sliders, press **Save**, then **Try** instead of **Save**. The values go to the FC the same checked way (disarmed check, backup, read back) but are not saved: Betaflight flies them until the pack comes out. TUNE shows an amber **Trying rates – not saved** strip with **Keep** and **Revert**. Fly a pack; Keep saves them, Revert writes the saved ones back. Unplugging the pack ends the trial by itself: the next connect says *Trial ended: the FC was powered off, the saved values run again*. A short link drop doesn't end it. One catch: if Betaflight's flight statistics are on (`stats` in the CLI), Betaflight saves all its settings at each disarm, the tried values too. Then a power cycle does not undo them; **Revert** still does (it writes the saved values back and saves).

### Switch rates type with the same feel

Rates looks like Betaflight's Rates page: **Rates Type: Actual ›** on top, Roll / Pitch / Yaw with the Configurator's column names and the max °/s of each axis, the curve of the selected axis, and a **Throttle** view (Mid, Expo, Limit Type, Limit %). Changing the Rates Type takes three steps: pick the type, compare (old curve grey, new yellow, max °/s per axis), then Try or Save. Between Actual and Betaflight the new numbers are worked out for you: the centre sensitivity sets the base, and the rest is fitted at quarter, half, three-quarter, 0.9 and full stick, so max rate and feel stay close (within about 5 % of max for usual rates). Any other change (to or from Quick, KISS or Raceflight) starts from the same values Betaflight Configurator puts in for that type, about 667 °/s on every axis, and you tune from there. Nothing is written until Save; the type reads **(new)** until then. Each type shows with its own column names (RC Rate, Acro+, RC Curve…) and its own curve. PIDs has the 8 sliders on two pages and a **Numbers** view: the P, I, D, D Max and FF the FC works out, old > new. **Filters** holds Gyro / D Tuning and their multipliers. The confirm sheet lists every change, old > new, before Try or Save to FC.

<p><img src="sim/tune-convert.png" alt="Rates Type change, step 2: compare" width="380"> <img src="sim/tune-trying.png" alt="Trying rates: Keep or Revert" width="380"><br>
<em>Rates Type change, step 2: compare · Trying rates: Keep or Revert</em></p>

### Find my quad

LINK → **Find my quad**, or SYS → Tools → **QD Find my quad** on any radio. You see the **path loss** (lower = closer), **warmer / colder**, the best so far and 30 s of history. The TX power goes up by itself when the signal is weak and down when it is very strong, each time with a reason line, and the tone gets faster as you get closer. Before the first change, the ELRS power, Dynamic power and packet rate are saved; leaving Find puts them back exactly (after a power-off, LINK offers **Put ELRS back**). With the quad's link lost, FLY shows a **Find my quad** chip.

**Which way first?** Hold the radio against your chest and turn slowly on the spot. Your body blocks part of the signal, so it is weakest with the quad behind you; when you face the strongest way, Find says **Strongest this way: walk**. Walking and the reading stays the same? You are going across, not towards it: Find says **Not closer: change direction**.

### ELRS presets

LINK shows the module in two tiles: **Settings now** (packet rate / power, and under them the Telem ratio, tap to change any one; **Std (auto)** means ELRS sets the ratio for the packet rate) and **Presets**. Race, Freestyle, Long range and Custom are for all quads; **This quad** belongs to the quad that is connected. Tap one to see exactly what it changes, then Apply: the settings are written one at a time, each read back. Arming, failsafe or the ARM switch stop it.

**Edit** sets each value from the module's own list, or "keep yours" to leave it as it is (the ready-made ones keep your TX power). Presets you edited or saved get an outlined tile, and the line under them says "All quads" or "This quad only". For bandos and city interference, a common choice is 250 Hz with Std telemetry and your top legal power; lower packet rates get through concrete better, and Std telemetry costs under 1% of packets while keeping the battery and link alarms.

**When a quad's own preset isn't running:** if **This quad** has a packet rate and the link runs another one, CRAFT suggests "This quad's link preset is 50Hz; the link runs 500Hz now. Apply it?" and the pre-flight check shows "Preset 50Hz, link 500Hz". **Apply** opens the same confirm on LINK. Nothing changes by itself: the rate comes from telemetry, the module is only written after you confirm.

**How Find puts ELRS back:** ELRS keeps its settings per *Receiver number* (Model → Internal RF), not per craft or model name, so the backup is offered on any EdgeTX model with that Receiver number. Find uses up to the module's highest power; the legal limit where you fly is yours to keep (for example 100 mW EIRP on 2.4 GHz in the EU). Each setting is written and read back; if one fails, the backup is kept and LINK still offers **Put ELRS back**.

### Bind code from the setup page

The setup page turns your bind phrase into the 6-byte code ELRS binds with (the UID) and writes only that code to the card; the phrase itself never leaves the browser. LINK then shows **Apply bind code** beside Find my quad. The confirm shows the code (the same one the setup page showed) and what happens: the radio module takes this binding and restarts, and your receiver must use the same phrase. A quad linked at that moment loses its link until it has the phrase too. Disarmed only: armed, failsafe or the ARM switch on, and nothing is sent.

**How:** the code goes to the module over CRSF (ExpressLRS 4.x only), the module restarts, and QuadDeck asks it for its code. When it reads back the same, LINK says **Done** and the code file is deleted: it has done its job, and a leftover would keep offering a code the module already has. If the module doesn't answer the check, LINK says *Sent; the module did not confirm* and keeps the file so you can try again; watch that the receiver connects. On ExpressLRS 3.x nothing is sent: LINK says to set the phrase with the ExpressLRS Lua script (its WiFi page) or when you flash the module.

### Digital PIT Mode

Only when the FC has a USER mode (a PINIO pad that switches the air unit's power). CRAFT → **Digital PIT Mode**: move the switch you want and Write: one mode slot, the checked way, with Undo. Test it once with goggles on. The page shows the three steps (pick a switch, video off, video back) with the ones done ticked and the next one in yellow. While the video is off, the bar shows **PIT ON** with the time. Arming never turns the video on for you.

<p><img src="sim/link-find.png" alt="Find my quad: path loss and history" width="380"> <img src="sim/craft-pit.png" alt="Digital PIT Mode on AUX7, tested" width="380"><br>
<em>Find my quad: path loss and history · Digital PIT Mode on AUX7, tested</em></p>

### TXled

CRAFT → **TXled** (the gimbal ring lights) → the **On / Off** switch at the top right. QuadDeck then drives the gimbal rings and the 6POS buttons (SW1–SW6) that are not set as switches; the model's own RGB LED special function is paused and comes back when you turn them off, even after a restart. With the default settings the free buttons light for Police, a show, Flight status and F1 RPM, and stay off with a plain look (Solid, Stick, Breathe, Gradient, Rainbow): **6POS buttons show** → Battery or Radio battery lights them always.

**What the rings show** is two choices, one **On the ground** and one **In flight**, each with a small picture of the rings. One thing owns the rings at a time, so nothing clashes. On the ground: your Disarmed look, Flight status, Police, Rainbow or a show (Christmas, Hanukkah, Birthday, Halloween). In flight: your Armed look, Throttle heat, F1 RPM, Flight status, Police, Rainbow or a show. Throttle heat and F1 RPM are in flight only: on the ground the throttle means nothing. **Looks** holds the Disarmed and Armed looks and a look per switch (+ Switch, then flip it; a 6POS button can be one); each opens one picker – effect, colour, brightness – and the real LEDs show it as you edit. **Settings** holds brightness, 6POS, feedback, the sim and Flight status's options. **Play a show** plays a holiday on the rings and buttons until you leave TXled. Arm state is always on: PREARM breathes amber, arming flashes green for 2 seconds. Nothing flashes more than 3 times a second, except Police.

**Flight status**: the six buttons are the pack. Six green when full; they go out one by one as it drains, the top one dimming first, amber under 30 %, red under 15 %. Under load the voltage sags: the LEDs the pack loses blink, in the pack's colour, red when the sag takes it under 15 % (or always red, in Settings). The left ring shows the pack the same way, or Throttle heat in flight if you choose. The right ring is the link (the margin over the receiver's limit when the module reports it, else LQ), neutral when good, amber, then red. On the ground, a quad with GPS fills the right ring with satellites until it has 8. With no pack reading (no quad, or no voltage sensor) the six show the radio's own battery.

**A battery on the six, whatever the rings show** (Settings → **6POS buttons show**): the rings keep your choice (a look, Stick follow, Throttle heat, F1 RPM, Police, a show) and the six show a battery the same way. **Battery** is the quad's pack, or the radio's own battery when no quad is connected (in a sim, say); **Radio battery** is always the radio's. A button set as a switch keeps the radio's colours.

**Try a choice:** what you pick for On the ground shows at once. Throttle heat, F1 RPM and Flight status picked for In flight play on the ground for 8 s, so you can move the throttle and see them before you fly.

**When idle** (Settings → **On the ground, idle**): a minute with no stick or switch moving on the ground, the lights dim and breathe slowly, one breath in 6 s. Any stick, switch, PREARM or arming brings them back at once; it never happens while armed.

**Seasons** (off by default; Settings → Seasons: all three, or one of them): on Hanukkah (it moves each year; dates to 2035), 20–26 December and 25–31 October, the season's show plays on the ground instead of your ground choice. One bar above the tabs says so, with **Keep** or **Turn off** (off for the rest of that season). Switch looks stay above it, and it never plays in flight.

**Looks for one quad:** with a quad connected, the **Looks for** row under the title has two choices, **All quads** and ***name* only**; the one in use is yellow. Pick the quad's name and from then on the looks you set are this quad's only (the whoop green, the 5″ blue), and the radio's looks come back for every other quad. Pick All quads to go back to the radio's looks. On / Off is the same for all quads.

**The lights tell you what happens** (Settings → **Event flashes**, on by default, disarmed only). When the radio starts, both rings and the six fill once in yellow and fade. When a quad connects, one soft light runs once round both rings and the free buttons fade in and out: you see QuadDeck found it without looking at the screen. Changing tab sends a light across the radio in that direction – left ring, SW1 to SW6, right ring – and back the other way; a sub-page blinks the free buttons once. During a write the free buttons run, then flash green or red. When the PID or rate profile changes (a switch, Betaflight or TUNE), the same green flash shows once, within a second on FLY (up to 5 s on other tabs). It also shows when a sim session starts (with In a sim on). A new quad connecting gets the soft light round the rings. Feedback **Off** stops all of these; failsafe still shows.

**F1 RPM** works like the shift lights on an F1 steering wheel: in flight the throttle fills both rings from the bottom: green while you cruise (to 40 %), amber when you punch (to 75 %), red near the top, and the six buttons light one by one in the same colours. Over 95 % everything flashes red, the "shift now" light. With a **Stick** look one white LED on each ring shows where its stick points, on top of F1 RPM.

**Stick** look: each ring brightens where its stick points. Pick a **Background** colour too, and the ring glows in that colour with the look's colour where the stick points (red on blue, say).

**Throttle heat**: the left ring fills with the throttle, red at the bottom to white-hot at the top, dark above; the right ring keeps your Armed look.

**How the layers work** (top wins).  
**Rings:** failsafe (red double blink) › feedback (connect, page sweep) › Find › arm state › the look you are editing › a switch's look (the newest one on) › what the rings show on the ground or in flight.  
**6POS buttons used** setting: **Automatic** (default): a button set as a switch keeps EdgeTX's ON / OFF colours, always, even on failsafe – the switch state can matter for safety; the free ones show failsafe › feedback › what **6POS buttons show** picks: with **Follow the rings** (default) Police, a show, Flight status or F1 RPM, animated with the rings, and off with a plain look. **Radio's own**: QuadDeck never touches the buttons. **All six**: every button follows the look, the one that is on bright and the rest dim, over EdgeTX's colours. "On" counts only for a button the model uses as a switch. EdgeTX lets a script colour a switch button only as an override of the model's colours: QuadDeck sets it only in All six, and removes it when it lets go. EdgeTX shows that override only where the switch's *Lua override* is on (Model → Customizable switches). A button turned into a switch while QuadDeck runs is noticed within about 5 seconds. A radio-wide *Global Function* with RGB LED can't be paused from a script: turn it off yourself if it fights the lights.

<p><img src="sim/craft-lights.png" alt="TXled: what the rings show, Looks, Settings" width="380"> <img src="sim/lights-edit.png" alt="Picker: effect, colours, brightness" width="380"><br>
<em>TXled: what the rings show, Looks, Settings · Picker: effect, colours, brightness</em></p>

<p><img src="sim/switches-sim.png" alt="SWITCHES › Sim: channels and your quads' rates" width="380"><br>
<em>SWITCHES › Sim: channels and your quads&#x27; rates</em></p>

### Accent colour

Picked in setup: yellow, ice, pink, violet or silver. Setup writes it for the widget and gives the EdgeTX theme the same colour, so the radio's own menus match. Status colours never change: green, orange and red keep their meaning, so none of them is offered as an accent. Change it later on the settings page, which writes both again; the radio uses it the next time the widget starts.

### Nav: flight instruments for one quad

For the moments the goggles are off: the video dropped, or GPS rescue is flying the quad home. Turn it on per quad in CRAFT › Settings › Screen › **Nav screen for this quad** (off by default), or on the settings page. Then tap the first tab again to switch between the flight screen and Nav; it never opens by itself. You see: the heading tape on top with a home mark in the accent colour, speed on the left and altitude on the right with the climb bar, the horizon with a roll scale and a fixed aircraft, and below them **Home**: an arrow (up = the nose points home), the distance (m, then km), which side, the time away at this speed and the height above or below home, beside the pack. While GPS rescue flies (Betaflight reports RTH) the flag reads **RESCUE** and a banner says so, in orange; a failsafe reads **FAILSAFE**. With the link lost the top says **LOST** and the last values stay, in grey. Missing data shows as missing: no heading = an empty tape, no attitude = a level horizon with "No attitude from the quad", and Home says **No GPS**, **No GPS fix** or **Home not set** (the quad armed before it had a fix).

How: the horizon uses the attitude Betaflight sends over ELRS, so it needs no GPS; it moves as often as ELRS sends it (every few seconds on Std telemetry, 4 to 5 times a second at a 1:2 to 1:8 ratio). Home is where the quad armed with a GPS fix; distance and direction are worked out on the radio. Values update at most 5 times a second; with Nav off for a quad its file is never loaded.

## Simulator

**Wireless (WiFi or Bluetooth), no menus.** With no quad linked, open LINK → **Simulator** and tap **WiFi** or **Bluetooth**. The ELRS module becomes a joystick for the PC and keeps running while you use any page; there is no need to stay in the ELRS Lua. FLY shows the sim with a **Stop** button, which brings the quad link back (the module restarts in about a second); it stays there when the widget reloads (another model, a changed option) until the radio is turned off. Starting needs two deliberate taps and is refused while a quad is linked, so it can't happen by accident at the field.

<p><img src="sim/sim-start.png" alt="LINK: start a wireless sim" width="380"> <img src="sim/sim-running.png" alt="FLY: sim running, Stop and the switches" width="380"><br>
<em>LINK: start a wireless sim · FLY: sim running, Stop and the switches</em></p>

**WiFi made easy.** The module looks for the network saved as its "Home network" and, if that isn't there within about 30 s, opens its own network **ExpressLRS TX** (password **expresslrs**). Most connection trouble comes from that wait, a 5 GHz-only network (the module needs 2.4 GHz), or Windows treating the new network as Public and blocking the sim. Easiest setup: a Windows Mobile Hotspot on 2.4 GHz while the PC is on a cable, saved once as the module's Home network, and the sim allowed in the firewall.

**USB cable, no sim model needed.** LINK → **Simulator** → **USB cable** turns the internal RF module and the gimbal LEDs off (the LED special functions are paused), then plug in and pick **USB Joystick**. FLY shows **USB simulator**, the switches and **Stop**, which turns the module and LEDs back on exactly as they were. The old values are saved on the SD card first, so Stop works even after a power cycle. One note: turning the module off makes EdgeTX clear the module's own options (Lua can't read them to save them): *Arm using switch* and its switch, failsafe mode and antenna. If you set any of them in Model → Internal RF, check them after a USB session; the screen says so before you start. A model of your own with the module off works too: FLY then shows **USB simulator** without Stop.

**Your sim switches.** The sim never tells the radio it armed. The first time a sim starts, QuadDeck asks you to flip the switch you arm with in the sim, then the one you use to reset or respawn (Skip if you have none). TXled then shows armed when that switch is on, and a reset brings back the green "go" flash. Change or clear them in SWITCHES → Sim.

<p><img src="sim/switches-radio.png" alt="SWITCHES with no quad: each switch, its AUX channel and position" width="380"><br>
<em>SWITCHES with no quad: each switch, its AUX channel and position</em></p>

## Arming messages

Betaflight's own names, per Betaflight version (checked against 4.3 to 2026.12). The most common:

| Message | Meaning and fix |
|---|---|
| THROTTLE | Throttle not at zero. Lower it. |
| ANGLE | Quad tilted more than the arming angle (25° by default, small_angle in Betaflight). Set it level. |
| BOOTGRACE | Just powered on. Wait a moment. |
| NOT_DISARMED (BADRX before 4.5) | Link came back while ARM was on. Flip ARM off, then on. |
| RXLOSS | No receiver signal reaching the FC. |
| MSP | Betaflight Configurator is connected. Unplug USB. |
| REBOOT_REQD | A setting needs a reboot. Power-cycle the quad. |
| NO_ACC_CAL | Accelerometer not calibrated. Calibrate it in Configurator. |
| ARMSWITCH (ARM_SWITCH from 2025.12) | ARM is on while something else blocks arming. Flip ARM off, fix the other message, then arm. |
| RUNAWAY, CRASH | Runaway takeoff or crash detected. Check the props and motor order, flip ARM off, then arm. |
| FLIP_SWITCH (2025.12+) | Turtle mode was used. Flip ARM off, then arm. |
| ALT_HOLD_SW, POS_HOLD_SW, AUTOPILOT_SW, RESCUE_SW, BOXFAILSAFE | That mode's switch is on. Turn it off to arm. |
| CMS | The OSD menu is open (stick menu). Close it. |
| DSHOT_TELEM, RPMFILTER | No RPM data from the ESCs. Check bidirectional DShot and the ESC firmware. |

## Settings

Widget settings (tap the widget, hold, **Widget settings**). They are the first-run defaults: once a setting is changed on CRAFT › Settings (Screen or Alerts), that choice wins. Settings also shows what is connected now: the quad's name, its firmware, board, MSP API, ELRS and EdgeTX on one line each (a long one is cut; **About** shows it whole), and whether each version is tested.

**On a computer:** the settings page (settings.html on the QuadDeck site) opens the radio's card and changes what is slow on the small screen, with a drawn radio showing each value. Its sections are in a side list (a row of links on a phone): **QuadDeck** (the accent; the Screen and Alerts switches under **Advanced**), **Nav per quad** and **TXled**. It lists every change old → new, has Undo, and writes only on Save: each file's old copy is kept as .bak and the new one is read back.

| Option | Default | What it does |
|---|---|---|
| Demo | off | Sample data so you can try every screen without a quad. Sends nothing. |
| Summary | on | Open the pack summary 30 s after landing. |
| TimerTip | off | Suggest a timer from your usual air time. |
| SagComp | off | Show the estimated voltage at rest while armed. |
| ArmedPic | off | Your own picture while armed. |
| DemoCraft | 1 | Which sample quad Demo shows: 1 a 1S LiHV whoop, 2 a 6S 5" freestyle (analog video, current sensor), 3 a 6S LiHV 7" long range with GPS. |

**Armed picture:** put your own PNG or JPG in `/WIDGETS/QuadDeck/img/armed/`, named after the quad (`AIR75.png`) or `all.png`. When you arm, it shows with a bar keeping ARMED, timer, battery and LQ. Tap to return to FLY. Below Betaflight's minimum cell voltage or when the link drops it returns to FLY by itself.

## Radios

The layout follows the screen height (480 × 320 and 480 × 272 checked). Touch is optional: PAGE moves between tabs and the wheel moves between buttons. Switch names come from your radio's mixer. Portrait screens (NV14, EL18) and black-and-white radios are not supported.

## How it works

Three pictures cover most of what goes on underneath. The code-level version is in [ARCHITECTURE.md](ARCHITECTURE.md).

### Plugging in a pack

Nothing is written to the quad here. Recognising it only reads.

```mermaid
flowchart LR
  A[Pack in] --> B[ELRS link up]
  B --> C[Read the flight controller<br>version, unique ID, name,<br>VTX, battery, switches, rates]
  C --> D{Unique ID<br>known?}
  D -- yes --> E[Its name, packs and history.<br>Anything changed in<br>Betaflight is listed]
  D -- no --> F[New craft: set it up,<br>or just fly]
  E --> G[FLY: why it won't arm,<br>or ready]
  F --> G
```

### A change sent to the quad

TUNE, the VTX tile and PIT Mode all go through the same steps. "Safe" means: link up, quad disarmed, no failsafe, your ARM switch off, and still the same quad. It is checked again before every frame of the write, so arming halfway stops it.

```mermaid
flowchart TD
  A[You tap Save] --> B{Safe?}
  B -- no --> X[Nothing sent.<br>The reason is shown]
  B -- yes --> C[Read the current values,<br>check the layout]
  C --> D[Show old and new.<br>You confirm]
  D --> E[Back up the old values<br>on the SD card]
  E --> F[Write, save to EEPROM]
  F --> G[Read back and compare]
  G --> H[Done, or<br>what went wrong]
```

### The radio comes first

EdgeTX runs the sticks-to-ELRS work at a higher priority than any Lua script, so the widget can never delay your sticks. If the widget ever used too much CPU, EdgeTX would stop the widget, not the link. The tests hold every screen well under that limit, with a season of logs and 20 quads on the card.

```mermaid
flowchart LR
  subgraph Radio
    M[Mixer: sticks to channels<br>highest priority] --> R[ELRS module] --> Q[Quad]
    U[Screen and widget<br>lowest priority]
  end
  Q -. telemetry .-> U
```

## Safety rules

- Nothing is ever written to the flight controller while it reports armed, during a failsafe, or with your ARM switch on; this is checked before every frame of every write.
- A change made for one quad is never sent to another, and nothing waits in a queue for the next link.
- With no flight-mode telemetry (Telem Ratio Race or Off, no FM sensor), the ARM switch counts as armed; with Off, switching it off counts as disarmed.
- Every write is confirmed, backed up, saved, read back and verified. Rates and PIDs can be restored (TUNE › History), a PIT Mode setup undone.
- An unknown Betaflight version is shown read-only.
- Recognising a quad never writes anything to it.
- In flight the screen stays as it is; voice alarms are EdgeTX's own, QuadDeck adds only a battery buzz.
- A link drop while armed is treated as a failsafe, never as a landing.
- QuadDeck writes files only inside its own folder.

Before the first change on a quad, save a `diff all` from Betaflight Configurator.

QuadDeck is free software, provided as is, without warranty of any kind. You use it at your own risk: the author is not responsible for any damage or loss, to your radio, your quad, other property or anyone, that comes from using it. Check your radio and your quad before every flight, and fly by your local rules.

## Questions

### The tabs don't react

Open the widget full screen (touch and hold). The small view always shows FLY.

**Pre-flight.** Before the first arm of each pack, the stick area shows a short check: pack full or not, pack number today and time flown, frame and prop direction (read from Betaflight), rate and PID profile, a warning if no switch drives the beeper or the blackbox is nearly full. The sticks come back on arm or as soon as the throttle moves; **x** hides the card until the next pack. When every line is green it steps aside by itself after 10 s; any warning keeps it up.

### A switch shows AUX instead of SA, SB…

QuadDeck reads the first switch in the channel's mixer line. If your mixer uses logical switches or other sources, it shows the channel instead; arming still works the same.

### Does it slow the radio or the quad?

No. While armed it only listens to the telemetry the receiver already sends. While disarmed it asks the FC one question at a time.

### My quad has no current sensor

Then mAh features hide themselves; everything based on voltage still works.
