-- The model's RGB LED special functions with two owners (TXled and the USB sim), kept per model file:
-- lua tests/test_regress_leds.lua
local H = dofile("tests/harness.lua")
FUNC_SET_SCREEN = FUNC_SET_SCREEN or 40
local RGB = FUNC_SET_SCREEN + 2
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end
local SF = "/WIDGETS/QuadDeck/lightsf.txt"
local sf
local info = { name = "Quad", filename = "model01.yml" }
model.getCustomFunction = function(i) local c = sf[i]; return c and { func = c.func, active = c.active } end
model.setCustomFunction = function(i, c) sf[i] = { func = c.func, active = c.active } end
model.getInfo = function() return { name = info.name, filename = info.filename } end
local W, wgt = H.load({})
-- the widget's own functions, found by name among the upvalues
local function up(fn, name, seen)
  seen = seen or {}
  if seen[fn] then return end
  seen[fn] = true
  for i = 1, 300 do
    local n, v = debug.getupvalue(fn, i)
    if not n then break end
    if n == name then return v end
    if type(v) == "function" then local r = up(v, name, seen); if r then return r end end
  end
end
local lightsOwn, usbStart = up(W.create, "lightsOwn"), up(W.create, "usbStart")
local usbStop = up(W.refresh, "usbStop") or up(W.create, "usbStop")
ok(lightsOwn and usbStart and usbStop, "found lightsOwn, usbStart, usbStop")
local function fresh() sf = { [0] = { func = 0, active = 1 }, { func = RGB, active = 1 }, { func = RGB, active = 1 } }; H.files[SF] = nil end

-- renamed model: its paused LED line still comes back (kept by model file, not name)
fresh()
lightsOwn(wgt, true)
ok(sf[1].active == 0 and sf[2].active == 0, "TXled on: both LED lines paused")
info.name = "Quad renamed"
lightsOwn(wgt, false)
ok(sf[1].active == 1 and sf[2].active == 1, "after a rename: put back")
info.name = "Quad"

-- two models with the same name: each keeps its own record
fresh()
lightsOwn(wgt, true)
local a = sf
sf = { [0] = { func = RGB, active = 0 } }; info.filename = "model02.yml"
lightsOwn(wgt, false)
ok(string.find(H.files[SF] or "", "model01.yml|1,2", 1, true) and sf[0].active == 0, "the twin leaves model01's record alone")
sf, info.filename = a, "model01.yml"

-- TXled on with a record already there: an LED line added since is paused too, and kept
fresh()
H.files[SF] = "model01.yml|1\n"; sf[1].active = 0
lightsOwn(wgt, true)
ok(sf[2].active == 0 and string.find(H.files[SF], "model01.yml|1,2", 1, true), "new LED line paused and added: " .. H.files[SF])
lightsOwn(wgt, false)

-- TXled turned on during a USB sim: Stop leaves the LED lines with TXled (no fight over the LEDs)
fresh()
wgt.ltCfg = { on = false }
ok(usbStart(), "USB sim started")
ok(sf[1].active == 0 and sf[2].active == 0, "USB sim: LED lines paused")
lightsOwn(wgt, true); wgt.ltCfg.on = true
usbStop(wgt)
ok(sf[1].active == 0 and sf[2].active == 0, "Stop with TXled on: LED lines stay paused")
ok(string.find(H.files[SF] or "", "model01.yml|1,2", 1, true), "kept in TXled's record: " .. tostring(H.files[SF]))
wgt.ltCfg.on = false; lightsOwn(wgt, false)
ok(sf[1].active == 1 and sf[2].active == 1, "TXled off later: put back")

-- TXled turned off during a USB sim: the LEDs stay off until Stop, which puts every line back
fresh()
wgt.ltCfg = { on = true }
lightsOwn(wgt, true)
ok(usbStart(), "USB sim started with TXled on")
wgt.ltCfg.on = false; lightsOwn(wgt, false)
ok(sf[1].active == 0 and sf[2].active == 0, "TXled off during the sim: LED lines stay paused")
usbStop(wgt)
ok(sf[1].active == 1 and sf[2].active == 1 and (H.files[SF] or "") == "", "Stop: LED lines back, record emptied")

print(fails == 0 and "all LED owner tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
