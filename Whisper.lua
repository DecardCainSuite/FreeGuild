-- Free Guild - invite by whisper keyword (off by default).
--
-- Someone whispers you the keyword set in Rules > Options (the whole message, any case). If they are
-- not in your guild, and you are allowed to invite, a small window offers "Invite <name>".
-- WoW Forever does not let addon code send guild invites, so the invite is one click on that button:
-- it runs /ginvite from a secure macro, the same way the rank buttons run /gpromote. Nothing is sent
-- during combat: requests wait in the window until the fight ends.
--
-- Limits: one handling per player per minute, at most 10 waiting requests, the optional reply is sent
-- once per request, and only to whispers from players who are not in your guild.

local ADDON, ns = ...

local HANDLE_GAP = 60      -- seconds before the same player can trigger a new request
local MAX_QUEUE = 10       -- requests waiting at the same time

local queue = {}           -- { name = "Name" or "Name-Realm" as the event gives it, key = short name }
local lastSeen = {}        -- [short name] = GetTime() of the last whisper that matched the keyword
local offered               -- the request the macro of the button last offered (dropped after the click)
local popup, inviteBtn, titleFS, nameFS, moreFS, skipBtn

local function Now() return GetTime and GetTime() or 0 end
local function Trim(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end

-- Settings live in FreeGuildDB (all guilds of this account): { keyword, reply, replyText }.
-- keyword "" = feature off.
function ns.InviteCfg()
    local d = ns.GetDB and ns.GetDB()
    if not d then return nil end
    d.invite = d.invite or {}
    local c = d.invite
    if c.keyword == nil then c.keyword = "" end
    if c.reply == nil then c.reply = false end
    if c.replyText == nil then c.replyText = "Thanks for asking! I am sending you a guild invitation now." end
    return c
end

-- May this character invite someone to the guild right now? (the server checks again on the click)
function ns.CanInviteToGuild()
    if not IsInGuild() then return false end
    if C_GuildInfo and type(C_GuildInfo.CanInvite) == "function" then
        local ok, v = pcall(C_GuildInfo.CanInvite)
        if ok then return v and true or false end
    end
    if type(CanGuildInvite) == "function" then
        local ok, v = pcall(CanGuildInvite)
        return ok and v and true or false
    end
    return false
end

local function InRoster(sender)
    local short = ns.Short(sender)
    for _, m in ipairs(ns.members) do
        if m.name == sender or m.short == short then return true end
    end
    return false
end

-- ------------------------------------------------------------ the window
local function Refresh()
    if not popup then return end
    -- in combat the window keeps its state: its button refuses clicks anyway (PreClick)
    if InCombatLockdown() then return end
    local head = queue[1]
    if not head then popup:Hide(); return end
    nameFS:SetText("Invite " .. head.name)
    moreFS:SetText(#queue > 1 and ("+ " .. (#queue - 1) .. " more waiting") or "")
    popup:Show()
end

-- the macro of the secure button, read at click time (PreClick): the first waiting request
local function NextMacro()
    local head = queue[1]
    if not head then offered = nil; return "" end
    offered = head
    return "/ginvite " .. head.name
end

local function DropOffered()
    if not offered then return end
    for i, q in ipairs(queue) do
        if q == offered then table.remove(queue, i); break end
    end
    offered = nil
end

local function BuildPopup()
    if popup then return end
    popup = CreateFrame("Frame", "FreeGuildInvitePopup", UIParent)
    popup:SetSize(300, 96)
    popup:SetPoint("CENTER", UIParent, "CENTER", 0, 220)
    popup:SetFrameStrata("DIALOG")
    popup:SetMovable(true)
    popup:EnableMouse(true)
    popup:RegisterForDrag("LeftButton")
    popup:SetScript("OnDragStart", function(self) self:StartMoving() end)
    popup:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    popup:Hide()
    popup.bg = popup:CreateTexture(nil, "BACKGROUND")
    popup.bg:SetAllPoints()
    popup.bg:SetColorTexture(0.098, 0.104, 0.118, 0.97)

    titleFS = popup:CreateFontString(nil, "OVERLAY")
    titleFS:SetFont("Fonts\\ARIALN.TTF", 11, "")
    titleFS:SetPoint("TOPLEFT", 12, -10)
    titleFS:SetTextColor(1, 0.54, 0.24)
    titleFS:SetText("GUILD INVITE REQUEST")

    nameFS = popup:CreateFontString(nil, "OVERLAY")
    nameFS:SetFont("Fonts\\ARIALN.TTF", 14, "")
    nameFS:SetPoint("TOPLEFT", 12, -30)
    nameFS:SetTextColor(0.93, 0.94, 0.96)

    moreFS = popup:CreateFontString(nil, "OVERLAY")
    moreFS:SetFont("Fonts\\ARIALN.TTF", 11, "")
    moreFS:SetPoint("TOPLEFT", 12, -50)
    moreFS:SetTextColor(0.5, 0.515, 0.56)

    -- secure button: the click runs /ginvite with the first waiting name (the game's own rule applies)
    inviteBtn = ns.MakeMacroButton("FreeGuildWhisperInviteButton", popup, NextMacro)
    inviteBtn:SetSize(180, 26)
    inviteBtn:SetPoint("BOTTOMLEFT", popup, "BOTTOMLEFT", 12, 10)
    inviteBtn.bg = inviteBtn:CreateTexture(nil, "BACKGROUND")
    inviteBtn.bg:SetAllPoints()
    inviteBtn.bg:SetColorTexture(0.145, 0.151, 0.170, 1)
    inviteBtn.label = inviteBtn:CreateFontString(nil, "OVERLAY")
    inviteBtn.label:SetFont("Fonts\\ARIALN.TTF", 13, "")
    inviteBtn.label:SetPoint("CENTER")
    inviteBtn.label:SetText("Invite to the guild")
    inviteBtn.label:SetTextColor(1, 0.54, 0.24)
    inviteBtn:HookScript("PostClick", function()
        DropOffered()
        Refresh()
    end)

    skipBtn = CreateFrame("Button", nil, popup)
    skipBtn:SetSize(84, 26)
    skipBtn:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -12, 10)
    skipBtn.bg = skipBtn:CreateTexture(nil, "BACKGROUND")
    skipBtn.bg:SetAllPoints()
    skipBtn.bg:SetColorTexture(0.145, 0.151, 0.170, 1)
    skipBtn.label = skipBtn:CreateFontString(nil, "OVERLAY")
    skipBtn.label:SetFont("Fonts\\ARIALN.TTF", 13, "")
    skipBtn.label:SetPoint("CENTER")
    skipBtn.label:SetText("Skip")
    skipBtn.label:SetTextColor(0.7, 0.712, 0.75)
    skipBtn:SetScript("OnClick", function()
        if InCombatLockdown() then ns.Print("skip after combat."); return end
        if queue[1] then table.remove(queue, 1) end
        Refresh()
    end)
end

-- ------------------------------------------------------------ whispers
local function OnWhisper(text, sender)
    local cfg = ns.InviteCfg()
    if not cfg then return end
    local kw = string.lower(Trim(cfg.keyword))
    if kw == "" then return end                       -- feature off
    if not sender or sender == "" then return end
    if string.lower(Trim(text)) ~= kw then return end  -- the whole message must be the keyword
    local me = UnitName and UnitName("player")
    if me and ns.Short(sender) == me then return end
    if not IsInGuild() or not ns.CanInviteToGuild() then return end
    if #ns.members == 0 then
        ns.Print("keyword from " .. sender .. " ignored: the guild roster is not loaded yet, ask again in a moment.")
        ns.RequestRoster()
        return
    end
    if InRoster(sender) then return end                -- already in the guild

    local key = ns.Short(sender)
    local t = Now()
    if lastSeen[key] and t - lastSeen[key] < HANDLE_GAP then return end
    lastSeen[key] = t
    for _, q in ipairs(queue) do if q.key == key then return end end
    if #queue >= MAX_QUEUE then
        ns.Print("keyword from " .. sender .. " ignored: " .. MAX_QUEUE .. " requests are already waiting.")
        return
    end
    queue[#queue + 1] = { name = sender, key = key }

    if cfg.reply and Trim(cfg.replyText) ~= "" then
        pcall(SendChatMessage, cfg.replyText, "WHISPER", nil, sender)
    end

    if InCombatLockdown() then
        ns.Print(sender .. " asked for a guild invite. The button appears after combat.")
    else
        ns.Print(sender .. " asked for a guild invite: use the window to send it.")
    end
    Refresh()
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
pcall(ev.RegisterEvent, ev, "CHAT_MSG_WHISPER")
ev:SetScript("OnEvent", function(_, event, text, sender)
    if event == "PLAYER_LOGIN" then
        BuildPopup()
    elseif event == "PLAYER_REGEN_ENABLED" then
        Refresh()
    elseif event == "CHAT_MSG_WHISPER" then
        OnWhisper(text, sender)
    end
end)
