--------------------------------------------------------------------------------
-- Cys's Guild Hall - promoting and removing a whole list of members
-- The game doesn't let addons promote or remove anyone. It does let you press a button that runs
-- /gpromote and /gremove lines, so this window builds those lines from your rules on Officer tools
-- (a macro fits about seven names) and you press the button, or Ctrl+Shift+K, once per batch.
-- The key only works while the window is open, and nothing happens without a press.
--
-- Everyone is checked again at each press: a member who came back online or no longer fits the
-- rule is left alone. A name only counts as done when the guild roster shows it.
--------------------------------------------------------------------------------
local GH = CysGuildHall
local S = GH.Style
local A = {}
GH.Actions = A

local ROWS, ROW_H, W, KEY = 12, 24, 420, "CTRL-SHIFT-K"
local MACRO_MAX, WAIT, PAUSE, SETTLE = 255, 25, 1, 13
local SOFT = { 0.84, 0.77, 0.62, 1 }
local win
local state = { items = {}, off = 0 }

local function Officer() return GH.Officer() or {} end
local function Remove() return state.mode == "remove" end
local function Hex(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    return c and ("%02x%02x%02x"):format(c.r * 255 + 0.5, c.g * 255 + 0.5, c.b * 255 + 0.5) or "d6c49e"
end

-- members marked "always keep" (the whole player: saved under their main)
function A.Kept(key) local k = Officer().keep; return k and k[key] and true or false end
function A.SetKept(key, on)
    local o = Officer()
    o.keep = o.keep or {}
    o.keep[key] = on and true or nil
end

--------------------------------------------------------------------------------
-- The list and what happened to each name
--------------------------------------------------------------------------------
-- who fits right now: [full] = entry
local function Fits()
    local out = {}
    for _, d in ipairs(Remove() and GH.RosterPanel.Idle(true) or not Remove() and GH.RosterPanel.Due() or {}) do out[d.full] = d end
    return out
end
-- "todo", "off" (not ticked), "kept", "sent", "done", "failed", "gone" (left the list by themselves)
local function Status(it, fits)
    local e = GH.roster[it.full]
    if Remove() then
        if not e then return it.sent and "done" or "gone" end
        if A.Kept(it.key) then return "kept" end
    else
        if not e then return "gone" end
        if e.rank <= it.to then return "done" end
    end
    if it.sent then
        -- up, but not all the way: only trust that once the roster has been asked again, or the next
        -- press could move them one rank too far
        if not Remove() and e.rank ~= it.sentRank and GetTime() - it.sent >= SETTLE then it.sent, it.failed, it.step = nil, nil, true
        elseif GetTime() - it.sent < WAIT then return "sent"
        else it.sent, it.failed, it.on = nil, true, false end
    end
    -- halfway up a rule that skips ranks: the rule's own rank no longer matches, but they aren't there yet
    if not (fits[it.full] or it.step) then return "gone" end
    if it.on then return "todo" end
    return it.failed and "failed" or "off"
end

-- the names of the next press and its macro
local function Batch()
    local lines, names, size = {}, {}, 0
    for _, it in ipairs(state.items) do
        if it.status == "todo" then
            local e = GH.roster[it.full]
            local line = (Remove() and "/gremove " or "/gpromote ") .. e.raw
            -- /gpromote goes up one rank at a time: one line for every rank on the way
            if not Remove() then line = line .. ("\n" .. line):rep(e.rank - it.to - 1) end
            if size + #line + 1 > MACRO_MAX then break end
            size = size + #line + 1
            lines[#lines + 1], names[#names + 1] = line, it
        end
    end
    return table.concat(lines, "\n"), names
end
A.Batch = Batch

local function Refresh()
    local fits = Fits()
    local n = { todo = 0, sent = 0, done = 0, failed = 0 }
    for _, it in ipairs(state.items) do
        it.status = Status(it, fits)
        n[it.status] = (n[it.status] or 0) + 1
        it.next = nil
    end
    local text, names = Batch()
    for _, it in ipairs(names) do it.next = true end
    state.n, state.names = n, names
    return text, names
end

local SAY = {
    kept = "|cff9cc4ffAlways keep|r", sent = "|cffe8b54aSent...|r", failed = "|cffff6060Didn't work|r",
}
local function Paint()
    if not win or not win:IsShown() then return end
    Refresh()
    local n, items = state.n, state.items
    win.title:SetText(Remove() and "Remove members" or "Promote members")
    win.help:SetText(Remove()
        and ("Offline %d+ days on every character. Click a name to skip it, right-click to always keep that player."):format(Officer().days or 30)
        or "Who your rules say should move up. Click a name to skip it.")
    local max = math.max(0, #items - ROWS)
    state.off = math.max(0, math.min(max, state.off))
    for i, r in ipairs(win.rows) do
        local it = items[state.off + i]
        r.data = it
        r:SetShown(it and true or false)
        if it then
            local e = GH.roster[it.full] or it.e
            local s = it.status
            r.next:SetShown(it.next and true or false)
            r.mark:SetShown(s == "todo")
            r.name:SetText("|cff" .. (s == "todo" and Hex(e.class) or "b3a78c") .. GH.Short(it.full) .. "|r" .. (it.main and "  |cffb3a78calt|r" or ""))
            r.info:SetText(Remove() and (e.rankName or "") or ((e.rankName or "?") .. " |cffe8b54a>|r " .. (it.toName or "?")))
            r.right:SetText(s == "done" and (Remove() and "|cff58d873Removed|r" or "|cff58d873Promoted|r")
                or s == "gone" and (Remove() and "|cffb3a78cActive again|r" or "|cffb3a78cNo longer due|r")
                or SAY[s] or it.last or not Remove() and e.rank - it.to > 1 and ("%d ranks up"):format(e.rank - it.to) or "")
        end
    end
    win.sb:Update(state.off, max, ROWS, math.max(1, #items))
    win.empty:SetText(#items == 0 and (Remove() and "Nobody has been away that long." or "Nobody is due for a promotion.") or "")
    local k = #state.names
    win.go:SetAlpha(k > 0 and 1 or 0.4)
    win.go.label:SetText(k == 0 and (n.sent > 0 and "Waiting for the guild roster..." or n.done > 0 and "All done" or "Nobody ticked")
        or ("%s %d member%s"):format(Remove() and "Remove" or "Promote", k, k == 1 and "" or "s"))
    win.hint:SetText(k == 0 and "" or n.todo > k and ("or press Ctrl+Shift+K. The gold names go first, %d more after that."):format(n.todo - k) or "or press Ctrl+Shift+K")
    win.count:SetText(("%d ticked"):format(n.todo) .. (n.done > 0 and ("   |cff58d873%d done|r"):format(n.done) or "") .. (n.failed > 0 and ("   |cffff6060%d didn't work|r"):format(n.failed) or ""))
    local h = GH.Officer()
    if h and GH.RosterPanel.PaintSoon then GH.RosterPanel.PaintSoon() end
end
A.Paint = Paint

local function AskRoster()
    if IsInGuild() and C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() end
end

--------------------------------------------------------------------------------
-- The window
--------------------------------------------------------------------------------
local function Build()
    local T = S.T()
    win = CreateFrame("Frame", "CysGuildHallActions", UIParent)
    win:SetSize(W, 86 + ROWS * ROW_H + 100)
    win:SetPoint("CENTER", 0, 30)
    win:SetFrameStrata("DIALOG")
    win:SetClampedToScreen(true)
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    win:Hide()
    S.Chrome(win)
    tinsert(UISpecialFrames, "CysGuildHallActions")
    win.title = S.Text(win, 15, T.brand)
    win.title:SetPoint("TOPLEFT", 14, -12)
    win.title:SetWordWrap(false)
    local x = S.Close(win)
    x:SetPoint("TOPRIGHT", -6, -6)
    x:SetScript("OnClick", function() if not InCombatLockdown() then win:Hide() end end)
    win.help = S.Text(win, 11, SOFT)
    win.help:SetPoint("TOPLEFT", 14, -36)
    win.help:SetPoint("RIGHT", -14, 0)
    win.help:SetWordWrap(true)

    local box = S.Panel(win, T.field)
    box:SetPoint("TOPLEFT", 12, -72)
    box:SetPoint("RIGHT", -12, 0)
    box:SetHeight(ROWS * ROW_H + 4)
    box:EnableMouseWheel(true)
    box:SetScript("OnMouseWheel", function(_, d) state.off = state.off - d * 3; Paint() end)
    win.sb = S.ScrollBar(box, function(off) state.off = off; Paint() end)
    win.sb:SetPoint("TOPRIGHT", -1, -3)
    win.sb:SetPoint("BOTTOMRIGHT", -1, 3)
    win.empty = S.Text(box, 12, SOFT, "CENTER")
    win.empty:SetPoint("CENTER")
    win.rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, box)
        r:SetHeight(ROW_H)
        r:SetPoint("TOPLEFT", 2, -2 - (i - 1) * ROW_H)
        r:SetPoint("TOPRIGHT", -10, -2 - (i - 1) * ROW_H)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.hl = S.Tex(r, "BACKGROUND", T.cardHover)
        r.hl:SetAllPoints()
        r.hl:Hide()
        r.next = S.Selection(r) -- goes with the next press
        r.next:Hide()
        local tick = CreateFrame("Frame", nil, r)
        tick:SetSize(14, 14)
        tick:SetPoint("LEFT", 8, 0)
        S.Tex(tick, "BACKGROUND", T.field):SetAllPoints()
        S.Border(tick, T.line)
        r.mark = tick:CreateTexture(nil, "ARTWORK")
        r.mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        r.mark:SetSize(20, 20)
        r.mark:SetPoint("CENTER", 1, 1)
        r.mark:SetVertexColor(T.glow[1], T.glow[2], T.glow[3])
        r.name = S.Text(r, 12, T.text)
        r.name:SetPoint("LEFT", 28, 0)
        r.name:SetWidth(166)
        r.name:SetWordWrap(false)
        r.info = S.Text(r, 11, SOFT)
        r.info:SetPoint("LEFT", 198, 0)
        r.info:SetWidth(112)
        r.info:SetWordWrap(false)
        r.right = S.Text(r, 11, SOFT, "RIGHT")
        r.right:SetPoint("RIGHT", -6, 0)
        r:SetScript("OnClick", function(s, b)
            local it = s.data
            if not it then return end
            if b == "RightButton" then
                if Remove() then
                    local keep = not A.Kept(it.key)
                    A.SetKept(it.key, keep)
                    -- taken off "always keep": back in the list, but not ticked by itself
                    for _, o in ipairs(state.items) do if o.key == it.key then o.on = false end end
                end
            elseif it.status == "todo" or it.status == "off" or it.status == "failed" then
                it.on, it.failed = not it.on, nil
            end
            Paint()
        end)
        r:SetScript("OnEnter", function(s)
            s.hl:Show()
            local it = s.data
            if not it then return end
            local e = GH.roster[it.full] or it.e
            GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
            GameTooltip:SetText(GH.Short(it.full), 1, 1, 1)
            GameTooltip:AddLine(("Level %d  -  %s"):format(e.level or 0, e.rankName or "?"), 0.84, 0.77, 0.62)
            if it.main then GameTooltip:AddLine("Alt of " .. GH.Short(it.main), 0.84, 0.77, 0.62) end
            if not Remove() and e.rank - it.to > 1 then
                GameTooltip:AddLine(("The game goes one rank at a time, so guild chat shows %d promotions."):format(e.rank - it.to), 0.84, 0.77, 0.62, true)
            end
            if (e.note or "") ~= "" then GameTooltip:AddLine("Note: " .. e.note, 1, 1, 1, true) end
            if (e.onote or "") ~= "" then GameTooltip:AddLine("Officer note: " .. e.onote, 1, 1, 1, true) end
            local p = GH.History and GH.History.Person(it.full)
            if p and p.note then GameTooltip:AddLine("History note: " .. p.note, 1, 1, 1, true) end
            if it.failed then GameTooltip:AddLine("The guild roster didn't change. Your rank may not be allowed to do this.", 1, 0.38, 0.38, true) end
            if Remove() then GameTooltip:AddLine(A.Kept(it.key) and "Right-click: no longer always keep" or "Right-click: always keep this player", 0.6, 0.6, 0.6) end
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function(s) s.hl:Hide(); GameTooltip:Hide() end)
        win.rows[i] = r
    end
    win.count = S.Text(win, 11, SOFT)
    win.count:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 4, -8)

    -- the one secure button: the game runs its lines because you pressed it
    local go = CreateFrame("Button", "CysGuildHallActionsGo", win, "SecureActionButtonTemplate")
    go:SetPoint("BOTTOMLEFT", 12, 30)
    go:SetPoint("BOTTOMRIGHT", -12, 30)
    go:SetHeight(32)
    go:RegisterForClicks("AnyUp")
    go:SetAttribute("useOnKeyDown", false) -- Forever acts on the press by default, and an AnyUp button never sees one
    go:SetAttribute("type", "macro")
    go:SetAttribute("macrotext", "")
    go.bg = S.Tex(go, "BACKGROUND", T.brand)
    go.bg:SetAllPoints()
    go.hover = S.Tex(go, "BACKGROUND", { 1, 1, 1, 0.18 }, 2)
    go.hover:SetAllPoints()
    go.hover:Hide()
    go.label = S.Text(go, 13, T.ink, "CENTER")
    go.label:SetPoint("CENTER")
    go.label:SetShadowColor(0, 0, 0, 0)
    go:SetScript("OnEnter", function(s) s.hover:Show() end)
    go:SetScript("OnLeave", function(s) s.hover:Hide() end)
    go:SetScript("PreClick", function(s, mouse)
        if InCombatLockdown() then return end
        s:SetAttribute("macrotext", "")
        state.sending = nil
        if mouse ~= "LeftButton" or (state.last and GetTime() - state.last < PAUSE) then return end
        local text, names = Refresh()
        if #names == 0 then return end
        state.sending = names
        s:SetAttribute("macrotext", text)
    end)
    go:SetScript("PostClick", function(s)
        if InCombatLockdown() then return end
        s:SetAttribute("macrotext", "")
        local names = state.sending
        state.sending = nil
        if not names then return end
        state.last = GetTime()
        local o = Officer()
        for _, it in ipairs(names) do
            it.sent, it.sentRank, it.failed = GetTime(), GH.roster[it.full].rank, nil
            if not Remove() and it.sentRank - it.to > 1 then
                -- if they get stuck on a rank in between, they stay on the list (a day long)
                o.mid = o.mid or {}
                o.mid[it.full] = { to = it.to, t = GetServerTime() }
            end
        end
        for _, t in ipairs({ 2, 12 }) do C_Timer.After(t, AskRoster) end
        C_Timer.After(SETTLE + 0.5, Paint)
        C_Timer.After(WAIT + 0.5, Paint)
        Paint()
    end)
    win.go = go
    win.hint = S.Text(win, 11, SOFT, "CENTER")
    win.hint:SetPoint("BOTTOM", 0, 11)

    win:SetScript("OnShow", function() SetOverrideBindingClick(win, true, KEY, "CysGuildHallActionsGo") end)
    win:SetScript("OnHide", function() if not InCombatLockdown() then ClearOverrideBindings(win) end; GameTooltip:Hide() end)
end

-- mode: "promote" or "remove"; only = tick just this member (the button on a row of Officer tools)
function A.Open(mode, only)
    if InCombatLockdown() then GH.Print("not in combat."); return end
    if not GH.Guild() or GH.rosterCount == 0 then GH.Print("the guild roster is still loading, try again in a moment."); return end
    local allowed = mode == "remove" and CanGuildRemove or mode == "promote" and CanGuildPromote
    if not (allowed and allowed()) then GH.Print(mode == "remove" and "your rank can't remove members." or "your rank can't promote members."); return end
    if not win then Build() end
    state.mode, state.off, state.items = mode, 0, {}
    local kept = {}
    for _, d in ipairs(Remove() and GH.RosterPanel.Idle(true) or not Remove() and GH.RosterPanel.Due() or {}) do
        local it = { full = d.full, e = d.e, main = d.main, key = d.key or d.full, to = d.to, toName = d.to and GH.RosterPanel.RankName(d.to),
            last = d.lastH and GH.RosterPanel.LastText({ lastH = d.lastH }) }
        it.on = not only or only == d.full
        local list = Remove() and A.Kept(it.key) and kept or state.items
        if list == state.items and only == d.full then table.insert(list, 1, it) else list[#list + 1] = it end
    end
    for _, it in ipairs(kept) do state.items[#state.items + 1] = it end
    AskRoster()
    win:Show()
    win:Raise()
    Paint()
end

GH.Listen("ROSTER", Paint)
GH.On("PLAYER_REGEN_DISABLED", function() if win and win:IsShown() then win:Hide() end end)
