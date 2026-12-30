--[[ LibFreeUI-1.0
     The look of the Free addons' option windows (graphite + ember), as one small kit:
     window with header, optional cards, tabs and footer; two responsive columns; switches, segmented
     choices, sliders with a free value box, dropdowns, text boxes, buttons. Opens inside Free Hub when
     it is installed.

     local kit = LibStub("LibFreeUI-1.0"):New({ name = "FreeGuildOptions", title = "Free Guild", sub = "Guild ranks",
                                                 icon = path, w = 860, h = 640, addon = "FreeGuild" })
]]
local MAJOR, MINOR = "LibFreeUI-1.0", 10   -- 10: rows of an open list always above the list, which takes their clicks if they do not get the mouse; 9: open lists take the clicks again inside Free Hub; 8: narrow windows (kit:MinWidth), tight rows, label column cut to its longest label, open lists never clipped by Free Hub; 7: windows closed at the start of a fight, reopened after it; 6: side navigation (o.nav), page builder (kit:Column), aligned label column
-- 5: SliderRow follows its number box while typing, commits on focus loss
local lib = LibStub and LibStub:NewLibrary(MAJOR, MINOR)
if not lib then return end

local WHITE = "Interface\\Buttons\\WHITE8x8"
local FONT = "Fonts\\ARIALN.TTF"

lib.C = {
    bg       = { 0.070, 0.074, 0.085, 0.97 },
    panel    = { 0.098, 0.104, 0.118, 1 },
    control  = { 0.145, 0.151, 0.170, 1 },
    hover    = { 0.190, 0.197, 0.222, 1 },
    text     = { 0.930, 0.937, 0.955, 1 },
    dim      = { 0.700, 0.712, 0.750, 1 },
    muted    = { 0.500, 0.515, 0.560, 1 },
    accent   = { 1.000, 0.540, 0.240, 1 },
    accentHi = { 1.000, 0.640, 0.380, 1 },
    onAccent = { 0.100, 0.050, 0.020, 1 },
    good     = { 0.450, 0.850, 0.500, 1 },
    bad      = { 1.000, 0.420, 0.380, 1 },
}
local C = lib.C

local Kit = {}
Kit.__index = Kit

function lib:New(o)
    local k = setmetatable({}, Kit)
    k.o = o
    k.W, k.H = o.w or 760, o.h or 600
    k.PAD, k.GAP = 18, 40
    -- o.nav: a side list of pages (groups of { key, label }) instead of tabs; the pages get the width left of it
    k.NAVW = o.nav and (o.navW or 176) or 0
    k.COLW = (k.W - k.NAVW - 2 * k.PAD - k.GAP) / 2
    k.LX, k.RX = k.PAD, k.PAD + k.COLW + k.GAP
    k.ROW = o.row or 36
    k.media = o.media or ("Interface\\AddOns\\" .. (o.addon or "") .. "\\Media\\")
    k.refreshers, k.flow, k.onResize = {}, {}, {}
    k.C = C
    return k
end

function Kit:OnRefresh(fn) self.refreshers[#self.refreshers + 1] = fn end
function Kit:Refresh()
    if self.frame and self.frame:IsShown() then for _, fn in ipairs(self.refreshers) do fn() end; self:TellHub() end
end
-- 8: another page can need another width: Free Hub gives it, with a scroll bar when its window is narrower
function Kit:TellHub()
    if self.frame and self.frame.fhEmbedded and FreeHub and FreeHub.Relayout then FreeHub:Relayout() end
end

-- ------------------------------------------------------------ widths (8)
-- PAGE_MIN: the narrowest page of rows; ROW_MAX: rows stop there in a wide window, so a switch stays near its label;
-- LIST_MAX: the same for a page that holds lines of its own (Column:Custom); LABEL_MIN / LABEL_MAX: the label column, as wide as its longest label
local PAGE_MIN, ROW_MAX, LIST_MAX, LABEL_MIN, LABEL_MAX = 400, 480, 640, 90, 210
-- the width of a text in the font of `fs`, whatever width `fs` was given
function lib.TextWidth(fs, text)
    local m = lib.measure
    if not m then
        m = UIParent:CreateFontString(nil, "ARTWORK"); m:Hide()
        lib.measure = m
    end
    local p, size, flags = fs:GetFont()
    if p then m:SetFont(p, size, flags or "") else lib.SetFont(m, 13) end
    text = text or fs:GetText() or ""
    m:SetText(text)
    local w = m:GetStringWidth() or 0
    if w <= 0 and text ~= "" then w = #text * 0.45 * (size or 13) end     -- not measured yet by the game
    return w
end
local function PageOf(f)
    local n = 0
    while f and n < 20 do
        if f.fhPage then return f end
        f = f.GetParent and f:GetParent() or nil
        n = n + 1
    end
end
-- pages of rows know their width; the others (tables, two columns) keep the one they were drawn for
function Kit:PageNeed(page, full)
    if not page then return full end
    if page.fhSub then return page.fhSub.width + self:PageNeed(page.fhSub.pages[page.fhSub.active], full - page.fhSub.width) end
    if not page.fhCols or page.fhFlow then return full end
    local w = PAGE_MIN
    for _, c in ipairs(page.fhCols) do w = math.max(w, c:NeedWidth()) end
    return w
end
-- the narrowest this window can be on its current page. o.minW forces it, o.footW: room for the footer's buttons
function Kit:MinWidth()
    if self.o.minW then return self.o.minW end
    local w = self.NAVW + self:PageNeed(self.pages and self.pages[self.activeTab], self.W - self.NAVW)
    return math.ceil(math.min(self.W, math.max(w, self.headNeed or 0, self.o.footW or 320)))
end
-- the side list is as wide as its longest name
function Kit:NavWidth(nav)
    local fs, w = self.frame:CreateFontString(nil, "ARTWORK"), 0
    lib.SetFont(fs, 13); fs:Hide()
    for _, g in ipairs(nav) do for _, it in ipairs(g[2]) do w = math.max(w, lib.TextWidth(fs, it[2])) end end
    return math.max(112, math.min(176, math.ceil(w * 1.06) + 32))
end
function Kit:Y(i) return -22 - (i - 1) * self.ROW end

-- point: anchor of the element at (x, y) from the parent's top-left. right: x is a right edge. width: stretched.
function Kit:Flow(obj, point, x, y, width, right)
    if self.noFlow then return end   -- the page builder anchors its rows to both edges itself
    local pg = PageOf(obj); if pg then pg.fhFlow = true end
    self.flow[#self.flow + 1] = { o = obj, p = point, x = x, y = y, w = width, right = right }
end
function Kit:Reflow(width)
    local real = width or self.W
    width = math.max(self.W, real)
    local colW = (width - self.NAVW - 2 * self.PAD - self.GAP) / 2
    local dC = colW - self.COLW
    local rx = self.PAD + colW + self.GAP
    for _, e in ipairs(self.flow) do
        if e.p then
            local x = e.x
            if x >= self.RX - 1 then x = x - self.RX + rx end
            if e.right then x = x + dC end
            e.o:SetPoint(e.p, e.o:GetParent(), "TOPLEFT", x, e.y)
        end
        if e.w and e.w >= 100 then e.o:SetWidth(e.w + dC) end
    end
    for _, fn in ipairs(self.onResize) do fn(real) end
end

-- ------------------------------------------------------------ primitives
function lib.SetFont(obj, size, flags)
    obj:SetFont(FONT, size, flags or "")
    if not obj:GetFont() then obj:SetFont(STANDARD_TEXT_FONT, size, flags or "") end
end
-- Font path of a dropdown item (item.font = path, or item.fontKey through LibFreeMedia); nil when none
local function ItemFont(it)
    if not it then return nil end
    if it.font then return it.font end
    if it.fontKey then
        local LFM = LibStub and LibStub("LibFreeMedia-1.0", true)
        if LFM then
            local ok, p = pcall(LFM.FontPath, LFM, it.fontKey)
            if ok then return p end
        end
    end
end
-- sets the preview font on a font string, or restores the default one
local function PaintFont(fs, it, size)
    local p = ItemFont(it)
    if p then
        local ok, res = pcall(fs.SetFont, fs, p, size, "")
        if ok and res ~= false then return end
    end
    lib.SetFont(fs, size)
end
function Kit:Text(parent, size, color, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    lib.SetFont(fs, size)
    fs:SetTextColor(unpack(color or C.text))
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(true)
    return fs
end
function Kit:Fill(parent, color, layer, sub)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
    t:SetTexture(WHITE)
    t:SetVertexColor(unpack(color))
    return t
end
function Kit:Border(f, alpha, layer)
    f.edges = {}
    for i, p in ipairs({ { "TOPLEFT", "TOPRIGHT", "h" }, { "BOTTOMLEFT", "BOTTOMRIGHT", "h" },
                         { "TOPLEFT", "BOTTOMLEFT", "v" }, { "TOPRIGHT", "BOTTOMRIGHT", "v" } }) do
        local e = f:CreateTexture(nil, layer or "BORDER")
        e:SetTexture(WHITE)
        e:SetVertexColor(1, 1, 1, alpha or 0.07)
        e:SetPoint(p[1]); e:SetPoint(p[2])
        if p[3] == "h" then e:SetHeight(1) else e:SetWidth(1) end
        f.edges[i] = e
    end
end
function Kit:BorderColor(f, r, g, b, a) for _, e in ipairs(f.edges or {}) do e:SetVertexColor(r, g, b, a) end end

function Kit:Label(parent, text, x, y)
    local fs = self:Text(parent, 13, C.text)
    fs:SetPoint("TOPLEFT", x, y)
    self:Flow(fs, "TOPLEFT", x, y)
    fs:SetText(text)
    return fs
end
function Kit:Hint(parent, text, x, y, width)
    local fs = self:Text(parent, 11, C.muted)
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetWidth(width)
    self:Flow(fs, "TOPLEFT", x, y, width)
    fs:SetText(text or "")
    return fs
end
function Kit:Caption(parent, text, x, y)
    local fs = self:Text(parent, 11, C.accent)
    fs:SetPoint("TOPLEFT", x, y)
    self:Flow(fs, "TOPLEFT", x, y)
    fs:SetText(text:upper())
    return fs
end

function Kit:Button(parent, label, width, primary, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 28)
    b.bg = self:Fill(b, primary and C.accent or C.control)
    b.bg:SetAllPoints()
    if not primary then self:Border(b, 0.08) end
    b.label = self:Text(b, 13, primary and C.onAccent or C.text)
    b.label:SetPoint("CENTER")
    b.label:SetText(label)
    b.primary = primary
    b:SetScript("OnEnter", function(s) if s:IsEnabled() then s.bg:SetVertexColor(unpack(primary and C.accentHi or C.hover)) end
        if s.tip then GameTooltip:SetOwner(s, "ANCHOR_TOP"); GameTooltip:AddLine(s.tip, 1, 1, 1, true); GameTooltip:Show() end end)
    b:SetScript("OnLeave", function(s) s.bg:SetVertexColor(unpack(primary and C.accent or C.control)); if s.tip then GameTooltip:Hide() end end)
    b:SetScript("OnClick", onClick)
    hooksecurefunc(b, "SetEnabled", function(s, on) s:SetAlpha(on and 1 or 0.4) end)
    return b
end

function Kit:Switch(parent, get, set)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(34, 18)
    local CIRCLE = self.o.circle
    local function cap(left)
        local t = b:CreateTexture(nil, "ARTWORK")
        if CIRCLE then t:SetTexture(CIRCLE); t:SetTexCoord(left and 0 or 0.5, left and 0.5 or 1, 0, 1) else t:SetTexture(WHITE) end
        t:SetSize(9, 18)
        t:SetPoint(left and "LEFT" or "RIGHT")
        return t
    end
    local l, r = cap(true), cap(false)
    local m = b:CreateTexture(nil, "ARTWORK"); m:SetTexture(WHITE)
    m:SetPoint("TOPLEFT", l, "TOPRIGHT"); m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")
    local knob = b:CreateTexture(nil, "OVERLAY"); knob:SetTexture(CIRCLE or WHITE); knob:SetSize(14, 14)
    local function paint(on)
        local col = on and C.accent or C.control
        l:SetVertexColor(unpack(col)); r:SetVertexColor(unpack(col)); m:SetVertexColor(unpack(col))
        knob:ClearAllPoints()
        if on then knob:SetPoint("RIGHT", -2, 0); knob:SetVertexColor(unpack(C.onAccent))
        else knob:SetPoint("LEFT", 2, 0); knob:SetVertexColor(unpack(C.dim)) end
    end
    b:SetScript("OnClick", function() set(not get()); paint(get() and true or false) end)
    self:OnRefresh(function() paint(get() and true or false) end)
    return b
end
function Kit:SwitchRow(parent, text, x, y, width, get, set)
    local lbl = self:Label(parent, text, x, y - 2)
    local s = self:Switch(parent, get, set)
    s:SetPoint("TOPRIGHT", parent, "TOPLEFT", x + width, y)
    self:Flow(s, "TOPRIGHT", x + width, y, nil, true)
    s.labelFS = lbl
    return s
end

function Kit:Segmented(parent, items, x, y, width, get, set, height)
    height = height or 26
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, height)
    f:SetPoint("TOPLEFT", x, y)
    self:Flow(f, "TOPLEFT", x, y, width)
    local bg = self:Fill(f, C.control); bg:SetAllPoints()
    local buttons = {}
    local function layout()
        local w = (f:GetWidth() or width) / #items
        if not w or w <= 0 then w = width / #items end
        for i, b in ipairs(buttons) do
            b:SetSize(w - 2, height - 4)
            b:SetPoint("LEFT", 1 + (i - 1) * w, 0)
        end
    end
    f:SetScript("OnSizeChanged", layout)
    for i, it in ipairs(items) do
        local b = CreateFrame("Button", nil, f)
        b.sel = self:Fill(b, C.accent, "ARTWORK"); b.sel:SetAllPoints()
        b.hl = self:Fill(b, { 1, 1, 1, 0.05 }, "ARTWORK", 1); b.hl:SetAllPoints(); b.hl:Hide()
        b.label = self:Text(b, 12, C.dim); b.label:SetPoint("CENTER"); b.label:SetText(it[2])
        b:SetScript("OnEnter", function(s) s.hl:Show() end)
        b:SetScript("OnLeave", function(s) s.hl:Hide() end)
        b:SetScript("OnClick", function() set(it[1]) end)
        b.value = it[1]
        buttons[i] = b
    end
    layout()
    self:OnRefresh(function()
        local v = get()
        for _, b in ipairs(buttons) do
            local on = (b.value == v)
            b.sel:SetShown(on)
            b.label:SetTextColor(unpack(on and C.onAccent or C.dim))
        end
    end)
    return f
end

function Kit:InputBox(parent, width, height)
    local eb = CreateFrame("EditBox", nil, parent)
    eb:SetSize(width, height or 24)
    eb:SetAutoFocus(false)
    eb:SetTextInsets(6, 6, 0, 0)
    lib.SetFont(eb, 13)
    eb:SetTextColor(unpack(C.text))
    local bg = self:Fill(eb, C.control); bg:SetAllPoints()
    self:Border(eb, 0.08)
    local kit = self
    eb:SetScript("OnEditFocusGained", function(s) kit:BorderColor(s, C.accent[1], C.accent[2], C.accent[3], 0.9); s:HighlightText() end)
    eb:SetScript("OnEditFocusLost", function(s) kit:BorderColor(s, 1, 1, 1, 0.08); s:HighlightText(0, 0) end)
    eb:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
    return eb
end

function lib.num(text)
    local t = tostring(text or ""):gsub(",", ".")
    t = t:gsub("[^%d%.%-]", "")
    return tonumber(t)
end
function lib.fmtNum(v)
    v = tonumber(v) or 0
    if math.floor(v) == v then return tostring(v) end
    local s = string.format("%.2f", v):gsub("0+$", "")
    s = s:gsub("%.$", "")
    return s
end

-- the label column of a row: every control of a column starts at the same x (6: was 110 px for sliders,
-- 120 for dropdowns, so long labels ran under the controls)
function Kit:LW(width) return math.floor(math.max(130, math.min(200, width * 0.42))) end
-- a label cut to its column, with the whole text in a tooltip when it does not fit
function Kit:FitLabel(fs, w)
    fs:SetWidth(w); fs:SetWordWrap(false)
    if (fs:GetStringWidth() or 0) > w + 1 then
        local hit = CreateFrame("Frame", nil, fs:GetParent())
        hit:SetAllPoints(fs); hit:EnableMouse(true)
        hit:SetScript("OnEnter", function(s) GameTooltip:SetOwner(s, "ANCHOR_TOP"); GameTooltip:AddLine(fs:GetText() or "", 1, 1, 1, true); GameTooltip:Show() end)
        hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
end

-- o = { lo, hi, step, min, max (hard limits for typed values, optional) }
function Kit:SliderRow(parent, text, x, y, width, get, set, o)
    local lw = self:LW(width)
    local lbl = self:Label(parent, text, x, y - 5)
    self:FitLabel(lbl, lw - 12)
    local box = self:InputBox(parent, 64)
    box:SetJustifyH("CENTER")
    box:SetPoint("TOPRIGHT", parent, "TOPLEFT", x + width, y)
    self:Flow(box, "TOPRIGHT", x + width, y, nil, true)
    local s = CreateFrame("Slider", nil, parent)
    s:SetOrientation("HORIZONTAL")
    -- s:SetSize(width - 110 - 64 - 12, 18)
    -- self:Flow(s, nil, 0, 0, width - 110 - 64 - 12)
    s:SetSize(width - lw - 64 - 12, 18)
    self:Flow(s, nil, 0, 0, width - lw - 64 - 12)
    s:SetPoint("RIGHT", box, "LEFT", -12, 0)
    s:SetMinMaxValues(o.lo, o.hi)
    s:SetValueStep(o.step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    s:EnableMouseWheel(true)
    local track = self:Fill(s, { 1, 1, 1, 0.10 }); track:SetHeight(4); track:SetPoint("LEFT"); track:SetPoint("RIGHT")
    local fill = self:Fill(s, C.accent, "ARTWORK"); fill:SetHeight(4); fill:SetPoint("LEFT")
    s:SetThumbTexture(WHITE)
    local thumb = s:GetThumbTexture()
    thumb:SetSize(6, 16)
    thumb:SetVertexColor(unpack(C.text))
    local function clamp(v)
        if o.min and v < o.min then v = o.min end
        if o.max and v > o.max then v = o.max end
        return v
    end
    local updating = false
    local function paint(v)
        local frac = (math.max(o.lo, math.min(o.hi, v)) - o.lo) / (o.hi - o.lo)
        fill:SetWidth(math.max(0.01, frac * (s:GetWidth() or 1)))
    end
    s:SetScript("OnSizeChanged", function() paint(tonumber(get()) or o.lo) end)
    s:SetScript("OnValueChanged", function(_, v)
        paint(v)
        if updating then return end
        v = math.floor(v / o.step + 0.5) * o.step
        set(clamp(v))
        if box and not box:HasFocus() then box:SetText(lib.fmtNum(clamp(v))) end
    end)
    s:SetScript("OnMouseWheel", function(_, d)
        local v = (tonumber(get()) or 0) + d * o.step * (IsShiftKeyDown() and 10 or 1)
        set(clamp(v))
        if self.Refresh then self:Refresh() end   -- setters do not always refresh (Free Threat): redraw here
    end)
    s:SetScript("OnEnter", function() thumb:SetVertexColor(unpack(C.accent)) end)
    s:SetScript("OnLeave", function() thumb:SetVertexColor(unpack(C.text)) end)
    local kit = self
    box:SetScript("OnEnterPressed", function(b)
        local v = lib.num(b:GetText())
        if v ~= nil then set(clamp(v)) end
        b.cancel = true          -- the focus loss below must not set it a second time
        b:ClearFocus()
        kit:Refresh()            -- setters do not always refresh: the slider and the box show the kept value
    end)
    box:SetScript("OnEscapePressed", function(b) b.cancel = true; b:ClearFocus(); kit:Refresh() end)
    -- typing moves the slider at once (nothing is saved yet: "2" on the way to "240" must not resize anything)
    box:SetScript("OnTextChanged", function(b, userInput)
        if not userInput then return end      -- SetText from a refresh fires this too, later
        local v = lib.num(b:GetText())
        if v == nil then return end
        updating = true
        s:SetValue(math.max(o.lo, math.min(o.hi, clamp(v))))
        updating = false
        paint(clamp(v))
    end)
    box:HookScript("OnEditFocusGained", function(b) b.cancel = nil end)
    -- leaving the box (click elsewhere, Tab) keeps what was typed, like Enter
    box:HookScript("OnEditFocusLost", function(b)
        if b.cancel then b.cancel = nil; return end
        local v = lib.num(b:GetText())
        if v ~= nil and v ~= tonumber(get()) then set(clamp(v)) end
        kit:Refresh()
    end)
    self:OnRefresh(function()
        local v = tonumber(get()) or o.lo
        updating = true
        s:SetValue(math.max(o.lo, math.min(o.hi, v)))
        updating = false
        paint(v)
        if not box:HasFocus() then box:SetText(lib.fmtNum(v)) end
    end)
    return s, box, lbl
end

-- 9: an open list goes under its button, or above it when Free Hub clips the options and there is more room there
function lib.PlaceList(list, b)
    local clip = list:GetParent()
    while clip and not (clip.DoesClipChildren and clip:DoesClipChildren()) do clip = clip.GetParent and clip:GetParent() or nil end
    local up = false
    if clip then
        local top, bottom, ct, cb = b:GetTop(), b:GetBottom(), clip:GetTop(), clip:GetBottom()
        if top and bottom and ct and cb then up = bottom - cb < list:GetHeight() + 2 and ct - top > bottom - cb end
    end
    list:ClearAllPoints()
    if up then list:SetPoint("BOTTOMLEFT", b, "TOPLEFT", 0, 2) else list:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -2) end
end

-- 10: the rows of an open list are put above the list itself at each opening. After a while in game the rows
-- still showed but the list took the mouse in their place (measured: list on top, level 104), as it does when both are
-- on the same level; what moves the rows down is not known. lib.ListMouse is the safety net: when the list
-- itself gets the mouse, it lights and clicks the row under the cursor.
function lib.RaiseList(list, rows, level)
    list:SetFrameStrata("FULLSCREEN_DIALOG")
    list:SetFrameLevel(level)
    for _, r in ipairs(rows) do
        r:SetFrameStrata("FULLSCREEN_DIALOG")
        r:SetFrameLevel(level + 2)
        r:EnableMouse(true)
    end
end
function lib.ListMouse(list, rows)
    local function light(r, on)
        if r.hl then r.hl:SetShown(on) elseif r.LockHighlight then if on then r:LockHighlight() else r:UnlockHighlight() end end
    end
    local function hover() for _, r in ipairs(rows) do light(r, r:IsShown() and not r.isSep and r:IsMouseOver() or false) end end
    local function stop() list:SetScript("OnUpdate", nil); for _, r in ipairs(rows) do light(r, false) end end
    list:SetScript("OnEnter", function() list:SetScript("OnUpdate", hover) end)
    list:SetScript("OnLeave", stop)
    list:HookScript("OnHide", stop)
    list:SetScript("OnMouseUp", function(_, button)
        if button ~= "LeftButton" then return end
        for _, r in ipairs(rows) do
            if r:IsShown() and r:IsMouseOver() then r:GetScript("OnClick")(r, button); return end
        end
    end)
end

-- items: { { key=, label= }, ... } or a function returning that. labelW: width of the label (0 = no label)
function Kit:Dropdown(parent, text, x, y, width, getItems, get, set, labelW)
    if type(getItems) ~= "function" then local items = getItems; getItems = function() return items end end
    -- labelW = labelW or (text and 120 or 0)
    labelW = labelW or (text and self:LW(width) or 0)
    local lbl
    if text then lbl = self:Label(parent, text, x, y - 5); if labelW > 12 then self:FitLabel(lbl, labelW - 12) end end
    local kit = self
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width - labelW, 26)
    b:SetPoint("TOPRIGHT", parent, "TOPLEFT", x + width, y)
    self:Flow(b, "TOPRIGHT", x + width, y, width - labelW, true)
    local bg = self:Fill(b, C.control); bg:SetAllPoints()
    self:Border(b, 0.08)
    -- item.texture: the closed box and the row show the texture behind the name (as Free Swing's bar textures)
    local prev = b:CreateTexture(nil, "ARTWORK"); prev:SetPoint("TOPLEFT", 1, -1); prev:SetPoint("BOTTOMRIGHT", -22, 1); prev:SetAlpha(0.35); prev:Hide()
    local val = self:Text(b, 13, C.text); val:SetPoint("LEFT", 8, 0); val:SetPoint("RIGHT", -24, 0); val:SetWordWrap(false)
    local arrow = self:Text(b, 12, C.dim); arrow:SetPoint("RIGHT", -8, 0); arrow:SetText("v")
    b:SetScript("OnEnter", function() bg:SetVertexColor(unpack(C.hover)) end)
    b:SetScript("OnLeave", function() bg:SetVertexColor(unpack(C.control)) end)
    local list = CreateFrame("Frame", nil, self.frame or parent)
    list:SetFrameStrata("FULLSCREEN_DIALOG")
    list:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -2)
    list:EnableMouse(true)
    list:EnableMouseWheel(true)
    list:Hide()
    local lbg = self:Fill(list, { 0.11, 0.115, 0.13, 1 }); lbg:SetAllPoints()
    self:Border(list, 0.12)
    local ROWS, RH = 12, 22
    local rows, offset = {}, 0
    -- slim scroll bar, shown only when there are more items than rows (the list scrolls with the mouse wheel)
    local track = self:Fill(list, { 1, 1, 1, 0.06 }, "OVERLAY"); track:SetWidth(4); track:SetPoint("TOPRIGHT", -2, -2); track:SetPoint("BOTTOMRIGHT", -2, 2)
    local thumb = self:Fill(list, C.accent, "OVERLAY", 2); thumb:SetWidth(4)
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, list)
        r:SetHeight(RH)
        r:SetPoint("TOPLEFT", 1, -1 - (i - 1) * RH); r:SetPoint("TOPRIGHT", -1, -1 - (i - 1) * RH)
        r.hl = self:Fill(r, { 1, 1, 1, 0.08 }, "ARTWORK", 2); r.hl:SetAllPoints(); r.hl:Hide()
        r.tex = r:CreateTexture(nil, "ARTWORK", nil, 0); r.tex:SetPoint("TOPLEFT", 2, -2); r.tex:SetPoint("BOTTOMRIGHT", -8, 2); r.tex:SetAlpha(0.45); r.tex:Hide()
        r.text = self:Text(r, 12, C.text); r.text:SetPoint("LEFT", 8, 0); r.text:SetPoint("RIGHT", -8, 0); r.text:SetWordWrap(false)
        -- item.check = true/false: a check box (filled orange when on); item.sep = a separator line
        r.box = self:Fill(r, C.control, "ARTWORK", 1); r.box:SetSize(12, 12); r.box:SetPoint("LEFT", 8, 0); r.box:Hide()
        r.sep = self:Fill(r, { 1, 1, 1, 0.12 }, "ARTWORK", 1); r.sep:SetHeight(1); r.sep:SetPoint("LEFT", 6, 0); r.sep:SetPoint("RIGHT", -10, 0); r.sep:Hide()
        r:SetScript("OnEnter", function(s) if not s.isSep then s.hl:Show() end end)
        r:SetScript("OnLeave", function(s) s.hl:Hide() end)
        -- item.keepOpen: the list stays open after a click (multi-select)
        r:SetScript("OnClick", function(s)
            if s.isSep then return end
            if s.keepOpen then
                if s.key ~= nil then set(s.key) end
                if list.render then list.render() end
                if kit.Refresh then kit:Refresh() end
                return
            end
            list:Hide(); lib.openList = nil; if s.key ~= nil then set(s.key) end
        end)
        rows[i] = r
    end
    local function render()
        local items = getItems()
        offset = math.max(0, math.min(offset, #items - ROWS))
        list:SetHeight(math.min(ROWS, #items) * RH + 2)
        if #items > ROWS then
            local h = ROWS * RH - 2
            local th = math.max(16, h * ROWS / #items)
            thumb:SetHeight(th); thumb:ClearAllPoints()
            thumb:SetPoint("TOPRIGHT", list, "TOPRIGHT", -2, -2 - (h - th) * offset / (#items - ROWS))
            track:Show(); thumb:Show()
        else
            track:Hide(); thumb:Hide()
        end
        for i = 1, ROWS do
            local it = items[i + offset]
            local r = rows[i]
            if it then
                r.key, r.keepOpen, r.isSep = it.key, it.keepOpen and true or false, it.sep and true or false
                PaintFont(r.text, it, 12)
                r.sep:SetShown(r.isSep)
                if it.texture then r.tex:SetTexture(it.texture); r.tex:Show() else r.tex:Hide() end
                r.text:ClearAllPoints(); r.text:SetPoint("RIGHT", -8, 0)
                if it.check ~= nil then
                    r.box:Show(); r.box:SetVertexColor(unpack(it.check and C.accent or C.control))
                    r.text:SetPoint("LEFT", 28, 0)
                else
                    r.box:Hide(); r.text:SetPoint("LEFT", 8, 0)
                end
                r.text:SetText(r.isSep and "" or (it.label or ""))
                r.text:SetTextColor(unpack(((it.check == nil) and it.key == get()) and C.accent or (it.color or C.text)))
                r:Show()
            else
                r.key = nil
                r:Hide()
            end
        end
    end
    list.render = render
    lib.ListMouse(list, rows)
    list:SetScript("OnMouseWheel", function(_, d) offset = offset - d * 3; render() end)
    b:SetScript("OnClick", function()
        if list:IsShown() then list:Hide(); lib.openList = nil; return end
        if lib.openList then lib.openList:Hide() end
        local items = getItems()
        offset = 0
        for i, it in ipairs(items) do if it.key == get() then offset = math.max(0, i - 6) end end
        list:SetWidth(b:GetWidth() or (width - labelW))
        -- 9: the list stays a child of this window. 8 gave it to Free Hub's window (to escape its clipping), but the game
        -- never gives the mouse to a frame outside a top-level window over that window, whatever its strata or level.
        lib.RaiseList(list, rows, ((kit.frame and kit.frame:GetFrameLevel()) or 1) + 100)
        render()
        lib.PlaceList(list, b)
        list:Show(); lib.openList = list
    end)
    b.placeholder = ""
    self:OnRefresh(function()
        local cur = get()
        local label, sel
        for _, it in ipairs(getItems()) do if it.key == cur then label = it.label; sel = it end end
        PaintFont(val, sel, 13)
        if sel and sel.texture then prev:SetTexture(sel.texture); prev:Show() else prev:Hide() end
        val:SetText(label or (cur ~= nil and tostring(cur)) or b.placeholder)
    end)
    b.labelFS = lbl
    b.list = list
    return b
end

-- Font picker: every row (and the closed box) shows its name in its own font. Needs LibFreeMedia-1.0 (falls back to game fonts).
function Kit:FontDropdown(parent, text, x, y, width, get, set, labelW)
    local function items()
        local LFM = LibStub and LibStub("LibFreeMedia-1.0", true)
        local out = {}
        local list = LFM and LFM:ListFonts()
        if list then
            for i, f in ipairs(list) do out[i] = { key = f.key, label = f.label, font = f.path } end
        else
            out = { { key = "ARIALN", label = "Arial Narrow", font = "Fonts\\ARIALN.TTF" }, { key = "FRIZQT", label = "Friz Quadrata", font = "Fonts\\FRIZQT__.TTF" },
                    { key = "MORPHEUS", label = "Morpheus", font = "Fonts\\MORPHEUS.TTF" }, { key = "SKURRI", label = "Skurri", font = "Fonts\\SKURRI.TTF" } }
        end
        return out
    end
    return self:Dropdown(parent, text, x, y, width, items, get, set, labelW)
end

-- Outline style picker (Shadow / None / Outline / Thick outline / Pixel outline)
function Kit:OutlineDropdown(parent, text, x, y, width, get, set, labelW)
    local function items()
        local LFM = LibStub and LibStub("LibFreeMedia-1.0", true)
        local src = (LFM and LFM.OUTLINES) or {
            { key = "NONE", label = "Shadow" }, { key = "CLEAN", label = "None" }, { key = "OUTLINE", label = "Outline" },
            { key = "THICKOUTLINE", label = "Thick outline" }, { key = "MONOCHROMEOUTLINE", label = "Pixel outline" } }
        return src
    end
    return self:Dropdown(parent, text, x, y, width, items, get, set, labelW)
end

-- Bar texture picker: every row shows its texture (LibFreeMedia-1.0, LibSharedMedia through it)
function Kit:TextureDropdown(parent, text, x, y, width, get, set, labelW)
    local function items()
        local LFM = LibStub and LibStub("LibFreeMedia-1.0", true)
        local out = {}
        for i, t in ipairs((LFM and LFM.ListTextures and LFM:ListTextures()) or {}) do out[i] = { key = t.key, label = t.label, texture = t.path } end
        if #out == 0 then out[1] = { key = "FLAT", label = "Flat", texture = WHITE } end
        return out
    end
    return self:Dropdown(parent, text, x, y, width, items, get, set, labelW)
end

-- ------------------------------------------------------------ window
-- o.cards  = { { title=, state=function, on=function, onClick=function, selected=function } ... } (optional)
-- o.tabs   = { { "key", "Label" }, ... }
-- returns pages[key], footer
-- 7: a window of the suite open when a fight starts is closed (the game still allows it at that moment, before the
-- lock), then opened again when the fight ends, as ElvUI does. Open in a fight, some of them could no longer be
-- closed (protected buttons inside) and Escape only emptied them. Windows inside Free Hub follow the hub.
-- lib:CombatGuard(frame) for windows not built by this library (Free Hub, Free Unit Frames, Free Bugs...).
lib.combatWindows = lib.combatWindows or setmetatable({}, { __mode = "k" })
lib.combatReopen = lib.combatReopen or {}
function lib:CombatGuard(frame) if frame then lib.combatWindows[frame] = true end end
function lib:OnCombat(event)
    if event == "PLAYER_REGEN_DISABLED" then
        for f in pairs(lib.combatWindows) do
            if f:IsShown() and f:GetParent() == UIParent then lib.combatReopen[f] = true; pcall(f.Hide, f) end
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        for f in pairs(lib.combatReopen) do
            lib.combatReopen[f] = nil
            if f:GetParent() == UIParent then pcall(f.Show, f) end
        end
    end
end
if not lib.combatWatcher then
    lib.combatWatcher = CreateFrame("Frame")
    lib.combatWatcher:RegisterEvent("PLAYER_REGEN_DISABLED")
    lib.combatWatcher:RegisterEvent("PLAYER_REGEN_ENABLED")
    lib.combatWatcher:SetScript("OnEvent", function(_, e) lib:OnCombat(e) end)
end

function Kit:Build()
    local o = self.o
    local kit = self
    local W, H, PAD = self.W, self.H, self.PAD
    local frame = CreateFrame("Frame", o.name, UIParent)
    self.frame = frame
    frame:SetSize(W, H)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    if frame.SetDontSavePosition then frame:SetDontSavePosition(true) end
    if o.name then tinsert(UISpecialFrames, o.name) end
    lib:CombatGuard(frame)
    local shadow = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    frame.fhShadow = shadow
    if o.shadow then shadow:SetTexture(o.shadow) else shadow:SetTexture(WHITE) end
    shadow:SetVertexColor(0, 0, 0, o.shadow and 0.8 or 0.35)
    shadow:SetPoint("TOPLEFT", -36, 36); shadow:SetPoint("BOTTOMRIGHT", 36, -36)
    if not o.shadow then shadow:SetPoint("TOPLEFT", -4, 4); shadow:SetPoint("BOTTOMRIGHT", 4, -4) end
    local bg = self:Fill(frame, C.bg, "BACKGROUND", -6); bg:SetAllPoints()
    self:Border(frame, 0.09)
    local topLine = self:Fill(frame, C.accent, "BORDER", 2); topLine:SetHeight(2); topLine:SetPoint("TOPLEFT"); topLine:SetPoint("TOPRIGHT")

    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT"); header:SetPoint("TOPRIGHT"); header:SetHeight(54)
    header:EnableMouse(true); header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() (frame.fhMover or frame):StartMoving() end)
    header:SetScript("OnDragStop", function() (frame.fhMover or frame):StopMovingOrSizing() end)
    local icon = header:CreateTexture(nil, "ARTWORK"); icon:SetTexture(o.icon); icon:SetSize(32, 32); icon:SetPoint("LEFT", PAD, -1)
    local title = self:Text(header, 17, C.text); title:SetPoint("LEFT", icon, "RIGHT", 10, 7); title:SetText(o.title or "")
    local ver = (C_AddOns and C_AddOns.GetAddOnMetadata and o.addon and C_AddOns.GetAddOnMetadata(o.addon, "Version")) or ""
    local sub = self:Text(header, 11, C.muted); sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
    self.subtitle = sub
    sub:SetWordWrap(false); sub:SetWidth(W - PAD - 42 - 44)
    self.onResize[#self.onResize + 1] = function(width) sub:SetWidth(math.max(60, width - PAD - 42 - 44)) end
    sub:SetText((o.sub or "") .. (ver ~= "" and ("  ·  v" .. ver) or ""))
    if o.subFn then self:OnRefresh(function() sub:SetText((o.sub or "") .. (ver ~= "" and ("  ·  v" .. ver) or "") .. o.subFn()) end) end
    local close = CreateFrame("Button", nil, header); close:SetSize(26, 26); close:SetPoint("RIGHT", -12, 0)
    local x1 = self:Fill(close, C.dim, "ARTWORK"); x1:SetSize(14, 2); x1:SetPoint("CENTER"); x1:SetRotation(math.rad(45))
    local x2 = self:Fill(close, C.dim, "ARTWORK"); x2:SetSize(14, 2); x2:SetPoint("CENTER"); x2:SetRotation(math.rad(-45))
    close:SetScript("OnEnter", function() x1:SetVertexColor(unpack(C.accent)); x2:SetVertexColor(unpack(C.accent)) end)
    close:SetScript("OnLeave", function() x1:SetVertexColor(unpack(C.dim)); x2:SetVertexColor(unpack(C.dim)) end)
    close:SetScript("OnClick", function() frame:Hide() end)
    frame.fhClose = close

    local top = -62
    if o.cards then
        local NB = #o.cards
        local gap = 6
        local cards = {}
        -- 8: too narrow for a name and a state: the name alone (it is grey when off)
        local function place(width)
            local cw = (width - 2 * PAD - (NB - 1) * gap) / NB
            local small = cw < 78
            for i, card in ipairs(cards) do
                card.dot:SetShown(not small); card.state:SetShown(not small)
                card.name:ClearAllPoints()
                if small then card.name:SetPoint("LEFT", 5, 0); card.name:SetPoint("RIGHT", -3, 0)
                else card.name:SetPoint("LEFT", card.dot, "RIGHT", 6, 0); card.name:SetPoint("RIGHT", card, "TOPRIGHT", -4, -16) end
                card:SetWidth(cw)
                card:SetPoint("TOPLEFT", PAD + (i - 1) * (cw + gap), -62)
            end
        end
        self.onResize[#self.onResize + 1] = place
        for i, info in ipairs(o.cards) do
            local card = CreateFrame("Button", nil, frame)
            card:SetHeight(46)
            cards[i] = card
            card.bg = self:Fill(card, C.panel); card.bg:SetAllPoints()
            self:Border(card, 0.06)
            card.mark = self:Fill(card, C.accent, "ARTWORK"); card.mark:SetHeight(2); card.mark:SetPoint("BOTTOMLEFT"); card.mark:SetPoint("BOTTOMRIGHT"); card.mark:Hide()
            card.dot = card:CreateTexture(nil, "ARTWORK"); card.dot:SetTexture(o.circle or WHITE); card.dot:SetSize(8, 8); card.dot:SetPoint("TOPLEFT", 10, -12)
            card.name = self:Text(card, 13, C.text); card.name:SetPoint("LEFT", card.dot, "RIGHT", 6, 0); card.name:SetPoint("RIGHT", card, "TOPRIGHT", -4, -16); card.name:SetWordWrap(false)
            card.name:SetText(info.title)
            card.state = self:Text(card, 11, C.muted); card.state:SetPoint("TOPLEFT", 24, -27); card.state:SetPoint("RIGHT", -4, 0); card.state:SetWordWrap(false)
            local function selected() return info.selected and info.selected() end
            card:SetScript("OnEnter", function(s) if not selected() then s.bg:SetVertexColor(unpack(C.control)) end end)
            card:SetScript("OnLeave", function(s) if not selected() then s.bg:SetVertexColor(unpack(C.panel)) end end)
            card:SetScript("OnClick", function() if info.onClick then if lib.openList then lib.openList:Hide(); lib.openList = nil end; info.onClick(); kit:Refresh() end end)
            self:OnRefresh(function()
                local sel = selected()
                local on = not info.on or info.on()
                card.bg:SetVertexColor(unpack(sel and C.control or C.panel))
                card.mark:SetShown(sel and true or false)
                -- info.dot() -> r, g, b: the dot in the card's own colour (Free Swing: the bar colour); info.titleFn(): a name that changes
                local dr, dg, db = C.accent[1], C.accent[2], C.accent[3]
                if info.dot then dr, dg, db = info.dot() end
                card.dot:SetVertexColor(dr, dg, db, on and 1 or 0.25)
                if info.titleFn then card.name:SetText(info.titleFn()) end
                card.name:SetTextColor(unpack(on and C.text or C.muted))
                card.state:SetText(info.state and info.state() or "")
            end)
        end
        place(W)
        local tw = 0
        for _, card in ipairs(cards) do tw = math.max(tw, lib.TextWidth(card.name)) end
        self.headNeed = 2 * PAD + (NB - 1) * gap + NB * math.ceil(math.min(100, tw * 1.05) + 10)
        top = -120
    end

    -- o.topExtra: room under the cards (a live preview, Free Swing): kit.previewTop is where it starts
    self.previewTop = top - 4
    if o.topExtra then top = top - o.topExtra end
    local pages, tabButtons = {}, {}
    self.pages = pages
    self.activeTab = o.tabs and o.tabs[1][1]
    if o.nav then self:BuildNav(frame, top, pages) end
    local tabY = top
    local line = self:Fill(frame, { 1, 1, 1, 0.07 }, "BORDER"); line:SetHeight(1)
    line:SetPoint("TOPLEFT", PAD, tabY - 30); line:SetPoint("TOPRIGHT", -PAD, tabY - 30)
    if o.nav then line:Hide() end
    local tx = PAD
    for _, t in ipairs((not o.nav and o.tabs) or {}) do
        local b = CreateFrame("Button", nil, frame)
        b.label = self:Text(b, 14, C.dim); b.label:SetPoint("LEFT"); b.label:SetText(t[2])
        b:SetSize((b.label:GetStringWidth() or 60) + 4, 30)
        b:SetPoint("TOPLEFT", tx, tabY)
        b.under = self:Fill(b, C.accent, "ARTWORK"); b.under:SetHeight(2); b.under:SetPoint("BOTTOMLEFT", 0, -1); b.under:SetPoint("BOTTOMRIGHT", 0, -1)
        b:SetScript("OnClick", function() kit.activeTab = t[1]; if lib.openList then lib.openList:Hide(); lib.openList = nil end; kit:Refresh() end)
        b:SetScript("OnEnter", function(s) if kit.activeTab ~= t[1] then s.label:SetTextColor(unpack(C.text)) end end)
        b:SetScript("OnLeave", function(s) if kit.activeTab ~= t[1] then s.label:SetTextColor(unpack(C.dim)) end end)
        tabButtons[t[1]] = b
        tx = tx + b:GetWidth() + 26
        local page = CreateFrame("Frame", nil, frame)
        page.fhPage = true
        page:SetPoint("TOPLEFT", 0, tabY - 44); page:SetPoint("BOTTOMRIGHT", 0, 60)
        pages[t[1]] = page
    end
    self.tabButtons = tabButtons
    -- 8: the tabs move closer together before the window has to scroll
    local list = (not o.nav and o.tabs) or {}
    if #list > 1 then
        local sum = tx - PAD - 26 * #list
        self.headNeed = math.max(self.headNeed or 0, math.ceil(2 * PAD + sum + 12 * (#list - 1)))
        self.onResize[#self.onResize + 1] = function(width)
            local gap, x = math.max(12, math.min(26, (width - 2 * PAD - sum) / (#list - 1))), PAD
            for _, t in ipairs(list) do
                local b = tabButtons[t[1]]
                b:SetPoint("TOPLEFT", x, tabY); x = x + b:GetWidth() + gap
            end
        end
    end
    self:OnRefresh(function()
        if o.tabShown and kit.activeTab and not o.tabShown(kit.activeTab) then
            for _, t in ipairs(o.tabs) do if o.tabShown(t[1]) then kit.activeTab = t[1]; break end end
        end
        for key, b in pairs(tabButtons) do
            local shown = not (o.tabShown and not o.tabShown(key))
            local on = (key == kit.activeTab)
            b:SetShown(shown)
            b.under:SetShown(on)
            b.label:SetTextColor(unpack(on and C.text or C.dim))
            pages[key]:SetShown(on and shown)
        end
    end)

    local footer = CreateFrame("Frame", nil, frame)
    footer:SetPoint("BOTTOMLEFT"); footer:SetPoint("BOTTOMRIGHT"); footer:SetHeight(56)
    local fbg = self:Fill(footer, C.panel, "BACKGROUND", -5); fbg:SetAllPoints()
    local fl = self:Fill(footer, { 1, 1, 1, 0.06 }, "BORDER"); fl:SetHeight(1); fl:SetPoint("TOPLEFT"); fl:SetPoint("TOPRIGHT")
    self.footer = footer

    function frame.Refresh() for _, fn in ipairs(kit.refreshers) do fn() end; kit:TellHub() end
    frame:SetScript("OnShow", function(s) s.Refresh() end)
    frame:SetScript("OnSizeChanged", function(_, w) kit:Reflow(w) end)
    frame:SetScript("OnHide", function() if lib.openList then lib.openList:Hide(); lib.openList = nil end end)
    frame:Hide()
    return pages, footer
end

-- ------------------------------------------------------------ side navigation (6)
-- o.nav = { { "Group", { { "key", "Label" }, ... } }, ... }   (a group may have no title: { false, {...} })
-- o.navShown(key) hides a page; o.crumb() puts a prefix in the path above the page (the selected card, e.g. "Player").
-- Each page is a scrolling frame: pages[key] is its content; build it with kit:Column(pages[key]).
function Kit:BuildNav(frame, top, pages)
    local o, kit = self.o, self
    if not o.navW then self.NAVW = self:NavWidth(o.nav) end
    local st = { get = function() return kit.activeTab end, set = function(k) kit.activeTab = k end }
    local side = self:NavList(frame, pages, { nav = o.nav, shown = o.navShown, crumb = o.crumb, top = top, bottom = 56 + (o.bottom or 0),
                                              width = self.NAVW, pageW = self.W - self.NAVW, state = st })
    self.navSide = side
    self.activeTab = st.first
end
function Kit:Select(key)
    self.activeTab = key
    if lib.openList then lib.openList:Hide(); lib.openList = nil end
    local pg = self.pages and self.pages[key]
    if pg and pg.scroll then pg.scroll:SetVerticalScroll(0) end
    self:Refresh()
end
-- A side list inside one page of a window with tabs (Free LFG's Options, Free Guild's Rules...):
-- local sub = kit:SubNav(pages.options, { { "Group", { { "key", "Label" }, ... } }, ... })   -> sub.pages[key], sub:Select(key)
function Kit:SubNav(parent, nav, o)
    o = o or {}
    local sub = { pages = {}, active = nil }
    sub.width = o.width or self:NavWidth(nav)
    parent.fhSub = sub
    local kit = self
    sub.state = { get = function() return sub.active end, set = function(k) sub.active = k end }
    function sub:Select(key)
        sub.active = key
        if lib.openList then lib.openList:Hide(); lib.openList = nil end
        local pg = sub.pages[key]
        if pg and pg.scroll then pg.scroll:SetVerticalScroll(0) end
        kit:Refresh()
    end
    sub.side = self:NavList(parent, sub.pages, { nav = nav, shown = o.shown, crumb = o.crumb, top = 0, bottom = 0, width = sub.width,
                                                 pageW = self.W - sub.width, state = sub.state, select = function(k) sub:Select(k) end })
    sub.active = sub.state.first
    return sub
end
-- the list itself: groups with an orange title, one row per page, the selected one marked; each page a scroll frame
function Kit:NavList(frame, pages, n)
    local kit = self
    local NAVW, top, BOT, st = n.width, n.top, n.bottom, n.state
    local select = n.select or function(k) kit:Select(k) end
    local side = CreateFrame("Frame", nil, frame)
    side:SetPoint("TOPLEFT", 0, top - 6); side:SetPoint("BOTTOMLEFT", 0, BOT); side:SetWidth(NAVW)
    local sbg = self:Fill(side, { 0.055, 0.058, 0.068, 1 }, "BACKGROUND", -5); sbg:SetAllPoints()
    local sl = self:Fill(side, { 1, 1, 1, 0.06 }, "BORDER"); sl:SetWidth(1); sl:SetPoint("TOPRIGHT"); sl:SetPoint("BOTTOMRIGHT")
    local rows, caps, order = {}, {}, {}
    for _, g in ipairs(n.nav) do
        if g[1] then
            local cap = self:Text(side, 11, C.accent); cap:SetText(tostring(g[1]):upper())
            caps[#caps + 1] = { fs = cap, g = g }
        end
        for _, it in ipairs(g[2]) do
            local key = it[1]
            order[#order + 1] = key
            local b = CreateFrame("Button", nil, side)
            b:SetHeight(24)
            b.bg = self:Fill(b, C.control, "BACKGROUND", -4); b.bg:SetAllPoints(); b.bg:Hide()
            b.mark = self:Fill(b, C.accent, "ARTWORK"); b.mark:SetWidth(2); b.mark:SetPoint("TOPLEFT"); b.mark:SetPoint("BOTTOMLEFT"); b.mark:Hide()
            b.label = self:Text(b, 13, C.dim); b.label:SetPoint("LEFT", 20, 0); b.label:SetPoint("RIGHT", -6, 0); b.label:SetWordWrap(false)
            b.label:SetText(it[2])
            b:SetScript("OnEnter", function(s) if st.get() ~= key then s.label:SetTextColor(unpack(C.text)) end end)
            b:SetScript("OnLeave", function(s) if st.get() ~= key then s.label:SetTextColor(unpack(C.dim)) end end)
            b:SetScript("OnClick", function() select(key) end)
            rows[#rows + 1] = { b = b, g = g, key = key, label = it[2] }
            -- the page: a scroll frame (mouse wheel, slim bar) whose content is pages[key]
            local sf = CreateFrame("ScrollFrame", nil, frame)
            sf:SetPoint("TOPLEFT", NAVW, top - 38); sf:SetPoint("BOTTOMRIGHT", 0, BOT + 2)
            local content = CreateFrame("Frame", nil, sf)
            content:SetSize(n.pageW, 10)
            content.fhPage = true
            -- a page of rows (kit:Column) is not stretched over a wide window
            function content.fhFit(w) content:SetWidth(content.fhCols and math.min(w, content.fhList and LIST_MAX or ROW_MAX) or w) end
            sf:SetScrollChild(content)
            local bar = self:Fill(sf, C.accent, "OVERLAY", 2); bar:SetWidth(3); bar:Hide()
            local function clamp(v) return math.max(0, math.min(v, math.max(0, (content:GetHeight() or 0) - (sf:GetHeight() or 0)))) end
            local function paintBar()
                local ch, vh = content:GetHeight() or 0, sf:GetHeight() or 0
                if ch <= vh + 1 then bar:Hide(); return end
                local h = math.max(20, vh * vh / ch)
                bar:SetHeight(h); bar:ClearAllPoints()
                bar:SetPoint("TOPRIGHT", sf, "TOPRIGHT", -3, -(vh - h) * (sf:GetVerticalScroll() or 0) / (ch - vh))
                bar:Show()
            end
            sf:EnableMouseWheel(true)
            sf:SetScript("OnMouseWheel", function(f, d)
                if lib.openList then lib.openList:Hide(); lib.openList = nil end
                f:SetVerticalScroll(clamp((f:GetVerticalScroll() or 0) - d * 40)); paintBar()
            end)
            sf:SetScript("OnSizeChanged", function(f, w) content.fhFit(w); f:SetVerticalScroll(clamp(f:GetVerticalScroll() or 0)); paintBar() end)
            content:SetScript("OnSizeChanged", paintBar)
            content.scroll, content.navKey = sf, key
            content.navGroup, content.navLabel = g[1], it[2]
            pages[key] = content
        end
    end
    st.first = order[1]
    -- the path above the page: [card ›] group › page
    local crumb = self:Text(frame, 12, C.muted); crumb:SetPoint("TOPLEFT", frame, "TOPLEFT", NAVW + 22, top - 14); crumb:SetWordWrap(false)
    local cl = self:Fill(frame, { 1, 1, 1, 0.06 }, "BORDER"); cl:SetHeight(1)
    cl:SetPoint("TOPLEFT", frame, "TOPLEFT", NAVW + 22, top - 32); cl:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -22, top - 32)
    local function shown(key) return not (n.shown and not n.shown(key)) end
    self:OnRefresh(function()
        if not st.get() then st.set(order[1]) end
        if not shown(st.get()) then for _, k in ipairs(order) do if shown(k) then st.set(k); break end end end
        local active = st.get()
        local y, lastG = -8, nil
        for _, c in ipairs(caps) do c.fs:Hide() end
        for _, r in ipairs(rows) do
            local vis = shown(r.key)
            r.b:SetShown(vis)
            if vis then
                if r.g ~= lastG then
                    if lastG then y = y - 8 end
                    for _, c in ipairs(caps) do if c.g == r.g then c.fs:ClearAllPoints(); c.fs:SetPoint("TOPLEFT", side, "TOPLEFT", 14, y - 4); c.fs:Show(); y = y - 22 end end
                    lastG = r.g
                end
                r.b:ClearAllPoints(); r.b:SetPoint("TOPLEFT", side, "TOPLEFT", 0, y); r.b:SetPoint("TOPRIGHT", side, "TOPRIGHT", -1, y)
                y = y - 24
                local on = (r.key == active)
                r.b.bg:SetShown(on); r.b.mark:SetShown(on)
                r.b.label:SetTextColor(unpack(on and C.text or C.dim))
            end
            pages[r.key].scroll:SetShown(vis and r.key == active)
            if r.key == active then
                local pre = n.crumb and n.crumb()
                local parts = {}
                if pre and pre ~= "" then parts[#parts + 1] = "|cffff8a3d" .. pre .. "|r" end
                if r.g[1] then parts[#parts + 1] = r.g[1] end
                parts[#parts + 1] = "|cffedeff3" .. r.label .. "|r"
                crumb:SetText(table.concat(parts, "   ›   "))
            end
        end
    end)
    return side
end

-- ------------------------------------------------------------ page builder (6)
-- local P = kit:Column(page)     rows stack by themselves, every control starts at the same x and ends at the
-- right edge (they stretch with the window); P:Section("Title") starts a group. Methods return their control.
local Col = {}
Col.__index = Col
function Kit:Column(page, o)
    o = o or {}
    local c = setmetatable({ kit = self, p = page, y = o.y or -10, L = o.left or 22, R = o.right or 22, first = true,
                             labels = {}, places = {}, needs = {} }, Col)
    c.LWID = o.labelW or LABEL_MAX
    c.fixed = o.labelW and true or nil
    local pg = PageOf(page)
    if pg then
        pg.fhCols = pg.fhCols or {}
        pg.fhCols[#pg.fhCols + 1] = c
        if page.fhFit then page.fhFit(page:GetWidth() or ROW_MAX)
        elseif page == pg then     -- a page behind a tab: its rows go in a frame that stops at ROW_MAX
            local h = CreateFrame("Frame", nil, page)
            h:SetPoint("TOPLEFT"); h:SetSize(math.min(ROW_MAX, self.W), 10)
            self.onResize[#self.onResize + 1] = function(w) h:SetWidth(math.min(ROW_MAX, w)) end
            c.p = h
        end
    end
    self:OnRefresh(function() if c.p:IsVisible() then c:Fit() end end)
    return c
end
-- 8: the label column takes the width of its longest label, measured on screen in the font in use (Free Hub can change it)
function Col:Fit()
    local ref = self.labels[1] or self.texts and self.texts[1]
    if not ref then return end
    local p, size = ref:GetFont()
    local key = tostring(p) .. tostring(size)
    if self.fitKey == key then return end
    self.fitKey = key
    if not self.fixed and #self.labels > 0 then
        local w = 0
        for _, fs in ipairs(self.labels) do w = math.max(w, lib.TextWidth(fs)) end
        self.LWID = math.max(LABEL_MIN, math.min(LABEL_MAX, math.ceil(w * 1.05) + 16))
    end
    for _, fn in ipairs(self.places) do fn() end
end
-- places a control now, and again when the label column changes
function Col:At(fn) self.places[#self.places + 1] = fn; fn() end
-- room a row asks for: from the control column, or from the left edge (full)
function Col:Need(w, full) self.needs[#self.needs + 1] = { w = w, full = full } end
function Col:NeedWidth()
    local most = 0
    for _, n in ipairs(self.needs) do
        local w = type(n.w) == "function" and n.w() or n.w
        most = math.max(most, self.L + self.R + (n.full and 0 or self.LWID) + w)
    end
    return math.ceil(most)
end
function Col:Grow() self.p:SetHeight(-self.y + 16) end
function Col:Space(n) self.y = self.y - (n or 10); self:Grow() end
function Col:Section(title)
    local k = self.kit
    if not self.first then self.y = self.y - 16 end
    self.first = false
    local cap = k:Text(self.p, 11, C.accent); cap:SetPoint("TOPLEFT", self.L, self.y); cap:SetText(tostring(title or ""):upper())
    local ln = k:Fill(self.p, { 1, 1, 1, 0.07 }, "BORDER"); ln:SetHeight(1)
    ln:SetPoint("TOPLEFT", self.L, self.y - 16); ln:SetPoint("TOPRIGHT", -self.R, self.y - 16)
    self.y = self.y - 24
    self:Grow()
    return cap
end
-- the label of a row, cut to the label column (whole text in a tooltip)
function Col:RowLabel(text, w)
    local k = self.kit
    self.first = false
    local fs = k:Text(self.p, 13, C.text); fs:SetPoint("TOPLEFT", self.L, self.y - 9); fs:SetText(text or "")
    fs:SetWordWrap(false)
    self.labels[#self.labels + 1] = fs
    self:At(function() self:LabelWidth(fs, w) end)
    return fs
end
function Col:LabelWidth(fs, w)
    fs:SetWidth(w or (self.LWID - 12))
    if fs.fhTip or lib.TextWidth(fs) <= (w or (self.LWID - 12)) + 1 then return end
    fs.fhTip = true
    self.kit:FitLabel(fs, w or (self.LWID - 12))
end
local ROWH = 32
function Col:Switch(text, get, set)
    local k = self.kit
    local fs = k:Text(self.p, 13, C.text); fs:SetPoint("TOPLEFT", self.L, self.y - 9); fs:SetPoint("RIGHT", self.p, "RIGHT", -(self.R + 46), 0)
    fs:SetText(text or ""); fs:SetWordWrap(false)
    self.first = false
    self.texts = self.texts or {}; self.texts[#self.texts + 1] = fs
    self:Need(function() return lib.TextWidth(fs) + 46 end, true)
    local sw = k:Switch(self.p, get, set)
    sw:SetPoint("TOPRIGHT", self.p, "TOPRIGHT", -self.R, self.y - 7)
    sw.labelFS = fs
    self.y = self.y - ROWH; self:Grow()
    return sw
end
-- o = { lo, hi, step, min, max } as SliderRow
function Col:Slider(text, get, set, o)
    local k = self.kit
    k.noFlow = true
    local s, box, lbl = k:SliderRow(self.p, text, self.L, self.y, 2000, get, set, o)   -- wide: the label is cut below
    k.noFlow = nil
    lbl:ClearAllPoints(); lbl:SetPoint("TOPLEFT", self.L, self.y - 9)
    self.labels[#self.labels + 1] = lbl
    self:Need(178)
    box:SetWidth(56)
    box:ClearAllPoints(); box:SetPoint("TOPRIGHT", self.p, "TOPRIGHT", -self.R, self.y - 4)
    local y = self.y - 7
    self:At(function()
        self:LabelWidth(lbl)
        s:ClearAllPoints(); s:SetPoint("TOPLEFT", self.p, "TOPLEFT", self.L + self.LWID, y); s:SetPoint("RIGHT", box, "LEFT", -12, 0)
    end)
    self.first = false
    self.y = self.y - ROWH; self:Grow()
    return s, box
end
-- stretch a control from the control column to the right edge
function Col:Place(f, h, full)
    local y = self.y - (ROWH - (h or 26)) / 2
    self:At(function()
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", self.p, "TOPLEFT", self.L + (full and 0 or self.LWID), y)
        f:SetPoint("RIGHT", self.p, "RIGHT", -self.R, 0)
    end)
end
-- items = { { value, "Label" }, ... }
function Col:Choice(text, items, get, set)
    local k = self.kit
    if text then self:RowLabel(text) end
    k.noFlow = true
    local f = k:Segmented(self.p, items, 0, 0, 300, get, set, 26)
    k.noFlow = nil
    self:Place(f, 26, not text)
    self:Need(function()
        local w = 0
        for _, b in ipairs({ f:GetChildren() }) do if b.label then w = math.max(w, lib.TextWidth(b.label)) end end
        return #items * (w + 12)
    end, not text)
    self.first = false
    self.y = self.y - ROWH; self:Grow()
    return f
end
-- getItems: { { key=, label= [, font=, texture=, color=] }, ... } or a function
function Col:Dropdown(text, getItems, get, set, kind)
    local k = self.kit
    self:RowLabel(text)
    k.noFlow = true
    local b
    if kind == "font" then b = k:FontDropdown(self.p, nil, 0, 0, 300, get, set, 0)
    elseif kind == "outline" then b = k:OutlineDropdown(self.p, nil, 0, 0, 300, get, set, 0)
    elseif kind == "texture" then b = k:TextureDropdown(self.p, nil, 0, 0, 300, get, set, 0)
    else b = k:Dropdown(self.p, nil, 0, 0, 300, getItems, get, set, 0) end
    k.noFlow = nil
    self:Place(b, 26)
    self:Need(150)
    -- the open list takes the button's width each time it opens (Dropdown sets it from b:GetWidth())
    self.y = self.y - ROWH; self:Grow()
    return b
end
function Col:Font(text, get, set) return self:Dropdown(text, nil, get, set, "font") end
function Col:Outline(text, get, set) return self:Dropdown(text, nil, get, set, "outline") end
function Col:Texture(text, get, set) return self:Dropdown(text, nil, get, set, "texture") end
-- a text box; set(text) on Enter / focus loss. o.numeric: a number box (set gets the number). o.width: narrower box
function Col:Input(text, get, set, o)
    o = o or {}
    local k = self.kit
    self:RowLabel(text)
    local eb = k:InputBox(self.p, 200, 24)
    self:Need(o.width or 150)
    if o.width then
        local y = self.y - 4
        self:At(function() eb:ClearAllPoints(); eb:SetPoint("TOPLEFT", self.p, "TOPLEFT", self.L + self.LWID, y); eb:SetWidth(o.width) end)
    else self:Place(eb, 24) end
    if o.numeric then eb:SetJustifyH("CENTER") end
    local function commit(b)
        local t = b:GetText() or ""
        if o.numeric then local v = lib.num(t); if v ~= nil or t == "" then set(v) end else set(t) end   -- empty = nil
    end
    eb:SetScript("OnEnterPressed", function(b) commit(b); b.cancel = true; b:ClearFocus(); k:Refresh() end)
    eb:SetScript("OnEscapePressed", function(b) b.cancel = true; b:ClearFocus(); k:Refresh() end)
    eb:HookScript("OnEditFocusGained", function(b) b.cancel = nil end)
    eb:HookScript("OnEditFocusLost", function(b) if b.cancel then b.cancel = nil; return end; commit(b); k:Refresh() end)
    k:OnRefresh(function() if not eb:HasFocus() then local v = get(); eb:SetText(v == nil and "" or (o.numeric and lib.fmtNum(v) or tostring(v))) end end)
    self.y = self.y - ROWH; self:Grow()
    return eb
end
-- a grey note under the rows above, from the left edge (8: was under the controls, too narrow there). Its height is
-- the one it takes in the narrowest page, so it never runs into the next row.
function Col:Hint(text)
    local k = self.kit
    local fs = k:Text(self.p, 11, C.muted)
    fs:SetPoint("TOPLEFT", self.L, self.y + 2)
    fs:SetWidth(PAGE_MIN - self.L - self.R)
    fs:SetText(text or "")
    local h = fs:GetStringHeight() or 14
    fs:SetPoint("RIGHT", self.p, "RIGHT", -self.R, 0)
    self.y = self.y - math.max(14, h) - 10; self:Grow()
    return fs
end
-- a line of buttons: { { "Label", onClick, primary, width }, ... } from the control column (o.left: from the left edge)
function Col:Buttons(list, fromLeft)
    local k = self.kit
    local x, y = 0, self.y - 2
    local out = {}
    for i, it in ipairs(list) do
        local b = k:Button(self.p, it[1], it[4] or 120, it[3], it[2])
        local at = x
        self:At(function() b:SetPoint("TOPLEFT", self.p, "TOPLEFT", self.L + (fromLeft and 0 or self.LWID) + at, y) end)
        x = x + (it[4] or 120) + 8
        out[i] = b
    end
    self:Need(x - 8, fromLeft)
    self.first = false
    self.y = self.y - 36; self:Grow()
    return unpack(out)
end
-- anything else: fn(parent, x, y, width) at the current row; h = height it takes
function Col:Custom(h, fn, full)
    local pg = PageOf(self.p)
    if full and pg and pg.fhFit and not pg.fhList then pg.fhList = true; pg.fhFit(self.kit.W - self.kit.NAVW) end
    if not full then self.fixed = true end     -- placed once, by fn: the label column keeps its width
    local x = full and self.L or (self.L + self.LWID)
    local w = (self.p:GetWidth() or (self.kit.W - self.kit.NAVW)) - x - self.R
    local r = fn(self.p, x, self.y, w)
    self.first = false
    self.y = self.y - h; self:Grow()
    return r
end

-- colour swatch: click = the game's colour picker. get() -> { r, g, b [, a] }, set({ r, g, b [, a] })
function lib.OpenColorPicker(r, g, b, a, onChange)
    local cp = ColorPickerFrame
    if not cp then return end
    local hasA = a ~= nil
    local function cur()
        local nr, ng, nb = cp:GetColorRGB()
        local na = hasA and (cp.GetColorAlpha and cp:GetColorAlpha() or (OpacitySliderFrame and (1 - OpacitySliderFrame:GetValue()))) or nil
        return nr, ng, nb, na
    end
    local function apply() onChange(cur()) end
    local function cancel(prev)
        if type(prev) == "table" then onChange(prev.r or prev[1], prev.g or prev[2], prev.b or prev[3], hasA and (prev.a or prev.opacity or prev[4]) or nil)
        else onChange(r, g, b, a) end
    end
    if cp.SetupColorPickerAndShow then
        cp:SetupColorPickerAndShow({ r = r, g = g, b = b, opacity = a, hasOpacity = hasA, swatchFunc = apply, opacityFunc = apply, cancelFunc = cancel })
    else
        cp.func, cp.opacityFunc, cp.cancelFunc, cp.hasOpacity, cp.previousValues = apply, apply, cancel, hasA, { r, g, b, a }
        cp.opacity = hasA and (1 - a) or nil
        cp:SetColorRGB(r, g, b)
        cp:Hide(); cp:Show()
    end
    cp:SetFrameStrata("FULLSCREEN_DIALOG")
end
function Col:Color(text, get, set, withAlpha)
    local k = self.kit
    self:RowLabel(text)
    local b = CreateFrame("Button", nil, self.p)
    b:SetSize(56, 22)
    local y = self.y - 5
    self:At(function() b:SetPoint("TOPLEFT", self.p, "TOPLEFT", self.L + self.LWID, y) end)
    local edge = k:Fill(b, { 0, 0, 0, 1 }, "BACKGROUND"); edge:SetAllPoints()
    local sw = b:CreateTexture(nil, "ARTWORK"); sw:SetTexture(WHITE); sw:SetPoint("TOPLEFT", 1, -1); sw:SetPoint("BOTTOMRIGHT", -1, 1)
    k:Border(b, 0.14)
    local function cur() local c = get() or { 1, 1, 1, 1 }; return c[1] or c.r or 1, c[2] or c.g or 1, c[3] or c.b or 1, c[4] or c.a end
    b:SetScript("OnClick", function()
        local r, g, bb, a = cur()
        lib.OpenColorPicker(r, g, bb, withAlpha and (a or 1) or nil, function(nr, ng, nb, na)
            set(withAlpha and { nr, ng, nb, na or 1 } or { nr, ng, nb }); sw:SetVertexColor(nr, ng, nb)
        end)
    end)
    b:SetScript("OnEnter", function() k:BorderColor(b, C.accent[1], C.accent[2], C.accent[3], 0.9) end)
    b:SetScript("OnLeave", function() k:BorderColor(b, 1, 1, 1, 0.14) end)
    k:OnRefresh(function() local r, g, bb = cur(); sw:SetVertexColor(r, g, bb) end)
    self.y = self.y - ROWH; self:Grow()
    return b
end

-- a row with a label and buttons in the control column: { { "Label", onClick, primary, width }, ... }
function Col:ButtonRow(text, list)
    self:RowLabel(text)
    local y0 = self.y
    local r = { self:Buttons(list) }
    self.y = y0 - ROWH - 4; self:Grow()      -- the button is 28 tall: a hint under it must not touch it
    return unpack(r)
end
-- a status line in the control column (refreshed by fn() -> text)
function Col:Status(text, fn)
    local k = self.kit
    if text then self:RowLabel(text) end
    local fs = k:Text(self.p, 12, C.dim)
    local y = self.y - 9
    self:At(function() fs:SetPoint("TOPLEFT", self.L + (text and self.LWID or 0), y); fs:SetPoint("RIGHT", self.p, "RIGHT", -self.R, 0) end)
    fs:SetWordWrap(false)
    k:OnRefresh(function() fs:SetText(fn() or "") end)
    self.y = self.y - ROWH + 4; self:Grow()
    return fs
end

-- The Profiles page every Free addon has (LibFreeProfiles-1.0 manager): o = { mgr = function() return manager end,
-- title = "Free Chat", switched = function() end, hint = "..." }
function Kit:ProfilesPage(page, o)
    local kit, P = self, self:Column(page)
    local PM = o.mgr
    local function items(exceptCurrent)
        local out, mgr = {}, PM()
        if not mgr then return out end
        for _, name in ipairs(mgr:List()) do
            if not (exceptCurrent and name == mgr:Current()) then
                local n = mgr.Users and mgr:Users(name) or 0
                out[#out + 1] = { key = name, label = name .. (n > 0 and ("  (" .. n .. " char.)") or "") }
            end
        end
        return out
    end
    local function Switched() if o.switched then o.switched() end; kit:Refresh() end
    P:Section("Profile")
    P:Dropdown("This character", function() return items(false) end,
        function() return PM() and PM():Current() end, function(v) if PM() then PM():Set(v); Switched() end end)
    P:Dropdown("Copy settings", function() return items(true) end,
        function() return "from another profile..." end, function(v) if PM() then PM():CopyFrom(v); Switched() end end)
    P:Dropdown("Delete", function() return items(true) end,
        function() return "choose a profile..." end, function(v) if PM() then PM():Delete(v); kit:Refresh() end end)
    local bReset
    bReset = P:ButtonRow("Reset", { { "Reset to defaults", function()
        local now = GetTime()
        if bReset.armed and now - bReset.armed < 4 then
            bReset.armed = nil; bReset.label:SetText("Reset to defaults")
            if PM() then PM():Reset(); Switched() end
        else bReset.armed = now; bReset.label:SetText("Click again") end
    end, false, 150 } })
    P:Hint("Reset: click twice within 4 seconds.")
    local LFP = LibStub("LibFreeProfiles-1.0", true)
    P:Section("Share")
    P:ButtonRow("Export / import", {
        { "Export profile", function() if LFP and PM() then LFP:ShowExport("Export " .. (o.title or "") .. " profile: " .. PM():Current(), PM():Export()) end end, false, 140 },
        { "Import profile", function()
            if LFP and PM() then
                LFP:ShowImport("Import a " .. (o.title or "") .. " profile", "Imported", function(text, name)
                    local ok, res = PM():Import(text, name)
                    if ok then Switched() end
                    return ok, res
                end)
            end
        end, false, 140 } })
    if o.hint then P:Hint(o.hint) end
    return P
end

-- ------------------------------------------------------------ Free Hub
function Kit:RegisterHub(id, build, minimapFn)
    local kit = self
    local function Embed(parent)
        if not kit.frame then build() end
        local frame = kit.frame
        frame.fhEmbedded = true
        frame:SetParent(parent)
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
        frame:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
        frame:SetFrameStrata(parent:GetFrameStrata())
        frame:SetFrameLevel(parent:GetFrameLevel() + 1)
        frame.fhShadow:Hide()
        frame.fhClose:Hide()
        frame.fhMover = FreeHub:GetFrame()
        frame.fhNaturalW, frame.fhNaturalH = kit.W, kit.H
        frame.fhNeedW = function() return kit:MinWidth() end
        frame:Show()
        return frame
    end
    local function Unembed()
        local frame = kit.frame
        if not frame or not frame.fhEmbedded then return end
        frame.fhEmbedded = nil
        frame:Hide()
        frame:SetParent(UIParent)
        frame:ClearAllPoints()
        frame:SetSize(kit.W, kit.H)
        frame:SetPoint("CENTER")
        frame:SetFrameStrata("DIALOG")
        frame.fhShadow:Show()
        frame.fhClose:Show()
        frame.fhMover = nil
    end
    if FreeHub and FreeHub.Register then
        FreeHub:Register(id, { embed = Embed, unembed = Unembed, minW = kit.W, minH = kit.H, minimap = minimapFn })
        return true
    end
end

function Kit:Toggle(id, build)
    if FreeHub and FreeHub.Toggle and FreeHub.IsRegistered and FreeHub:IsRegistered(id) then FreeHub:Toggle(id); return end
    if not self.frame then build() end
    self.frame:SetShown(not self.frame:IsShown())
end
