-- Desktop stand-in for the EdgeTX + LVGL API, enough to load main.lua and build every page.
-- Used by test_budget.lua (instruction counts, rebuilds). Files live in memory (H.files).
local H = { files = {}, now = 0, objs = 0, events = {} }
local SRC = "src/WIDGETS/QuadDeck/"

-- one shared object: on the radio these calls are C (nearly free), so the stand-in must cost ~nothing
local NOP = function() end
local O = setmetatable({}, { __index = function() return NOP end })
-- H.track: each object its own, hide / show kept in its args (a.hidden) -- for tests of what shows when
local TRACK = { hide = function(o) o.a.hidden = true end, show = function(o) o.a.hidden = nil end }
local TMT = { __index = function(_, n) return TRACK[n] or NOP end }
local function obj(a)
  H.objs = H.objs + 1; if H.made then H.made[#H.made + 1] = a end   -- H.made = {}: keep the args
  if H.track then return setmetatable({ a = a }, TMT) end
  return O
end
local LV = { isFullScreen = function() return true end, clear = function() H.objs = 0 end }
for _, n in ipairs({ "rectangle", "label", "circle", "image", "line", "arc", "box", "button", "triangle" }) do LV[n] = obj end
lvgl = LV
lcd = { RGB = function(r, g, b) return (r or 0) * 65536 + (g or 0) * 256 + (b or 0) end, drawText = function() end,
  sizeText = function(s) return #tostring(s) * 9, 20 end, exitFullScreen = function() end }
SMLSIZE, MIDSIZE, DBLSIZE, XXLSIZE, BOLD, CENTER, RIGHT, LEFT, BOOL, PLAY_NOW = 1, 2, 4, 8, 16, 32, 64, 0, 1, 1
for i, n in ipairs({ "EVT_MODEL_BREAK", "EVT_MODEL_LONG", "EVT_ROT_LEFT", "EVT_ROT_RIGHT", "EVT_SYS_BREAK", "EVT_SYS_LONG",
  "EVT_TELEM_BREAK", "EVT_TELEM_LONG", "EVT_TOUCH_BREAK", "EVT_TOUCH_FIRST", "EVT_TOUCH_SLIDE", "EVT_TOUCH_TAP", "EVT_VIRTUAL_DEC",
  "EVT_VIRTUAL_ENTER", "EVT_VIRTUAL_EXIT", "EVT_VIRTUAL_INC", "EVT_VIRTUAL_NEXT", "EVT_VIRTUAL_NEXT_PAGE",
  "EVT_VIRTUAL_PREV", "EVT_VIRTUAL_PREV_PAGE" }) do _G[n] = 100 + i end
LCD_W, LCD_H = 480, 320
function getTime() return H.now end
function getVersion() return "2.12.6", "tx15", 2, 12, 6, "EdgeTX" end
function getValue() return 0 end
function getSourceValue() return 0, true end
function getFieldInfo(n) return { id = #n, name = n } end
function getSourceName() return "SA" end
function getOutputValue() return 0 end
function getGeneralSettings() return { battWarn = 6.6, battMin = 6.0, battMax = 8.4 } end
function getDateTime() return { year = 2026, mon = 12, day = 12, hour = 12, min = 0, sec = 0 } end
function playTone() end; function playHaptic() end; function playFile() end
function setRGBLedColor() end; function applyRGBLedColors() end
function crossfireTelemetryPush() return true end; function crossfireTelemetryPop() return nil end
model = setmetatable({ getModule = function() return { Type = 5 } end, getMixesCount = function() return 0 end,
  getTimer = function() return { value = 0 } end, getInfo = function() return { name = "Quad" } end,
  getCustomFunction = function() return nil end },
  { __index = function() return function() end end })
-- files
function fstat(p) local f = H.files[p]; return f and { size = #f } or nil end
function mkdir() return 0 end
function dir(d) local t = {}; if string.sub(d, -1) ~= "/" then d = d .. "/" end   -- EdgeTX takes the folder with or without "/"
  for k in pairs(H.files) do local n = string.match(k, "^" .. d:gsub("%p", "%%%0") .. "([^/]+)$"); if n then t[#t + 1] = n end end
  local i = 0; return function() i = i + 1; return t[i] end end
function del(p) H.files[p] = nil; return 0 end
function rename(a, b) if not H.files[a] then return 4 end; H.files[b] = H.files[a]; H.files[a] = nil; return 0 end
io = { open = function(p, m)
    if m == "r" and not H.files[p] then return nil end
    if m == "w" then H.files[p] = "" end
    if m == "a" then H.files[p] = H.files[p] or "" end
    return { p = p, pos = 1 }
  end,
  read = function(h, n) local s = H.files[h.p] or ""; local r = string.sub(s, h.pos, h.pos + n - 1); h.pos = h.pos + n; return r end,
  write = function(h, ...) for _, v in ipairs({ ... }) do H.files[h.p] = H.files[h.p] .. tostring(v) end end,
  close = function() end }
function loadScript(p) return loadfile(SRC .. string.match(p, "([^/]+)$")) end

function H.load(opts)
  local W = loadfile(SRC .. "main.lua")()
  local o = {}; for _, d in ipairs(W.options) do o[d[1]] = d[3] end
  for k, v in pairs(opts or {}) do o[k] = v end
  local wgt
  H.createCost = H.count(function() wgt = W.create({ x = 0, y = 0, w = 480, h = 320 }, o) end)
  return W, wgt
end
-- instructions used by fn, exact (Lua 5.4 counts small hook steps twice: a step of 10 read 1.7x high)
function H.count(fn, ...)
  local n = 0
  debug.sethook(function() n = n + 1 end, "", 1)
  local ok, err = pcall(fn, ...)
  debug.sethook()
  if not ok then error(err, 0) end
  return n
end
return H
