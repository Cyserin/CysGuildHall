--------------------------------------------------------------------------------
-- Cys's Guild Hall - History (Members tab, officers): what happened in the guild, everyone who
-- left, the do not invite list, and one card per person to set their join date and notes.
-- The data lives in History.lua.
--------------------------------------------------------------------------------
local GH = CysGuildHall
local S, H = GH.Style, GH.History
local UI = {}
GH.HistoryPanel = UI

local ROWS, ROW_H, LIST_W = 16, 23, 474
local SOFT = { 0.70, 0.65, 0.55 }
local panel
local state = { show = "all", off = 0, query = "", list = {} }
local Paint

local function Hex(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if not c then return "d6c49e" end
    return ("%02x%02x%02x"):format(c.r * 255 + 0.5, c.g * 255 + 0.5, c.b * 255 + 0.5)
end
local function ClassOf(full, class)
    local p = H.Person(full)
    return class or (GH.roster[full] and GH.roster[full].class) or (p and p.cls)
end
local function Name(full, class) return "|cff" .. Hex(ClassOf(full, class)) .. GH.Short(full) .. "|r" end

--------------------------------------------------------------------------------
-- The lists
--------------------------------------------------------------------------------
local SHOW = {
    { "all", "Everything" }, { "move", "Joined and left" }, { "rank", "Promotions" }, { "level", "Levels" }, { "note", "Note changes" },
    { "former", "Former members" }, { "ban", "Do not invite" }, { "old", "Guild Roster Manager log" },
}
local IN = { move = { join = 1, left = 1, name = 1, back = 1 }, rank = { up = 1, down = 1 }, level = { level = 1 }, note = { note = 1, onote = 1 } }
local function By(e) return e.by and ("  |cffb3a78cby " .. GH.Short(e.by) .. "|r") or "" end
local function Quoted(s) return (s or "") ~= "" and ('"' .. s .. '"') or "nothing" end
local TEXT = {
    join = function(e) return e.a and ("|cff58d873Came back|r  |cffb3a78cleft " .. e.a .. "|r") or "|cff58d873Joined|r" end,
    left = function(e) return (e.by and "|cffff6060Removed|r" or "|cffff8a60Left|r") .. By(e) .. (e.b and ("  |cffb3a78c" .. (e.a or "") .. ", level " .. e.b .. "|r") or "") end,
    up = function(e) return "|cffe8b54aPromoted|r to " .. (e.b or "?") .. By(e) end,
    down = function(e) return "Demoted to " .. (e.b or "?") .. By(e) end,
    level = function(e) return "Reached level " .. (e.a or "?") end,
    note = function(e) return "Note: " .. Quoted(e.a) end,
    onote = function(e) return "Officer note: " .. Quoted(e.a) end,
    name = function(e) return "New name, was " .. GH.Short(e.a or "?") end,
    back = function(e) return "Back after " .. (e.a or "?") .. " days away" end,
}
local function Fits(q, ...)
    if q == "" then return true end
    for i = 1, select("#", ...) do
        local s = select(i, ...)
        if s and tostring(s):lower():find(q, 1, true) then return true end
    end
    return false
end
local function List()
    local h, out, q = H.Store(), {}, state.query:lower()
    if not h then return out end
    if state.show == "former" or state.show == "ban" then
        for full, p in pairs(h.p) do
            local ban = p.ban
            if (state.show == "ban" and ban or state.show == "former" and p.left and not GH.roster[full]) and Fits(q, GH.Short(full), p.note, ban and ban.why, p.rank) then
                local text
                if state.show == "ban" then
                    text = ((ban.why or "") ~= "" and ban.why or "No reason given") .. (ban.by and ("  |cffb3a78cby " .. GH.Short(ban.by) .. "|r") or "")
                else
                    text = (p.by and ("|cffff6060Removed|r by " .. GH.Short(p.by)) or "Left") .. (p.rank and ("  |cffb3a78c" .. p.rank .. (p.lvl and ", level " .. p.lvl or "") .. "|r") or "")
                        .. (ban and "  |cffff6060do not invite|r" or "")
                end
                out[#out + 1] = { t = state.show == "ban" and ban.t or p.left, n = full, text = text }
            end
        end
        table.sort(out, function(a, b) if (a.t or 0) ~= (b.t or 0) then return (a.t or 0) > (b.t or 0) end return a.n < b.n end)
    elseif state.show == "old" then
        for _, line in ipairs(h.old or {}) do if Fits(q, line) then out[#out + 1] = { line = line } end end
    else
        local want = IN[state.show]
        for _, e in ipairs(h.log) do
            if not want or want[e.k] then
                local text = TEXT[e.k] and TEXT[e.k](e) or ""
                if Fits(q, GH.Short(e.n), text) then out[#out + 1] = { t = e.t, n = e.n, c = e.c, text = text, e = e } end
            end
        end
    end
    return out
end

--------------------------------------------------------------------------------
-- Painting
--------------------------------------------------------------------------------
local function PaintList()
    local list = state.list
    state.max = math.max(0, #list - ROWS)
    state.off = math.max(0, math.min(state.max, state.off))
    for i, r in ipairs(panel.rows) do
        local x = list[state.off + i]
        r.data = x
        r:SetShown(x and true or false)
        if x then
            r.date:SetText(x.t and H.Date(x.t) or "")
            r.name:SetText(x.n and Name(x.n, x.c) or "")
            r.text:ClearAllPoints()
            r.text:SetPoint("LEFT", x.line and 8 or 218, 0)
            r.text:SetPoint("RIGHT", -6, 0)
            r.text:SetText(x.line or x.text)
            r.sel:SetShown(x.n ~= nil and x.n == state.sel)
        end
    end
    panel.sb:Update(state.off, state.max, ROWS, math.max(1, #list))
end

-- the card on the right: what is typed stays until saved, or until another person is picked
local function PaintPerson()
    local d = panel.d
    local full = state.sel
    d.person:SetShown(full and true or false)
    d.sum:SetShown(not full)
    if not full then
        local h = H.Store()
        local joined, left, bans, former = 0, 0, 0, 0
        local month = GetServerTime() - 30 * 86400
        for _, e in ipairs(h and h.log or {}) do
            if e.t >= month then if e.k == "join" then joined = joined + 1 elseif e.k == "left" then left = left + 1 end end
        end
        for full2, p in pairs(h and h.p or {}) do
            if p.ban then bans = bans + 1 end
            if p.left and not GH.roster[full2] then former = former + 1 end
        end
        d.info:SetText(("Last 30 days: |cff58d873%d joined|r, |cffff8a60%d left|r\nFormer members: %d\nDo not invite: %d%s"):format(joined, left, former, bans,
            h and h.since and ("\nRecorded here since " .. H.Date(h.since)) or ""))
        local can = H.CanImport()
        d.imp:SetActive(can)
        d.impText:SetText(can and "Guild Roster Manager is on. This copies its join dates, ranks, notes, bans, former members, alts and log. Do this before you remove it."
            or "Coming from Guild Roster Manager? Turn it on, log in once, and copy its data here.")
        d.levels:Refresh()
        d.tell:Refresh()
        return
    end
    local p, e = H.Person(full) or {}, GH.roster[full]
    d.name:SetText(Name(full))
    if e then d.sub:SetText(("Level %d  -  %s"):format(e.level or 0, e.rankName or ""))
    elseif p.left then d.sub:SetText((p.by and ("|cffff6060Removed|r by " .. GH.Short(p.by)) or "Left") .. ", " .. H.Date(p.left))
    else d.sub:SetText("Not in the guild") end
    local lines = {}
    if p.j then lines[1] = "In the guild " .. (e and "for " .. H.Span(p.j) or "from " .. H.Date(p.j)) end
    if not e and p.main and p.main ~= full then lines[#lines + 1] = "Alt of " .. GH.Short(p.main) end
    for i, r in ipairs(p.ranks or {}) do
        if i <= 4 then lines[#lines + 1] = r[1] .. "  |cffb3a78csince " .. H.Date(r[2]) .. "|r" end
    end
    d.ranks:SetText(#lines > 0 and table.concat(lines, "\n") or "|cffb3a78cNothing recorded yet.|r")
    local key = full .. (p.rev or 0) .. (p.j or 0)
    if state.loaded ~= key then
        state.loaded = key
        state.ban = p.ban and true or false
        d.join:SetText(p.j and date("%m/%d/%Y", p.j) or "")
        d.note:SetText(p.note or "")
        d.why:SetText(p.ban and p.ban.why or "")
    end
    d.ban:Refresh()
    d.why:SetShown(state.ban)
    d.card:SetActive(e and true or false)
end

function Paint()
    if not panel or not panel:IsShown() then return end
    state.list = List()
    local h = H.Store()
    panel.empty:SetText(#state.list > 0 and "" or state.query ~= "" and "Nothing matches."
        or state.show == "former" and "Nobody has left since Guild Hall started recording."
        or state.show == "ban" and "Nobody is on the list.\nSearch a name to add someone."
        or state.show == "old" and "Nothing copied yet." or h and h.since and "Nothing has happened yet.\nGuild Hall now records what changes in the guild." or "Reading the guild roster...")
    -- a typed name that isn't anyone here can go straight on the list
    local add = state.show == "ban" and #state.list == 0 and state.query:match("^%s*(%a[^%s%-]*[%s%-]?[^%s]*)%s*$")
    panel.add:SetShown(add and #add >= 3 or false)
    if add then
        panel.add.who = add:gsub("%s", "-")
        panel.add:SetLabel("Add " .. add)
        panel.add:SetWidth(math.min(300, panel.add.label:GetStringWidth() + 30))
    end
    panel.count:SetText(#state.list .. (#state.list == 1 and " entry" or " entries"))
    panel.show:Refresh()
    PaintList()
    PaintPerson()
end
UI.Paint = Paint
local soon
local function Soon()
    if soon or not panel or not panel:IsShown() then return end
    soon = true
    C_Timer.After(0.3, function() soon = nil; Paint() end)
end
GH.Listen("HIST", Soon)
GH.Listen("ROSTER", Soon)

local function Msg(text, bad)
    panel.msg:SetText(text or "")
    if bad then panel.msg:SetTextColor(1, 0.38, 0.38) else panel.msg:SetTextColor(0.35, 0.85, 0.45) end
end
function UI.Select(full)
    if not H.Allowed() then return end
    GH.Window.Open(nil, "history")
    state.sel, state.loaded = full, nil
    Msg("")
    Paint()
end
local function Save()
    local d, full = panel.d, state.sel
    if not full then return end
    local old = H.Person(full) or {}
    local joined = d.join:GetText()
    -- read them all first: saving one repaints the boxes
    local note, why, ban = d.note:GetText(), d.why:GetText(), state.ban
    if joined ~= (old.j and date("%m/%d/%Y", old.j) or "") then
        local ok, err = H.SetJoined(full, joined)
        if not ok then Msg(err, true); return end
    end
    H.SetNote(full, note)
    if ban ~= (old.ban and true or false) or (ban and why ~= (old.ban and old.ban.why or "")) then H.SetBan(full, ban, why) end
    d.join:ClearFocus(); d.note:ClearFocus(); d.why:ClearFocus()
    state.loaded = nil
    Msg("Saved.")
    Paint()
end

--------------------------------------------------------------------------------
-- Export window
--------------------------------------------------------------------------------
local export
local function ShowExport()
    if not export then
        local T = S.T()
        export = CreateFrame("Frame", "CysGuildHallRosterExport", UIParent)
        export:SetSize(460, 400)
        export:SetPoint("CENTER", 0, 40)
        export:SetFrameStrata("DIALOG")
        export:EnableMouse(true)
        S.Chrome(export)
        tinsert(UISpecialFrames, "CysGuildHallRosterExport")
        local title = S.Text(export, 14, T.brand)
        title:SetPoint("TOPLEFT", 14, -12)
        title:SetText("Export member list")
        local x = S.Close(export)
        x:SetPoint("TOPRIGHT", -5, -5)
        x:SetScript("OnClick", function() export:Hide() end)
        local box = S.Panel(export, T.field)
        box:SetPoint("TOPLEFT", 14, -38)
        box:SetPoint("BOTTOMRIGHT", -14, 44)
        local sf = CreateFrame("ScrollFrame", nil, box)
        sf:SetPoint("TOPLEFT", 8, -8)
        sf:SetPoint("BOTTOMRIGHT", -8, 8)
        local edit = CreateFrame("EditBox", nil, sf)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        edit:SetWidth(416)
        S.SetFont(edit, 11)
        edit:SetTextColor(T.text[1], T.text[2], T.text[3])
        edit:SetScript("OnEscapePressed", function() export:Hide() end)
        sf:SetScrollChild(edit)
        sf:EnableMouseWheel(true)
        sf:SetScript("OnMouseWheel", function(s, delta)
            s:SetVerticalScroll(math.min(math.max(0, edit:GetHeight() - s:GetHeight()), math.max(0, s:GetVerticalScroll() - delta * 40)))
        end)
        export.edit = edit
        local hint = S.Text(export, 11, SOFT)
        hint:SetPoint("BOTTOMLEFT", 16, 18)
        hint:SetText("Ctrl+C to copy, then paste in a spreadsheet.")
    end
    export:Show()
    export.edit:SetText(H.Export())
    export.edit:SetFocus()
    export.edit:HighlightText()
end

--------------------------------------------------------------------------------
-- Build (called by the main window once)
--------------------------------------------------------------------------------
local function Tip(w, title, text)
    w:HookScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        GameTooltip:SetText(title, 1, 1, 1)
        if text then GameTooltip:AddLine(text, SOFT[1], SOFT[2], SOFT[3], true) end
        GameTooltip:Show()
    end)
    w:HookScript("OnLeave", function() GameTooltip:Hide() end)
end
function UI.Build(frame)
    local T = S.T()
    panel = CreateFrame("Frame", nil, frame)
    panel:SetPoint("TOPLEFT", frame.body, "TOPLEFT", 2, 0)
    panel:SetPoint("BOTTOMRIGHT", frame.body, "BOTTOMRIGHT", -2, 2)
    panel:SetFrameLevel(frame:GetFrameLevel() + 30)
    panel:EnableMouse(true)
    S.Tex(panel, "BACKGROUND", { T.bg[1], T.bg[2], T.bg[3], 1 }):SetAllPoints()
    panel:Hide()
    panel:SetScript("OnShow", function() Msg(""); Paint() end)

    local search = S.EditBox(panel, 260, 24)
    search:SetPoint("TOPLEFT", 8, -4)
    search:SetSearch()
    search.hint:SetText("Search by name or text...")
    search:SetScript("OnTextChanged", function(e)
        e.hint:SetShown(e:GetText() == "")
        state.query, state.off = e:GetText() or "", 0
        Paint()
    end)
    panel.show = S.Dropdown(panel, 206, 24, function()
        local out, h = {}, H.Store()
        for _, x in ipairs(SHOW) do if x[1] ~= "old" or (h and h.old and #h.old > 0) then out[#out + 1] = x end end
        return out
    end, function() return state.show end, function(v) state.show, state.off = v, 0; Paint() end)
    panel.show:SetPoint("LEFT", search, "RIGHT", 8, 0)
    Tip(panel.show, "What to list")

    local box = S.Panel(panel, T.field)
    box:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 0, -8)
    box:SetSize(LIST_W, ROWS * ROW_H + 4)
    box:EnableMouseWheel(true)
    box:SetScript("OnMouseWheel", function(_, d) state.off = state.off - d * 3; PaintList() end)
    panel.sb = S.ScrollBar(box, function(off) state.off = off; PaintList() end)
    panel.sb:SetPoint("TOPRIGHT", -1, -3)
    panel.sb:SetPoint("BOTTOMRIGHT", -1, 3)
    panel.empty = S.Text(box, 12, SOFT, "CENTER")
    panel.empty:SetPoint("CENTER")
    panel.empty:SetWidth(360)
    panel.empty:SetSpacing(3)
    panel.rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, box)
        r:SetHeight(ROW_H)
        r:SetPoint("TOPLEFT", 2, -2 - (i - 1) * ROW_H)
        r:SetPoint("TOPRIGHT", -8, -2 - (i - 1) * ROW_H)
        if i % 2 == 0 then S.Tex(r, "BACKGROUND", { 1, 1, 1, 0.022 }, -1):SetAllPoints() end
        r.hl = S.Tex(r, "BACKGROUND", T.cardHover)
        r.hl:SetAllPoints()
        r.hl:Hide()
        r.sel = S.Selection(r)
        r.sel:Hide()
        r.date = S.Text(r, 11, SOFT)
        r.date:SetPoint("LEFT", 8, 0)
        r.name = S.Text(r, 12, T.text)
        r.name:SetPoint("LEFT", 84, 0)
        r.name:SetWidth(130)
        r.name:SetWordWrap(false)
        r.text = S.Text(r, 11, T.text)
        r.text:SetWordWrap(false)
        r:SetScript("OnClick", function(s)
            if not (s.data and s.data.n) then return end
            state.sel, state.loaded = s.data.n ~= state.sel and s.data.n or nil, nil
            Msg("")
            Paint()
        end)
        r:SetScript("OnEnter", function(s)
            s.hl:Show()
            local x = s.data
            if not x then return end
            GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
            GameTooltip:SetText(x.n and GH.Short(x.n) or "Guild Roster Manager", 1, 1, 1)
            GameTooltip:AddLine(x.line or x.text, T.text[1], T.text[2], T.text[3], true)
            local e = x.e
            if e and (e.k == "note" or e.k == "onote") then GameTooltip:AddLine("Before: " .. Quoted(e.b), SOFT[1], SOFT[2], SOFT[3], true) end
            if e and (e.k == "up" or e.k == "down") and e.a then GameTooltip:AddLine("Was " .. e.a, SOFT[1], SOFT[2], SOFT[3]) end
            if e and e.w then GameTooltip:AddLine("Seen when you logged in; it happened after " .. H.Date(e.w) .. ".", SOFT[1], SOFT[2], SOFT[3], true) end
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function(s) s.hl:Hide(); GameTooltip:Hide() end)
        panel.rows[i] = r
    end
    panel.add = S.Button(box, 160, 24, "")
    panel.add:SetPoint("CENTER", 0, -44)
    panel.add:SetScript("OnClick", function(s)
        local full = GH.FindMember(s.who) or s.who
        H.SetBan(full, true, "")
        state.sel, state.loaded = full, nil
        search:SetText("")
        Msg("Added. You can write the reason here.")
        Paint()
    end)
    panel.count = S.Text(panel, 11, SOFT)
    panel.count:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 4, -8)

    local d = S.Panel(panel, T.card)
    d:SetPoint("TOPLEFT", box, "TOPRIGHT", 10, 32)
    d:SetPoint("BOTTOMRIGHT", -8, 8)
    S.Watermark(d)
    panel.d = d
    panel.msg = S.Text(d, 11, SOFT)
    panel.msg:SetPoint("BOTTOMLEFT", 12, 44)
    panel.msg:SetPoint("RIGHT", -12, 0)

    -- nobody picked: numbers, settings, import, export
    local sum = CreateFrame("Frame", nil, d)
    sum:SetAllPoints()
    d.sum = sum
    local hd = S.Heading(sum, "Overview")
    hd:SetPoint("TOPLEFT", 19, -14)
    d.info = S.Text(sum, 12, T.text)
    d.info:SetPoint("TOPLEFT", 12, -36)
    d.info:SetPoint("RIGHT", -12, 0)
    d.info:SetSpacing(4)
    local lt = S.Text(sum, 11, SOFT)
    lt:SetPoint("TOPLEFT", 12, -124)
    lt:SetText("Record levels")
    d.levels = S.Dropdown(sum, 130, 20, function()
        return { { "all", "Every level" }, { "ten", "Every 10" }, { "cap", "Only level 60" }, { "off", "Never" } }
    end, function() return GH.db.settings.histLevels or "ten" end, function(v) GH.db.settings.histLevels = v; d.levels:Refresh() end)
    d.levels:SetPoint("LEFT", lt, "RIGHT", 8, 0)
    d.tell = S.Check(sum, "Tell me at login what I missed", function() return GH.db.settings.histTell ~= false end, function(v) GH.db.settings.histTell = v and true or false end)
    d.tell:SetPoint("TOPLEFT", 12, -150)
    local ih = S.Heading(sum, "Guild Roster Manager")
    ih:SetPoint("TOPLEFT", 19, -188)
    d.impText = S.Text(sum, 11, SOFT)
    d.impText:SetPoint("TOPLEFT", 12, -208)
    d.impText:SetPoint("RIGHT", -12, 0)
    d.impText:SetWordWrap(true)
    d.impText:SetSpacing(2)
    d.imp = S.Primary(S.Button(sum, 130, 24, "Copy its data"))
    d.imp:SetPoint("TOPLEFT", 12, -274)
    d.imp:SetScript("OnClick", function()
        local c, err = H.Import()
        if not c then Msg(err, true); return end
        Msg("Copied.")
        GH.Print(("copied from Guild Roster Manager: %d join dates, %d notes, %d do not invite, %d former members, %d alts, %d log lines."):format(c.joined, c.notes, c.bans, c.former, c.alts, c.lines))
        Paint()
    end)
    local ex = S.Button(sum, 130, 24, "Export member list")
    ex:SetPoint("BOTTOMLEFT", 12, 12)
    ex:SetScript("OnClick", ShowExport)
    Tip(ex, "Export member list", "Everyone in the guild with class, rank, join date, main and notes, as text for a spreadsheet.")

    -- one person
    local b = CreateFrame("Frame", nil, d)
    b:SetAllPoints()
    d.person = b
    d.name = S.Text(b, 15, T.text)
    d.name:SetPoint("TOPLEFT", 12, -14)
    d.name:SetWordWrap(false)
    d.sub = S.Text(b, 12, SOFT)
    d.sub:SetPoint("TOPLEFT", 12, -34)
    d.sub:SetPoint("RIGHT", -12, 0)
    d.sub:SetWordWrap(false)
    local close = S.Close(b)
    close:SetPoint("TOPRIGHT", -6, -8)
    close:SetScript("OnClick", function() state.sel, state.loaded = nil, nil; Msg(""); Paint() end)
    d.ranks = S.Text(b, 12, T.text)
    d.ranks:SetPoint("TOPLEFT", 12, -60)
    d.ranks:SetPoint("RIGHT", -12, 0)
    d.ranks:SetSpacing(4)
    local function Field(label, y, max, hint)
        local l = S.Text(b, 11, SOFT)
        l:SetPoint("TOPLEFT", 12, y)
        l:SetText(label)
        local e = S.EditBox(b, 100, 22)
        e:SetPoint("TOPLEFT", 12, y - 16)
        e:SetMaxLetters(max)
        e.hint:SetText(hint)
        e:SetScript("OnTextChanged", function(s) s.hint:SetShown(s:GetText() == "") end)
        e:SetScript("OnEnterPressed", Save)
        return e
    end
    d.join = Field("Joined", -164, 10, "11/19/2026")
    d.note = Field("Note for officers", -212, 90, "Only officers with Guild Hall see it")
    d.note:SetPoint("RIGHT", -12, 0)
    d.ban = S.Check(b, "Do not invite", function() return state.ban end, function(v) state.ban = v and true or false; d.why:SetShown(state.ban) end)
    d.ban:SetPoint("TOPLEFT", 12, -262)
    d.why = S.EditBox(b, 100, 22)
    d.why:SetPoint("TOPLEFT", 12, -284)
    d.why:SetPoint("RIGHT", -12, 0)
    d.why:SetMaxLetters(60)
    d.why.hint:SetText("Why?")
    d.why:SetScript("OnTextChanged", function(s) s.hint:SetShown(s:GetText() == "") end)
    d.why:SetScript("OnEnterPressed", Save)
    d.save = S.Primary(S.Button(b, 90, 24, "Save"))
    d.save:SetPoint("BOTTOMLEFT", 12, 12)
    d.save:SetScript("OnClick", Save)
    d.card = S.Button(b, 110, 24, "Member card")
    d.card:SetPoint("LEFT", d.save, "RIGHT", 6, 0)
    d.card:SetScript("OnClick", function() if state.sel then GH.RosterPanel.Select(state.sel) end end)
    return panel
end
