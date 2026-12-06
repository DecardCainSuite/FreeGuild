-- Free Guild - raid rosters shared with the whole guild (06/12).
--
-- Every member running Free Guild keeps a full copy of the rosters in his saved variables, so the data
-- survives when nobody else is online, and copies meet again whenever two players are online together.
--
-- Who can change what: only the guild master and the ranks he allows (default: rank 1, the officers)
-- edit. Data is accepted only when the player who SENT it holds such a rank right now, checked against
-- the game's own guild roster (the sender's name comes from the server, it cannot be faked). A member
-- who edits his saved variables only changes what he sees himself: nobody accepts data from him, and the
-- next exchange with an officer puts his copy back in line.
--
-- Data: rosters[rid][key] = item, every item carries ts (server time of its last change) and del (deleted).
--   R            roster header: name                      C (pseudo roster "_")  edit rank
--   M<full name> member: role, bench, excused             E<id>                  raid: t, s = { [name] = P|A|E|B }
-- Conflicts: the newest ts wins (same second: the larger text wins, so every copy picks the same one).
--
-- Exchange (addon messages, prefix FreeGuildRS, cut in pieces of 250 bytes, at most ~1 per second):
--   H~rid:hash,...          GUILD    hello at login and every 10 min: a summary of my copy
--   I~name                  GUILD    "I answer this one" (other officers stay quiet)
--   K~rid~R item~16 hashes  WHISPER  an officer's hashes of the roster, cut in 16 buckets
--   Q~rid~b,b               WHISPER  "send me these buckets"
--   D~rid~b~item#item       WHISPER  a whole bucket (officers merge it, members replace theirs with it)
--   U~rid~item#item         GUILD    live changes from an officer
-- Only the buckets that differ travel, so a copy that is nearly right costs a few messages.

local ADDON, ns = ...
local PREFIX = "FreeGuildRS"
local NB = 16                    -- buckets per roster
local MAXMSG = 250               -- bytes per addon message (the game allows 255)
local HELLO_EVERY = 600          -- seconds between two hellos

local function Now() return (GetServerTime and GetServerTime()) or (time and time()) or 0 end
local function Clock() return GetTime and GetTime() or 0 end
local function After(d, fn) if C_Timer and C_Timer.After then C_Timer.After(d, fn) end end
local function Changed() if ns.OnChanged then ns.OnChanged() end end
local function Rand(a, b) return (math.random and math.random(a, b)) or a end

-- ------------------------------------------------------------ text helpers
local function Hash(s, h)
    h = h or 5381
    for i = 1, #s do h = (h * 33 + s:byte(i)) % 4294967296 end
    return h
end
local function Hex(h) return string.format("%08x", h) end
ns.RSHash = Hash

local function Split(s, sep)
    local out, i = {}, 1
    while true do
        local j = s:find(sep, i, true)
        if not j then out[#out + 1] = s:sub(i); return out end
        out[#out + 1] = s:sub(i, j - 1)
        i = j + 1
    end
end

local function MyRealm()
    local r = GetNormalizedRealmName and GetNormalizedRealmName()
    if r and r ~= "" then return r end
    return ((GetRealmName and GetRealmName()) or ""):gsub("[%s%-]", "")
end
local function RealmOf(name) return name and name:match("%-(.+)$") end
-- names travel without my own realm; the receiver puts the sender's realm back
local function Packer()
    local suffix = "-" .. MyRealm()
    return function(n) if #suffix > 1 and n:sub(-#suffix) == suffix then return n:sub(1, -#suffix - 1) end return n end
end
local function Unpacker(sender)
    local realm = RealmOf(sender) or MyRealm()
    return function(n)
        if not n:find("-", 1, true) and realm ~= "" then n = n .. "-" .. realm end
        local m = ns.RaidMember and ns.RaidMember(n)
        return m and m.name or n          -- the spelling of my own guild roster
    end
end

-- ------------------------------------------------------------ items
local ROLE_CODE = { TANK = "T", HEALER = "H", DAMAGER = "D" }
local CODE_ROLE = { T = "TANK", H = "HEALER", D = "DAMAGER" }

-- one item as text: key^ts^del^fields. pack (optional) shortens player names for the wire;
-- without it this is the canonical text used by hashes and ties.
local function Encode(key, it, pack)
    local kind = key:sub(1, 1)
    local k = (kind == "M" and pack) and ("M" .. pack(key:sub(2))) or key
    local head = k .. "^" .. tostring(math.floor(tonumber(it.ts) or 0)) .. "^" .. (it.del and "1" or "0")
    if it.del then return head end
    if kind == "R" then return head .. "^" .. tostring(it.name or "")
    elseif kind == "C" then return head .. "^" .. tostring(tonumber(it.rank) or 1)
    elseif kind == "M" then
        return head .. "^" .. (ROLE_CODE[it.role] or "") .. "^" .. (it.bench and "b" or "") .. (it.excused and "e" or "")
    elseif kind == "E" then
        local list = {}
        for n, s in pairs(it.s or {}) do list[#list + 1] = (pack and pack(n) or n) .. "=" .. s end
        table.sort(list)
        return head .. "^" .. tostring(math.floor(tonumber(it.t) or 0)) .. "^" .. table.concat(list, ",")
    end
    return head
end
ns.RSEncode = Encode

-- text -> key, item (nil when the text is not valid)
local function Decode(str, unpack)
    local f = Split(str, "^")
    local key, ts = f[1], tonumber(f[2])
    if not key or #key < 1 or not ts then return nil end
    local kind = key:sub(1, 1)
    if kind == "M" then
        local n = key:sub(2)
        if n == "" then return nil end
        key = "M" .. unpack(n)
    elseif kind == "E" then
        if not key:sub(2):match("^%w+$") then return nil end
    elseif key ~= "R" and key ~= "C" then return nil end
    local it = { ts = ts }
    if f[3] == "1" then it.del = true; return key, it end
    if kind == "R" then it.name = (f[4] or ""):sub(1, 40)
    elseif kind == "C" then it.rank = tonumber(f[4]) or 1
    elseif kind == "M" then
        it.role = CODE_ROLE[f[4] or ""]
        local fl = f[5] or ""
        it.bench = fl:find("b", 1, true) and true or nil
        it.excused = fl:find("e", 1, true) and true or nil
    elseif kind == "E" then
        it.t = tonumber(f[4]) or 0
        it.s = {}
        for _, pair in ipairs(Split(f[5] or "", ",")) do
            local n, s = pair:match("^(.+)=([PAEB])$")
            if n then it.s[unpack(n)] = s end
        end
        it.id = key:sub(2)
    end
    return key, it
end
ns.RSDecode = Decode

-- ------------------------------------------------------------ hashes (cached per roster)
local cache = {}
function ns.RSDirty(rid) if rid then cache[rid] = nil else wipe(cache) end end
local function Bucket(key) return Hash(key) % NB end

local function Hashes(rid)
    local c = cache[rid]
    if c then return c end
    local items = ns.RS()[rid] or {}
    c = { b = {} }
    local R = items.R
    if R and R.del then c.h = "x" .. Hex(Hash(Encode("R", R))); cache[rid] = c; return c end
    local lists = {}
    for key in pairs(items) do
        local b = Bucket(key)
        lists[b] = lists[b] or {}
        lists[b][#lists[b] + 1] = key
    end
    for b = 0, NB - 1 do
        local l = lists[b]
        if l then
            table.sort(l)
            local parts = {}
            for i, key in ipairs(l) do parts[i] = Encode(key, items[key]) end
            c.b[b] = Hex(Hash(table.concat(parts, "#")))
        else c.b[b] = "0" end
    end
    local all = {}
    for b = 0, NB - 1 do all[#all + 1] = c.b[b] end
    c.h = Hex(Hash(table.concat(all, ",")))
    cache[rid] = c
    return c
end
ns.RSHashes = Hashes

local function ValidRid(rid) return type(rid) == "string" and rid:match("^[%w_]+$") and #rid <= 24 end

-- ------------------------------------------------------------ merge
local function Newer(key, a, b)
    if not b then return true end
    local ta, tb = tonumber(a.ts) or 0, tonumber(b.ts) or 0
    if ta ~= tb then return ta > tb end
    return Encode(key, a) > Encode(key, b)
end

-- store one item received from a trusted player. force = take it even if mine looks newer (members).
local function Put(rid, key, it, force)
    if rid == "_" and key ~= "C" then return false end
    if rid ~= "_" and key == "C" then return false end
    local rs = ns.RS()
    local items = rs[rid]
    if not items then items = {}; rs[rid] = items end
    if key ~= "R" and items.R and items.R.del then return false end      -- deleted roster: nothing more
    local cur = items[key]
    if cur and Encode(key, cur) == Encode(key, it) then return false end
    if not force and not Newer(key, it, cur) then return false end
    items[key] = it
    if key == "R" and it.del then for k in pairs(items) do if k ~= "R" then items[k] = nil end end end
    cache[rid] = nil
    return true
end
ns.RSPut = Put

-- ------------------------------------------------------------ who may edit
function ns.RSEditRank()
    local c = ns.RS()["_"]
    c = c and c.C
    return (c and not c.del and tonumber(c.rank)) or 1
end
function ns.IsRaidEditor(name)
    local r
    if name then local m = ns.RaidMember and ns.RaidMember(name); r = m and m.rank
    else r = ns.MyRank and ns.MyRank() end
    if r == nil then return false end
    return r == 0 or r <= ns.RSEditRank()
end
function ns.CanEditRaids() return IsInGuild and IsInGuild() and ns.IsRaidEditor(nil) or false end

-- the guild master chooses the last rank that may edit (0 = only him)
function ns.SetRaidEditRank(rank)
    if not ns.IsGuildMaster() then ns.Print("only the guild master chooses who edits the rosters."); return end
    local rs = ns.RS()
    rs["_"] = rs["_"] or {}
    rs["_"].C = { rank = math.max(0, math.floor(tonumber(rank) or 1)) }
    ns.RSTouch("_", "C")
    Changed()
end

-- ------------------------------------------------------------ status (for the window)
local function Seen(sender)
    local g = ns.GuildDB()
    if g then g.rsLast = { from = ns.Short(sender), t = Now() } end
end
function ns.RSStatus()
    local g = ns.GuildDB()
    local l = g and g.rsLast
    return l and l.from, l and l.t
end

-- ------------------------------------------------------------ sending (queue + pieces)
local qHigh, qLow = {}, {}
local tokens, lastRefill, pumping = 10, nil, false
local STREAM = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
local sid = 0
ns.rsSent = 0                    -- messages sent (tests, diagnostics)

local function SendRaw(text, channel, target)
    local send = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
    if not send then return true end
    local ok, res = pcall(send, PREFIX, text, channel, target)
    if not ok then return true end                       -- bad call: drop it
    if res == false then return false end                -- old clients: false = try again
    if type(res) == "number" and (res == 3 or res == 8) then return false end   -- throttled
    ns.rsSent = ns.rsSent + 1
    return true
end

local function Pump()
    local now = Clock()
    tokens = math.min(10, tokens + (now - (lastRefill or now)))
    lastRefill = now
    while tokens >= 1 do
        local q = (#qHigh > 0) and qHigh or qLow
        local m = q[1]
        if not m then pumping = false; return end
        if SendRaw(m[1], m[2], m[3]) then table.remove(q, 1); tokens = tokens - 1
        else
            m.tries = (m.tries or 0) + 1
            if m.tries > 8 then table.remove(q, 1) end
            break
        end
    end
    pumping = true
    After(1, Pump)
end

local function Send(msg, channel, target, low)
    local q = low and qLow or qHigh
    if #msg <= MAXMSG then
        q[#q + 1] = { "S" .. msg, channel, target }
    else
        sid = sid % #STREAM + 1
        local id = STREAM:sub(sid, sid)
        local i, first = 1, true
        while i <= #msg do
            local j = math.min(#msg, i + MAXMSG - 3)
            while j < #msg do                                  -- never cut a UTF-8 character
                local b = msg:byte(j + 1)
                if b >= 128 and b < 192 then j = j - 1 else break end
            end
            local mark = first and "F" or (j >= #msg and "E" or "C")
            q[#q + 1] = { mark .. id .. msg:sub(i, j), channel, target }
            first = false
            i = j + 1
        end
    end
    if not pumping then Pump() end
end
ns.RSSend = Send
function ns.RSQueued() return #qHigh, #qLow end

-- ------------------------------------------------------------ live changes (officers)
local dirty, flushing = {}, false
local function Flush()
    flushing = false
    if not ns.CanEditRaids() then wipe(dirty); return end
    local pack = Packer()
    for rid, keys in pairs(dirty) do
        local items = ns.RS()[rid]
        local parts = {}
        for key in pairs(keys) do
            local it = items and items[key]
            if it then parts[#parts + 1] = Encode(key, it, pack) end
        end
        if #parts > 0 then Send("U~" .. rid .. "~" .. table.concat(parts, "#"), "GUILD") end
    end
    wipe(dirty)
end

-- an item was changed here: new time stamp, send it to the guild a moment later (changes are grouped)
function ns.RSTouch(rid, key)
    local items = ns.RS()[rid]
    local it = items and items[key]
    if not it then return end
    it.ts = math.max(Now(), (tonumber(it.ts) or 0) + 1)
    cache[rid] = nil
    dirty[rid] = dirty[rid] or {}
    dirty[rid][key] = true
    if not flushing then flushing = true; After(1.5, Flush) end
end

-- ------------------------------------------------------------ hello / answers
local function Summary()
    local parts = {}
    for rid in pairs(ns.RS()) do if ValidRid(rid) then parts[#parts + 1] = rid .. ":" .. Hashes(rid).h end end
    table.sort(parts)
    return table.concat(parts, ",")
end

local helloAt = 0
function ns.RSHello()
    if not (IsInGuild and IsInGuild()) or #ns.members == 0 or not ns.GuildDB() then return false end
    helloAt = Clock()
    Send("H~" .. Summary(), "GUILD")
    return true
end

local claimed, answered, served = {}, {}, {}

local function SendK(rid, target)
    local items = ns.RS()[rid]
    local R = items and items.R
    local c = Hashes(rid)
    local hs = {}
    if not (R and R.del) then for b = 0, NB - 1 do hs[#hs + 1] = c.b[b] end end
    Send("K~" .. rid .. "~" .. (R and Encode("R", R, Packer()) or "-") .. "~" .. table.concat(hs, ","), "WHISPER", target)
end

local function SendBuckets(rid, list, target)
    local items = ns.RS()[rid] or {}
    local pack = Packer()
    local by = {}
    for key, it in pairs(items) do
        local b = Bucket(key)
        by[b] = by[b] or {}
        by[b][#by[b] + 1] = Encode(key, it, pack)
    end
    for _, b in ipairs(list) do
        Send("D~" .. rid .. "~" .. b .. "~" .. table.concat(by[b] or {}, "#"), "WHISPER", target, true)
    end
end

-- someone said hello: an officer answers when the copies differ
local function OnHello(sender, summary)
    if not ns.CanEditRaids() then return end
    local now = Clock()
    if answered[sender] and now - answered[sender] < 30 then return end
    local theirs = {}
    for _, p in ipairs(Split(summary or "", ",")) do
        local rid, h = p:match("^([%w_]+):(%w+)$")
        if rid then theirs[rid] = h end
    end
    local trusted = ns.IsRaidEditor(sender)
    local todo = {}
    for rid in pairs(ns.RS()) do
        if ValidRid(rid) and theirs[rid] ~= Hashes(rid).h then todo[#todo + 1] = rid end
    end
    if trusted then                                           -- a roster only he has: pull it
        for rid in pairs(theirs) do if not ns.RS()[rid] and ValidRid(rid) then todo[#todo + 1] = rid end end
    end
    if #todo == 0 then return end
    After(0.3 + Rand(0, 40) / 10, function()
        if claimed[sender] and Clock() - claimed[sender] < 15 then return end      -- another officer answers
        answered[sender] = Clock()
        Send("I~" .. sender, "GUILD")
        for _, rid in ipairs(todo) do SendK(rid, sender) end
    end)
end

-- an officer's hashes: ask for the buckets that differ (and an officer sends his own ones back)
local function OnK(sender, rid, rtext, hashes, unpack)
    local editor = ns.CanEditRaids()
    if rtext ~= "-" then
        local key, it = Decode(rtext, unpack)
        if key == "R" and Put(rid, key, it, not editor) then Changed() end
    end
    local items = ns.RS()[rid]
    if items and items.R and items.R.del then return end
    local theirs = Split(hashes or "", ",")
    if #theirs ~= NB then return end
    local mine = Hashes(rid)
    local want = {}
    for b = 0, NB - 1 do if theirs[b + 1] ~= mine.b[b] then want[#want + 1] = b end end
    if #want == 0 then return end
    Send("Q~" .. rid .. "~" .. table.concat(want, ","), "WHISPER", sender)
    if editor then SendBuckets(rid, want, sender) end
end

local function OnQ(sender, rid, list)
    if not ns.CanEditRaids() or not ns.RS()[rid] then return end
    local now, todo = Clock(), {}
    for _, s in ipairs(Split(list or "", ",")) do
        local b = tonumber(s)
        local k = sender .. rid .. tostring(b)
        if b and b >= 0 and b < NB and not (served[k] and now - served[k] < 20) then served[k] = now; todo[#todo + 1] = b end
    end
    if #todo > 0 then SendBuckets(rid, todo, sender) end
end

-- a whole bucket from an officer: officers merge it, members take it as it is
local function OnD(sender, rid, b, body, unpack)
    b = tonumber(b)
    if not b or b < 0 or b >= NB then return end
    local editor = ns.CanEditRaids()
    local got, changed = {}, false
    for _, s in ipairs(body ~= "" and Split(body, "#") or {}) do
        local key, it = Decode(s, unpack)
        if key and Bucket(key) == b then got[key] = it end
    end
    if got.R and Put(rid, "R", got.R, not editor) then changed = true end     -- the header first
    for key, it in pairs(got) do if key ~= "R" and Put(rid, key, it, not editor) then changed = true end end
    if not editor then                                        -- a member's copy = exactly the officer's bucket
        local items = ns.RS()[rid]
        for key in pairs(items or {}) do
            if Bucket(key) == b and not got[key] then items[key] = nil; changed = true end
        end
        cache[rid] = nil
        if items and not next(items) then ns.RS()[rid] = nil end
    end
    if changed then Changed() end
end

local function OnU(rid, body, unpack)
    local changed = false
    for _, s in ipairs(Split(body or "", "#")) do
        local key, it = Decode(s, unpack)
        if key and Put(rid, key, it, false) then changed = true end
    end
    if changed then Changed() end
end

-- ------------------------------------------------------------ receiving
local function IsMe(sender)
    local me = UnitName and UnitName("player")
    if not me then return false end
    if sender == me then return true end
    return sender == me .. "-" .. MyRealm()
end

local function Handle(msg, channel, sender)
    local f = Split(msg, "~")
    local op = f[1]
    if not ns.GuildDB() then return end
    if channel == "WHISPER" and not (ns.RaidMember and ns.RaidMember(sender)) then return end   -- not in my guild
    if op == "H" then return OnHello(sender, f[2])
    elseif op == "I" then if f[2] then claimed[f[2]] = Clock() end return
    elseif op == "Q" then if ValidRid(f[2]) then OnQ(sender, f[2], f[3]) end return end
    -- data: only from a player who may edit, right now
    if not ValidRid(f[2]) or not ns.IsRaidEditor(sender) then return end
    local unpack = Unpacker(sender)
    if op == "K" then OnK(sender, f[2], f[3] or "-", f[4], unpack)
    elseif op == "D" then OnD(sender, f[2], f[3], f[4] or "", unpack)
    elseif op == "U" then OnU(f[2], f[3], unpack)
    else return end
    Seen(sender)
end

local bufs = {}
function ns.RSReceive(text, channel, sender)
    if type(text) ~= "string" or type(sender) ~= "string" or #text < 2 then return end
    if channel ~= "GUILD" and channel ~= "WHISPER" then return end
    if IsMe(sender) then return end
    local mk = text:sub(1, 1)
    if mk == "S" then return Handle(text:sub(2), channel, sender) end
    local key = sender .. "\001" .. channel .. "\001" .. text:sub(2, 2)
    if mk == "F" then bufs[key] = { text:sub(3) }
    elseif mk == "C" or mk == "E" then
        local b = bufs[key]
        if not b then return end
        b[#b + 1] = text:sub(3)
        if #b > 600 then bufs[key] = nil; return end
        if mk == "E" then bufs[key] = nil; Handle(table.concat(b), channel, sender) end
    end
end

-- ------------------------------------------------------------ events
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
pcall(ev.RegisterEvent, ev, "CHAT_MSG_ADDON")
local started = false
local function Tick()
    if Clock() - helloAt >= HELLO_EVERY - 5 then ns.RSHello() end
    After(HELLO_EVERY + Rand(0, 60), Tick)
end
local function Start()
    if started then return end
    if ns.RSHello() then started = true; After(HELLO_EVERY + Rand(0, 60), Tick)
    else After(10, Start) end                                 -- roster not there yet
end
ev:SetScript("OnEvent", function(_, e, prefix, text, channel, sender)
    if e == "PLAYER_LOGIN" then
        local reg = (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix
        if reg then pcall(reg, PREFIX) end
        After(20 + Rand(0, 10), Start)
        return
    end
    if prefix ~= PREFIX then return end
    if issecretvalue and (issecretvalue(text) or issecretvalue(sender)) then return end
    local ok, err = pcall(ns.RSReceive, text, channel, sender)
    if not ok and ns.GetDB() then
        local d = ns.GetDB()
        d.errors = d.errors or {}
        if #d.errors < 20 then d.errors[#d.errors + 1] = tostring(err) end
    end
end)
