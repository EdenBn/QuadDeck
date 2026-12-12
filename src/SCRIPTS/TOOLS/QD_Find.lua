-- QuadDeck · Find my quad, from the radio's Tools menu (same logic as LINK > Find in the widget).
-- Needs find.lua + elrs.lua in /WIDGETS/QuadDeck/ (colour radios) or /SCRIPTS/QD/ (mono radios). ELRS power / Dynamic are backed up before the first change
-- and put back when you leave (RTN). © 2026 Eden Banim
local toolName = "TNS|QD Find my quad|TNE"
local DIR = (fstat and fstat("/WIDGETS/QuadDeck/find.lua")) and "/WIDGETS/QuadDeck/" or "/SCRIPTS/QD/"
local FINDF = DIR .. "find_state.txt"
local Fd, E, P, map, cur, s, toneAt, leaving, armed
local floor = math.floor

local function tlm(n) local f = getFieldInfo(n); if not f then return nil end; local v = getValue(f.id); return type(v) == "number" and v or nil end
local function modelName() local i = model.getInfo and model.getInfo(); return i and i.name or "" end
-- ELRS keeps settings per Receiver number, not model name (old backups hold a name)
local function rxKey() local m = model.getModule and model.getModule(0); return "rx" .. tostring(m and m.modelId or 0) end
local function dbm(n) local v = tlm(n); return v and v < 0 and v or nil end   -- 0 dBm = no such antenna (single-antenna receiver)
local function now() return getTime() * 10 end

local function write(p, body)
  local f = io.open(p, "w")
  if f then io.write(f, body); io.close(f) end
end

local function powers()
  local f = E.f.power
  P, map, cur = nil, nil, nil
  if not (f and f.options) then return end
  P, map = {}, {}
  for k, o in ipairs(f.options) do
    -- EU LR1121 "25/250": sub-GHz (capped at 25) / 2.4 GHz; the 2.4 GHz figure is used (on 868 MHz Find's learning absorbs it)
    local mw = tonumber(o) or tonumber(string.match(o, "/(%d+)"))
    if mw then P[#P + 1] = mw; map[#P] = k - 1; if k - 1 == f.value then cur = #P end end
  end
end

local function init()
  Fd = loadScript(DIR .. "find.lua")()()
  E = loadScript(DIR .. "elrs.lua")()(function(c, b) if crossfireTelemetryPush then crossfireTelemetryPush(c, b) end end)
  local f = io.open(FINDF, "r")                   -- left inside Find last time: put that back first
  if f then Fd.parse(io.read(f, 1024)); io.close(f) end
end

local function pump()
  while crossfireTelemetryPop do
    local c, d = crossfireTelemetryPop()
    if not c then return end
    if c == 0x29 or c == 0x2B then E.handle(c, d) end
  end
end

local tries = 0
local function restoreStep(t)
  local r = Fd.restore()
  if not r or (r.model and r.model ~= rxKey() and r.model ~= modelName()) then return true end   -- another model's backup: kept for it
  if E.state ~= "done" then return E.state == "failed" end
  local q = { { "power", r.power }, { "dyn", r.dyn } }
  for _, x in ipairs(q) do
    local f = E.f[x[1]]
    if x[2] and f and f.value ~= x[2] then
      tries = tries + 1                             -- give up after a few: RTN must always leave
      if tries > 6 or not E.set(x[1], x[2], t) then return true end
      return false
    end
  end
  Fd.forget()
  if del then del(FINDF) end
  return true
end

local function run(event)
  local t = now()
  pump()
  E.tick(t)
  if event and event ~= 0 and (event == EVT_VIRTUAL_EXIT or event == EVT_EXIT_BREAK) then leaving = true end
  if leaving then
    lcd.clear()
    lcd.drawText(10, 10, E.state == "failed" and "Module did not answer: check ELRS power in the ELRS Lua" or "Putting ELRS back...", 0)
    return restoreStep(t) and 1 or 0
  end
  powers()
  local link = (tlm("RQly") or 0) > 0
  local fm = getValue("FM")                      -- Betaflight ends the flight mode with "*" while disarmed
  if link and type(fm) == "string" and fm ~= "" and fm ~= "!FS!" then armed = not string.find(fm, "[%*!%?]$") end   -- disarmed: * (2025+ also ! and ?)
  s = Fd.step(t, { link = link, armed = armed,
    rss1 = dbm("1RSS"), rss2 = dbm("2RSS"), ant = tlm("ANT"), lq = tlm("RQly"), snr = tlm("RSNR"), tpwr = tlm("TPWR"),
    powers = P, powerIdx = cur })
  if s.want and P and map[s.want] and s.want ~= cur and E.state == "done" then
    if Fd.backup({ power = E.f.power.value, dyn = E.f.dyn and E.f.dyn.value, model = rxKey() }) then write(FINDF, Fd.serialize()) end
    if E.f.dyn and E.f.dyn.value ~= 0 then E.set("dyn", 0, t) else E.set("power", map[s.want], t) end
    if playHaptic then playHaptic(10, 0) end
  end
  if s.tone and t >= (toneAt or 0) then playTone(s.tone.freq, s.tone.len, 0, PLAY_NOW or 0); toneAt = t + s.tone.len + s.tone.pause end
  if event and event ~= 0 and (event == EVT_VIRTUAL_ENTER or event == EVT_ENTER_BREAK) then Fd.setMode(Fd.mode == "max" and "auto" or "max") end

  lcd.clear()
  local W = LCD_W
  local pw = tlm("TPWR")
  if W < 300 then                                  -- small mono screen (128x64)
    lcd.drawText(0, 0, "Find", BOLD)
    lcd.drawText(W, 0, s.stage == "finding" and "finding" or s.stage == "closing" and "closing in" or "pinpointing", RIGHT + SMLSIZE)
    lcd.drawText(0, 12, s.pathLoss and (floor(s.pathLoss + 0.5) .. "dB") or "-", DBLSIZE)
    lcd.drawText(W, 14, s.trend or "", RIGHT + BOLD)
    lcd.drawText(W, 24, s.best and ("best " .. floor(s.best + 0.5)) or "", RIGHT + SMLSIZE)
    lcd.drawText(0, 34, (pw and (floor(pw) .. "mW") or "-") .. (Fd.mode == "max" and " max" or " auto"), SMLSIZE)
    lcd.drawText(0, 44, s.hint or s.why or "", SMLSIZE)
    lcd.drawText(0, LCD_H - 8, "ENT max/auto  RTN back", SMLSIZE)
    return 0
  end
  lcd.drawText(8, 6, "Find my quad", BOLD)
  lcd.drawText(W - 8, 6, s.stage == "finding" and "Finding link" or s.stage == "closing" and "Closing in" or "Pinpointing", RIGHT)
  lcd.drawText(8, 34, "Path loss (lower = closer)", SMLSIZE)
  lcd.drawText(8, 50, s.pathLoss and (floor(s.pathLoss + 0.5) .. " dB") or "-", DBLSIZE)
  lcd.drawText(W / 2, 56, s.trend or "", BOLD)
  lcd.drawText(8, 100, s.best and ("best " .. floor(s.best + 0.5) .. " dB") or "", SMLSIZE)
  lcd.drawText(8, 124, "TX power " .. (pw and (floor(pw) .. " mW") or "-") .. (Fd.mode == "max" and " (max)" or " (auto)"), 0)
  lcd.drawText(8, 148, s.why or "Power follows the signal by itself.", SMLSIZE)
  lcd.drawText(8, 168, s.hint or s.diversity or "", SMLSIZE)
  lcd.drawText(8, LCD_H - 22, "ENTER: auto / always max    RTN: leave (ELRS put back)", SMLSIZE)
  return 0
end

return { init = init, run = run }
