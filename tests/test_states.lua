-- The states a real radio is in that the demo never shows: no sensors, some sensors missing, link lost,
-- armed then failsafe, the ELRS module reading / failed, a quad that answers nothing. In each: every tab and
-- sub-page opens, and every button on it can be pressed, without an error.
local KEYF = {}                                  -- read before the harness swaps io for its in-memory card
for w in io.lines("tests/keys.txt") do KEYF[#KEYF + 1] = w end
local H = dofile("tests/harness.lua")
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end

-- sensors by name: nil = the sensor does not exist on this radio / model
local S = {}
function getFieldInfo(n) if S[n] ~= nil then return { id = n, name = n } end end
function getValue(id) if type(id) == "string" then return S[id] end return 0 end
function getSourceValue(id) if type(id) == "string" then if S[id] == nil then return nil end return S[id], true end return 0, true end

-- a fake flight controller over CRSF MSP: answers the commands in FC (nil = a silent quad)
if not bit32 then bit32 = { band = function(x, y) return x & y end, bxor = function(x, y) return x ~ y end } end
local FC, toRadio, reqBuf, fcSeq = nil, {}, {}, 0
local REPLIES = {
  [1] = { 0, 1, 46 }, [2] = { 66, 84, 70, 76 }, [3] = { 4, 5, 2 },
  [4] = { 83, 52, 48, 53, 0, 0, 2, 0, 9, 83, 84, 77, 51, 50, 70, 52, 48, 53, 15, 83, 80, 69, 69, 68, 89, 66, 69, 69, 70, 52, 48, 53, 86, 52, 4, 83, 80, 66, 69 },
  [160] = { 0x3A, 1, 2, 3, 4, 5, 6, 7, 8, 9, 0xC9, 0x02 }, [130] = { 4, 0x14, 0x05, 160, 0, 0, 0, 0, 0 },
  [10] = { 65, 73, 82, 55, 53 }, [88] = { 3, 5, 4, 2, 0, 0x89, 0x16, 1, 0, 0, 0, 1, 5, 8, 4 },
  [34] = { 0, 0, 32, 48, 1, 1, 16, 32 }, [238] = { 2, 0, 0, 0, 1, 0, 0 }, [119] = { 0, 1, 2, 35 },
  [150] = { 125, 0, 0, 0, 0x23, 0, 0, 0, 0, 0, 0, 20, 0, 4, 0, 0, 26, 128, 0, 0, 0, 0 },
  [111] = { 7, 54, 67, 67, 67, 0, 50, 0, 0x6C, 0x07, 54, 7, 7, 54, 0, 100, 0xE8, 0x03, 0xE8, 0x03, 0xE8, 0x03, 3 },
  [32] = { 33, 43, 35, 0xC2, 0x01, 1, 1, 0x4A, 0x01, 0xAE, 0x01, 0x5E, 0x01 },
  [70] = { 3, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0x9F, 0 }, [42] = { 3, 1 },
}
REPLIES[140] = { 1, 100, 100, 100, 100, 100, 100, 100, 100 }
for i = 10, 53 do REPLIES[140][i] = 0 end
local function fcAnswer(cmd)
  local body = FC and FC[cmd]
  if not body then return end
  local all = { #body, cmd }
  for _, x in ipairs(body) do all[#all + 1] = x end
  local i, first = 1, true
  repeat
    local f = { 0xEA, 0xC8, fcSeq + 0x20 + (first and 0x10 or 0) }
    fcSeq = (fcSeq + 1) % 16
    while i <= #all and #f - 3 < 57 do f[#f + 1] = all[i]; i = i + 1 end
    toRadio[#toRadio + 1] = { 0x7B, f }
    first = false
  until i > #all
end
function crossfireTelemetryPush(t, f)
  if not t then return true end
  if t ~= 0x7A and t ~= 0x7C then return true end
  if bit32.band(f[3], 0x10) ~= 0 then reqBuf = {} end
  for i = 4, #f do reqBuf[#reqBuf + 1] = f[i] end
  if reqBuf[1] and #reqBuf >= reqBuf[1] + 3 then
    local cmd = reqBuf[2]
    if t == 0x7C then FC[cmd] = FC[cmd] or {} ; toRadio[#toRadio + 1] = { 0x7B, { 0xEA, 0xC8, 0x30, 0, cmd } } else fcAnswer(cmd) end
    reqBuf = {}
  end
  return true
end
function crossfireTelemetryPop() local x = table.remove(toRadio, 1); if x then return x[1], x[2] end end
local FCS = {
  { "quad silent", nil },
  { "quad answers only who it is", { [1] = REPLIES[1], [2] = REPLIES[2], [3] = REPLIES[3], [160] = REPLIES[160], [150] = REPLIES[150] } },
  { "quad answers everything", REPLIES },
}

local FULL = { RQly = 100, ["1RSS"] = -60, ["2RSS"] = -64, RSNR = 9, TPWR = 100, RxBt = 16.2, Curr = 0.4, Capa = 12,
  FM = "ACRO*", RFMD = 7, Sats = 0, ant = 0 }
local STATES = {
  { "no sensors at all", {} },
  { "link up, only LQ", { RQly = 100 } },
  { "link up, no battery or FM", { RQly = 100, ["1RSS"] = -60, RSNR = 9, TPWR = 25, RFMD = 7 } },
  { "link up, all sensors, disarmed", FULL },
  { "link up, armed", setmetatable({ FM = "ACRO" }, { __index = FULL }) },
  { "link lost after armed (failsafe)", setmetatable({ RQly = 0, FM = "ACRO" }, { __index = FULL }) },
  { "link lost, disarmed", setmetatable({ RQly = 0 }, { __index = FULL }) },
  { "flight mode !FS!", setmetatable({ FM = "!FS!" }, { __index = FULL }) },
}
local MODULES = {
  { "module not read", function() return nil end },
  { "module reading", function() return { state = "reading", tick = function() end, f = {} } end },
  { "module failed", function() return { state = "failed", tick = function() end, f = {} } end },
  { "module done, rate only", function() return { state = "done", tick = function() end, set = function() return true end,
    f = { rate = { options = { "500Hz(-105dBm)", "250Hz(-108dBm)" }, value = 0 } } } end },
}
local PAGES = { "FLY", "TUNE", "TUNE/RATES", "TUNE/PIDS", "TUNE/FILTERS", "TUNE/PROFILES", "TUNE/HISTORY", "LINK", "LINK/FIND",
  "SWITCHES", "SWITCHES/CHANNELS", "SWITCHES/SIM", "CRAFT", "CRAFT/PIT", "CRAFT/LIGHTS", "CRAFT/QUAD", "CRAFT/PACKS",
  "CRAFT/LOGS", "CRAFT/SETTINGS" }

local seen = {}
local function check(wgt, where)
  if wgt.failed then
    local k = tostring(wgt.failed)
    if not seen[k] then seen[k] = true; ok(false, where .. ": " .. k) end
    wgt.failed = nil
  end
end

local RUNS = {}
for _, st in ipairs(STATES) do for _, md in ipairs(MODULES) do RUNS[#RUNS + 1] = { st, md, FCS[1] } end end
for _, f in ipairs({ FCS[2], FCS[3] }) do
  for _, si in ipairs({ 2, 3, 4, 5, 7 }) do for _, mi in ipairs({ 1, 4 }) do RUNS[#RUNS + 1] = { STATES[si], MODULES[mi], f } end end
end
-- files an older version left on the card: few fields, no version line, capacity 0, one history value,
-- a worst link without its pack number. Loaded for the same quad the fake FC is.
local OLD = "hTime=7\ndayD=810796\nuid=3A010203040506070809C902\ndayN=1\nname=OLD QUAD\nlastSeen=384220\nlastMah=1\ncapacity=0\ndayLq=55\n"
for _, si in ipairs({ 4, 5, 7 }) do RUNS[#RUNS + 1] = { STATES[si], MODULES[4], FCS[3], old = true } end
-- damaged by a power-off mid-save: every field the screens read holds garbage, or nothing
local KEYS = { "cells", "chg", "dayD", "dayLq", "dayLqN", "dayN", "dayT", "frame", "hTime", "hv", "hvSeen", "lastMah", "lr",
  "propsOut", "video", "hCap", "hHover", "capacity", "fA", "lastSeen", "fM", "fB", "fV", "fX", "fR1", "fP1", "pitOk", "vtxP" }
local function damaged(v)
  local t = { "uid=3A010203040506070809C902", "name=" .. (v == "" and "" or "X") }
  for _, k in ipairs(KEYS) do t[#t + 1] = k .. "=" .. v end
  return table.concat(t, string.char(10)) .. string.char(10)
end
-- every other file the widget keeps, damaged the same way: every word of the source as a key
local ALL = KEYF
local function junk(v)
  local t = { "v=1" }
  for _, k in ipairs(ALL) do t[#t + 1] = k .. "=" .. v end
  return table.concat(t, string.char(10)) .. string.char(10)
end
local OTHER = { "crafts/settings.txt", "crafts/module.txt", "crafts/elrsfav.txt", "crafts/3A010203040506070809C902-elrs.txt",
  "crafts/3A010203040506070809C902-vtx.txt", "crafts/3A010203040506070809C902-trial.txt",
  "crafts/3A010203040506070809C902-bak-111.txt", "crafts/3A010203040506070809C902-bak-140.txt",
  "crafts/3A010203040506070809C902-bak-34.txt", "find_state.txt", "lights.txt", "lightsf.txt",
  "logs/3A010203040506070809C902.idx" }
for _, v in ipairs({ "x", "", "-1", "1,x,,3", "999999999" }) do
  for _, si in ipairs({ 4, 7 }) do RUNS[#RUNS + 1] = { STATES[si], MODULES[4], FCS[3], old = damaged(v), what = "fields = '" .. v .. "'" } end
  RUNS[#RUNS + 1] = { STATES[4], MODULES[4], FCS[3], old = damaged(v), others = junk(v), what = "all files = '" .. v .. "'" }
end
for _, R in ipairs(RUNS) do
  local st, md = R[1], R[2]
  FC = R[3][2] and setmetatable({}, { __index = R[3][2] }) or nil
  toRadio, reqBuf = {}, {}
  do
    for k in pairs(S) do S[k] = nil end
    for k, v in pairs(st[2]) do S[k] = v end
    if getmetatable(st[2]) then for k, v in pairs(FULL) do if S[k] == nil and st[2][k] ~= nil then S[k] = st[2][k] end end end
    H.files = {}
    if R.old then
      local f = type(R.old) == "string" and R.old or OLD
      H.files["/WIDGETS/QuadDeck/crafts/3A010203040506070809C902.txt"] = f
      H.files["/WIDGETS/QuadDeck/crafts/last.txt"] = f
      for _, f2 in ipairs(R.others and OTHER or {}) do H.files["/WIDGETS/QuadDeck/" .. f2] = R.others end
      if not R.others then H.files["/WIDGETS/QuadDeck/crafts/settings.txt"] = "v=1\nsimUsed=1\n" end
    end
    local W, wgt = H.load({ Demo = 0 })
    local tag = st[1] .. " / " .. md[1] .. " / " .. R[3][1] .. (R.old and (" / " .. (R.what or "old files")) or "")
    local function run(n) for _ = 1, n do H.now = H.now + 10; W.refresh(wgt, 0); check(wgt, tag) end end
    run(FC and 120 or 4)                         -- a quad: let the connect reads finish (or time out)
    if R[3] == FCS[3] and st[2].RQly == 100 and st[2].FM ~= "ACRO" then
      ok(wgt.st.fc.uid and wgt.st.craft and wgt.st.fc.status and not wgt.st.reading, tag .. ": the quad is read and known (" ..
        tostring(wgt.st.reading) .. ", " .. tostring(wgt.st.link) .. ")")
    end
    local function goTo(page)
      local tab, sub = string.match(page, "^(%w+)/?(%w*)$")
      wgt.pick = nil
      if wgt.page ~= tab then wgt.goPage(tab) end
      if wgt.page ~= tab then return false end
      wgt.goSub(tab, sub ~= "" and sub or nil)
      return true
    end
    for _, page in ipairs(PAGES) do
      wgt.elrs = md[2]()
      local where = tag .. " / " .. page
      if goTo(page) then
        run(4); check(wgt, where)
        -- every button on the page, one at a time, the page rebuilt fresh before each
        local n = #wgt.hitsForTest()
        for b = 1, n do
          if not goTo(page) then break end
          run(2)
          local hs = wgt.hitsForTest()
          local h = hs[b]
          if h and h[5] then
            local okc, err = pcall(h[5])
            if not okc then
              local key = tostring(err)
              if not seen[key] then seen[key] = true; ok(false, where .. " pressing " .. tostring(h[7]) .. ": " .. key) end
            end
            run(3)
            check(wgt, where .. " after " .. tostring(h[7]))
            -- an overlay that opened: press its buttons too (one level)
            local hs2 = wgt.hitsForTest()
            for c = 1, #hs2 do
              local h2 = wgt.hitsForTest()[c]
              if h2 and h2[5] and h2[7] ~= h[7] then
                local ok2, e2 = pcall(h2[5])
                if not ok2 and not seen[tostring(e2)] then seen[tostring(e2)] = true; ok(false, where .. " > " .. tostring(h[7]) .. " > " .. tostring(h2[7]) .. ": " .. tostring(e2)) end
                run(2)
                check(wgt, where .. " > " .. tostring(h[7]) .. " > " .. tostring(h2[7]))
              end
              if wgt.page ~= string.match(page, "^%w+") then break end
            end
          end
        end
      end
    end
  end
end
print(fails == 0 and "all state tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
