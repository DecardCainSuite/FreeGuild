-- Free Guild - mains and alts (1.5). Each member tells, from his own Free Guild, which character is his main
-- ("Declare": an addon message on the guild channel, nothing in the chat). Officers who can edit officer notes
-- see the declarations and accept them in one click: the officer note gets "Main: First Last" (31 letters max,
-- the rest of the note kept when it fits; an overwritten note goes to the log). Members without the addon are
-- linked by hand (member + main). The Alts tab shows the families: each main with its alts, from the notes.

local ADDON, ns = ...
local PREFIX = "FGALT"
local MAXNOTE = 31

local function Trim(s) return (tostring(s or ""):match("^%s*(.-)%s*$")) end

-- the main named in a note, or nil (pure): "Main: Megas Magisos", "main:Rawg | bank"
function ns.MainInNote(note)
    if type(note) ~= "string" then return nil end
    local m = note:match("[Mm][Aa][Ii][Nn]%s*:%s*([^|;,]+)")
    m = m and Trim(m)
    return (m and m ~= "") and m or nil
end

-- the officer note with "Main: X" in it (pure); returns text, lostOldText
function ns.NoteWithMain(note, main)
    note = Trim(note)
    local tag = "Main: " .. Trim(main)
    local rest = Trim((note:gsub("[Mm][Aa][Ii][Nn]%s*:%s*[^|;,]*[|;,]?%s*", "", 1)))
    if rest == "" then return tag:sub(1, MAXNOTE), false end
    local both = tag .. " | " .. rest
    if #both <= MAXNOTE then return both, false end
    return tag:sub(1, MAXNOTE), true
end

-- families (pure): members = { { short, level, class, onote, note } } -> list of { main = member|{short}, alts = {...} }
function ns.Families(members)
    local byName, fams, order = {}, {}, {}
    for _, m in ipairs(members) do byName[(m.short or ""):lower()] = m end
    for _, m in ipairs(members) do
        local main = ns.MainInNote(m.onote) or ns.MainInNote(m.note)
        if main and main:lower() ~= (m.short or ""):lower() then
            local key = main:lower()
            if not fams[key] then fams[key] = { main = byName[key] or { short = main, missing = true }, alts = {} }; order[#order + 1] = key end
            table.insert(fams[key].alts, m)
        end
    end
    local out = {}
    for _, k in ipairs(order) do
        table.sort(fams[k].alts, function(a, b) return (a.level or 0) > (b.level or 0) end)
        out[#out + 1] = fams[k]
    end
    table.sort(out, function(a, b) return (a.main.short or ""):lower() < (b.main.short or ""):lower() end)
    return out
end

-- ------------------------------------------------------------ messages between Free Guilds
local function MyFull()
    local LFP = LibStub and LibStub("LibFreeProfiles-1.0", true)
    local n = (LFP and LFP.FullName and LFP.FullName()) or (UnitName and UnitName("player"))   -- full name (05/12)
    local r = GetRealmName and GetRealmName()
    return (r and r ~= "") and (n .. "-" .. r) or n
end
local function Store()
    local db = ns.GetDB and ns.GetDB()
    if not db then return nil end
    db.myMain = db.myMain or {}
    return db
end
function ns.MyMain() local db = Store(); return db and db.myMain[MyFull() or "?"] or nil end

local function Send(main)
    local send = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
    if not (send and IsInGuild and IsInGuild()) then return false end
    return pcall(send, PREFIX, "MAIN:" .. main, "GUILD")
end

function ns.DeclareMain(main)
    main = Trim(main)
    local db = Store()
    if not db then return false end
    if main == "" then db.myMain[MyFull() or "?"] = nil; ns.Print("your main is cleared."); return true end
    if #("Main: " .. main) > MAXNOTE then ns.Print("this name is too long for an officer note.") return false end
    db.myMain[MyFull() or "?"] = main
    if Send(main) then ns.Print("your main (" .. main .. ") was sent to the officers who use Free Guild.") end
    return true
end

local function Pending()
    local g = ns.GuildDB and ns.GuildDB()
    if not g then return {} end
    g.altPending = g.altPending or {}
    return g.altPending
end
ns.AltPending = Pending

local function OnDeclare(sender, main)
    if not (CanEditOfficerNote and CanEditOfficerNote()) then return end
    local m = ns.FindMember and ns.FindMember(nil, sender)
    if not m then for _, x in ipairs(ns.members or {}) do if x.short == ns.Short(sender) then m = x end end end
    if m and (ns.MainInNote(m.onote) or ""):lower() == main:lower() then Pending()[sender] = nil return end
    Pending()[sender] = { main = main, time = time and time() or 0 }
    if ns.OnAltsChanged then ns.OnAltsChanged() end
end

-- write the main in a member's officer note (Accept, or a link made by hand)
function ns.SetMain(memberName, main)
    main = Trim(main)
    local m
    for _, x in ipairs(ns.members or {}) do
        if x.name == memberName or x.short == memberName or x.short:lower() == Trim(memberName):lower() then m = x end
    end
    if not m then ns.Print("member not found: " .. tostring(memberName)) return false end
    local text, lost = ns.NoteWithMain(m.onote, main)
    if lost and ns.Log then ns.Log("officer note of " .. m.short .. " replaced (was: " .. m.onote .. ")") end
    local ok = ns.SetNote(m, text, true)
    if ok then Pending()[m.name] = nil; if ns.Log then ns.Log(m.short .. ": main = " .. main) end end
    if ns.OnAltsChanged then ns.OnAltsChanged() end
    return ok
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
pcall(ev.RegisterEvent, ev, "CHAT_MSG_ADDON")
ev:SetScript("OnEvent", function(_, e, prefix, text, channel, sender)
    if e == "PLAYER_LOGIN" then
        local reg = (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix
        if reg then pcall(reg, PREFIX) end
        -- the declaration is sent again once per session (officers who were away get it)
        C_Timer.After(40, function() local main = ns.MyMain(); if main then Send(main) end end)
        return
    end
    if prefix ~= PREFIX or channel ~= "GUILD" or type(text) ~= "string" then return end
    if issecretvalue and (issecretvalue(text) or issecretvalue(sender)) then return end
    local main = text:match("^MAIN:(.+)$")
    if main and sender then pcall(OnDeclare, sender, Trim(main)) end
end)

-- ------------------------------------------------------------ the Alts tab
function ns.BuildAltsPage(kit, p)
    local C = LibStub("LibFreeUI-1.0").C
    local LX, W = kit.LX, (kit.RX + kit.COLW - kit.LX)
    kit:Caption(p, "My main", LX, 0)
    local mine = kit:InputBox(p, 220); mine:SetPoint("TOPLEFT", LX, -22)
    local decl = kit:Button(p, "Declare", 100, true, function() ns.DeclareMain(mine:GetText()); kit:Refresh() end)
    decl:SetHeight(24); decl:SetPoint("LEFT", mine, "RIGHT", 8, 0)
    local mh = kit:Text(p, 11, C.muted); mh:SetPoint("TOPLEFT", LX, -52); mh:SetWidth(W); mh:SetJustifyH("LEFT")
    mh:SetText("On each of your alts, write the name of your main (empty on the main itself) and press Declare. The officers who use Free Guild accept it in one click.")

    kit:Caption(p, "Link by hand (officers)", LX, -80)
    local who = kit:InputBox(p, 180); who:SetPoint("TOPLEFT", LX, -102)
    local whom = kit:InputBox(p, 180); whom:SetPoint("LEFT", who, "RIGHT", 8, 0)
    local t1 = kit:Text(p, 11, C.muted); t1:SetPoint("TOPLEFT", who, "BOTTOMLEFT", 2, -2); t1:SetText("Member (the alt)")
    local t2 = kit:Text(p, 11, C.muted); t2:SetPoint("TOPLEFT", whom, "BOTTOMLEFT", 2, -2); t2:SetText("Its main")
    local link = kit:Button(p, "Link", 80, false, function()
        if ns.SetMain(who:GetText(), whom:GetText()) then who:SetText(""); whom:SetText("") end
    end)
    link:SetHeight(24); link:SetPoint("LEFT", whom, "RIGHT", 8, 0)

    kit:Caption(p, "Declarations to accept", LX, -146)
    local pendRows, famTexts = {}, {}
    local list = kit:Text(p, 12, C.text)
    local function PRow(i)
        local r = pendRows[i]
        if r then return r end
        r = CreateFrame("Frame", nil, p); r:SetSize(W, 26)
        r.t = kit:Text(r, 12, C.text); r.t:SetPoint("LEFT", 4, 0); r.t:SetJustifyH("LEFT"); r.t:SetWidth(W - 200)
        r.ok = kit:Button(r, "Accept", 80, true, function() if r.who then ns.SetMain(r.who, r.main) end end)
        r.ok:SetHeight(22); r.ok:SetPoint("RIGHT", -90, 0)
        r.no = kit:Button(r, "Ignore", 80, false, function() if r.who then Pending()[r.who] = nil; kit:Refresh() end end)
        r.no:SetHeight(22); r.no:SetPoint("RIGHT", -4, 0)
        pendRows[i] = r
        return r
    end
    local function FText(i)
        local t = famTexts[i]
        if not t then t = kit:Text(p, 12, C.text); t:SetJustifyH("LEFT"); t:SetWidth(W); famTexts[i] = t end
        return t
    end
    local function Draw()
        if not mine:HasFocus() then mine:SetText(ns.MyMain() or "") end
        local officer = CanEditOfficerNote and CanEditOfficerNote()
        who:SetShown(officer); whom:SetShown(officer); link:SetShown(officer); t1:SetShown(officer); t2:SetShown(officer)
        for _, r in ipairs(pendRows) do r:Hide() end
        for _, t in ipairs(famTexts) do t:Hide() end
        local y = -168
        local n = 0
        if officer then
            for sender, d in pairs(Pending()) do
                n = n + 1
                local r = PRow(n)
                r.who, r.main = sender, d.main
                r.t:SetText("|cffffffff" .. ns.Short(sender) .. "|r says the main is |cffff8a3d" .. d.main .. "|r")
                r:ClearAllPoints(); r:SetPoint("TOPLEFT", LX, y); r:Show()
                y = y - 28
            end
        end
        list:ClearAllPoints(); list:SetPoint("TOPLEFT", LX, y)
        list:SetText(officer and (n == 0 and "|cff808590None.|r" or "") or "|cff808590Only officers who can edit officer notes see the declarations.|r")
        list:SetShown(not officer or n == 0)
        if not officer or n == 0 then y = y - 20 end
        y = y - 10
        if not p.famCap then p.famCap = kit:Caption(p, "Families", LX, y) end
        p.famCap:ClearAllPoints(); p.famCap:SetPoint("TOPLEFT", LX, y)
        y = y - 22
        local fams = ns.Families(ns.members or {})
        for i, f in ipairs(fams) do
            local alts = {}
            for _, a in ipairs(f.alts) do alts[#alts + 1] = a.short .. " (" .. (a.level or "?") .. ")" end
            local t = FText(i)
            local mainTxt = f.main.missing and ("|cff808590" .. f.main.short .. " (not in the guild)|r")
                or ("|cffffffff" .. f.main.short .. "|r (" .. (f.main.level or "?") .. " " .. (f.main.classDisplay or "") .. ")")
            t:SetText(mainTxt .. "  —  " .. table.concat(alts, ", "))
            t:ClearAllPoints(); t:SetPoint("TOPLEFT", LX, y); t:Show()
            y = y - 18
        end
        if #fams == 0 then local t = FText(1); t:SetText("|cff808590No main / alt link in the notes yet (\"Main: Name\").|r"); t:ClearAllPoints(); t:SetPoint("TOPLEFT", LX, y); t:Show(); y = y - 18 end
        if p.scroll then p:SetHeight(-y + 20) end
    end
    kit:OnRefresh(function() pcall(Draw) end)
    ns.OnAltsChanged = function() if kit.frame and kit.frame:IsShown() then kit:Refresh() end end
end
