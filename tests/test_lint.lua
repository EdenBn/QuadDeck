-- EdgeTX's Lua has no string metatable: s:find() fails on the radio. Use string.find(s, ...).
local fails = 0
for _, f in ipairs({ "main", "msp", "parse", "state", "flight", "alerts", "elrs", "tune", "demo", "find", "lights", "logs", "heat", "pit", "tab_tune", "tab_link", "tab_craft", "tab_switches", "../../SCRIPTS/TOOLS/QD_Find", "../../SCRIPTS/TELEMETRY/qd" }) do
  local n = 0
  for line in io.lines("src/WIDGETS/QuadDeck/" .. f .. ".lua") do
    n = n + 1
    local code = line:gsub("%-%-.*$", "")
    -- a table field swallowed by a comment typed before it ("-- note rssi = x,") silently drops the field
    local cm = line:match("%-%-(.*)$")
    if cm and cm:match("[%a_][%w_]* = [^=]+,%s*$") and not cm:match("^%[") and not cm:match("[{→]") then
      print("FAIL " .. f .. ".lua:" .. n .. " code inside a comment: " .. cm); fails = fails + 1
    end
    for m in code:gmatch(":(%a+)%(") do
      if ({ find = 1, match = 1, sub = 1, gsub = 1, gmatch = 1, format = 1, upper = 1, lower = 1, rep = 1, byte = 1, len = 1 })[m] then
        print("FAIL " .. f .. ".lua:" .. n .. " uses :" .. m .. "()"); fails = fails + 1
      end
    end
  end
end
-- every U.name a tab file uses is in main.lua's screen kit (a missing one is nil only when that screen opens)
do
  local m = io.open("src/WIDGETS/QuadDeck/main.lua"):read("a")
  local ui = m:sub(m:find("local UI = {", 1, true), m:find("local TABF", 1, true))
  local have = {}
  for k in ui:gmatch("([%a_][%w_]*)%s*=") do have[k] = true end
  for k in m:gmatch("UI%.([%a_][%w_]*)") do have[k] = true end
  for _, t in ipairs({ "tune", "link", "craft", "switches" }) do
    local s = io.open("src/WIDGETS/QuadDeck/tab_" .. t .. ".lua"):read("a")
    for k in s:gmatch("%f[%w_]U%.([%a_][%w_]*)") do
      if not have[k] then print("FAIL tab_" .. t .. ".lua uses U." .. k .. ", not in main.lua's UI"); fails = fails + 1; have[k] = true end
    end
  end
end
print(fails == 0 and "all lint tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
