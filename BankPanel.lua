--------------------------------------------------------------------------------
-- Cys's Guild Hall - Bank tab
-- Left: everything in the guild bank (shared by whoever opened it last), one line per
-- item with the count and the tab it sits in (or its type, when there's only one tab in
-- view). Tab, Type and Sort dropdowns, search. Sort "Type groups" folds the list under
-- one header per item type (click a header to fold/unfold; remembered).
-- Right: the bank's gold, its tabs (slots used, who read each one and when) and recent
-- changes; pick an item to see it per tab, who in the guild can craft it, and how it ties
-- into guild crafting (recipe items: who knows it / who could learn it; reagents: which
-- guild recipes use it). With nothing picked, a dropdown switches the right side between
-- the summary and the game's own bank log (who put in / took out what), and Export opens a
-- copy box with the stock in view, ready to paste into Discord.
--------------------------------------------------------------------------------
local GH = CysGuildHall
local S = GH.Style
local UI = {}
GH.BankPanel = UI

local SOFT = { 0.84, 0.77, 0.62, 1 }
local ROWS, ROW_H, HEAD_H = 15, 22, 18

local panel
local state = { sel = nil, offset = 0, query = "", tab = 0, type = "all", sort = "name", view = "summary", list = {} }
local LOG_LINES = 16

-- folded type groups, remembered between sessions: [type name] = true
local function Folds()
    GH.db.bankFold = GH.db.bankFold or {}
    return GH.db.bankFold
end

local Paint, PaintList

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
    return "|TInterface\\Buttons\\WHITE8x8:10:2:0:-1:8:8:0:8:0:8:224:174:44|t |cffe8b54a" .. text .. "|r"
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

-- the third column shows the tab only when several tabs are in view
local function ShowTabColumn()
    return state.tab == 0 and #GH.Bank.Tabs() > 1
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

local TAGS = {
    known = "|cffb3a78cKnown|r",
    learn = "|cff4ade80Learnable|r",
    nobody = "|cffffa040Unlearned|r",
    reagent = "|cffd6c49eReagent|r",
}

--------------------------------------------------------------------------------
-- List
--------------------------------------------------------------------------------
local SORTS = {
    name = function(a, b) return a.name < b.name end,
    count = function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return a.name < b.name
    end,
    tab = function(a, b)
        if a.first ~= b.first then return a.first < b.first end
        return a.name < b.name
    end,
    type = function(a, b)
        if a.typ ~= b.typ then return a.typ < b.typ end
        if a.sub ~= b.sub then return a.sub < b.sub end
        return a.name < b.name
    end,
}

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

local function List(flat)
    local byId, out, total = {}, {}, 0
    for _, e in ipairs(GH.Bank.Tabs()) do
        if state.tab == 0 or state.tab == e.tab then
            for id, c in pairs(e.t.items or {}) do
                local it = byId[id]
                if not it then
                    it = { id = id, count = 0, tabs = {}, first = e.tab }
                    byId[id] = it
                end
                it.count = it.count + c
                it.tabs[#it.tabs + 1] = e.tab
            end
        end
    end
    local q = state.query:lower()
    for id, it in pairs(byId) do
        it.name = Name(id)
        it.cls, it.typ, it.sub = TypeOf(id)
        it.craft = Craft(id, it.name)
        if state.type == "all" or state.type == it.cls then
            total = total + it.count
            if q == "" or it.name:lower():find(q, 1, true) then out[#out + 1] = it end
        end
    end
    local kinds = #out
    if flat or state.sort ~= "group" then
        table.sort(out, SORTS[state.sort] or SORTS.name)
        return out, total, kinds
    end
    -- one header per item type, items A-Z by subtype then name; folded groups keep only the header
    table.sort(out, SORTS.type)
    local grouped, folds, head = {}, Folds(), nil
    for _, it in ipairs(out) do
        if not head or head.typ ~= it.typ then
            head = { head = true, typ = it.typ, n = 0, count = 0, folded = folds[it.typ] and true or false }
            grouped[#grouped + 1] = head
        end
        head.n = head.n + 1
        head.count = head.count + it.count
        if not head.folded then grouped[#grouped + 1] = it end
    end
    return grouped, total, kinds
end

function PaintList(list)
    if not panel then return end
    local max = math.max(0, #list - ROWS)
    state.offset = math.min(state.offset, max)
    local showTab = ShowTabColumn()
    panel.col3:SetText(showTab and "TAB" or "TYPE")
    for i = 1, ROWS do
        local r = panel.rows[i]
        local it = list[state.offset + i]
        r.data = it
        if it and it.head then
            r:Show()
            r.icon:SetTexture(it.folded and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
            r.icon:SetTexCoord(0, 1, 0, 1)
            r.edge:SetColorTexture(0, 0, 0, 0)
            r.name:SetText("|cffe8b54a" .. it.typ .. "|r")
            r.name:SetWidth(226)
            r.tag:SetText("")
            r.count:SetText("|cffe8b54a" .. it.count .. "|r")
            r.where:SetText(it.n .. (it.n == 1 and " item" or " items"))
            r.sel:Hide()
        elseif it then
            r:Show()
            r.icon:SetTexture(C_Item.GetItemIconByID(it.id) or 134400)
            r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            local q = Quality(it.id)
            local c = q and q >= 2 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
            if c then r.edge:SetColorTexture(c.r, c.g, c.b, 0.9) else r.edge:SetColorTexture(0, 0, 0, 0.8) end
            r.name:SetText("|cff" .. QualityHex(it.id) .. it.name .. "|r")
            local tag = it.craft and TAGS[it.craft]
            r.tag:SetText(tag or "")
            r.name:SetWidth(tag and 166 or 226)
            r.count:SetText(tostring(it.count))
            if showTab then
                r.where:SetText(#it.tabs == 1 and TabName(it.tabs[1]) or (#it.tabs .. " tabs"))
            else
                r.where:SetText(it.sub)
            end
            r.sel:SetShown(state.sel == it.id)
        else
            r:Hide()
        end
    end
    panel.sb:Update(state.offset, max, ROWS, #list)
end

--------------------------------------------------------------------------------
-- Detail
--------------------------------------------------------------------------------
local function Summary()
    local gb = GH.Bank.Data()
    local lines = { Head("Guild bank") }
    if gb and gb.money then
        lines[#lines + 1] = "Gold: " .. Money(gb.money.c)
            .. ("  |cffb3a78c(%s%s)|r"):format(Ago(gb.money.rev), gb.money.by and (", " .. GH.Short(gb.money.by)) or "")
    end
    lines[#lines + 1] = " "
    lines[#lines + 1] = Head("Tabs")
    for _, e in ipairs(GH.Bank.Tabs()) do
        local n = 0
        for _ in pairs(e.t.items or {}) do n = n + 1 end
        local icon = e.t.i and ("|T" .. tostring(e.t.i) .. ":14:14|t ") or ""
        local slots = ""
        if e.t.s then
            local full = e.t.s / GH.Bank.Slots()
            local hex = full >= 0.95 and "ff5050" or full >= 0.8 and "ffa040" or "8a8a8a"
            slots = ("  |cffb3a78c\194\183|r  |cff%s%d/%d slots|r"):format(hex, e.t.s, GH.Bank.Slots())
        end
        lines[#lines + 1] = ("%s|cffffffff%s|r  |cffd6c49e%d %s|r%s"):format(icon, TabName(e.tab), n, n == 1 and "item" or "items", slots)
        lines[#lines + 1] = ("      |cffb3a78cread|r %s|cffb3a78c%s|r"):format(AgeText(e.t.rev), e.t.by and (" by " .. GH.Short(e.t.by)) or "")
    end
    -- recent changes (seen by this client): the net change per item and tab, so something
    -- taken out and put back (-1 then +1) drops out; newest first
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
        return math.abs(a.v) > math.abs(b.v)
    end)
    local changes = {}
    for i = 1, math.min(8, #kept) do
        local n = kept[i]
        changes[i] = ("%s  %s  |cffb3a78c\194\183 %s \194\183 %s|r"):format(
            n.v > 0 and ("|cff4ade80+" .. n.v .. "|r") or ("|cffff6060" .. n.v .. "|r"),
            "|cff" .. QualityHex(n.id) .. Name(n.id) .. "|r", TabName(n.tab), Ago(n.r))
    end
    lines[#lines + 1] = " "
    lines[#lines + 1] = Head("Recent changes")
    if #changes == 0 and #log > 0 then
        lines[#lines + 1] = "|cffb3a78cNothing changed overall (what went out came back in).|r"
    elseif #changes == 0 then
        lines[#lines + 1] = "|cffb3a78cNothing yet. Changes show up here from the next time the bank is read.|r"
    else
        for _, l in ipairs(changes) do lines[#lines + 1] = l end
    end
    lines[#lines + 1] = " "
    lines[#lines + 1] = "|cffb3a78cUpdated whenever someone running Guild Hall opens the guild bank.|r"
    return table.concat(lines, "\n")
end

-- the game's bank log, newest first, following the Tab dropdown (gold shows under All tabs)
local function LogAgo(t)
    local d = GetServerTime() - (t or 0)
    if d < 3600 then return "<1 h" end
    if d < 86400 then return math.floor(d / 3600) .. " h" end
    return math.floor(d / 86400) .. " d"
end

local function LogText()
    local lines = { Head("Bank log") }
    if not GH.Bank.HasLogAPI() then
        lines[#lines + 1] = "|cffb3a78cThis game client doesn't provide the guild bank log.|r"
        return table.concat(lines, "\n")
    end
    local r, by = GH.Bank.LogRead()
    if not r then
        lines[#lines + 1] = "|cffb3a78cNothing read yet. Open the guild bank and the log of every tab you can see is read and kept here.|r"
        return table.concat(lines, "\n")
    end
    lines[#lines + 1] = ("|cffb3a78cread|r %s|cffb3a78c%s|r"):format(AgeText(r), by and (" by " .. GH.Short(by)) or "")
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
    local showTab = ShowTabColumn()
    local gray = "|cffb3a78c"
    local dot = gray .. " \194\183 |r"
    for i = 1, math.min(LOG_LINES, #all) do
        local tab, e = all[i].tab, all[i].e
        local who = "|cffffffff" .. (e.who and GH.Short(e.who) or "Unknown") .. "|r"
        local when = dot .. gray .. LogAgo(e.t) .. (all[i].n > 1 and (" (" .. all[i].n .. "x)") or "") .. "|r"
        local item = e.id and ("|cff" .. QualityHex(e.id) .. Name(e.id) .. "|r") or "?"
        local c = e.c or 0
        local l
        if tab == 0 then
            local amt = Money(c)
            if e.k == "deposit" then l = ("|cff4ade80+|r%s%s%s%s"):format(amt, dot, who, when)
            elseif e.k == "depositSummary" then l = ("|cff4ade80+|r%s %s(loot)|r%s%s%s"):format(amt, gray, dot, who, when)
            elseif e.k == "repair" then l = ("|cffff6060-|r%s %s(repairs)|r%s%s%s"):format(amt, gray, dot, who, when)
            elseif e.k == "buyTab" then l = ("%s %sbought a tab:|r %s%s"):format(who, gray, amt, when)
            else l = ("|cffff6060-|r%s%s%s%s"):format(amt, dot, who, when) end
        elseif e.k == "move" then
            l = ("%s %smoved|r %d %s %s(%s > %s)|r%s"):format(who, gray, c, item, gray, TabName(e.a or tab), TabName(e.b or tab), when)
        else
            local sign = e.k == "deposit" and ("|cff4ade80+" .. c .. "|r") or ("|cffff6060-" .. c .. "|r")
            l = ("%s %s%s%s%s%s"):format(sign, item, dot, who, showTab and (dot .. gray .. TabName(tab) .. "|r") or "", when)
        end
        lines[#lines + 1] = l
    end
    if #all == 0 then
        lines[#lines + 1] = "|cffb3a78cNo entries for this tab.|r"
    elseif #all > LOG_LINES then
        lines[#lines + 1] = ("|cffb3a78cNewest %d of %d (pick a tab to see more)|r"):format(LOG_LINES, #all)
    end
    return table.concat(lines, "\n")
end

-- "Name (225), Name (180) +3", class colored when online, gray when not
local function People(list, skill)
    local names = {}
    for i = 1, math.min(6, #list) do
        local c = list[i]
        local r, g, b = 0.70, 0.65, 0.55
        if c.online then r, g, b = GH.ClassColor(c.name) end
        names[i] = ("|cff%02x%02x%02x%s|r"):format(r * 255, g * 255, b * 255, GH.Short(c.name))
            .. ((skill and c.s and c.s > 0) and (" |cffb3a78c(" .. c.s .. ")|r") or "")
    end
    local t = table.concat(names, ", ")
    if #list > 6 then t = t .. (" |cffb3a78c+%d|r"):format(#list - 6) end
    return t
end

-- the guild-known recipe that makes this item (for "Request a craft"), nil when none
local function CraftRecipe(id)
    local rec = GH.Index and GH.Index.RecipesOfItem and GH.Index.RecipesOfItem(id)
    return rec and rec[1]
end

local function PaintDetail()
    local d = panel.detail
    local id = state.sel
    d.btn:Hide()
    d.view:Hide()
    d.export:Hide()
    if not GH.Bank.HasData() then
        d.body:Hide()
        d.none:SetText("Nobody has shared the guild bank yet.\n\nOpen the guild bank once (anyone running Guild Hall who can see a tab) and its contents show here for the whole guild.")
        d.none:Show()
        return
    end
    d.none:Hide()
    d.body:Show()
    if not id then
        d.icon:Hide()
        d.name:SetText("")
        d.sub:SetText("")
        d.view:Show()
        if d.view.Refresh then d.view:Refresh() end
        d.export:Show()
        d.text:ClearAllPoints()
        d.text:SetPoint("TOPLEFT", 10, -38)
        d.text:SetPoint("BOTTOMRIGHT", -10, 40)
        d.text:SetText(state.view == "log" and LogText() or Summary())
        return
    end
    d.icon:Show()
    d.icon:SetTexture(C_Item.GetItemIconByID(id) or 134400)
    d.name:SetText("|cff" .. QualityHex(id) .. Name(id) .. "|r")
    local oldest
    for _, e in ipairs(GH.Bank.Tabs()) do
        if e.t.items and e.t.items[id] and (not oldest or (e.t.rev or 0) < oldest) then oldest = e.t.rev or 0 end
    end
    d.sub:SetText(("In the guild bank: |cffffffff%d|r  |cffb3a78cas of|r %s"):format(GH.Bank.Count(id), oldest and AgeText(oldest) or ""))
    local rid = CraftRecipe(id)
    d.btn.rid = rid
    d.btn:SetShown(rid ~= nil and GH.Guild() ~= nil)
    d.text:ClearAllPoints()
    d.text:SetPoint("TOPLEFT", d.icon, "BOTTOMLEFT", 0, -12)
    d.text:SetPoint("BOTTOMRIGHT", -10, d.btn:IsShown() and 42 or 10)
    local lines = { Head("By tab") }
    for _, e in ipairs(GH.Bank.Tabs()) do
        local c = e.t.items and e.t.items[id]
        if c then lines[#lines + 1] = ("%s  |cffffffff%d|r  |cffb3a78c(read|r %s|cffb3a78c)|r"):format(TabName(e.tab), c, AgeText(e.t.rev)) end
    end
    local mine = C_Item.GetItemCount(id, true) or 0
    lines[#lines + 1] = " "
    lines[#lines + 1] = ("|cffd6c49eYou have %d (bags + bank).|r"):format(mine)
    local crafters = GH.Index and GH.Index.CraftersOfItem and GH.Index.CraftersOfItem(id)
    if crafters and #crafters > 0 then
        lines[#lines + 1] = " "
        lines[#lines + 1] = Head("Guild crafters")
        local names = {}
        for i = 1, math.min(8, #crafters) do
            local c = crafters[i]
            local r, g, b = 0.70, 0.65, 0.55
            if c.online then r, g, b = GH.ClassColor(c.name) end
            names[i] = ("|cff%02x%02x%02x%s|r"):format(r * 255, g * 255, b * 255, GH.Short(c.name))
        end
        local t = table.concat(names, ", ")
        if #crafters > 8 then t = t .. (" |cffb3a78c+%d|r"):format(#crafters - 8) end
        lines[#lines + 1] = t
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
            lines[#lines + 1] = Line(gap, "8a8a8a")
        end
    end
    lines[#lines + 1] = " "
    lines[#lines + 1] = "|cffb3a78cShift-click a line to link the item in chat. Click it again to go back to the bank summary.|r"
    d.text:SetText(table.concat(lines, "\n"))
end

function Paint()
    if not panel or not panel:IsShown() then return end
    if panel.tabDD.Refresh then panel.tabDD:Refresh() end
    if panel.typeDD.Refresh then panel.typeDD:Refresh() end
    panel.refresh:SetActive(GH.Bank.IsOpen())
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
    local gb = GH.Bank.Data()
    panel.gold:SetText(gb and gb.money and Money(gb.money.c) or "")
    local old, new, by = ViewAge()
    if not old then
        panel.age:SetText("")
    else
        local text = "Bank data updated " .. AgeText(new) .. (by and (" by |cffffffff" .. GH.Short(by) .. "|r") or "")
        if new - old.rev >= 3600 then
            text = text .. ("  |cffb3a78c(oldest: %s,|r %s|cffb3a78c)|r"):format(TabName(old.tab), AgeText(old.rev))
        end
        if GetServerTime() - old.rev >= 86400 then
            text = text .. "  |cffb3a78c- open the guild bank to refresh|r"
        end
        panel.age:SetText(text)
    end
    PaintDetail()
end
UI.Paint = function() Paint() end

--------------------------------------------------------------------------------
-- Build
--------------------------------------------------------------------------------
function UI.Build(frame)
    local T = S.T()
    panel = CreateFrame("Frame", nil, frame)
    panel:SetPoint("TOPLEFT", frame.body, "TOPLEFT", 2, 0)
    panel:SetPoint("BOTTOMRIGHT", frame.body, "BOTTOMRIGHT", -2, 2)
    panel:SetFrameLevel(frame:GetFrameLevel() + 30)
    panel:EnableMouse(true)
    S.Tex(panel, "BACKGROUND", { T.bg[1], T.bg[2], T.bg[3], 1 }):SetAllPoints()
    panel:Hide()
    panel:SetScript("OnShow", function() Paint() end)

    -- filter row
    local search = S.EditBox(panel, 112, 22)
    search:SetPoint("TOPLEFT", 10, -10)
    search:SetSearch()
    search.hint:SetText("Search bank...")
    search:SetScript("OnTextChanged", function(e)
        e.hint:SetShown(e:GetText() == "")
        state.query = e:GetText() or ""
        state.offset = 0
        Paint()
    end)
    search:SetScript("OnEnterPressed", function(e) e:ClearFocus() end)
    panel.search = search
    local tabDD = S.Dropdown(panel, 100, 22, function()
        local items = { { 0, "All tabs" } }
        for _, e in ipairs(GH.Bank.Tabs()) do items[#items + 1] = { e.tab, TabName(e.tab) } end
        return items
    end, function() return state.tab end, function(v) state.tab = v; state.type = "all"; state.offset = 0; Paint() end)
    tabDD:SetPoint("LEFT", search, "RIGHT", 8, 0)
    panel.tabDD = tabDD
    local typeDD = S.Dropdown(panel, 100, 22, function()
        local items = { { "all", "All types" } }
        for _, t in ipairs(Types()) do items[#items + 1] = t end
        return items
    end, function() return state.type end, function(v) state.type = v; state.offset = 0; Paint() end)
    typeDD:SetPoint("LEFT", tabDD, "RIGHT", 8, 0)
    typeDD:HookScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        GameTooltip:SetText("Item type", 1, 1, 1)
        GameTooltip:Show()
    end)
    typeDD:HookScript("OnLeave", function() GameTooltip:Hide() end)
    panel.typeDD = typeDD
    local sortDD = S.Dropdown(panel, 72, 22, function()
        return { { "name", "Name" }, { "count", "Count" }, { "type", "Type" }, { "tab", "Tab" }, { "group", "Type groups" } }
    end, function() return state.sort end, function(v) state.sort = v; state.offset = 0; Paint() end)
    sortDD:SetPoint("LEFT", typeDD, "RIGHT", 8, 0)
    sortDD:HookScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        GameTooltip:SetText("Sort by", 1, 1, 1)
        GameTooltip:AddLine("Type groups: one header per item type. Click a header to fold or unfold it.", 0.84, 0.77, 0.62, true)
        GameTooltip:Show()
    end)
    sortDD:HookScript("OnLeave", function() GameTooltip:Hide() end)

    -- Refresh: read the guild bank again (only while standing at it)
    local refresh = S.Button(panel, 60, 22, "Refresh")
    refresh:SetPoint("LEFT", sortDD, "RIGHT", 8, 0)
    refresh:SetScript("OnClick", function(s)
        if not GH.Bank.IsOpen() then return end
        GH.Bank.Refresh()
        s:SetLabel("Reading...")
        C_Timer.After(3, function() s:SetLabel("Refresh") end)
    end)
    refresh:HookScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        GameTooltip:SetText("Read the guild bank again", 1, 1, 1)
        if GH.Bank.IsOpen() then
            GameTooltip:AddLine("Loads every tab you can see and shares it with the guild.", 0.84, 0.77, 0.62, true)
        else
            GameTooltip:AddLine("Open the guild bank first. It's also read on its own every time you open it.", 0.84, 0.77, 0.62, true)
        end
        GameTooltip:Show()
    end)
    refresh:HookScript("OnLeave", function() GameTooltip:Hide() end)
    panel.refresh = refresh

    -- item list
    local box = S.Panel(panel, T.field)
    box:SetPoint("TOPLEFT", 10, -40)
    box:SetSize(480, HEAD_H + ROWS * ROW_H + 4)
    box:EnableMouseWheel(true)
    box:SetScript("OnMouseWheel", function(_, delta)
        state.offset = math.max(0, state.offset - delta * 3)
        PaintList(state.list)
    end)
    panel.sb = S.ScrollBar(box, function(off)
        state.offset = off
        PaintList(state.list)
    end)
    panel.sb:SetPoint("TOPRIGHT", -3, -3 - HEAD_H)
    panel.sb:SetPoint("BOTTOMRIGHT", -3, 3)
    local sep = box:CreateTexture(nil, "ARTWORK")
    sep:SetColorTexture(T.brand[1], T.brand[2], T.brand[3], 0.25)
    sep:SetHeight(1)
    sep:SetPoint("TOPLEFT", 2, -HEAD_H - 1)
    sep:SetPoint("TOPRIGHT", -2, -HEAD_H - 1)
    for _, hd in ipairs({ { "Item", 30, 230, "LEFT" }, { "Count", 264, 50, "RIGHT" }, { "Tab", 330, 120, "LEFT" } }) do
        local h = S.Text(box, 10, SOFT, hd[4])
        h:SetPoint("TOPLEFT", hd[2], -4)
        h:SetWidth(hd[3])
        h:SetText(hd[1]:upper())
        panel.col3 = h
    end
    panel.rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, box)
        r:SetHeight(ROW_H)
        r:SetPoint("TOPLEFT", 2, -2 - HEAD_H - (i - 1) * ROW_H)
        r:SetPoint("TOPRIGHT", -14, -2 - HEAD_H - (i - 1) * ROW_H)
        if i % 2 == 0 then S.Tex(r, "BACKGROUND", { 1, 1, 1, 0.022 }, -1):SetAllPoints() end
        r.hl = S.Tex(r, "BACKGROUND", T.cardHover)
        r.hl:SetAllPoints()
        r.hl:Hide()
        r.sel = S.Selection(r)
        r.sel:SetAllPoints()
        r.sel:Hide()
        r.edge = r:CreateTexture(nil, "ARTWORK", nil, -1)
        r.edge:SetSize(19, 19)
        r.edge:SetPoint("LEFT", 5, 0)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(17, 17)
        r.icon:SetPoint("LEFT", 6, 0)
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.name = S.Text(r, 12, T.text)
        r.name:SetPoint("LEFT", 28, 0)
        r.name:SetWidth(226)
        r.name:SetWordWrap(false)
        r.tag = S.Text(r, 10, SOFT, "RIGHT")
        r.tag:SetPoint("RIGHT", r, "LEFT", 254, 0)
        r.tag:SetWidth(60)
        r.count = S.Text(r, 12, T.text, "RIGHT")
        r.count:SetPoint("LEFT", 262, 0)
        r.count:SetWidth(50)
        r.where = S.Text(r, 11, SOFT)
        r.where:SetPoint("LEFT", 328, 0)
        r.where:SetPoint("RIGHT", -6, 0)
        r.where:SetWordWrap(false)
        r:SetScript("OnClick", function(s)
            local it = s.data
            if not it then return end
            if it.head then
                local f = Folds()
                f[it.typ] = not it.folded or nil
                Paint()
                return
            end
            if IsModifiedClick("CHATLINK") then
                local _, link = C_Item.GetItemInfo(it.id)
                if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
                return
            end
            state.sel = (state.sel ~= it.id) and it.id or nil
            Paint()
        end)
        r:SetScript("OnEnter", function(s)
            s.hl:Show()
            if not s.data or s.data.head then return end
            GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
            GameTooltip:SetItemByID(s.data.id)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function(s) s.hl:Hide(); GameTooltip:Hide() end)
        panel.rows[i] = r
    end
    panel.empty = S.Text(box, 11, SOFT, "CENTER")
    panel.empty:SetPoint("CENTER")
    panel.count = S.Text(panel, 11, SOFT)
    panel.count:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 2, -6)
    panel.gold = S.Text(panel, 11, T.text, "RIGHT")
    panel.gold:SetPoint("TOPRIGHT", box, "BOTTOMRIGHT", -2, -6)
    panel.age = S.Text(panel, 11, SOFT)
    panel.age:SetPoint("TOPLEFT", panel.count, "BOTTOMLEFT", 0, -5)
    panel.age:SetWidth(480)
    panel.age:SetWordWrap(false)
    panel.age:SetJustifyH("LEFT")

    -- detail
    local d = S.Panel(panel, T.field)
    d:SetPoint("TOPLEFT", 500, -10)
    d:SetPoint("BOTTOMRIGHT", -10, 10)
    panel.detail = d
    if S.Watermark then S.Watermark(d, 140) end
    d.none = S.Text(d, 11, SOFT, "CENTER")
    d.none:SetPoint("CENTER")
    d.none:SetWidth(220)
    local body = CreateFrame("Frame", nil, d)
    body:SetAllPoints()
    d.body = body
    d.icon = body:CreateTexture(nil, "ARTWORK")
    d.icon:SetSize(32, 32)
    d.icon:SetPoint("TOPLEFT", 10, -10)
    d.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    d.name = S.Text(body, 14, T.text)
    d.name:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", 8, -1)
    d.name:SetPoint("RIGHT", body, "RIGHT", -10, 0)
    d.name:SetWordWrap(false)
    d.sub = S.Text(body, 11, SOFT)
    d.sub:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -4)
    d.text = S.Text(body, 11, T.text)
    d.text:SetJustifyV("TOP")
    -- Summary / Bank log (only while no item is picked)
    d.view = S.Dropdown(body, 100, 22, function()
        return { { "summary", "Summary" }, { "log", "Bank log" } }
    end, function() return state.view end, function(v) state.view = v; Paint() end)
    d.view:SetPoint("TOPRIGHT", -8, -8)
    d.view:HookScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        GameTooltip:SetText("Summary / Bank log", 1, 1, 1)
        GameTooltip:AddLine("Bank log is the game's own guild bank log, read when someone running Guild Hall opens the guild bank (the tabs they can see) and shared with the guild.", 0.84, 0.77, 0.62, true)
        GameTooltip:Show()
    end)
    d.view:HookScript("OnLeave", function() GameTooltip:Hide() end)
    d.view:Hide()
    d.text:SetWordWrap(true)
    if d.text.SetSpacing then d.text:SetSpacing(3) end
    -- Request a craft: opens the Crafting tab on the recipe (amount + delivery live there)
    d.btn = S.Button(d, 130, 22, "Request a craft")
    d.btn:SetPoint("BOTTOMLEFT", 10, 10)
    d.btn:Hide()
    d.btn:SetScript("OnClick", function(s)
        if s.rid and GH.Window and GH.Window.OpenRecipe then GH.Window.OpenRecipe(s.rid, Name(state.sel)) end
    end)
    d.btn:HookScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        GameTooltip:SetText("Request a craft", 1, 1, 1)
        GameTooltip:AddLine("Opens this item on the Crafting tab, where you pick how many and how you want it delivered.", 0.84, 0.77, 0.62, true)
        GameTooltip:Show()
    end)
    d.btn:HookScript("OnLeave", function() GameTooltip:Hide() end)
    -- Export (only while no item is picked): copy box for Discord
    d.export = S.Button(d, 90, 22, "Export")
    d.export:SetPoint("BOTTOMLEFT", 10, 10)
    d.export:Hide()
    d.export:SetScript("OnClick", function() UI.ShowExport() end)
    d.export:HookScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        GameTooltip:SetText("Export for Discord", 1, 1, 1)
        GameTooltip:AddLine("Opens a box with the bank stock in view (follows the Tab, Type and search) to copy and paste into Discord.", 0.84, 0.77, 0.62, true)
        GameTooltip:Show()
    end)
    d.export:HookScript("OnLeave", function() GameTooltip:Hide() end)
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
