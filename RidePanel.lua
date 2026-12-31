--------------------------------------------------------------------------------
-- Cys's Guild Hall - Rides page (Members tab) and the small pop-up for helpers.
-- Left: what is being asked for now. Right: ask for something, who is around, what you help with.
-- Data: Rides.lua.
--------------------------------------------------------------------------------
local GH = CysGuildHall
local S, R = GH.Style, GH.Rides
local UI = {}
GH.RidePanel = UI

local ROWS, ROW_H, LIST_W, WHO = 8, 49, 430, 5
local SOFT = { 0.84, 0.77, 0.62 }
local panel, pop
local state = { off = 0, whoOff = 0, k = "s", n = 1, food = "b" }
local Paint, PaintPop

local function Msg(text, bad)
    if not panel then return end
    panel.msg:SetText(text or "")
    if bad then panel.msg:SetTextColor(1, 0.45, 0.4) else panel.msg:SetTextColor(0.35, 0.85, 0.45) end
end

-- the buttons of one ask, laid out from the right edge
local function PaintButtons(list, acts, at, y)
    local left
    for i, b in ipairs(list) do
        local a = acts[i]
        b.act = a
        b:SetShown(a and true or false)
        if a then
            b:SetLabel(a[1])
            if a[3] then S.Primary(b) else S.Plain(b) end
            b:SetWidth(math.max(56, math.ceil(b.label:GetStringWidth()) + 18))
            b:ClearAllPoints()
            if left then b:SetPoint("RIGHT", left, "LEFT", -5, 0) else b:SetPoint("BOTTOMRIGHT", at, "BOTTOMRIGHT", -8, y) end
            left = b
        end
    end
end
local function MakeButtons(parent, say)
    local out = {}
    for i = 1, 3 do
        local b = S.Button(parent, 60, 20, "")
        b:SetScript("OnClick", function(s)
            if not s.act then return end
            local ok, err = s.act[2]()
            if not ok and err then say(err) end
            Paint()
            PaintPop()
        end)
        out[i] = b
    end
    return out
end

--------------------------------------------------------------------------------
-- The page
--------------------------------------------------------------------------------
local function PaintWho()
    local T = S.T()
    local list = R.Helpers(state.k)
    local max = math.max(0, #list - WHO)
    state.whoOff = math.max(0, math.min(max, state.whoOff))
    for i, r in ipairs(panel.who) do
        local x = list[state.whoOff + i]
        r.data = x
        r:SetShown(x and true or false)
        if x then
            r.name:SetText(R.Hex(x.who))
            r.right:SetText(x.yes and "|cff58d873Helps|r" .. (x.zone and "  " .. x.zone or "") or x.zone or "")
            local c = x.yes and T.green or T.dim
            r.dot:SetColorTexture(c[1], c[2], c[3], x.yes and 1 or 0.5)
        end
    end
    local class = R.KINDS[state.k].class == "MAGE" and "Mages" or "Warlocks"
    panel.whoHead:SetText(class .. " online" .. (#list > 0 and "  |cfff4f1ea" .. #list .. "|r" or ""))
    panel.whoNone:SetText(#list == 0 and ("No guild " .. class .. " online right now.") or "")
    panel.whoMore:SetText(max > 0 and "Scroll for more" or "")
end

function Paint()
    if not panel or not panel:IsShown() then return end
    local list = R.List()
    local max = math.max(0, #list - ROWS)
    state.off = math.max(0, math.min(max, state.off))
    for i, row in ipairs(panel.rows) do
        local r = list[state.off + i]
        row:SetShown(r and true or false)
        if r then
            row.icon:SetTexture(R.KINDS[r.k].icon)
            local acts = R.Actions(r)
            PaintButtons(row.btns, acts, row, 14)
            local e = GH.RosterEntry(r.by)
            local mine = r.by == GH.Me()
            row.text:SetText((mine and "You need %s" or R.Hex(r.by) .. " needs %s"):format(R.What(r)))
            local where = not mine and e and e.zone and "In " .. e.zone .. ". " or ""
            row.sub:SetText(r.note ~= "" and r.st == "o" and where .. "\"" .. r.note .. "\"" or r.st == "o" and where .. R.State(r) or R.State(r))
            local last = row.btns[#acts]
            for _, t in ipairs({ row.text, row.sub }) do
                if last then t:SetPoint("RIGHT", last, "LEFT", -8, 0) else t:SetPoint("RIGHT", row, "RIGHT", -10, 0) end
            end
            row.tip = r
        end
    end
    panel.sb:Update(state.off, max, ROWS, math.max(1, #list))
    panel.none:SetText(#list == 0 and (GH.Guild() and "Nobody needs anything right now.\n\nStuck somewhere? Ask on the right, and guild\nWarlocks or Mages who help get a pop-up." or "You are not in a guild.") or "")

    -- the form
    panel.what:Refresh()
    panel.where:SetShown(state.k == "s")
    panel.people:SetShown(state.k == "s")
    panel.city:SetShown(state.k == "p")
    panel.food:SetShown(state.k == "f")
    panel.stacks:SetShown(state.k == "f")
    for _, d in ipairs({ panel.people, panel.city, panel.food, panel.stacks }) do d:Refresh() end
    local mine = R.Mine() ~= nil
    panel.ask:SetActive(not mine)
    if state.asked and not mine then state.asked = nil; Msg() end   -- "Asked" goes away with it
    PaintWho()

    -- what you help with
    local could = R.Could()
    for i, c in ipairs(panel.help) do
        c.k = could[i]
        c:SetShown(could[i] and true or false)
        if could[i] then
            c.label:SetText(could[i] == "s" and "Ask me for summons" or could[i] == "p" and "Ask me for portals" or "Ask me for food and water")
            c:SetWidth(22 + c.label:GetStringWidth())
            c:Refresh()
        end
    end
    panel.helpNote:SetText(#could == 0 and "Only Warlocks and Mages can help with these. Log in on yours and tick it there."
        or "You get a pop-up when a guildmate asks. Not in a fight, a dungeon or a raid.")
    panel.helpNote:SetPoint("TOPLEFT", 12, -346 - #could * 22)
end
UI.Paint = Paint

local timer
local function Soon()
    if timer then return end
    timer = C_Timer.NewTimer(0.2, function() timer = nil; Paint(); PaintPop() end)
end
GH.Listen("RIDES", Soon)
GH.Listen("ROSTER", Soon)
GH.On("GROUP_ROSTER_UPDATE", Soon)

local function Ask()
    panel.where:ClearFocus()
    panel.note:ClearFocus()
    local w = state.k == "s" and panel.where:GetText() or state.k == "p" and state.city or state.food
    local r, err = R.Ask(state.k, w, state.n, panel.note:GetText())
    if not r then Msg(err, true) return end
    panel.note:SetText("")
    local yes = 0
    for _, x in ipairs(R.Helpers(state.k)) do if x.yes then yes = yes + 1 end end
    Msg(yes > 0 and ("Asked. %d %s online."):format(yes, yes == 1 and "helper is" or "helpers are") or "Asked. It stays up for 15 minutes.")
    state.asked = true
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
    panel:SetScript("OnShow", function() Msg(); if pop then pop:Hide() end end)
    panel:SetScript("OnHide", function() GameTooltip:Hide(); Soon() end)

    -- asked for now
    local box = S.Panel(panel, T.card, T.border)
    box:SetPoint("TOPLEFT", 8, -6)
    box:SetSize(LIST_W, ROWS * ROW_H + 4)
    box:EnableMouseWheel(true)
    box:SetScript("OnMouseWheel", function(_, delta) state.off = state.off - delta; Paint() end)
    panel.sb = S.ScrollBar(box, function(off) state.off = off; Paint() end)
    panel.sb:SetPoint("TOPRIGHT", -3, -4)
    panel.sb:SetPoint("BOTTOMRIGHT", -3, 4)
    panel.none = S.Text(box, 12, SOFT, "CENTER")
    panel.none:SetPoint("CENTER")
    panel.none:SetSpacing(3)
    panel.rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Frame", nil, box)
        r:SetHeight(ROW_H)
        r:SetPoint("TOPLEFT", 2, -2 - (i - 1) * ROW_H)
        r:SetPoint("TOPRIGHT", -13, -2 - (i - 1) * ROW_H)
        if i > 1 then
            local l = S.Tex(r, "ARTWORK", T.line)
            l:SetHeight(1)
            l:SetPoint("TOPLEFT", 8, 0)
            l:SetPoint("TOPRIGHT", -8, 0)
        end
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(28, 28)
        r.icon:SetPoint("LEFT", 8, 0)
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.text = S.Text(r, 12, T.text)
        r.text:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 9, 0)
        r.text:SetWordWrap(false)
        r.sub = S.Text(r, 11, SOFT)
        r.sub:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 9, 0)
        r.sub:SetWordWrap(false)
        r.btns = MakeButtons(r, function(e) Msg(e, true) end)
        r:EnableMouse(true)
        r:SetScript("OnEnter", function(s)
            local x = s.tip
            if not x then return end
            GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
            GameTooltip:SetText(GH.Short(x.by) .. " needs " .. R.What(x), 1, 1, 1, 1, true)
            if x.note ~= "" then GameTooltip:AddLine("\"" .. x.note .. "\"", 1, 1, 1, true) end
            GameTooltip:AddLine(R.State(x), SOFT[1], SOFT[2], SOFT[3], true)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        panel.rows[i] = r
    end

    -- ask
    local d = S.Panel(panel, T.card, T.border)
    d:SetPoint("TOPLEFT", box, "TOPRIGHT", 10, 0)
    d:SetPoint("BOTTOMRIGHT", -8, 8)
    S.Watermark(d)
    S.Heading(d, "What do you need?"):SetPoint("TOPLEFT", 19, -14)
    panel.what = S.Dropdown(d, 140, 22, function()
        local t = {}
        for i, k in ipairs(R.ORDER) do t[i] = { k, R.KINDS[k].name } end
        return t
    end, function() return state.k end, function(v) state.k = v; state.n = 1; state.whoOff = 0; Msg(); Paint() end)
    panel.what:SetPoint("TOPLEFT", 12, -36)
    panel.people = S.Dropdown(d, 110, 22, function()
        local t = { { 1, "Just me" } }
        for i = 2, 5 do t[i] = { i, i .. " people" } end
        return t
    end, function() return state.n end, function(v) state.n = v; Paint() end)
    panel.people:SetPoint("LEFT", panel.what, "RIGHT", 6, 0)
    panel.stacks = S.Dropdown(d, 110, 22, function()
        local t = { { 1, "1 stack" } }
        for i = 2, 10 do t[i] = { i, i .. " stacks" } end
        return t
    end, function() return state.n end, function(v) state.n = v; Paint() end)
    panel.stacks:SetPoint("LEFT", panel.what, "RIGHT", 6, 0)
    panel.where = S.EditBox(d, 256, 22)
    panel.where:SetPoint("TOPLEFT", 12, -64)
    panel.where:SetMaxLetters(40)
    panel.where.hint:SetText("Where to? A zone, town or dungeon")
    panel.city = S.Dropdown(d, 256, 22, function()
        local t = {}
        for i, c in ipairs(R.Cities()) do t[i] = { c, c } end
        return t
    end, function() return state.city end, function(v) state.city = v; Paint() end)
    panel.city.placeholder = "Pick a city"
    panel.city:SetPoint("TOPLEFT", 12, -64)
    panel.food = S.Dropdown(d, 256, 22, function() return R.FOOD end, function() return state.food end, function(v) state.food = v; Paint() end)
    panel.food:SetPoint("TOPLEFT", 12, -64)
    panel.note = S.EditBox(d, 256, 22)
    panel.note:SetPoint("TOPLEFT", 12, -92)
    panel.note:SetMaxLetters(60)
    panel.note.hint:SetText("Note, if you like: where to meet, a tip...")
    for _, e in ipairs({ panel.where, panel.note }) do
        e:SetScript("OnTextChanged", function(s) s.hint:SetShown(s:GetText() == "") end)
        e:SetScript("OnEnterPressed", Ask)
    end
    local tell = S.Check(d, "Ask in guild chat too", function() return GH.db.settings.rideTell end, function(v) GH.db.settings.rideTell = v and true or false end)
    tell:SetPoint("TOPLEFT", 12, -121)
    tell:HookScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        GameTooltip:SetText("One line in guild chat, for guildmates who don't run Guild Hall.", 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    tell:HookScript("OnLeave", function() GameTooltip:Hide() end)
    panel.ask = S.Primary(S.Button(d, 80, 24, "Ask"))
    panel.ask:SetPoint("TOPLEFT", 12, -146)
    panel.ask:SetScript("OnClick", Ask)
    panel.msg = S.Text(d, 11, SOFT)
    panel.msg:SetPoint("LEFT", panel.ask, "RIGHT", 10, 0)
    panel.msg:SetPoint("RIGHT", d, "RIGHT", -10, 0)
    panel.msg:SetWordWrap(true)

    -- who is around
    panel.whoHead = S.Heading(d, "")
    panel.whoHead:SetPoint("TOPLEFT", 19, -186)
    panel.whoMore = S.Text(d, 11, SOFT, "RIGHT")
    panel.whoMore:SetPoint("TOPRIGHT", -12, -187)
    panel.whoNone = S.Text(d, 11, SOFT)
    panel.whoNone:SetPoint("TOPLEFT", 12, -208)
    panel.who = {}
    for i = 1, WHO do
        local r = CreateFrame("Button", nil, d)
        r:SetHeight(20)
        r:SetPoint("TOPLEFT", 6, -204 - (i - 1) * 20)
        r:SetPoint("TOPRIGHT", -6, -204 - (i - 1) * 20)
        r.hl = S.Tex(r, "BACKGROUND", T.cardHover)
        r.hl:SetAllPoints()
        r.hl:Hide()
        r.dot = r:CreateTexture(nil, "ARTWORK")
        r.dot:SetSize(6, 6)
        r.dot:SetPoint("LEFT", 6, 0)
        r.name = S.Text(r, 12, T.text)
        r.name:SetPoint("LEFT", 18, 0)
        r.right = S.Text(r, 11, SOFT, "RIGHT")
        r.right:SetPoint("RIGHT", -6, 0)
        r.right:SetPoint("LEFT", r.name, "RIGHT", 8, 0)
        r.right:SetWordWrap(false)
        r:SetScript("OnEnter", function(s)
            s.hl:Show()
            if not s.data then return end
            GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
            GameTooltip:SetText(GH.Short(s.data.who), 1, 1, 1)
            GameTooltip:AddLine(s.data.yes and "Said they help: gets a pop-up when you ask." or "Hasn't said they help, so no pop-up for them. A whisper works.", SOFT[1], SOFT[2], SOFT[3], true)
            GameTooltip:AddLine("Click to whisper.", SOFT[1], SOFT[2], SOFT[3])
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function(s) s.hl:Hide(); GameTooltip:Hide() end)
        r:SetScript("OnClick", function(s) if s.data then R.Whisper(s.data.who) end end)
        r:EnableMouseWheel(true)
        r:SetScript("OnMouseWheel", function(_, delta) state.whoOff = state.whoOff - delta; PaintWho() end)
        panel.who[i] = r
    end

    -- helping
    S.Heading(d, "I can help"):SetPoint("TOPLEFT", 19, -320)
    panel.help = {}
    for i = 1, 2 do
        local c
        c = S.Check(d, "", function() return c and c.k and R.Helping(c.k) end, function(v) R.SetHelping(c.k, v) end)
        c:SetPoint("TOPLEFT", 12, -340 - (i - 1) * 22)
        panel.help[i] = c
    end
    panel.helpNote = S.Text(d, 11, SOFT)
    panel.helpNote:SetPoint("TOPLEFT", 12, -346)
    panel.helpNote:SetPoint("RIGHT", d, "RIGHT", -12, 0)
    panel.helpNote:SetWordWrap(true)
    panel.helpNote:SetSpacing(2)
    return panel
end

--------------------------------------------------------------------------------
-- The pop-up: somebody needs what you help with, then the one you took until it is done.
-- Never in a fight, and new ones not in a dungeon, raid or battleground.
--------------------------------------------------------------------------------
local SHOW_FOR = 60
local seen = {}      -- [id] = true: answered Not now, or shown long enough
local hidden         -- id of the job whose pop-up was closed

local function BuildPop()
    local T = S.T()
    pop = CreateFrame("Frame", "CysGuildHallRide", UIParent)
    pop:SetSize(340, 92)
    pop:SetFrameStrata("DIALOG")   -- in front of the Guild Hall window
    pop:SetClampedToScreen(true)
    pop:SetMovable(true)
    pop:EnableMouse(true)
    pop:RegisterForDrag("LeftButton")
    S.Chrome(pop)
    pop:SetScript("OnDragStart", pop.StartMoving)
    pop:SetScript("OnDragStop", function(f)
        f:StopMovingOrSizing()
        local p, _, rp, x, y = f:GetPoint()
        GH.db.settings.ridePos = { p, rp, x, y }
    end)
    local pos = GH.db.settings.ridePos
    if pos then pop:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else pop:SetPoint("TOP", UIParent, "TOP", 0, -210) end
    pop.icon = pop:CreateTexture(nil, "ARTWORK")
    pop.icon:SetSize(32, 32)
    pop.icon:SetPoint("TOPLEFT", 11, -11)
    pop.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local close = S.Close(pop, 18)
    close:SetPoint("TOPRIGHT", -5, -5)
    close:SetScript("OnClick", function()
        if pop.job then hidden = pop.id else seen[pop.id or ""] = true end
        PaintPop()
    end)
    pop.text = S.Text(pop, 12, T.text)
    pop.text:SetPoint("TOPLEFT", 53, -10)
    pop.text:SetWidth(258)
    pop.text:SetWordWrap(true)
    pop.sub = S.Text(pop, 11, SOFT)
    pop.sub:SetPoint("TOPLEFT", pop.text, "BOTTOMLEFT", 0, -4)
    pop.sub:SetWidth(275)
    pop.sub:SetWordWrap(true)
    pop.btns = MakeButtons(pop, function(e) pop.err = e; C_Timer.After(5, function() pop.err = nil; PaintPop() end) end)
    pop:Hide()
end

local function Offer()
    if IsInInstance and IsInInstance() then return nil end
    for _, r in ipairs(R.List()) do
        if R.CanHelp(r) and R.Helping(r.k) and not seen[r.id] and not r.no then return r end
    end
end

function PaintPop()
    if not GH.db then return end
    local r = R.Job()
    if r and hidden == r.id then r = nil end
    local job = r ~= nil
    if not job and not R.Job() then r = Offer() end
    -- the page itself has the same buttons
    if not r or InCombatLockdown() or panel and panel:IsVisible() then
        if pop then pop:Hide() end
        return
    end
    if not pop then BuildPop() end
    local new = pop.id ~= r.id or pop.job ~= job
    pop.id, pop.job = r.id, job
    pop.icon:SetTexture(R.KINDS[r.k].icon)
    pop.text:SetText(("%s needs %s."):format(R.Hex(r.by), R.What(r)))
    local e = GH.RosterEntry(r.by)
    local sub = job and R.State(r) .. "." or e and e.zone and "They are in " .. e.zone .. "." or ""
    if r.note ~= "" then sub = sub .. (sub ~= "" and "\n" or "") .. "\"" .. r.note .. "\"" end
    pop.sub:SetText(pop.err and "|cffff7366" .. pop.err .. "|r" or sub)
    local acts = R.Actions(r)
    if not job then acts[#acts + 1] = { "Not now", function() seen[r.id] = true end } end
    PaintButtons(pop.btns, acts, pop, 8)
    pop:SetHeight(math.max(84, 10 + pop.text:GetStringHeight() + 4 + pop.sub:GetStringHeight() + 40))
    pop:Show()
    if new and not job then
        if PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.TELL_MESSAGE or 3081) end
        local id = r.id
        C_Timer.After(SHOW_FOR, function()
            -- still on the page and under For you on Home
            if pop.id == id and not pop.job then seen[id] = true; PaintPop() end
        end)
    end
end
UI.PaintPop = PaintPop

GH.On("PLAYER_REGEN_DISABLED", function() if pop then pop:Hide() end end)
GH.On("PLAYER_REGEN_ENABLED", Soon)
GH.On("PLAYER_ENTERING_WORLD", Soon)
