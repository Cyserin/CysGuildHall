--------------------------------------------------------------------------------
-- Cys's Guild Hall - Bank page
-- Left: everything in the guild bank (shared by whoever opened it last) under a header per
-- item type (or per tab; click to open / close, remembered), each with its count. Recipes
-- someone could still learn are tagged. Search, Tab, Type and layout dropdowns on top.
-- Right: opens on the summary: gold, the tabs (slots used, who read each one and when) and
-- recent changes, or the game's own bank log (dropdown). Pick an item to see which tabs it
-- is in, who in the guild can craft it, and how it ties into guild crafting (recipe items:
-- who knows it / who could learn it; reagents: which guild recipes use it). Export opens a
-- copy box with the stock in view, ready to paste into Discord.
--------------------------------------------------------------------------------
local GH = CysGuildHall
local S = GH.Style
local UI = {}
GH.BankPanel = UI

local SOFT = { 0.84, 0.77, 0.62, 1 }
local LIST_W, ROWS, ROW_H = 300, 13, 28      -- same list as on Crafting
local TAB_H, LINE_H, BAR_W = 26, 19, 70

local panel
local state = { sel = nil, offset = 0, query = "", tab = 0, type = "all", view = "summary", list = {}, detOff = 0 }

-- headers opened (true) or closed (false) by hand, remembered between sessions: ["type" .. name / "tab" .. n]
local function Open()
    GH.db.bankOpen = GH.db.bankOpen or {}
    return GH.db.bankOpen
end

local Paint, PaintList, PaintDetail

local function Ago(t)
    if not t then return "" end
    local d = GetServerTime() - t
    if d < 3600 then return math.max(1, math.floor(d / 60)) .. " min ago" end
    if d < 86400 then return math.floor(d / 3600) .. " h ago" end
    local days = math.floor(d / 86400)
    return days .. (days == 1 and " day ago" or " days ago")
end

-- age colored by how stale it is: normal under a day, orange 1-7 days, red after a week
local function AgeHex(t)
    local d = GetServerTime() - (t or 0)
    if d >= 7 * 86400 then return "ff5050" end
    if d >= 86400 then return "ffa040" end
    return "d6c49e"
end
local function AgeText(t)
    return "|cff" .. AgeHex(t) .. Ago(t) .. "|r"
end

-- oldest and newest read among the tabs in view (tab 0 = all), and who made the newest
local function ViewAge()
    local old, new, by
    for _, e in ipairs(GH.Bank.Tabs()) do
        if state.tab == 0 or state.tab == e.tab then
            local r = e.t.rev or 0
            if not old or r < old.rev then old = { rev = r, tab = e.tab } end
            if not new or r > new then new, by = r, e.t.by end
        end
    end
    return old, new, by
end

local function Head(text)
    local c = S.T().accent
    local r, g, b = math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5)
    return ("|TInterface\\Buttons\\WHITE8x8:10:2:0:-1:8:8:0:8:0:8:%d:%d:%d|t |cff%02x%02x%02x%s|r"):format(r, g, b, r, g, b, text)
end

local function Name(id) return GH.Prof.ItemName(id) or ("Item " .. id) end

local function Quality(id)
    return C_Item.GetItemQualityByID(id) or (GH.db.quality and GH.db.quality[id])
end

local function QualityHex(id)
    local q = Quality(id)
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c then return ("%02x%02x%02x"):format(math.floor(c.r * 255), math.floor(c.g * 255), math.floor(c.b * 255)) end
    return "e0e0e0"
end

-- item class (number), class name and subclass name; works before the item is cached
local Instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local function TypeOf(id)
    local _, typ, sub, _, _, cls = Instant(id)
    typ = (typ and typ ~= "") and typ or "Other"
    sub = (sub and sub ~= "") and sub or typ
    return cls or -1, typ, sub
end

local function TabName(tab)
    local gb = GH.Bank.Data()
    local t = gb and gb.tabs and gb.tabs[tab]
    return (t and t.n and t.n ~= "") and t.n or ("Tab " .. tab)
end

local function Money(c)
    if GetCoinTextureString then return GetCoinTextureString(c or 0) end
    return tostring(math.floor((c or 0) / 10000)) .. "g"
end

-- How an item ties into guild crafting, for the list tag:
-- recipe items -> "known" (someone knows it), "learn" (a member with the profession doesn't
-- know it yet), "nobody" (nobody in the guild has that profession); reagents -> "reagent".
local craftCache = {}   -- [itemID] = { kind, ids } (false = no tie), cleared when guild data changes
local function Craft(id, name)
    local hit = craftCache[id]
    if hit ~= nil then
        if hit then return hit[1], hit[2] end
        return nil
    end
    local I = GH.Index
    if not I or not I.RecipesTaught then return nil end
    local kind, ids
    local taught = I.RecipesTaught(id, name)
    if taught then
        kind, ids = "nobody", taught
        for _, rid in ipairs(taught) do
            local knows, learners = I.Learners(rid)
            if #knows > 0 then kind = "known"; break end
            if #learners > 0 then kind = "learn" end
        end
    else
        local known, gap = I.RecipesUsing(id)
        if known or gap then kind, ids = "reagent", { known = known or {}, gap = gap or {} } end
    end
    craftCache[id] = kind and { kind, ids } or false
    return kind, ids
end

-- recipe items only; what everyone already knows has no tag
local TAGS = {
    learn = "|cff58d873Learnable|r",
    nobody = "|cfff0a04bUnlearned|r",
}

--------------------------------------------------------------------------------
-- List
--------------------------------------------------------------------------------
local function ByName(a, b) return a.name < b.name end
local SORTS = {
    name = ByName,
    count = function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return a.name < b.name
    end,
    type = function(a, b)
        if a.typ ~= b.typ then return a.typ < b.typ end
        if a.sub ~= b.sub then return a.sub < b.sub end
        return a.name < b.name
    end,
}

-- how the list is laid out (remembered): "group" = by type, "tabs" = by bank tab, "name", "count"
local function Layout() return GH.db.settings.bankSort or "group" end

-- item classes present in the tabs in view: { { cls, name } } A-Z
local function Types()
    local seen, out = {}, {}
    for _, e in ipairs(GH.Bank.Tabs()) do
        if state.tab == 0 or state.tab == e.tab then
            for id in pairs(e.t.items or {}) do
                local cls, typ = TypeOf(id)
                if not seen[cls] then seen[cls] = true; out[#out + 1] = { cls, typ } end
            end
        end
    end
    table.sort(out, function(a, b) return a[2] < b[2] end)
    return out
end

-- the list in view, the number of items in all and the number of different ones.
-- flat = just the items, A-Z (for the export)
local function List(flat)
    local byId, out, total = {}, {}, 0
    for _, e in ipairs(GH.Bank.Tabs()) do
        if state.tab == 0 or state.tab == e.tab then
            for id, c in pairs(e.t.items or {}) do
                local it = byId[id]
                if not it then
                    it = { id = id, count = 0, tabs = {} }
                    byId[id] = it
                end
                it.count = it.count + c
                it.tabs[#it.tabs + 1] = { e.tab, c }
            end
        end
    end
    local q = state.query:lower()
    for id, it in pairs(byId) do
        it.name = Name(id)
        it.cls, it.typ, it.sub = TypeOf(id)
        it.craft = Craft(id, it.name)
        if (state.type == "all" or state.type == it.cls) and (q == "" or it.name:lower():find(q, 1, true)) then
            total = total + it.count
            out[#out + 1] = it
        end
    end
    local kinds, layout = #out, Layout()
    -- headers only help while browsing: a search, one type or one tab is a plain list
    if flat or q ~= "" or layout == "name" or layout == "count" or (layout == "tabs" and state.tab ~= 0) then
        table.sort(out, flat and ByName or SORTS[layout] or ByName)
        return out, total, kinds
    end
    table.sort(out, SORTS.type)
    if layout == "group" and state.type ~= "all" then return out, total, kinds end

    local groups = {}
    if layout == "tabs" then
        local byTab = {}
        for _, e in ipairs(GH.Bank.Tabs()) do
            byTab[e.tab] = { key = "tab" .. e.tab, title = TabName(e.tab), items = {} }
        end
        table.sort(out, ByName)
        for _, it in ipairs(out) do
            for _, t in ipairs(it.tabs) do
                local g = byTab[t[1]]
                g.items[#g.items + 1] = setmetatable({ count = t[2] }, { __index = it })
            end
        end
        for _, e in ipairs(GH.Bank.Tabs()) do
            if #byTab[e.tab].items > 0 then groups[#groups + 1] = byTab[e.tab] end
        end
    else
        for _, it in ipairs(out) do
            local g = groups[#groups]
            if not g or g.title ~= it.typ then
                g = { key = "type" .. it.typ, title = it.typ, items = {} }
                groups[#groups + 1] = g
            end
            g.items[#g.items + 1] = it
        end
    end
    -- the first group starts open; after that each one stays the way you left it
    local list, open = {}, Open()
    for i, g in ipairs(groups) do
        local on = open[g.key]
        if on == nil then on = i == 1 end
        list[#list + 1] = { head = true, key = g.key, title = g.title, n = #g.items, open = on }
        if on then for _, it in ipairs(g.items) do list[#list + 1] = it end end
    end
    return list, total, kinds
end

function PaintList(list)
    if not panel then return end
    local T = S.T()
    local max = math.max(0, #list - ROWS)
    state.offset = math.min(state.offset, max)
    for i = 1, ROWS do
        local r = panel.rows[i]
        local it = list[state.offset + i]
        r.data = it
        r:SetShown(it and true or false)
        if it then
            local head = it.head
            r.band:SetShown(head and true or false)
            r.fold:SetShown(head and true or false)
            r.icon:SetShown(not head)
            r.text:ClearAllPoints()
            r.text:SetPoint("LEFT", head and 24 or 34, 0)
            r.text:SetPoint("RIGHT", r.tag, "LEFT", -8, 0)
            if head then
                r.fold:SetText(it.open and "-" or "+")
                r.text:SetText(it.title)
                r.text:SetTextColor(T.brand[1], T.brand[2], T.brand[3])
                r.tag:SetText("")
                r.right:SetText(it.n .. (it.n == 1 and " item" or " items"))
                r.right:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
                r.sel:Hide()
            else
                r.icon:SetTexture(C_Item.GetItemIconByID(it.id) or 134400)
                r.text:SetText("|cff" .. QualityHex(it.id) .. it.name .. "|r")
                r.tag:SetText(it.craft and TAGS[it.craft] or "")
                r.right:SetText(tostring(it.count))
                r.right:SetTextColor(T.text[1], T.text[2], T.text[3])
                r.sel:SetShown(state.sel == it.id)
            end
        end
    end
    panel.sb:Update(state.offset, max, ROWS, #list)
end

--------------------------------------------------------------------------------
-- Right side: lines with a text on the left and a quiet note on the right
--------------------------------------------------------------------------------
local function PaintLines(list, top, bottom)
    local d = panel.detail
    local room = math.max(1, math.floor((d:GetHeight() + top - bottom) / LINE_H))
    local n = math.min(room, #d.lines)
    local max = math.max(0, #list - n)
    state.detOff = math.min(state.detOff, max)
    state.detMax = max
    for i, l in ipairs(d.lines) do
        local x = i <= n and list[state.detOff + i] or nil
        l:SetShown(x and true or false)
        if x then
            l:ClearAllPoints()
            l:SetPoint("TOPLEFT", 12, top - (i - 1) * LINE_H)
            l:SetPoint("RIGHT", d.body, "RIGHT", -18, 0)
            l.right:SetText(x[2] or "")
            l.text:SetText(x[1])
            l.id = x.id
        end
    end
    d.sb:ClearAllPoints()
    d.sb:SetPoint("TOPRIGHT", -5, top)
    d.sb:SetPoint("BOTTOMRIGHT", -5, bottom)
    d.sb:Update(state.detOff, max, n, math.max(1, #list))
end

-- recent changes (seen by this client): the net change per item and tab, so something
-- taken out and put back (-1 then +1) drops out; newest first
local function Changes()
    local net, order = {}, {}
    local log = GH.Bank.Log()
    for _, entry in ipairs(log) do
        for id, v in pairs(entry.d) do
            local k = entry.tab .. ":" .. id
            local n = net[k]
            if not n then
                n = { tab = entry.tab, id = id, v = 0, r = entry.r }
                net[k] = n
                order[#order + 1] = n
            end
            n.v = n.v + v
        end
    end
    local kept = {}
    for _, n in ipairs(order) do if n.v ~= 0 then kept[#kept + 1] = n end end
    table.sort(kept, function(a, b)
        if a.r ~= b.r then return a.r > b.r end
        if math.abs(a.v) ~= math.abs(b.v) then return math.abs(a.v) > math.abs(b.v) end
        return a.id < b.id
    end)
    local out = {}
    for i, n in ipairs(kept) do
        out[i] = { (n.v > 0 and ("|cff58d873+" .. n.v .. "|r") or ("|cffff6060" .. n.v .. "|r"))
            .. "  |cff" .. QualityHex(n.id) .. Name(n.id) .. "|r", TabName(n.tab) .. ", " .. Ago(n.r), id = n.id }
    end
    if #out == 0 then
        out[1] = { #log > 0 and "|cffb3a78cNothing changed overall (what went out came back in).|r"
            or "|cffb3a78cNothing yet. Changes show from the next time the bank is read.|r" }
    end
    return out
end

local function PaintSummary()
    local T = S.T()
    local d = panel.detail
    local gb = GH.Bank.Data()
    d.head:SetText("Guild bank")
    if gb and gb.money then
        d.info:SetText(Money(gb.money.c) .. ("   |cffb3a78c%s%s|r"):format(Ago(gb.money.rev), gb.money.by and (" by " .. GH.Short(gb.money.by)) or ""))
    else
        d.info:SetText("|cffb3a78cGold not read yet|r")
    end
    local tabs = GH.Bank.Tabs()
    local y = -60
    for i, r in ipairs(d.tabs) do
        local e = tabs[i]
        r:SetShown(e and true or false)
        if e then
            r.tab = e.tab
            local n = 0
            for _ in pairs(e.t.items or {}) do n = n + 1 end
            r.icon:SetTexture(e.t.i or 134400)
            r.text:SetText(TabName(e.tab))
            r.sub:SetText(("%d %s, |cff%s%s|r%s"):format(n, n == 1 and "item" or "items", AgeHex(e.t.rev), Ago(e.t.rev), e.t.by and (" by " .. (GH.Short(e.t.by):match("^%S+") or "?")) or ""))
            r.by = e.t.by
            local s, all = e.t.s, GH.Bank.Slots()
            r.bar:SetShown(s and true or false)
            r.slots:SetText(s and ("%d / %d"):format(s, all) or "")
            if s then
                local full = math.min(1, s / all)
                local c = full >= 0.95 and T.danger or full >= 0.8 and T.warn or T.soft
                r.fill:SetColorTexture(c[1], c[2], c[3], 0.85)
                r.fill:SetWidth(math.max(1, full * BAR_W))
            end
            r.on:SetShown(state.tab == e.tab)
            y = y - TAB_H
        end
    end
    d.head2:ClearAllPoints()
    d.head2:SetPoint("TOPLEFT", 19, y - 12)
    d.head2:SetText("Recent changes")
    PaintLines(Changes(), y - 32, 42)
end

-- the game's bank log, newest first, following the Tab dropdown (gold shows under All tabs)
local function LogAgo(t)
    local d = GetServerTime() - (t or 0)
    if d < 3600 then return "under 1 h" end
    if d < 86400 then return math.floor(d / 3600) .. " h" end
    return math.floor(d / 86400) .. " d"
end

local function PaintLog()
    local d = panel.detail
    d.head:SetText("Bank log")
    d.head2:SetText("")
    for _, r in ipairs(d.tabs) do r:Hide() end
    local r, by = nil, nil
    if GH.Bank.HasLogAPI() then r, by = GH.Bank.LogRead() end
    if not r then
        d.info:SetText(GH.Bank.HasLogAPI() and "|cffb3a78cNothing read yet. Open the guild bank and the log of every tab you can see is kept here.|r"
            or "|cffb3a78cThis game client doesn't provide the guild bank log.|r")
        PaintLines({}, -60, 42)
        return
    end
    d.info:SetText(("|cffb3a78cRead|r %s|cffb3a78c%s|r"):format(AgeText(r), by and (" by " .. GH.Short(by)) or ""))
    local raw = GH.Bank.BankLog(state.tab ~= 0 and state.tab or nil)
    -- merge repeats (same person, same thing, same tab, same hour): 4x "+20 Chowder" -> "+80 Chowder (4x)"
    local all = {}
    for _, x in ipairs(raw) do
        local p, e = all[#all], x.e
        if p and p.tab == x.tab and p.e.k == e.k and p.e.who == e.who and p.e.id == e.id
            and p.e.t == e.t and p.e.a == e.a and p.e.b == e.b then
            p.e.c = (p.e.c or 0) + (e.c or 0)
            p.n = p.n + 1
        else
            all[#all + 1] = { tab = x.tab, n = 1, e = { k = e.k, who = e.who, id = e.id, c = e.c, a = e.a, b = e.b, t = e.t } }
        end
    end
    local showTab = state.tab == 0 and #GH.Bank.Tabs() > 1
    local gray = "|cffb3a78c"
    local lines = {}
    for i, x in ipairs(all) do
        local tab, e = x.tab, x.e
        local who = "   " .. gray .. (e.who and GH.Short(e.who) or "Unknown") .. "|r"
        local item = e.id and ("|cff" .. QualityHex(e.id) .. Name(e.id) .. "|r") or "?"
        local c = e.c or 0
        local times = x.n > 1 and (gray .. " (" .. x.n .. "x)|r") or ""
        local l, where
        if tab == 0 then
            local amt = Money(c)
            if e.k == "deposit" then l = "|cff58d873+|r" .. amt .. times .. who
            elseif e.k == "depositSummary" then l = "|cff58d873+|r" .. amt .. " " .. gray .. "from loot|r" .. who
            elseif e.k == "repair" then l = "|cffff6060-|r" .. amt .. " " .. gray .. "for repairs|r" .. who
            elseif e.k == "buyTab" then l = amt .. " " .. gray .. "for a new tab|r" .. who
            else l = "|cffff6060-|r" .. amt .. times .. who end
        elseif e.k == "move" then
            l = ("%smoved|r %d %s%s%s"):format(gray, c, item, times, who)
            where = TabName(e.a or tab) .. " to " .. TabName(e.b or tab)
        else
            l = (e.k == "deposit" and ("|cff58d873+" .. c .. "|r") or ("|cffff6060-" .. c .. "|r")) .. "  " .. item .. times .. who
            where = showTab and TabName(tab) or nil
        end
        lines[i] = { l, (where and (where .. ", ") or "") .. LogAgo(e.t), id = e.id }
    end
    if #lines == 0 then lines[1] = { "|cffb3a78cNo entries for this tab.|r" } end
    PaintLines(lines, -60, 42)
end

-- "Name (225), Name (180) +3", class colored when online, gray when not
local function People(list, skill, most)
    most = most or 6
    local names = {}
    for i = 1, math.min(most, #list) do
        local c = list[i]
        local r, g, b = 0.70, 0.65, 0.55
        if c.online then r, g, b = GH.ClassColor(c.name) end
        names[i] = ("|cff%02x%02x%02x%s|r"):format(r * 255, g * 255, b * 255, GH.Short(c.name))
            .. ((skill and c.s and c.s > 0) and (" |cffb3a78c(" .. c.s .. ")|r") or "")
    end
    local t = table.concat(names, ", ")
    if #list > most then t = t .. (" |cffb3a78c+%d|r"):format(#list - most) end
    return t
end

-- the guild-known recipe that makes this item (for "Request a craft"), nil when none
local function CraftRecipe(id)
    local rec = GH.Index and GH.Index.RecipesOfItem and GH.Index.RecipesOfItem(id)
    return rec and rec[1]
end

function PaintDetail()
    local d = panel.detail
    local id = state.sel
    local data = GH.Bank.HasData()
    d.none:SetShown(not data)
    d.body:SetShown(data and true or false)
    if not data then
        d.none:SetText("Nobody has shared the guild bank yet.\n\nOpen the guild bank once (anyone running Guild Hall who can see a tab) and its contents show here for the whole guild.")
        return
    end
    for _, w in ipairs(d.sumParts) do w:SetShown(not id) end
    for _, w in ipairs(d.itemParts) do w:SetShown(id and true or false) end
    if not id then
        d.view:Refresh()
        if state.view == "log" then PaintLog() else PaintSummary() end
        local old = ViewAge()
        d.note:SetText(old and GetServerTime() - old.rev >= 86400 and "|cfff0a04bGetting old: open the guild bank to read it again.|r"
            or "Read again whenever a guildmate with Guild Hall opens the bank.")
        return
    end
    for _, r in ipairs(d.tabs) do r:Hide() end
    for _, l in ipairs(d.lines) do l:Hide() end
    d.head:SetText("")
    d.head2:SetText("")
    d.sb:Hide()
    state.detMax = 0
    d.icon:SetTexture(C_Item.GetItemIconByID(id) or 134400)
    d.name:SetText("|cff" .. QualityHex(id) .. Name(id) .. "|r")
    local mine = C_Item.GetItemCount(id, true) or 0
    d.sub:SetText(("|cfff4f1ea%d|r in the guild bank, you have |cfff4f1ea%d|r"):format(GH.Bank.Count(id), mine))
    local rid = CraftRecipe(id)
    d.btn.rid = rid
    d.btn:SetShown(rid ~= nil and GH.Guild() ~= nil)

    local lines = { Head("Where it is") }
    for _, e in ipairs(GH.Bank.Tabs()) do
        local c = e.t.items and e.t.items[id]
        if c then lines[#lines + 1] = ("|cfff4f1ea%d|r in %s  |cffb3a78cread|r %s"):format(c, TabName(e.tab), AgeText(e.t.rev)) end
    end
    if #lines == 1 then lines[2] = "|cffb3a78cNone left the last time the bank was read.|r" end
    local crafters = GH.Index and GH.Index.CraftersOfItem and GH.Index.CraftersOfItem(id)
    if crafters and #crafters > 0 then
        lines[#lines + 1] = " "
        lines[#lines + 1] = Head("Guild crafters")
        lines[#lines + 1] = People(crafters, false, 8)
    end
    local kind, ids = Craft(id, Name(id))
    if kind and kind ~= "reagent" then
        -- recipe item: per recipe it teaches, who knows it and who has the profession but not it
        for _, rid in ipairs(ids) do
            local knows, learners, pid = GH.Index.Learners(rid)
            lines[#lines + 1] = " "
            lines[#lines + 1] = Head("Teaches: " .. GH.Index.RecipeName(rid) .. (pid and ("  |cffb3a78c(" .. GH.ProfName(pid) .. ")|r") or ""))
            if #knows > 0 then
                lines[#lines + 1] = "|cffb3a78cKnown by|r " .. People(knows)
            end
            if #learners > 0 then
                lines[#lines + 1] = "|cff4ade80Could learn it|r " .. People(learners, true)
            elseif #knows == 0 then
                lines[#lines + 1] = pid and "|cffffa040Nobody in the guild has this profession yet.|r"
                    or "|cffb3a78cProfession not known yet (shows once someone shares that profession's full list).|r"
            end
        end
    elseif kind == "reagent" then
        local function Names(list)
            local names, seen = {}, {}
            for _, rid in ipairs(list) do
                local n = GH.Index.RecipeName(rid)
                if not seen[n] then seen[n] = true; names[#names + 1] = n end
            end
            table.sort(names)
            return names
        end
        local function Line(names, hex)
            local shown = {}
            for i = 1, math.min(6, #names) do shown[i] = names[i] end
            local t = "|cff" .. hex .. table.concat(shown, ", ") .. "|r"
            if #names > 6 then t = t .. (" |cffb3a78c+%d|r"):format(#names - 6) end
            return t
        end
        local known, gap = Names(ids.known), Names(ids.gap)
        lines[#lines + 1] = " "
        if #known > 0 then
            lines[#lines + 1] = Head(("Used in %d guild %s"):format(#known, #known == 1 and "recipe" or "recipes"))
            lines[#lines + 1] = Line(known, "d6c49e")
        else
            lines[#lines + 1] = Head("Used in guild recipes")
            lines[#lines + 1] = "|cffb3a78cNo recipe anyone in the guild knows uses it yet.|r"
        end
        if #gap > 0 then
            lines[#lines + 1] = ("|cffffa040Also in %d %s nobody has learned:|r"):format(#gap, #gap == 1 and "recipe" or "recipes")
            lines[#lines + 1] = Line(gap, "b3a78c")
        end
    end
    d.text:SetText(table.concat(lines, "\n"))
end

function Paint()
    if not panel or not panel:IsShown() then return end
    panel.tabDD:Refresh()
    panel.typeDD:Refresh()
    panel.sortDD:Refresh()
    panel.refresh:SetShown(GH.Bank.IsOpen() and true or false)
    local list, total, kinds = List()
    state.list = list
    PaintList(list)
    if not GH.Bank.HasData() then
        panel.empty:SetText("No guild bank data yet.")
        panel.empty:Show()
        panel.count:SetText("")
    else
        panel.empty:SetShown(kinds == 0)
        panel.empty:SetText(state.query ~= "" and "Nothing in the bank matches." or "This tab is empty.")
        panel.count:SetText(("%d different items, %d in all"):format(kinds, total))
    end
    PaintDetail()
end
UI.Paint = function() Paint() end

--------------------------------------------------------------------------------
-- Build
--------------------------------------------------------------------------------
local function Tip(w, title, text)
    w:HookScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        GameTooltip:SetText(title, 1, 1, 1)
        if text then GameTooltip:AddLine(text, 0.84, 0.77, 0.62, true) end
        GameTooltip:Show()
    end)
    w:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function ItemTip(owner, id)
    if not id then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(id)
    GameTooltip:Show()
end

local function Pick(id)
    if IsModifiedClick("CHATLINK") then
        local _, link = C_Item.GetItemInfo(id)
        if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
        return
    end
    state.sel, state.detOff = id, 0
    Paint()
end

local function Reset() state.offset, state.detOff = 0, 0 end

function UI.Build(frame)
    local T = S.T()
    panel = CreateFrame("Frame", nil, frame)
    panel:SetPoint("TOPLEFT", frame.body, "TOPLEFT", 2, 0)
    panel:SetPoint("BOTTOMRIGHT", frame.body, "BOTTOMRIGHT", -2, 2)
    panel:SetFrameLevel(frame:GetFrameLevel() + 30)
    panel:EnableMouse(true)
    S.Tex(panel, "BACKGROUND", { T.bg[1], T.bg[2], T.bg[3], 1 }):SetAllPoints()
    panel:Hide()
    panel:SetScript("OnShow", function()
        -- always opens on the summary
        state.sel, state.detOff = nil, 0
        Paint()
    end)

    -- filter row (same spots as on Crafting)
    local search = S.EditBox(panel, LIST_W, 24)
    search:SetPoint("TOPLEFT", 8, -4)
    search:SetSearch()
    search.hint:SetText("Search the guild bank...")
    search:SetScript("OnTextChanged", function(e)
        e.hint:SetShown(e:GetText() == "")
        state.query = e:GetText() or ""
        Reset()
        Paint()
    end)
    panel.search = search
    local tabDD = S.Dropdown(panel, 126, 24, function()
        local items = { { 0, "All tabs" } }
        for _, e in ipairs(GH.Bank.Tabs()) do items[#items + 1] = { e.tab, TabName(e.tab) } end
        return items
    end, function() return state.tab end, function(v) state.tab = v; state.type = "all"; Reset(); Paint() end)
    tabDD:SetPoint("LEFT", search, "RIGHT", 10, 0)
    Tip(tabDD, "Bank tab")
    panel.tabDD = tabDD
    local typeDD = S.Dropdown(panel, 134, 24, function()
        local items = { { "all", "All types" } }
        for _, t in ipairs(Types()) do items[#items + 1] = t end
        return items
    end, function() return state.type end, function(v) state.type = v; Reset(); Paint() end)
    typeDD:SetPoint("LEFT", tabDD, "RIGHT", 6, 0)
    Tip(typeDD, "Item type")
    panel.typeDD = typeDD
    local sortDD = S.Dropdown(panel, 112, 24, function()
        return { { "group", "By type" }, { "tabs", "By tab" }, { "name", "A-Z" }, { "count", "Most first" } }
    end, Layout, function(v) GH.db.settings.bankSort = v; Reset(); Paint() end)
    sortDD:SetPoint("LEFT", typeDD, "RIGHT", 6, 0)
    Tip(sortDD, "How the list is laid out", "By type and By tab put the items under headers you can open and close.")
    panel.sortDD = sortDD

    -- Refresh: read the guild bank again (only there while you stand at it)
    local refresh = S.Button(panel, 76, 24, "Refresh")
    refresh:SetPoint("LEFT", sortDD, "RIGHT", 6, 0)
    refresh:SetScript("OnClick", function(s)
        if not GH.Bank.IsOpen() then return end
        GH.Bank.Refresh()
        s:SetLabel("Reading...")
        C_Timer.After(3, function() s:SetLabel("Refresh") end)
    end)
    Tip(refresh, "Read the guild bank again", "Loads every tab you can see and shares it with the guild. It's also read on its own every time you open it.")
    refresh:Hide()
    panel.refresh = refresh

    -- item list
    local box = S.Panel(panel, T.field)
    box:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 0, -8)
    box:SetSize(LIST_W, ROWS * ROW_H + 4)
    box:EnableMouseWheel(true)
    box:SetScript("OnMouseWheel", function(_, delta)
        state.offset = math.max(0, state.offset - delta * 3)
        PaintList(state.list)
    end)
    panel.sb = S.ScrollBar(box, function(off)
        state.offset = off
        PaintList(state.list)
    end)
    panel.sb:SetPoint("TOPRIGHT", -1, -3)
    panel.sb:SetPoint("BOTTOMRIGHT", -1, 3)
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
        r.band = S.Tex(r, "BACKGROUND", { T.brand[1], T.brand[2], T.brand[3], 0.05 })
        r.band:SetAllPoints()
        r.fold = S.Text(r, 14, T.brand, "CENTER")
        r.fold:SetPoint("LEFT", 8, 0)
        r.fold:SetWidth(12)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(20, 20)
        r.icon:SetPoint("LEFT", 7, 0)
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.right = S.Text(r, 12, T.text, "RIGHT")
        r.right:SetPoint("RIGHT", -8, 0)
        r.tag = S.Text(r, 11, SOFT, "RIGHT")
        r.tag:SetPoint("RIGHT", r.right, "LEFT", -8, 0)
        r.text = S.Text(r, 13, T.text)
        r.text:SetWordWrap(false)
        r:SetScript("OnClick", function(s)
            local it = s.data
            if not it then return end
            if it.head then
                Open()[it.key] = not it.open
                Paint()
            else
                Pick(it.id)
            end
        end)
        r:SetScript("OnEnter", function(s)
            s.hl:Show()
            if s.data and not s.data.head then ItemTip(s, s.data.id) end
        end)
        r:SetScript("OnLeave", function(s) s.hl:Hide(); GameTooltip:Hide() end)
        panel.rows[i] = r
    end
    panel.empty = S.Text(box, 12, SOFT, "CENTER")
    panel.empty:SetPoint("CENTER")
    panel.empty:SetWidth(LIST_W - 30)
    panel.count = S.Text(panel, 12, SOFT)
    panel.count:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 4, -10)

    -- right side
    local d = S.Panel(panel, T.card)
    d:SetPoint("TOPLEFT", search, "BOTTOMRIGHT", 10, -8)
    d:SetPoint("BOTTOMRIGHT", -8, 8)
    panel.detail = d
    S.Watermark(d)
    d.none = S.Text(d, 12, SOFT, "CENTER")
    d.none:SetPoint("CENTER")
    d.none:SetWidth(320)
    local body = CreateFrame("Frame", nil, d)
    body:SetAllPoints()
    body:EnableMouseWheel(true)
    body:SetScript("OnMouseWheel", function(_, delta)
        if (state.detMax or 0) <= 0 then return end
        state.detOff = math.max(0, math.min(state.detMax, state.detOff - delta * 3))
        PaintDetail()
    end)
    d.body = body

    -- nothing picked: gold, tabs and recent changes, or the bank log
    d.head = S.Heading(body, "Guild bank")
    d.head:SetPoint("TOPLEFT", 19, -14)
    d.info = S.Text(body, 12, T.text)
    d.info:SetPoint("TOPLEFT", 12, -36)
    d.info:SetWidth(440)
    d.info:SetWordWrap(false)
    d.view = S.Dropdown(body, 110, 22, function()
        return { { "summary", "Summary" }, { "log", "Bank log" } }
    end, function() return state.view end, function(v) state.view = v; state.detOff = 0; Paint() end)
    d.view:SetPoint("TOPRIGHT", -10, -8)
    Tip(d.view, "Summary / Bank log", "Bank log is the game's own guild bank log: who put in or took out what. It's read when someone running Guild Hall opens the bank, and shared with the guild.")
    d.tabs = {}
    for i = 1, 8 do
        local r = CreateFrame("Button", nil, body)
        r:SetHeight(TAB_H)
        r:SetPoint("TOPLEFT", 8, -60 - (i - 1) * TAB_H)
        r:SetPoint("RIGHT", body, "RIGHT", -8, 0)
        r.hl = S.Tex(r, "BACKGROUND", T.cardHover)
        r.hl:SetAllPoints()
        r.hl:Hide()
        r.on = S.Selection(r)
        r.on:Hide()
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(18, 18)
        r.icon:SetPoint("LEFT", 6, 0)
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.text = S.Text(r, 12, T.text)
        r.text:SetPoint("LEFT", 32, 0)
        r.text:SetWidth(112)
        r.text:SetWordWrap(false)
        r.slots = S.Text(r, 11, SOFT, "RIGHT")
        r.slots:SetPoint("RIGHT", -6, 0)
        r.bar = CreateFrame("Frame", nil, r)
        r.bar:SetSize(BAR_W, 4)
        r.bar:SetPoint("RIGHT", -52, 0)
        S.Tex(r.bar, "BACKGROUND", { 1, 1, 1, 0.08 }):SetAllPoints()
        r.fill = S.Tex(r.bar, "ARTWORK", T.soft)
        r.fill:SetPoint("TOPLEFT")
        r.fill:SetPoint("BOTTOMLEFT")
        r.fill:SetWidth(1)
        r.sub = S.Text(r, 11, T.dim)
        r.sub:SetPoint("LEFT", 150, 0)
        r.sub:SetPoint("RIGHT", r.bar, "LEFT", -10, 0)
        r.sub:SetWordWrap(false)
        r:SetScript("OnClick", function(s)
            -- show just this tab; again = all of them
            state.tab = state.tab ~= s.tab and s.tab or 0
            state.type = "all"
            Reset()
            Paint()
        end)
        r:SetScript("OnEnter", function(s)
            s.hl:Show()
            GameTooltip:SetOwner(s, "ANCHOR_TOP")
            GameTooltip:SetText(state.tab == s.tab and "Click to list every tab again." or "Click to list only this tab.", 1, 1, 1)
            if s.by then GameTooltip:AddLine("Last read by " .. GH.Short(s.by), 0.84, 0.77, 0.62) end
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function(s) s.hl:Hide(); GameTooltip:Hide() end)
        d.tabs[i] = r
    end
    d.head2 = S.Heading(body, "")
    d.lines = {}
    for i = 1, 16 do
        local l = CreateFrame("Button", nil, body)
        l:SetHeight(LINE_H)
        l.hl = S.Tex(l, "BACKGROUND", T.cardHover)
        l.hl:SetAllPoints()
        l.hl:Hide()
        l.right = S.Text(l, 11, T.dim, "RIGHT")
        l.right:SetPoint("RIGHT", 0, 0)
        l.text = S.Text(l, 12, T.text)
        l.text:SetPoint("LEFT")
        l.text:SetPoint("RIGHT", l.right, "LEFT", -10, 0)
        l.text:SetWordWrap(false)
        l:SetScript("OnClick", function(s) if s.id then Pick(s.id) end end)
        l:SetScript("OnEnter", function(s) if s.id then s.hl:Show(); ItemTip(s, s.id) end end)
        l:SetScript("OnLeave", function(s) s.hl:Hide(); GameTooltip:Hide() end)
        d.lines[i] = l
    end
    d.sb = S.ScrollBar(body, function(off) state.detOff = off; PaintDetail() end)
    -- copy box for Discord
    d.export = S.Button(body, 90, 22, "Export")
    d.export:SetPoint("BOTTOMLEFT", 12, 10)
    d.export:SetScript("OnClick", function() UI.ShowExport() end)
    Tip(d.export, "Export for Discord", "Opens a box with the bank stock in view (follows the search and the dropdowns on top) to copy and paste into Discord.")
    d.note = S.Text(body, 11, T.dim)
    d.note:SetPoint("LEFT", d.export, "RIGHT", 10, 0)
    d.sumParts = { d.info, d.view, d.export, d.note }

    -- an item
    local hit = CreateFrame("Frame", nil, body)
    hit:SetSize(36, 36)
    hit:SetPoint("TOPLEFT", 12, -12)
    S.Border(hit, T.line)
    hit:EnableMouse(true)
    hit:SetScript("OnEnter", function(s) ItemTip(s, state.sel) end)
    hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    d.icon = hit:CreateTexture(nil, "ARTWORK")
    d.icon:SetAllPoints()
    d.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    d.back = S.Button(body, 106, 22, "Bank summary")
    d.back:SetPoint("TOPRIGHT", -10, -10)
    d.back:SetScript("OnClick", function() state.sel, state.detOff = nil, 0; Paint() end)
    d.name = S.Text(body, 14, T.text)
    d.name:SetPoint("TOPLEFT", hit, "TOPRIGHT", 10, -2)
    d.name:SetWidth(284)
    d.name:SetWordWrap(false)
    d.sub = S.Text(body, 11, SOFT)
    d.sub:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -4)
    d.text = S.Text(body, 12, T.text)
    d.text:SetPoint("TOPLEFT", 12, -64)
    d.text:SetPoint("BOTTOMRIGHT", -12, 42)
    d.text:SetJustifyV("TOP")
    d.text:SetWordWrap(true)
    d.text:SetSpacing(4)
    -- Request this craft: opens Crafting on the recipe (amount + delivery live there)
    d.btn = S.Primary(S.Button(body, 140, 24, "Request this craft"))
    d.btn:SetPoint("BOTTOMRIGHT", -12, 10)
    d.btn:SetScript("OnClick", function(s)
        if s.rid and GH.Window and GH.Window.OpenRecipe then GH.Window.OpenRecipe(s.rid, Name(state.sel)) end
    end)
    Tip(d.btn, "Request this craft", "Opens it on Crafting, where you pick how many and how you want it delivered.")
    d.itemParts = { hit, d.back, d.name, d.sub, d.text, d.btn }
    return panel
end

--------------------------------------------------------------------------------
-- Export: plain text for Discord (bold headers, one item per line)
--------------------------------------------------------------------------------
local DISCORD_MAX = 2000
local export
local exportMode = "tab"

local function PlainMoney(c)
    c = c or 0
    local g, sv, cp = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    local t = {}
    if g > 0 then t[#t + 1] = g .. "g" end
    if sv > 0 then t[#t + 1] = sv .. "s" end
    if cp > 0 or #t == 0 then t[#t + 1] = cp .. "c" end
    return table.concat(t, " ")
end

local function ExportText()
    local list = List(true)
    local keep = {}
    for _, it in ipairs(list) do keep[it.id] = it end
    local gb = GH.Bank.Data()
    local out = {}
    local gname = GetGuildInfo("player")
    local _, new = ViewAge()
    out[1] = "**Guild bank" .. (gname and (" - " .. gname) or "") .. "**" .. (new and (" (updated " .. Ago(new) .. ")") or "")
    if state.tab == 0 and gb and gb.money then out[#out + 1] = "Gold: " .. PlainMoney(gb.money.c) end
    local filt = {}
    if state.type ~= "all" then
        for _, it in ipairs(list) do filt[1] = it.typ; break end
    end
    if state.query ~= "" then filt[#filt + 1] = "\"" .. state.query .. "\"" end
    if #filt > 0 then out[#out + 1] = "Only: " .. table.concat(filt, ", ") end
    local function Line(id, c) return c .. "x " .. keep[id].name end
    if exportMode == "tab" then
        for _, e in ipairs(GH.Bank.Tabs()) do
            if state.tab == 0 or state.tab == e.tab then
                local ids = {}
                for id in pairs(e.t.items or {}) do if keep[id] then ids[#ids + 1] = id end end
                if #ids > 0 then
                    table.sort(ids, function(a, b) return keep[a].name < keep[b].name end)
                    out[#out + 1] = ""
                    out[#out + 1] = "**" .. TabName(e.tab) .. "**" .. (e.t.s and (" (" .. e.t.s .. "/" .. GH.Bank.Slots() .. " slots)") or "")
                    for _, id in ipairs(ids) do out[#out + 1] = Line(id, e.t.items[id]) end
                end
            end
        end
    else
        table.sort(list, function(a, b) return a.name < b.name end)
        out[#out + 1] = ""
        for _, it in ipairs(list) do out[#out + 1] = Line(it.id, it.count) end
    end
    if #list == 0 then out[#out + 1] = "(nothing)" end
    return table.concat(out, "\n")
end

local function FillExport()
    local text = ExportText()
    export.edit:SetText(text)
    export.edit:SetCursorPosition(0)
    export.edit:HighlightText()
    export.edit:SetFocus()
    export.sf:SetVerticalScroll(0)
    local n = #text
    if n > DISCORD_MAX then
        export.count:SetText(("|cffff6060%d characters|r: over Discord's %d per message. Pick one tab or type, or paste it in parts."):format(n, DISCORD_MAX))
    else
        export.count:SetText(("%d characters (Discord allows %d per message)"):format(n, DISCORD_MAX))
    end
    if export.mode.Refresh then export.mode:Refresh() end
end

local function BuildExport()
    local T = S.T()
    local W, H = 420, 440
    export = CreateFrame("Frame", "CysGuildHallBankExport", UIParent)
    export:SetSize(W, H)
    export:SetFrameStrata("DIALOG")
    export:SetClampedToScreen(true)
    export:SetMovable(true)
    export:EnableMouse(true)
    export:RegisterForDrag("LeftButton")
    export:SetScript("OnDragStart", export.StartMoving)
    export:SetScript("OnDragStop", export.StopMovingOrSizing)
    export:SetPoint("CENTER", 0, 40)
    S.Chrome(export)
    tinsert(UISpecialFrames, "CysGuildHallBankExport")

    local header = CreateFrame("Frame", nil, export)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(30)
    S.HeaderBg(header)
    local icon = header:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(S.LOGO)
    icon:SetSize(22, 22)
    icon:SetPoint("LEFT", 9, 0)
    local title = S.Text(header, 14, T.brand)
    title:SetPoint("LEFT", icon, "RIGHT", 7, 0)
    title:SetText("Export guild bank")
    local x = S.Close(header)
    x:SetPoint("RIGHT", -4, 0)
    x:SetScript("OnClick", function() export:Hide() end)

    local lbl = S.Text(export, 11, SOFT)
    lbl:SetPoint("TOPLEFT", 16, -46)
    lbl:SetText("Layout")
    export.mode = S.Dropdown(export, 130, 22, function()
        return { { "tab", "By tab" }, { "list", "One list (totals)" } }
    end, function() return exportMode end, function(v) exportMode = v; FillExport() end)
    export.mode:SetPoint("LEFT", lbl, "RIGHT", 8, 0)

    local box = S.Panel(export, T.field)
    box:SetPoint("TOPLEFT", 14, -76)
    box:SetPoint("BOTTOMRIGHT", -14, 70)
    local sf = CreateFrame("ScrollFrame", nil, box)
    sf:SetPoint("TOPLEFT", 8, -8)
    sf:SetPoint("BOTTOMRIGHT", -8, 8)
    local edit = CreateFrame("EditBox", nil, sf)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetWidth(W - 44)
    S.SetFont(edit, 12)
    edit:SetTextColor(T.text[1], T.text[2], T.text[3])
    edit:SetScript("OnEscapePressed", function() export:Hide() end)
    edit:SetScript("OnCursorChanged", function(_, _, y, _, h)
        local top, view = sf:GetVerticalScroll(), sf:GetHeight()
        y = -y
        if y < top then sf:SetVerticalScroll(y)
        elseif y + h > top + view then sf:SetVerticalScroll(y + h - view) end
    end)
    sf:SetScrollChild(edit)
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, delta)
        local max = math.max(0, edit:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - delta * 40)))
    end)
    box:EnableMouse(true)
    box:SetScript("OnMouseDown", function() edit:SetFocus() end)
    export.edit, export.sf = edit, sf

    export.count = S.Text(export, 11, SOFT)
    export.count:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 2, -6)
    export.count:SetPoint("RIGHT", export, "RIGHT", -16, 0)
    export.count:SetJustifyH("LEFT")
    local hint = S.Text(export, 11, SOFT)
    hint:SetPoint("BOTTOMLEFT", 16, 20)
    hint:SetText("Ctrl+C to copy, then paste in Discord.")
    local sel = S.Button(export, 90, 24, "Select all")
    sel:SetPoint("BOTTOMRIGHT", -112, 14)
    sel:SetScript("OnClick", function() edit:SetFocus(); edit:HighlightText() end)
    local close = S.Button(export, 90, 24, "Close")
    close:SetPoint("BOTTOMRIGHT", -14, 14)
    close:SetScript("OnClick", function() export:Hide() end)
end

function UI.ShowExport()
    if not GH.Bank.HasData() then return end
    if not export then BuildExport() end
    export:Show()
    FillExport()
end

local function Soon()
    if not panel or not panel:IsShown() or panel.timer then return end
    panel.timer = C_Timer.NewTimer(0.3, function() panel.timer = nil; Paint() end)
end
local function Fresh() wipe(craftCache); Soon() end
GH.Listen("GBANK", Soon)
GH.Listen("NAMES", Fresh)
GH.Listen("DATA", Fresh)
GH.Listen("GUILD", Fresh)
GH.Listen("INDEX", Fresh)
