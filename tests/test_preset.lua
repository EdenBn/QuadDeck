-- the quad's own ELRS preset differs from the link's packet rate: a suggestion on CRAFT and in pre-flight, never applied
local H = dofile("tests/harness.lua")
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end
H.files["/WIDGETS/QuadDeck/crafts/3A010203040506070809C902-elrs.txt"] = "v=1\nrate=50Hz(-115dBm)\ntlm=Std\n"
local W, wgt = H.load({ Demo = 1 })
for _ = 1, 200 do H.now = H.now + 5; W.refresh(wgt, 0); if wgt.st.craft and wgt.inp.rate then break end end
ok(wgt.st.craft and wgt.inp.rate == "500Hz", "demo whoop connected at 500Hz: " .. tostring(wgt.inp.rate))
local found
for _, t in ipairs(wgt.tipsForTest()) do if string.find(t[1], "link preset is 50Hz; the link runs 500Hz", 1, true) then found = t end end
ok(found and found[2] == "Apply", "preset tip shown, with Apply")
ok(not wgt.link.phase, "nothing applied by itself")
found[3]()
ok(wgt.page == "LINK" and wgt.link.phase == "fav" and wgt.link.fav == 5, "Apply opens the preset's confirm on LINK")
H.files["/WIDGETS/QuadDeck/crafts/3A010203040506070809C902-elrs.txt"] = "v=1\nrate=500Hz\n"
wgt.qpUid = nil
local none = true
for _, t in ipairs(wgt.tipsForTest()) do if string.find(t[1], "link preset", 1, true) then none = false end end
ok(none, "same rate: no tip")
if fails > 0 then print(fails .. " failed"); os.exit(1) end
print("all preset tests passed")
