--------------------------------------------------------------------------------
-- Cys's Guild Hall - Home
-- The page the window opens on. Top: one search box for items, players and
-- professions. Left: a tile per crafting profession (click = its crafts). Right:
-- what is waiting on you (craft requests, raid prep you still owe) and the next raid.
--------------------------------------------------------------------------------
local GH = CysGuildHall
local S = GH.Style
local UI = {}
GH.HomePanel = UI

local TILES = { 171, 164, 333, 202, 165, 197 }           -- Alchemy ... Tailoring
local OTHERS = { 185, 129, 356, 182, 186, 393, 40 }      -- Cooking, First Aid, Fishing, gathering, Poisons
local TODO_ROWS, TODO_H = 5, 42
local HIT_ROWS, HIT_H = 10, 26
local ROLE_ORDER = { { "T", "Tanks" }, { "H", "Healers" }, { "M", "Melee" }, { "R", "Ranged" }, { "F", "Flex" } }

local panel
local state = { hits = {}, rescan = true }

local function ItemName(id) return GH.Prof.ItemName(id) or ("Item " .. id) end
local function ItemIcon(id) return id and C_Item.GetItemIconByID(id) or 134400 end
local function ProfIcon(pid) return GH.RosterPanel and GH.RosterPanel.ProfIcon(pid) or 134400 end
local function Crop(t) t:SetTexCoord(0.08, 0.92, 0.08, 0.92) end

--------------------------------------------------------------------------------
-- Search: professions, then players, then items
--------------------------------------------------------------------------------
local function ProfLine(full)
    local g = GH.Guild()
    local m = g and g.members[full]
    local list = {}
    for pid, p in pairs(m and m.profs or {}) do list[#list + 1] = { GH.ProfName(pid), p.s or 0 } end
    if #list == 0 then return nil end
    table.sort(list, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
    local out = {}
    for i = 1, math.min(3, #list) do out[i] = list[i][1] .. " " .. list[i][2] end
    return table.concat(out, ", ")
end

local function Hits(q)
    local out = {}
    -- professions
    for _, e in ipairs(panel.counts or {}) do
        if #out < 2 and e.name:lower():find(q, 1, true) then
            out[#out + 1] = { icon = ProfIcon(e.pid), name = e.name, right = ("%d %s"):format(e.count, e.count == 1 and "crafter" or "crafters"),
                go = function() UI.OpenProf(e.pid) end }
        end
    end
    -- players: online first
    local players = {}
    for full, e in pairs(GH.roster or {}) do
        if GH.Short(full):lower():find(q, 1, true) then players[#players + 1] = { full = full, online = e.online and true or false } end
    end
    table.sort(players, function(a, b)
        if a.online ~= b.online then return a.online end
        return a.full < b.full
    end)
    for i = 1, math.min(3, #players) do
        local p = players[i]
        local line = ProfLine(p.full)
        out[#out + 1] = { class = p.full, name = GH.Short(p.full), on = p.online, right = line or "Member",
            go = function()
                if line then GH.Window.OpenCrafter(p.full) elseif GH.RosterPanel then GH.RosterPanel.Select(p.full) end
            end }
    end
    -- items take the rest
    local items = GH.Index.Search(q)
    -- names that start with the search come first
    local first, rest = {}, {}
    for _, r in ipairs(items) do
        if r.name:lower():sub(1, #q) == q then first[#first + 1] = r else rest[#rest + 1] = r end
    end
    for _, r in ipairs(rest) do first[#first + 1] = r end
    for _, r in ipairs(first) do
        if #out >= HIT_ROWS then break end
        local c = GH.db.recipes[r.id]
        out[#out + 1] = { icon = c and c.o and ItemIcon(c.o) or 134400, item = c and c.o, name = r.name, quality = c and c.o and GH.db.quality[c.o],
            right = ("%d %s%s"):format(r.crafters, r.crafters == 1 and "crafter" or "crafters", r.online > 0 and ("  |cff58d873" .. r.online .. " online|r") or ""),
            go = function() GH.Window.OpenRecipe(r.id, r.name) end }
    end
    return out, #items
end

local function PaintHits()
    local q = (panel.search:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", ""):lower()
    local box = panel.hits
    if q == "" or not GH.Guild() then box:Hide(); state.hits = {}; return end
    local T = S.T()
    local hits, items = Hits(q)
    state.hits = hits
    for i = 1, HIT_ROWS do
        local row, h = box.rows[i], hits[i]
        row.data = h
        row:SetShown(h and true or false)
        if h then
            row.icon:SetShown(h.icon and true or false)
            if h.icon then row.icon:SetTexture(h.icon) end
            row.dot:SetShown(h.class and true or false)
            if h.class then
                local c = h.on and T.green or T.dim
                row.dot:SetColorTexture(c[1], c[2], c[3], h.on and 1 or 0.5)
            end
            row.text:SetText(h.name)
            local r, g, b = T.text[1], T.text[2], T.text[3]
            local qc = h.quality and h.quality ~= 1 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[h.quality]
            if qc then r, g, b = qc.r, qc.g, qc.b end
            row.text:SetTextColor(r, g, b)
            row.right:SetText(h.right or "")
        end
    end
    local foot
    if #hits == 0 then foot = "Nothing found. Nobody in the guild can make that yet."
    elseif items > 0 then
        local seen = 0
        for _, h in ipairs(hits) do if h.item or h.icon and not h.class then seen = seen + 1 end end
        if items > seen then foot = ("Show all %d items"):format(items) end
    end
    box.more:SetText(foot or "Enter opens the first one")
    box.all.on = #hits > 0 and foot ~= nil
    local c = box.all.on and T.accent or T.soft
    box.more:SetTextColor(c[1], c[2], c[3])
    box:SetHeight(#hits * HIT_H + 6 + 24)
    box:Show()
end

--------------------------------------------------------------------------------
-- Professions
--------------------------------------------------------------------------------
-- a profession's crafts; gathering ones have none, so those list their people
function UI.OpenProf(pid)
    local crafts
    for _, p in ipairs(GH.Index.Professions()) do if p.pid == pid and p.recipes > 0 then crafts = true end end
    if crafts then GH.Window.OpenProfession(pid) else GH.Window.OpenCrafters(pid) end
end

local function PaintProfs()
    local T = S.T()
    local count = {}
    local list = {}
    for _, e in ipairs(GH.Index.CrafterList(nil, "", nil)) do
        if e.kind == "crprof" then count[e.pid] = e.count; list[#list + 1] = e end
    end
    panel.counts = list
    for _, t in ipairs(panel.tiles) do
        local n = count[t.pid] or 0
        t.n = n
        t.name:SetText(GH.ProfName(t.pid))
        t.count:SetText(n == 0 and "nobody yet" or ("%d %s"):format(n, n == 1 and "crafter" or "crafters"))
        t.icon:SetAlpha(n == 0 and 0.35 or 1)
        local c = n == 0 and T.dim or T.text
        t.name:SetTextColor(c[1], c[2], c[3])
    end
    -- the quiet line: only what someone has, wrapped over the width of the tiles
    local x, y = 0, 0
    local width = panel.also:GetWidth()
    if not width or width < 50 then width = 372 end
    local any
    for _, b in ipairs(panel.others) do
        local n = count[b.pid] or 0
        b:SetShown(n > 0)
        if n > 0 then
            any = true
            b.label:SetText(("%s |cffd6c49e%d|r"):format(GH.ProfName(b.pid), n))
            local w = math.ceil(b.label:GetStringWidth()) + 18
            if x > 0 and x + w > width then x, y = 0, y - 26 end
            b:SetWidth(w)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", panel.also, "TOPLEFT", x, y)
            x = x + w + 6
        end
    end
    panel.alsoNote:SetText(any and "" or (#list == 0 and "Open each of your profession windows once so Guild Hall can read your recipes. Guildmates who run it show up as they log in." or ""))
end

--------------------------------------------------------------------------------
-- For you
--------------------------------------------------------------------------------
local function Todo()
    local out = {}
    if not GH.Guild() then return out end
    for _, x in ipairs(GH.Birthdays and GH.BirthdayPanel and GH.Birthdays.Today() or {}) do
        local me = x.who == (GH.MainOfAny(GH.Me()) or GH.Me())
        out[#out + 1] = { icon = GH.Birthdays.ICON, text = me and "Happy birthday!" or GH.Short(x.who) .. "'s birthday",
            sub = me and "Have a great day" or "Today. Wish them a happy birthday",
            go = function()
                if me or not GH.RosterPanel then GH.Window.Open(nil, "birthdays") else GH.RosterPanel.Select(x.who) end
            end }
    end
    -- a ride you take or asked for, and asks you said you help with
    for _, r in ipairs(GH.RidePanel and GH.Rides.List() or {}) do
        local me = GH.Me()
        if r.by == me or r.cr == me or GH.Rides.CanHelp(r) and GH.Rides.Helping(r.k) then
            table.insert(out, 1, { icon = GH.Rides.KINDS[r.k].icon, text = (r.by == me and "You need " or GH.Short(r.by) .. " needs ") .. GH.Rides.What(r),
                sub = GH.Rides.State(r), go = function() GH.Window.Open(nil, "rides") end })
        end
    end
    for _, w in ipairs(GH.Requests.Waiting()) do
        local r = w.r
        local c = GH.db.recipes[r.rc]
        local sub
        if w.why == "craft" then sub = ("Mats are in. Craft it for %s"):format(GH.Short(r.by))
        elseif w.why == "make" then sub = ("%s needs this, and you can make it"):format(GH.Short(r.by))
        else
            local from = GH.Requests.MatsFrom(r)
            sub = from == r.cr and ("%s has the mats and is making it"):format(GH.Short(r.cr))
                or ("%s is making it. Send the mats"):format(r.cr and GH.Short(r.cr) or "A crafter")
        end
        out[#out + 1] = { icon = ItemIcon(c and c.o), item = c and c.o, text = ("%dx %s"):format(r.n or 1, GH.Index.RecipeName(r.rc)), sub = sub,
            go = function() GH.Window.OpenRequest(r.id) end }
    end
    -- your craft cooldowns that are ready, one line per kind
    local kinds, order = {}, {}
    for _, x in ipairs(GH.Alts and GH.CraftsPanel and GH.Alts.Cooldowns() or {}) do
        if x.at == 0 then
            if not kinds[x.cd] then kinds[x.cd] = {}; order[#order + 1] = x.cd end
            table.insert(kinds[x.cd], x.c)
        end
    end
    local ready = {}
    for _, cd in ipairs(order) do
        local who = {}
        for i, c in ipairs(kinds[cd]) do who[i] = c.me and "this character" or GH.Short(c.full) end
        local c = GH.Alts.Craft(GH.Alts.MainCraft(kinds[cd][1].full, cd))
        ready[#ready + 1] = { icon = ItemIcon(c.o), item = c.o, text = cd.name .. " is ready", sub = "On " .. table.concat(who, ", "),
            go = function() GH.CraftsPanel.SelectCd(kinds[cd][1].full, cd) end }
    end
    for _, o in ipairs(GH.Prep and GH.Prep.Owed and GH.Prep.Owed() or {}) do
        local due = GH.Prep.DueText(o.t, true)
        local sub = "Raid prep" .. (due == "overdue" and ", overdue" or due and (", due " .. due) or "")
        if o.made > 0 then sub = sub .. (", %d ready to hand in"):format(math.min(o.made, o.owe)) end
        out[#out + 1] = { icon = ItemIcon(o.item), item = o.item, text = ("%dx %s"):format(o.owe, ItemName(o.item)), sub = sub,
            go = function() if GH.PrepPanel then GH.PrepPanel.Select(o.t.id, o.item) end end }
    end
    for _, r in ipairs(ready) do out[#out + 1] = r end
    return out
end

local function PaintTodo()
    local list = Todo()
    local more = #list > TODO_ROWS
    for i = 1, TODO_ROWS do
        local row, d = panel.todo[i], list[i]
        row.data = d
        row:SetShown(d and true or false)
        if d then
            row.icon:SetTexture(d.icon)
            row.text:SetText(d.text)
            row.sub:SetText(d.sub)
        end
    end
    panel.todoHead:SetText(#list > 0 and ("For you  |cfff4f1ea%d|r"):format(#list) or "For you")
    panel.todoMore:SetText(more and ("+%d more"):format(#list - TODO_ROWS) or "")
    panel.todoNone:SetShown(#list == 0)
    if #list == 0 then
        panel.todoNone:SetText(GH.Guild() and "You're all caught up.\n\nCraft requests you can make, raid prep you\nclaimed and ready cooldowns show up here." or "You are not in a guild.")
    end
end

--------------------------------------------------------------------------------
-- Next raid
--------------------------------------------------------------------------------
local function PaintRaid()
    local T = S.T()
    local r = panel.raid
    local Cal = GH.CalPanel
    local e, n, locked
    if Cal and IsInGuild() then e, n, locked = Cal.Next(state.rescan) end
    state.rescan = false
    r.event = e
    r.body:SetShown(e and true or false)
    r.none:SetShown(not e)
    r.head:SetText((not e or e.type == 0) and "Next raid" or "Next event")
    if not e then
        r.none:SetText(locked and "The calendar can't be read right now.\nIt comes back after combat." or "No raids on the calendar yet.")
        return
    end
    r.icon:SetTexture(e.icon or Cal.ICONS[e.type] or 134400)
    r.title:SetText(e.title)
    r.when:SetText(Cal.WhenText(e.t) .. " |cffb3a78c(realm time)|r")
    for _, s in ipairs(r.roles) do s.text:SetText(n and tostring(n[s.role] or 0) or "-") end
    if n then
        r.going:SetText(("%d going"):format(n.going) .. ((n.none or 0) > 0 and (", %d without a role"):format(n.none) or ""))
    else
        r.going:SetText("Reading sign-ups...")
    end
    local needs = Cal.NeedsAnswer(e)
    r.btn:SetShown(needs)
    r.open:SetShown(not needs)
    r.you:SetText(needs and "" or Cal.YouText(e))
    Cal.ReadRoles(e)
end

--------------------------------------------------------------------------------
-- Paint
--------------------------------------------------------------------------------
function UI.Paint()
    if not panel or not panel:IsShown() then return end
    PaintProfs()
    PaintTodo()
    PaintRaid()
    PaintHits()
end

local timer
function UI.PaintSoon()
    if not panel or not panel:IsShown() or timer then return end
    timer = C_Timer.NewTimer(0.3, function() timer = nil; UI.Paint() end)
end
local function CalChanged() state.rescan = true; UI.PaintSoon() end
GH.Listen("PREP", UI.PaintSoon)
GH.Listen("CRAFTS", UI.PaintSoon)
GH.Listen("BDAY", UI.PaintSoon)
GH.Listen("RIDES", UI.PaintSoon)
GH.Listen("CALREAD", UI.PaintSoon)
GH.On("CALENDAR_UPDATE_EVENT_LIST", CalChanged)
GH.On("CALENDAR_UPDATE_GUILD_EVENTS", CalChanged)
GH.On("CALENDAR_NEW_EVENT", CalChanged)
GH.On("PLAYER_REGEN_ENABLED", CalChanged)

--------------------------------------------------------------------------------
-- Build (called by the main window once)
--------------------------------------------------------------------------------
local function ItemTip(owner, id)
    if not id then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(id)
    GameTooltip:Show()
end

local function Hover(b)
    local T = S.T()
    b.hl = S.Tex(b, "BACKGROUND", T.cardHover, 1)
    b.hl:SetAllPoints()
    b.hl:Hide()
    b:SetScript("OnEnter", function(s)
        s.hl:Show()
        if s.edges then S.SetBorder(s.edges, { T.brand[1], T.brand[2], T.brand[3], 0.7 }) end
        if s.tip then s.tip(s) end
    end)
    b:SetScript("OnLeave", function(s)
        s.hl:Hide()
        if s.edges then S.SetBorder(s.edges, T.border) end
        GameTooltip:Hide()
    end)
end

function UI.Build(frame, top)
    local T = S.T()
    panel = CreateFrame("Frame", nil, frame)
    panel:SetPoint("TOPLEFT", 2, -top)
    panel:SetPoint("BOTTOMRIGHT", -2, 2)
    panel:SetFrameLevel(frame:GetFrameLevel() + 30)
    panel:EnableMouse(true)
    S.Tex(panel, "BACKGROUND", { T.bg[1], T.bg[2], T.bg[3], 1 }):SetAllPoints()
    panel:Hide()

    -- search
    local search = S.EditBox(panel, GH.RidePanel and 630 or 764, 34)
    search:SetPoint("TOPLEFT", 16, -16)
    if GH.RidePanel then
        local ride = S.Button(panel, 126, 34, "Need a ride?")
        ride:SetPoint("LEFT", search, "RIGHT", 8, 0)
        ride:SetScript("OnClick", function() GH.Window.Open(nil, "rides") end)
        ride:HookScript("OnEnter", function(s)
            GameTooltip:SetOwner(s, "ANCHOR_BOTTOM")
            GameTooltip:SetText("Ask guildmates for a summon, a portal or food and water.", 1, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        ride:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end
    S.SetFont(search, 13)
    search:SetSearch()
    search:SetTextInsets(28, 10, 0, 0)
    S.SetFont(search.hint, 13)
    search.hint:SetTextColor(T.soft[1], T.soft[2], T.soft[3])
    search.hint:SetPoint("LEFT", 29, 0)
    search.hint:SetText("What do you need made? Type an item, player or profession")
    search:SetScript("OnTextChanged", function(e)
        e.hint:SetShown(e:GetText() == "")
        PaintHits()
    end)
    search:SetScript("OnEnterPressed", function(e)
        local h = state.hits[1]
        if h then e:ClearFocus(); h.go() end
    end)
    search:SetScript("OnEscapePressed", function(e)
        if e:GetText() ~= "" then e:SetText("") else e:ClearFocus(); frame:Hide() end
    end)
    panel.search = search

    -- search results, over the rest of the page
    local box = S.Panel(panel, T.card, T.border)
    box:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 0, -2)
    box:SetPoint("TOPRIGHT", search, "BOTTOMRIGHT", 0, -2)
    box:SetFrameLevel(panel:GetFrameLevel() + 20)
    box:EnableMouse(true)
    box:Hide()
    box.rows = {}
    for i = 1, HIT_ROWS do
        local r = CreateFrame("Button", nil, box)
        r:SetHeight(HIT_H)
        r:SetPoint("TOPLEFT", 3, -3 - (i - 1) * HIT_H)
        r:SetPoint("TOPRIGHT", -3, -3 - (i - 1) * HIT_H)
        Hover(r)
        r.tip = function(s) ItemTip(s, s.data and s.data.item) end
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(18, 18)
        r.icon:SetPoint("LEFT", 8, 0)
        Crop(r.icon)
        r.dot = r:CreateTexture(nil, "ARTWORK")
        r.dot:SetSize(7, 7)
        r.dot:SetPoint("LEFT", 14, 0)
        r.right = S.Text(r, 11, T.soft, "RIGHT")
        r.right:SetPoint("RIGHT", -10, 0)
        r.text = S.Text(r, 12, T.text)
        r.text:SetPoint("LEFT", 34, 0)
        r.text:SetPoint("RIGHT", r.right, "LEFT", -10, 0)
        r.text:SetWordWrap(false)
        r:SetScript("OnClick", function(s) if s.data then search:ClearFocus(); s.data.go() end end)
        box.rows[i] = r
    end
    local all = CreateFrame("Button", nil, box)
    all:SetPoint("BOTTOMLEFT", 3, 3)
    all:SetPoint("BOTTOMRIGHT", -3, 3)
    all:SetHeight(22)
    box.more = S.Text(all, 11, T.soft)
    box.more:SetPoint("LEFT", 10, 0)
    all:SetScript("OnClick", function(s)
        if not s.on then return end
        local q = search:GetText()
        search:ClearFocus()
        GH.Window.Open(q)
    end)
    box.all = all
    panel.hits = box

    -- professions
    local ph = S.Heading(panel, "Browse by profession")
    ph:SetPoint("TOPLEFT", 23, -68)
    panel.tiles = {}
    for i, pid in ipairs(TILES) do
        local t = CreateFrame("Button", nil, panel)
        t:SetSize(118, 122)
        t:SetPoint("TOPLEFT", 16 + ((i - 1) % 3) * 127, -90 - math.floor((i - 1) / 3) * 131)
        S.Tex(t, "BACKGROUND", T.card):SetAllPoints()
        t.edges = S.Border(t, T.border)
        Hover(t)
        t.pid = pid
        t.icon = t:CreateTexture(nil, "ARTWORK")
        t.icon:SetSize(42, 42)
        t.icon:SetPoint("TOP", 0, -18)
        t.icon:SetTexture(ProfIcon(pid))
        Crop(t.icon)
        t.name = S.Text(t, 12, T.text, "CENTER")
        t.name:SetPoint("TOP", t.icon, "BOTTOM", 0, -12)
        t.count = S.Text(t, 11, T.soft, "CENTER")
        t.count:SetPoint("TOP", t.name, "BOTTOM", 0, -5)
        t:SetScript("OnClick", function(s) if s.n and s.n > 0 then UI.OpenProf(s.pid) end end)
        t.tip = function(s)
            if s.n and s.n > 0 then return end
            GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
            GameTooltip:SetText(GH.ProfName(s.pid), 1, 1, 1)
            GameTooltip:AddLine("Nobody in the guild has shared this one yet. It fills in when a guildmate with it runs Guild Hall.", T.soft[1], T.soft[2], T.soft[3], true)
            GameTooltip:Show()
        end
        panel.tiles[i] = t
    end
    local also = CreateFrame("Frame", nil, panel)
    also:SetPoint("TOPLEFT", 16, -360)
    also:SetSize(372, 80)
    panel.also = also
    panel.others = {}
    for i, pid in ipairs(OTHERS) do
        local b = CreateFrame("Button", nil, also)
        b:SetHeight(20)
        b.edges = S.Border(b, T.border)
        Hover(b)
        b.pid = pid
        b.label = S.Text(b, 11, T.text, "CENTER")
        b.label:SetPoint("CENTER")
        b:SetScript("OnClick", function(s) UI.OpenProf(s.pid) end)
        panel.others[i] = b
    end
    panel.alsoNote = S.Text(also, 11, T.soft)
    panel.alsoNote:SetPoint("TOPLEFT", 2, 0)
    panel.alsoNote:SetWidth(366)

    -- for you
    local X, WR = 408, 372
    panel.todoHead = S.Heading(panel, "For you")
    panel.todoHead:SetPoint("TOPLEFT", X + 7, -68)
    panel.todoMore = S.Text(panel, 11, T.soft, "RIGHT")
    panel.todoMore:SetPoint("TOPRIGHT", panel, "TOPLEFT", X + WR, -69)
    local tb = S.Panel(panel, T.card, T.border)
    tb:SetPoint("TOPLEFT", X, -90)
    tb:SetSize(WR, TODO_ROWS * TODO_H + 4)
    panel.todo = {}
    for i = 1, TODO_ROWS do
        local r = CreateFrame("Button", nil, tb)
        r:SetHeight(TODO_H)
        r:SetPoint("TOPLEFT", 2, -2 - (i - 1) * TODO_H)
        r:SetPoint("TOPRIGHT", -2, -2 - (i - 1) * TODO_H)
        Hover(r)
        r.tip = function(s) ItemTip(s, s.data and s.data.item) end
        if i > 1 then
            local l = S.Tex(r, "ARTWORK", T.line)
            l:SetHeight(1)
            l:SetPoint("TOPLEFT", 8, 0)
            l:SetPoint("TOPRIGHT", -8, 0)
        end
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(26, 26)
        r.icon:SetPoint("LEFT", 8, 0)
        Crop(r.icon)
        local open = S.Button(r, 54, 20, "Open")
        open:SetPoint("RIGHT", -8, 0)
        local function Go() if r.data then r.data.go() end end
        open:SetScript("OnClick", Go)
        r:SetScript("OnClick", Go)
        r.text = S.Text(r, 12, T.text)
        r.text:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 9, 1)
        r.text:SetPoint("RIGHT", open, "LEFT", -8, 0)
        r.text:SetWordWrap(false)
        r.sub = S.Text(r, 11, T.soft)
        r.sub:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 9, -1)
        r.sub:SetPoint("RIGHT", open, "LEFT", -8, 0)
        r.sub:SetWordWrap(false)
        panel.todo[i] = r
    end
    panel.todoNone = S.Text(tb, 12, T.soft, "CENTER")
    panel.todoNone:SetPoint("CENTER")
    panel.todoNone:SetWidth(WR - 40)

    -- next raid
    local r = {}
    panel.raid = r
    r.head = S.Heading(panel, "Next raid")
    r.head:SetPoint("TOPLEFT", X + 7, -322)
    local rb = S.Panel(panel, T.card, T.border)
    rb:SetPoint("TOPLEFT", X, -344)
    rb:SetSize(WR, 112)
    r.none = S.Text(rb, 12, T.soft, "CENTER")
    r.none:SetPoint("CENTER")
    local body = CreateFrame("Frame", nil, rb)
    body:SetAllPoints()
    r.body = body
    r.icon = body:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(36, 36)
    r.icon:SetPoint("TOPLEFT", 10, -10)
    r.title = S.Text(body, 14, T.text)
    r.title:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, -1)
    r.title:SetPoint("RIGHT", body, "RIGHT", -10, 0)
    r.title:SetWordWrap(false)
    r.when = S.Text(body, 12, T.soft)
    r.when:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 10, 0)
    r.roles = {}
    for i, ro in ipairs(ROLE_ORDER) do
        local s = CreateFrame("Frame", nil, body)
        s:SetSize(46, 20)
        s:SetPoint("TOPLEFT", 10 + (i - 1) * 50, -56)
        s.role = ro[1]
        s.icon = s:CreateTexture(nil, "ARTWORK")
        s.icon:SetSize(18, 18)
        s.icon:SetPoint("LEFT")
        if GH.CalPanel then GH.CalPanel.SetRoleIcon(s.icon, ro[1]) end
        s.text = S.Text(s, 12, T.text)
        s.text:SetPoint("LEFT", s.icon, "RIGHT", 6, 0)
        s:EnableMouse(true)
        s:SetScript("OnEnter", function(f)
            GameTooltip:SetOwner(f, "ANCHOR_TOP")
            GameTooltip:SetText(ro[2] .. " going", 1, 1, 1)
            GameTooltip:Show()
        end)
        s:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r.roles[i] = s
    end
    r.going = S.Text(body, 11, T.soft)
    r.going:SetPoint("BOTTOMLEFT", 10, 12)
    local function Go() if r.event and GH.CalPanel then GH.CalPanel.Select(r.event.key) end end
    -- signing up happens on the Raids page, where you also pick your role
    r.btn = S.Primary(S.Button(body, 92, 26, "Sign up"))
    r.btn:SetPoint("BOTTOMRIGHT", -10, 10)
    r.btn:SetScript("OnClick", Go)
    r.btn:HookScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        GameTooltip:SetText("Opens the raid, where you pick your role and sign up.", 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    r.btn:HookScript("OnLeave", function() GameTooltip:Hide() end)
    r.open = S.Button(body, 70, 22, "Open")
    r.open:SetPoint("BOTTOMRIGHT", -10, 10)
    r.open:SetScript("OnClick", Go)
    r.you = S.Text(body, 12, T.text, "RIGHT")
    r.you:SetPoint("RIGHT", r.open, "LEFT", -10, 0)

    panel:SetScript("OnShow", function()
        state.rescan = true
        pcall(C_Calendar.OpenCalendar)
        UI.Paint()
    end)
    panel:SetScript("OnHide", function()
        if search:GetText() ~= "" then search:SetText("") end
        search:ClearFocus()
        GameTooltip:Hide()
    end)
    return panel
end
