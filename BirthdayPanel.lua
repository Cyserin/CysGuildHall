--------------------------------------------------------------------------------
-- Cys's Guild Hall - Birthdays (Members tab): who is next, your own, the guild chat switch,
-- and for officers a form for members who don't run Guild Hall. Data: Birthdays.lua.
--------------------------------------------------------------------------------
local GH = CysGuildHall
local S, B = GH.Style, GH.Birthdays
local UI = {}
GH.BirthdayPanel = UI

local ROWS, ROW_H, LIST_W = 14, 28, 430
local SOFT = { 0.84, 0.77, 0.62 }
local panel
local state = { off = 0, list = {}, mine = {}, other = {} }
local Paint

local function Msg(fs, text, err)
    fs:SetText(text or "")
    if err then fs:SetTextColor(1, 0.45, 0.4) else fs:SetTextColor(0.35, 0.85, 0.45) end
end

local function Load(f, d)
    f.m, f.d = d and math.floor(d / 100) or nil, d and d % 100 or nil
end
local function Value(f) return f.m and f.d and f.m * 100 + f.d or nil end

-- Month + day dropdowns that write into f
local function Picker(parent, f)
    local day
    local month = S.Dropdown(parent, 120, 22, function()
        local t = {}
        for i, n in ipairs(B.MONTHS) do t[i] = { i, n } end
        return t
    end, function() return f.m end, function(v)
        f.m = v
        if f.d and f.d > B.DaysIn(v) then f.d = B.DaysIn(v) end
        day:Refresh()
    end)
    month.placeholder = "Month"
    day = S.Dropdown(parent, 64, 22, function()
        local t = {}
        for i = 1, B.DaysIn(f.m) do t[i] = { i, tostring(i) } end
        return t
    end, function() return f.d end, function(v) f.d = v end)
    day.placeholder = "Day"
    day:SetPoint("LEFT", month, "RIGHT", 6, 0)
    function month.Both() month:Refresh(); day:Refresh() end
    month.Both()
    return month, day
end

function Paint()
    if not panel or not panel:IsShown() then return end
    local T = S.T()
    local list = B.List()
    state.list = list
    local max = math.max(0, #list - ROWS)
    state.off = math.max(0, math.min(max, state.off))
    for i, r in ipairs(panel.rows) do
        local x = list[state.off + i]
        r.data = x
        r:SetShown(x and true or false)
        if x then
            r.date:SetText(B.Text(x.d))
            local cr, cg, cb = GH.ClassColor(x.who)
            r.name:SetText(GH.Short(x.who))
            r.name:SetTextColor(cr, cg, cb)
            r.right:SetText(B.When(x.days))
            r.icon:SetShown(x.days == 0)
        end
    end
    panel.sb:Update(state.off, max, ROWS, math.max(1, #list))
    panel.none:SetText(#list == 0 and (GH.Guild() and "No birthdays yet.\n\nSet yours on the right. Guildmates who run\nGuild Hall show up here once they set theirs." or "You are not in a guild.") or "")
    panel.count:SetText(#list == 0 and "" or #list == 1 and "1 birthday" or #list .. " birthdays")

    local d, by, off = B.Of(GH.Me())
    if not state.loaded then state.loaded = true; Load(state.mine, d) end
    panel.mine.Both()
    panel.mineNow:SetText(d and ("Yours is |cfff4f1ea%s|r%s"):format(B.Text(d), by and (", set by " .. GH.Short(by) .. ".") or ".")
        or off and "You removed yours." or "You haven't set yours.")
    panel.mineDel:SetShown(d ~= nil)
    panel.tell:Refresh()
    local o = GH.IsOfficer()
    panel.off:SetShown(o)
    if o then panel.other.Both() end
end
UI.Paint = Paint

local timer
local function PaintSoon()
    if not panel or not panel:IsShown() or timer then return end
    timer = C_Timer.NewTimer(0.2, function() timer = nil; Paint() end)
end
for _, k in ipairs({ "BDAY", "ROSTER", "ALTS" }) do GH.Listen(k, PaintSoon) end

local function Who()
    local text = panel.who:GetText() or ""
    if not text:find("%S") then return nil, "Type the member's name." end
    local full, why = GH.FindMember(text)
    if not full then return nil, why and (why:sub(1, 1):upper() .. why:sub(2)) or "Nobody by that name in the guild." end
    return full
end
local function SaveOther(d)
    panel.who:ClearFocus()
    local full, err = Who()
    local ok
    if full then ok, err = B.SetFor(full, d or 0) end
    if not ok then Msg(panel.offMsg, err, true); return end
    Msg(panel.offMsg, (d == 0 and "Removed: " or "Saved: ") .. GH.Short(full))
    panel.who:SetText("")
    Load(state.other)
    Paint()
end

function UI.Build(frame)
    local T = S.T()
    panel = CreateFrame("Frame", nil, frame.body)
    panel:SetAllPoints()
    panel:SetFrameLevel(frame:GetFrameLevel() + 30)
    panel:EnableMouse(true)
    S.Tex(panel, "BACKGROUND", { T.bg[1], T.bg[2], T.bg[3], 1 }):SetAllPoints()
    panel:Hide()
    panel:SetScript("OnShow", function() state.loaded = nil; Msg(panel.mineMsg); Msg(panel.offMsg) end)

    local box = S.Panel(panel, T.card, T.border)
    box:SetPoint("TOPLEFT", 8, -6)
    box:SetSize(LIST_W, ROWS * ROW_H + 4)
    box:EnableMouseWheel(true)
    box:SetScript("OnMouseWheel", function(_, delta) state.off = state.off - delta * 3; Paint() end)
    panel.sb = S.ScrollBar(box, function(off) state.off = off; Paint() end)
    panel.sb:SetPoint("TOPRIGHT", -3, -4)
    panel.sb:SetPoint("BOTTOMRIGHT", -3, 4)
    panel.none = S.Text(box, 12, SOFT, "CENTER")
    panel.none:SetPoint("CENTER")
    panel.none:SetSpacing(3)
    panel.count = S.Text(panel, 11, SOFT)
    panel.count:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 4, -7)
    panel.rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, box)
        r:SetHeight(ROW_H)
        r:SetPoint("TOPLEFT", 2, -2 - (i - 1) * ROW_H)
        r:SetPoint("TOPRIGHT", -13, -2 - (i - 1) * ROW_H)
        r.hl = S.Tex(r, "BACKGROUND", T.cardHover)
        r.hl:SetAllPoints()
        r.hl:Hide()
        r.date = S.Text(r, 12, SOFT)
        r.date:SetPoint("LEFT", 10, 0)
        r.name = S.Text(r, 13, T.text)
        r.name:SetPoint("LEFT", 116, 0)
        r.name:SetWidth(180)
        r.name:SetWordWrap(false)
        r.right = S.Text(r, 12, SOFT, "RIGHT")
        r.right:SetPoint("RIGHT", -8, 0)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(18, 18)
        r.icon:SetPoint("RIGHT", r.right, "LEFT", -8, 0)
        r.icon:SetTexture(B.ICON)
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r:SetScript("OnEnter", function(s)
            s.hl:Show()
            local x = s.data
            if not x then return end
            GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
            GameTooltip:SetText(GH.Short(x.who), 1, 1, 1)
            GameTooltip:AddLine(B.Text(x.d), SOFT[1], SOFT[2], SOFT[3])
            if x.by then GameTooltip:AddLine("Set by " .. GH.Short(x.by), SOFT[1], SOFT[2], SOFT[3]) end
            GameTooltip:AddLine("Click for their member card.", SOFT[1], SOFT[2], SOFT[3])
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function(s) s.hl:Hide(); GameTooltip:Hide() end)
        r:SetScript("OnClick", function(s) if s.data and GH.RosterPanel then GH.RosterPanel.Select(s.data.who) end end)
        panel.rows[i] = r
    end

    local d = S.Panel(panel, T.card, T.border)
    d:SetPoint("TOPLEFT", box, "TOPRIGHT", 10, 0)
    d:SetPoint("BOTTOMRIGHT", -8, 8)
    S.Watermark(d)
    local function Line(parent, y, text, color)
        local t = S.Text(parent, 11, color or SOFT)
        t:SetPoint("TOPLEFT", 12, y)
        t:SetPoint("RIGHT", -12, 0)
        t:SetWordWrap(true)
        t:SetSpacing(2)
        t:SetText(text or "")
        return t
    end

    S.Heading(d, "Your birthday"):SetPoint("TOPLEFT", 19, -14)
    panel.mineNow = Line(d, -36)
    panel.mine = Picker(d, state.mine)
    panel.mine:SetPoint("TOPLEFT", 12, -58)
    local save = S.Primary(S.Button(d, 80, 24, "Save"))
    save:SetPoint("TOPLEFT", 12, -90)
    save:SetScript("OnClick", function()
        local ok, err = B.SetMine(Value(state.mine) or -1)
        Msg(panel.mineMsg, ok and "Saved." or err, not ok)
        Paint()
    end)
    panel.mineDel = S.Button(d, 80, 24, "Remove")
    panel.mineDel:SetPoint("LEFT", save, "RIGHT", 6, 0)
    panel.mineDel:SetScript("OnClick", function()
        local ok, err = B.SetMine(0)
        if ok then Load(state.mine) end
        Msg(panel.mineMsg, ok and "Removed." or err, not ok)
        Paint()
    end)
    panel.mineMsg = Line(d, -121)
    Line(d, -140, "Only the day and month, never your age. Everyone in the guild who runs Guild Hall can see it, and your officers can have it posted on Discord on the day.")

    S.Heading(d, "On the day"):SetPoint("TOPLEFT", 19, -194)
    panel.tell = S.Check(d, "Tell guild chat about birthdays", function() return GH.db.settings.bdayTell end, function(v)
        GH.db.settings.bdayTell = v and true or false
        if v then GH.Fire("BDAYTELL") end
    end)
    panel.tell:SetPoint("TOPLEFT", 12, -214)
    Line(d, -236, "One line a day, from 9:00 realm time. If several of you have this on, only one says it.")

    local o = CreateFrame("Frame", nil, d)
    o:SetPoint("TOPLEFT", 0, -276)
    o:SetPoint("BOTTOMRIGHT")
    panel.off = o
    S.Heading(o, "For another member (officers)"):SetPoint("TOPLEFT", 19, 0)
    panel.who = S.EditBox(o, 196, 22)
    panel.who:SetPoint("TOPLEFT", 12, -22)
    panel.who:SetMaxLetters(40)
    panel.who.hint:SetText("Member's name")
    panel.who:SetScript("OnTextChanged", function(s) s.hint:SetShown(s:GetText() == "") end)
    panel.other = Picker(o, state.other)
    panel.other:SetPoint("TOPLEFT", 12, -50)
    local os = S.Button(o, 80, 24, "Save")
    os:SetPoint("TOPLEFT", 12, -80)
    os:SetScript("OnClick", function() SaveOther(Value(state.other) or -1) end)
    local od = S.Button(o, 80, 24, "Remove")
    od:SetPoint("LEFT", os, "RIGHT", 6, 0)
    od:SetScript("OnClick", function() SaveOther(0) end)
    panel.offMsg = Line(o, -110)
    panel.offMsg:SetWordWrap(false)
    return panel
end
