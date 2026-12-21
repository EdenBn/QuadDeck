--[[
  QuadDeck · packet rate and TX power on the ELRS module, over the CRSF parameter messages
  (the same ones the ELRS Lua uses; only one script talks to the module at a time).
  Settings are found by name and their choices read from the module every time, so a new ELRS
  version keeps working; a name we cannot find stays read-only. Pure logic, tested on the PC.
    E = newElrs(push)      push(cmd, bytes)
    E.handle(cmd, data)    every 0x29 / 0x2B frame popped from the module
    E.tick(now)            each refresh while LINK is open and the quad is disarmed
    E.set(key, index)      key = "rate" | "power"; E.state, E.err, E.f.rate / E.f.power
    E.run(key) / E.stop()  key = "wifi" | "ble": wireless sim joystick. The module stays in that mode until
                           E.stop() (it then reboots back to normal), whatever page or model is open.
    E.resume(key, id)      one the widget started before it was rebuilt: running again, Stop offered (ELRS resets a
                           command's step when it is read, so reading the module cannot tell)
    E.bind(hex, now)       ELRS 4.x (E.bindOk): the module takes this 6-byte binding UID (MSP_ELRS_RXTX_CONFIG, UID),
                           restarts, then is asked for its UID: E.bound = "ok" | "differs" | "sent" (no answer).
]]
local MODULE, RADIO = 0xEE, 0xEA
local PING, INFO, ENTRY, READ, WRITE = 0x28, 0x29, 0x2B, 0x2C, 0x2D
local SELECT, COMMAND = 9, 13                        -- CRSF parameter types
local NAMES = { ["Packet Rate"] = "rate", ["Max Power"] = "power", ["TX Power"] = "power", ["Dynamic"] = "dyn", ["Telem Ratio"] = "tlm",
                ["Enable WiFi"] = "wifi", ["BLE Joystick"] = "ble" }
local CLICK, RUNNING, ASK, CONFIRM, CANCEL = 1, 2, 3, 4, 5   -- command steps
local MSP_REQ, MSP_WRITE, MSP_RESP, RXTX = 0x7A, 0x7C, 0x7B, 0x2D

-- MSP to the module itself (ELRS 4.x RxTxEndpoint): 0x30, size, MSP_ELRS_RXTX_CONFIG, sub-command 0 (UID), data, xor CRC
local function rxtx(data)
  local n = #data + 1
  local f, crc = { MODULE, RADIO, 0x30, n, RXTX, 0 }, bit32.bxor(n, RXTX)
  for _, b in ipairs(data) do f[#f + 1] = b; crc = bit32.bxor(crc, b) end
  f[#f + 1] = crc
  return f
end

local function cstr(b, i)                            -- zero-terminated string at i → text, next index
  local t = {}
  while b[i] and b[i] ~= 0 do t[#t + 1] = string.char(b[i]); i = i + 1 end
  return table.concat(t), i + 1
end

-- one finished parameter entry (all chunks joined) → { id, name, options, value } for a selection
local function parse(id, b)
  local kind = (b[2] or 0) % 128
  local hidden = (b[2] or 0) >= 128
  local name, i = cstr(b, 3)
  if kind == COMMAND and not hidden then return { id = id, name = name, cmd = true, step = b[i] } end
  if kind ~= SELECT or hidden then return { id = id, name = name } end
  local opts, j = cstr(b, i)
  local list = {}
  for o in string.gmatch(opts .. ";", "([^;]*);") do list[#list + 1] = o end
  return { id = id, name = name, options = list, value = b[j] }
end

return function(push)
  local E = { state = "idle", f = {} }
  local count, nextId, buf, chunk, sentAt, tries, want, wrote = 0, 1, {}, 0, 0, 0, nil, nil
  local left                                         -- chunks still to come, from the first chunk of an entry

  local function send(now, cmd, bytes) push(cmd, bytes); sentAt, tries = now, tries + 1 end
  local function readField(now) send(now, READ, { MODULE, RADIO, nextId, chunk }) end

  function E.start(now)
    E.state, E.err, E.f, count, nextId, buf, chunk, tries = "ping", nil, {}, 0, 1, {}, 0, 0
    send(now, PING, { 0x00, RADIO })
  end

  function E.handle(cmd, d)
    if not d or d[2] ~= MODULE then return end
    if cmd == MSP_RESP then                          -- the module's UID, asked after a bind
      if E.state == "bind" and d[5] == RXTX and d[6] == 0 and d[12] then
        local h = string.format(string.rep("%02x", 6), d[7], d[8], d[9], d[10], d[11], d[12])
        E.state, E.bindAt, E.bound = "done", nil, h == E.want and "ok" or "differs"
      end
      return
    end
    local c = E.cmd and E.f[E.cmd]
    if cmd == ENTRY and c and d[3] == c.id and (E.state == "cmd" or E.state == "running") then
      local b = {}
      for k = 5, #d do b[#b + 1] = d[k] end
      local p = parse(c.id, b)
      if p.step == ASK then push(WRITE, { MODULE, RADIO, c.id, CONFIRM })
      elseif p.step == RUNNING then E.state, tries = "running", 0 end
      return
    end
    if cmd == INFO and E.state == "ping" then
      local name, i = cstr(d, 3)
      count = d[i + 12] or 0                         -- after serial, hardware and software ids
      E.dev = name                                   -- shown in CRAFT > Settings with the version
      if d[i + 11] then E.ver = d[i + 9] .. "." .. d[i + 10] .. "." .. d[i + 11] end
      E.bindOk = string.char(d[i] or 0, d[i + 1] or 0, d[i + 2] or 0, d[i + 3] or 0) == "ELRS" and (d[i + 9] or 0) >= 4
      E.state, tries, sentAt = count > 0 and "read" or "done", 0, -1e9
    elseif cmd == ENTRY and (E.state == "read" or E.state == "verify") and d[3] == nextId then
      -- a repeated or out-of-order chunk (a resend crossing a late reply) is dropped, never joined twice
      if chunk > 0 and (d[4] or 0) ~= left - chunk then return end
      if chunk == 0 then left = d[4] or 0 end
      for k = 5, #d do buf[#buf + 1] = d[k] end
      if (d[4] or 0) > 0 then chunk = chunk + 1; tries, sentAt = 0, -1e9; return end
      local p = parse(nextId, buf)
      buf, chunk, tries, sentAt = {}, 0, 0, -1e9
      local key = NAMES[p.name]
      if key and (p.options or p.cmd) then E.f[key] = p end
      if p.cmd and p.step == RUNNING and key then E.cmd = key end   -- still running from before
      if E.state == "verify" then
        E.state = "done"
        E.result = p.value == wrote and "ok" or "failed"
      elseif (E.f.rate and E.f.power and E.f.dyn and E.f.tlm and E.f.wifi and E.f.ble) or nextId >= count then
        E.state = E.cmd and "running" or "done"
      else
        nextId = nextId + 1
      end
    end
  end

  function E.tick(now)
    if E.state == "idle" then E.start(now) return end
    if E.state == "bind" then                         -- the module restarts (200 ms), then is asked for its UID
      if now < E.bindAt then return end
      if E.bindTries >= 5 then E.state, E.bindAt, E.bound = "done", nil, "sent" return end
      push(MSP_REQ, rxtx({}))
      E.bindTries, E.bindAt = E.bindTries + 1, now + 1000
      return
    end
    if E.state == "done" or E.state == "failed" or E.state == "running" or E.state == "off" then return end
    if E.state == "cmd" then                          -- no answer yet: click again, three times
      if now - sentAt < 500 then return end
      if tries >= 3 then E.state, E.err, E.cmd = "failed", "The module did not start it" return end
      send(now, WRITE, { MODULE, RADIO, E.f[E.cmd].id, CLICK })
      return
    end
    if E.pend then                                    -- the radio's telemetry queue was full: send the write again
      if push(WRITE, E.pend) ~= false then E.pend, sentAt = nil, now end
      return
    end
    if E.state == "wait" then                         -- module applies the change, then we read it back
      if now - sentAt > 500 then E.state, tries = "verify", 0; readField(now) end
      return
    end
    if now - sentAt < 500 then return end
    if tries >= 3 then E.state, E.err = "failed", "The module did not answer" return end
    if E.state == "ping" then send(now, PING, { 0x00, RADIO }) else readField(now) end
  end

  -- write a choice (0-based index into options); the caller checks "disarmed" first
  function E.set(key, index, now)
    local p = E.f[key]
    if not p or not p.options[index + 1] or p.options[index + 1] == "" then return false end
    wrote, nextId, buf, chunk, tries, E.result = index, p.id, {}, 0, 0, nil
    local w = { MODULE, RADIO, p.id, index }
    if push(WRITE, w) == false then E.pend = w end   -- queue full: tick sends it (never lost, then "failed")
    E.state, sentAt = "wait", now
    return true
  end

  -- wireless joystick: the caller checks that no quad is linked first (the radio link stops while it runs)
  function E.run(key, now)
    local c = E.f[key]
    if not c or E.state ~= "done" then return false end
    E.cmd, E.state, tries = key, "cmd", 0
    send(now, WRITE, { MODULE, RADIO, c.id, CLICK })
    return true
  end

  -- binding UID (12 hex digits) to the module; the caller checks "disarmed" first. Never a phrase: the UID only
  function E.bind(hex, now)
    local u = {}
    for h in string.gmatch(hex or "", "%x%x") do u[#u + 1] = tonumber(h, 16) end
    if not E.bindOk or E.state ~= "done" or #u ~= 6 or #hex ~= 12 then return false end
    if push(MSP_WRITE, rxtx(u)) == false then return false end   -- queue full: nothing sent, tap again
    E.want, E.state, E.bound, E.bindAt, E.bindTries = string.lower(hex), "bind", nil, now + 2500, 0
    return true
  end

  function E.resume(key, id)
    E.f[key] = E.f[key] or { id = id, name = key, cmd = true }
    E.cmd, E.state = key, "running"
  end

  function E.stop()                                  -- the module reboots to its normal mode
    local c = E.cmd and E.f[E.cmd]
    if c then push(WRITE, { MODULE, RADIO, c.id, CANCEL }) end
    E.cmd, E.state = nil, "off"
  end

  return E
end
