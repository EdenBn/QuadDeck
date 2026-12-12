-- Self-tests for pit.lua:  lua tests/test_pit.lua
local X = dofile("src/WIDGETS/QuadDeck/pit.lua")
local fails = 0
local function ok(c, what) if not c then fails = fails + 1; print("FAIL " .. what) end end
local function bytes(s) local t = {}; for i = 1, #s do t[i] = string.byte(s, i) end; return t end

local names = X.names(bytes("ARM;ANGLE;VTX PWR;USER2;"))
ok(#names == 4 and names[3] == "VTX PWR", "BOXNAMES split")
local u = X.users({ 0, 1, 40, 41 }, names)
ok(#u == 2 and u[1].name == "VTX PWR" and u[1].user == "USER1" and u[2].name == "USER2", "USER modes with their names")
ok(#X.users({ 0, 1, 36 }) == 0, "no USER mode: nothing")

local ranges = { { id = 0, aux = 0, lo = 1700, hi = 2100 }, { id = 40, aux = 5, lo = 1700, hi = 2100 } }
ok(X.mapped(ranges, 40).aux == 5 and X.mapped(ranges, 41) == nil, "mapped")

-- 20 slots: ARM in slot 0, ANGLE in slot 1, the rest empty
local raw = {}
for i = 1, 80 do raw[i] = 0 end
raw[1], raw[2], raw[3], raw[4] = 0, 0, 32, 48
raw[5], raw[6], raw[7], raw[8] = 1, 1, 16, 32
ok(X.freeSlot(raw) == 2, "first empty slot is 2")
local full = {}
for i = 1, 80, 4 do full[i], full[i + 1], full[i + 2], full[i + 3] = 0, 0, 0, 48 end
ok(X.freeSlot(full) == nil and X.freeSlot({ 1, 2, 3 }) == nil, "no free slot / bad length")

local p = X.payload(2, 40, 6, 1700, 2100)
ok(p[1] == 2 and p[2] == 40 and p[3] == 6 and p[4] == 32 and p[5] == 48, "payload steps 32..48")
local chk = X.check(2, 40, 6, 1700, 2100)
local after = {}
for i = 1, 80 do after[i] = raw[i] end
after[9], after[10], after[11], after[12] = 40, 6, 32, 48
ok(chk(after) == true, "read-back matches")
local bad = { table.unpack(after) }
bad[11] = 31
local okb, at = chk(bad)
ok(not okb and at == 11, "read-back mismatch at byte 11")
local un = X.undo(raw, 2)
ok(un[1] == 2 and un[2] == 0 and un[4] == 0 and un[5] == 0, "undo puts the empty slot back")

-- a linked mode (own id, empty range) is not free; the write carries logic OR and no link
local lk = { 0, 0, 32, 48,  13, 0, 0, 0,  0, 0, 0, 0 }
ok(X.freeSlot(lk) == 2, "linked mode in slot 1 skipped: " .. tostring(X.freeSlot(lk)))
local pl = X.payload(2, 40, 2, 1700, 2100)
ok(#pl == 7 and pl[6] == 0 and pl[7] == 0, "7-byte write: logic OR, linked to none")

-- an ARM slot (id 0) with an empty range but linked to another mode (238) is not free
ok(X.freeSlot({ 0, 0, 0, 0,  0, 0, 0, 0 }, { 2, 0, 0, 13, 0, 0, 0 }) == 1, "linked ARM slot 0 skipped")

print(fails == 0 and "all pit tests passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
