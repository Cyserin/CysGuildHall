--------------------------------------------------------------------------------
-- Cys's Guild Hall - My Crafts page
-- Left: one list with three parts: your craft cooldowns, the checklist of things you want to
-- be able to make yourself, and your characters. Right: the picked line. A craft shows who of
-- yours can make it (or what is missing) and its materials on every character + guild bank.
--------------------------------------------------------------------------------
local GH = CysGuildHall
local S = GH.Style
local A = GH.Alts
local UI = {}
GH.CraftsPanel = UI

local SOFT = { 0.84, 0.77, 0.62, 1 }
local LIST_W, ROWS, ROW_H = 300, 13, 28      -- same list as on Crafting
local CARD_TOP, LINE_H, LINES, FOOT = 62, 24, 18, 78
local MAKE = { 1, 2, 3, 4, 5, 10, 15, 20, 30, 40, 50, 100 }
local PLUS, MINUS = "+", "-"

local panel
local state = { offset = 0, query = "", list = {}, sel = nil, make = 1, lines = {}, off = 0, max = 0 }
local Paint, PaintList, PaintCard

local function Icon(itemID, spellID)
    local t = itemID and C_Item.GetItemIconByID(itemID)
    if not t and spellID and C_Spell and C_Spell.GetSpellTexture then t = C_Spell.GetSpellTexture(spellID) end
    return t or 134400
end
local function ProfIcon(pid) return GH.RosterPanel and GH.RosterPanel.ProfIcon(pid) or 134400 end
local function ClassIcon(tex, class)
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    if GH.RosterPanel and GH.RosterPanel.SetClassIcon then GH.RosterPanel.SetClassIcon(tex, class) end
end
-- first name only, unless two of your characters share it
local function First(full)
    local n = 0
    for _, c in ipairs(A.Chars()) do if GH.Bare(c.full) == GH.Bare(full) then n = n + 1 end end
    return n > 1 and GH.Short(full) or (full:match("^([^%-]+)") or full)
end
local function Colored(c, name)
    local k = c.cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.cls]
    name = name or First(c.full)
    return k and ("|cff%02x%02x%02x%s|r"):format(math.floor(k.r * 255), math.floor(k.g * 255), math.floor(k.b * 255), name) or name
end
local function QualityColor(id)
    local q = id and (C_Item.GetItemQualityByID(id) or GH.db.quality[id])
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c then return c.r, c.g, c.b end
    return 0.96, 0.95, 0.92
end
local function Ago(t)
    local s = math.max(0, GetServerTime() - t)
    if s < 3600 then return math.max(1, math.floor(s / 60)) .. " min ago" end
    if s < 86400 then return math.floor(s / 3600) .. " h ago" end
    local d = math.floor(s / 86400)
    return d .. (d == 1 and " day ago" or " days ago")
end

--------------------------------------------------------------------------------
-- List
--------------------------------------------------------------------------------
local function Search(q)
    local out, seen = {}, {}
    for id, c in pairs(GH.db.recipes) do
        local name = (c.o and GH.db.names[c.o]) or c.n
        if name and name:lower():find(q, 1, true) and not seen[name] then
            seen[name] = true
            out[#out + 1] = { k = "craft", id = id, name = name, key = "g" .. id, first = name:lower():sub(1, #q) == q }
        end
    end
    table.sort(out, function(a, b)
        if a.first ~= b.first then return a.first end
        return a.name < b.name
    end)
    for i = #out, 61, -1 do out[i] = nil end
    return out
end

local function List()
    local q = state.query:lower():gsub("^%s+", ""):gsub("%s+$", "")
    if q ~= "" then return Search(q) end
    local out = {}
    local fold = GH.db.settings.craftFold or {}
    local function Head(key, name, right, rows)
        out[#out + 1] = { k = "head", key = key, name = name, right = right, closed = fold[key] }
        if not fold[key] then for _, r in ipairs(rows) do out[#out + 1] = r end end
    end
    local rows, ready = {}, 0
    for _, x in ipairs(A.Cooldowns()) do
        if x.at == 0 then ready = ready + 1 end
        rows[#rows + 1] = { k = "cd", key = "c" .. x.cd.key .. x.c.full, id = A.MainCraft(x.c.full, x.cd), x = x }
    end
    if #rows > 0 then Head("cds", "Cooldowns", ready > 0 and ("|cff58d873%d ready|r"):format(ready) or "", rows) end
    local have
    rows, have = {}, 0
    for _, id in ipairs(A.Goals()) do
        local r = { k = "craft", key = "g" .. id, id = id, name = A.CraftName(id), makers = A.Makers(id) }
        if #r.makers > 0 then have = have + 1 end
        rows[#rows + 1] = r
    end
    Head("goals", "Can I make it?", ("%d of %d"):format(have, #rows), rows)
    rows = {}
    for _, c in ipairs(A.Chars()) do rows[#rows + 1] = { k = "char", key = "p" .. c.full, c = c } end
    Head("chars", "My characters", tostring(#rows), rows)
    return out
end

function PaintList()
    local list = state.list
    local maxOff = math.max(0, #list - ROWS)
    state.offset = math.max(0, math.min(state.offset, maxOff))
    local T = S.T()
    for i = 1, ROWS do
        local r, d = panel.rows[i], list[state.offset + i]
        r.data = d
        r:SetShown(d and true or false)
        if d then
            local head = d.k == "head"
            r.band:SetShown(head)
            r.fold:SetShown(head)
            r.icon:SetShown(not head)
            r.sel:SetShown(not head and d.key == state.sel)
            for _, t in ipairs(r.prof) do t:Hide() end
            r.right:SetText("")
            r.text:ClearAllPoints()
            r.text:SetPoint("LEFT", head and 26 or 34, 0)
            r.text:SetPoint("RIGHT", r.right, "LEFT", -8, 0)
            local c = head and T.accent or T.text
            r.text:SetTextColor(c[1], c[2], c[3])
            if head then
                r.fold:SetText(d.closed and PLUS or MINUS)
                r.text:SetText(d.name)
                r.right:SetText(d.right)
            elseif d.k == "cd" then
                r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                r.icon:SetTexture(Icon(A.Craft(d.id).o, d.id))
                r.text:SetText(d.x.cd.name .. "   " .. Colored(d.x.c))
                r.right:SetText(A.AtText(d.x.at))
            elseif d.k == "craft" then
                local o = A.Craft(d.id).o
                r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                r.icon:SetTexture(Icon(o, d.id))
                r.text:SetText(d.name)
                r.text:SetTextColor(QualityColor(o))
                local m = d.makers or A.Makers(d.id)
                r.right:SetText(#m == 0 and "|cfff0a04bnobody|r" or #m == 1 and Colored(m[1]) or (#m .. " of yours"))
            else
                ClassIcon(r.icon, d.c.cls)
                r.text:SetText(Colored(d.c) .. ((d.c.lvl or 0) > 0 and ("  |cffb3a78c%d|r"):format(d.c.lvl) or ""))
                local pids = {}
                for pid, p in pairs(A.Profs(d.c.full)) do pids[#pids + 1] = { pid, p.s or 0 } end
                table.sort(pids, function(a, b)
                    if a[2] ~= b[2] then return a[2] > b[2] end
                    return a[1] < b[1]
                end)
                local n = math.min(#pids, #r.prof)
                for k = 1, n do
                    local t = r.prof[k]
                    t:SetTexture(ProfIcon(pids[k][1]))
                    t:ClearAllPoints()
                    t:SetPoint("RIGHT", -8 - (n - k) * 19, 0)
                    t:Show()
                end
            end
        end
    end
    panel.sb:Update(state.offset, maxOff, ROWS, math.max(1, #list))
    panel.empty:SetText(#list == 0 and "Nothing found.\nOnly crafts Guild Hall has seen are listed." or "")
end

--------------------------------------------------------------------------------
-- Card lines: { k = head | who | mat | prof | note, ... }
--------------------------------------------------------------------------------
local function CraftLines(id)
    local out, c = {}, A.Craft(id)
    local cd = A.CdOf(id)
    local makers = A.Makers(id)
    local prof = c.p and GH.ProfName(c.p)
    out[#out + 1] = { k = "head", text = "Your crafters" }
    for _, m in ipairs(makers) do
        local p = c.p and A.Profs(m.full)[c.p]
        out[#out + 1] = { k = "who", c = m, right = cd and A.AtText(A.ReadyAt(m.full, cd)) or p and ("%d / %d"):format(p.s or 0, p.m or 0) or "" }
    end
    if #makers == 0 then
        local lines = {}
        local with = c.p and A.WithProf(c.p) or {}
        if not c.p then
            lines[1] = "None of your characters can make this yet."
        elseif #with == 0 then
            lines[1] = ("None of your characters has %s."):format(prof) .. (c.s and ("\nIt takes skill %d."):format(c.s) or "")
        else
            local w = with[1]
            local need = {}
            if c.s and w.s < c.s then need[#need + 1] = "skill " .. c.s end
            if cd and cd.tool then
                if #need == 0 then need[1] = "a " .. (GH.Prof.ItemName(cd.tool) or cd.name) .. " (an engineer makes it)" end
            else
                need[#need + 1] = "the recipe"
            end
            lines[1] = ("Closest: %s with %s %d / %d.\nStill needs %s."):format(Colored(w.c), prof, w.s, w.m, table.concat(need, " and "))
        end
        out[#out + 1] = { k = "note", text = lines[1], warn = true }
        if not (cd and cd.tool) then
            local src = GH.Prof.SourceLines(c) or {}
            if type(c.src) == "string" and c.src ~= "" then src[#src + 1] = c.src end
            if #src > 0 then out[#out + 1] = { k = "note", text = table.concat(src, "\n") } end
        end
    end
    -- the rest of the guild
    local mine, others, on = {}, 0, 0
    for _, m in ipairs(A.Chars()) do mine[m.full] = true end
    if GH.Guild() and not (cd and cd.tool) then
        for _, cr in ipairs(GH.Index.Crafters(id)) do
            local own
            for _, o in ipairs(cr.chars or { cr }) do if mine[o.name] or GH.db.mine[o.name] then own = true end end
            if not own then
                others = others + 1
                if cr.online then on = on + 1 end
            end
        end
    end
    out.others = others
    if others > 0 then
        out[#out + 1] = { k = "note", text = ("%d in the guild can make it%s."):format(others, on > 0 and (", |cff58d873%d online|r"):format(on) or "") }
    end
    out[#out + 1] = { k = "head", text = "Materials", right = "yours / needed" }
    local short, bankHelps = {}, 0
    for _, rg in ipairs(c.r or {}) do
        local where, sum, gb = A.Stock(rg[1])
        local need = rg[2] * state.make
        local parts = {}
        for i = 1, math.min(3, #where) do parts[i] = First(where[i].c.full) .. " " .. (where[i].bag + where[i].bank) end
        if #where > 3 then parts[#parts + 1] = "..." end
        if gb > 0 then parts[#parts + 1] = "|cff6fb7ffguild bank " .. gb .. "|r" end
        out[#out + 1] = { k = "mat", id = rg[1], where = where, gb = gb, sum = sum, need = need, mid = table.concat(parts, ", ") }
        if sum + gb < need then short[#short + 1] = rg[1] elseif sum < need then bankHelps = bankHelps + 1 end
    end
    if #(c.r or {}) == 0 then out[#out + 1] = { k = "note", text = "The game hasn't given the materials for this one yet." } end
    out.short, out.bankHelps, out.mats = short, bankHelps, #(c.r or {})
    return out
end

local function CharLines(c)
    local out = {}
    out[#out + 1] = { k = "head", text = "Professions" }
    local pids = {}
    for pid, p in pairs(A.Profs(c.full)) do pids[#pids + 1] = { pid = pid, p = p } end
    table.sort(pids, function(a, b)
        local x, y = GH.Prof.PRIMARY[a.pid] and 1 or 2, GH.Prof.PRIMARY[b.pid] and 1 or 2
        if x ~= y then return x < y end
        if (a.p.s or 0) ~= (b.p.s or 0) then return (a.p.s or 0) > (b.p.s or 0) end
        return a.pid < b.pid
    end)
    for _, e in ipairs(pids) do
        local n = #(e.p.r or {})
        local spec = GH.Prof.SpecName(e.p.x)
        out[#out + 1] = { k = "prof", pid = e.pid, text = GH.ProfName(e.pid) .. (spec and ("  |cff9cc4ff" .. spec .. "|r") or ""),
            right = (n > 0 and ("|cffb3a78c%d recipes|r     "):format(n) or "") .. ("%d / %d"):format(e.p.s or 0, e.p.m or 0) }
    end
    if #pids == 0 then out[#out + 1] = { k = "note", text = "No professions read yet. Log in on this character and open each profession window once." } end
    local any
    for _, x in ipairs(A.Cooldowns()) do
        if x.c.full == c.full then
            if not any then out[#out + 1] = { k = "head", text = "Cooldowns" }; any = true end
            out[#out + 1] = { k = "cd", id = A.MainCraft(c.full, x.cd), text = x.cd.name, right = A.AtText(x.at) }
        end
    end
    out[#out + 1] = { k = "head", text = "Materials" }
    if c.ch.t then
        local n = 0
        for _ in pairs(c.ch.bag or {}) do n = n + 1 end
        for id in pairs(c.ch.bank or {}) do if not (c.ch.bag or {})[id] then n = n + 1 end end
        out[#out + 1] = { k = "note", text = ("%d kinds of crafting items in bags and bank%s."):format(n, c.me and "" or (", read " .. Ago(c.ch.t))) }
    else
        out[#out + 1] = { k = "note", text = "Log in on this character once so its bags and bank count too." }
    end
    return out
end

function PaintCard()
    local d, lines, T = panel.detail, state.lines, S.T()
    local room = d:GetHeight() - CARD_TOP - (d.foot:IsShown() and FOOT or 10)
    -- heights first (notes wrap), then how far the list can scroll
    local width = d:GetWidth() - 32
    for _, x in ipairs(lines) do
        x.h = LINE_H
        if x.k == "note" then
            d.probe:SetWidth(width - 8)
            d.probe:SetText(x.text)
            x.h = math.ceil(d.probe:GetStringHeight()) + 10
        elseif x.k == "head" then
            x.h = LINE_H + 4
        end
    end
    d.probe:SetText("")
    local sum, fit = 0, 0
    for i = #lines, 1, -1 do
        sum = sum + lines[i].h
        if sum > room then break end
        fit = fit + 1
    end
    state.max = math.max(0, #lines - fit)
    state.off = math.max(0, math.min(state.off, state.max))
    local y, n = 0, 0
    for i = 1, LINES do
        local r, x = d.rows[i], lines[state.off + i]
        if x and y + x.h > room then x = nil; lines = {} end
        r.data = x
        r:SetShown(x and true or false)
        if x then
            n = n + 1
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 12, -CARD_TOP - y)
            r:SetPoint("RIGHT", d.body, "RIGHT", state.max > 0 and -18 or -12, 0)
            r:SetHeight(x.h)
            y = y + x.h
            local head, note = x.k == "head", x.k == "note"
            r.bar:SetShown(head)
            r.note:SetShown(note)
            r.icon:SetShown(not head and not note)
            r.text:SetShown(not note)
            r.right:SetText(x.right or "")
            r.mid:SetText("")
            r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            r.text:ClearAllPoints()
            r.text:SetPoint("LEFT", head and 8 or 28, 0)
            local c = head and T.accent or T.text
            r.text:SetTextColor(c[1], c[2], c[3])
            if note then
                r.note:SetText(x.text)
                c = x.warn and T.warn or T.soft
                r.note:SetTextColor(c[1], c[2], c[3])
            elseif head then
                r.text:SetText(x.text)
            elseif x.k == "who" then
                ClassIcon(r.icon, x.c.cls)
                r.text:SetText(Colored(x.c))
            elseif x.k == "mat" then
                r.icon:SetTexture(Icon(x.id))
                r.text:SetText(GH.Prof.ItemName(x.id) or ("Item " .. x.id))
                r.text:SetTextColor(QualityColor(x.id))
                r.mid:SetText(x.mid)
                r.right:SetText(("|cff%s%d|r / %d"):format(x.sum >= x.need and "58d873" or "f0a04b", x.sum, x.need))
            elseif x.k == "cd" then
                r.icon:SetTexture(Icon(A.Craft(x.id).o, x.id))
                r.text:SetText(x.text)
            else
                r.icon:SetTexture(ProfIcon(x.pid))
                r.text:SetText(x.text)
            end
        end
    end
    d.sb:Update(state.off, state.max, math.max(1, n), math.max(1, #state.lines))
end

local function PaintDetail(x)
    local d, T = panel.detail, S.T()
    d.body:SetShown(x and true or false)
    d.pick = x
    if not x then return end
    if state.cardOf ~= x.key then state.cardOf, state.off, state.make = x.key, 0, 1 end
    if x.k == "char" then
        ClassIcon(d.icon, x.c.cls)
        d.icon.itemID = nil
        d.name:SetText(Colored(x.c, GH.Short(x.c.full)))
        d.name:SetTextColor(T.text[1], T.text[2], T.text[3])
        d.sub:SetText(("Level %d"):format(x.c.lvl or 0) .. (x.c.me and "  -  you're on this one" or x.c.ch.t and ("  -  last read " .. Ago(x.c.ch.t)) or ""))
        state.lines = CharLines(x.c)
        d.foot:Hide()
        d.hide:SetShown(not x.c.me)
        PaintCard()
        return
    end
    d.hide:Hide()
    d.foot:Show()
    local id = x.id
    local c, cd = A.Craft(id), A.CdOf(id)
    d.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    d.icon:SetTexture(Icon(c.o, id))
    d.icon:Show()
    d.icon.itemID = c.o
    d.name:SetText(A.CraftName(id))
    d.name:SetTextColor(QualityColor(c.o))
    local hours
    for _, s in ipairs(cd and cd.ids or {}) do if s[1] == id then hours = s[2] end end
    d.sub:SetText((c.p and GH.ProfName(c.p) or "") .. (hours and hours >= 1 and ("  -  one every %d hours%s"):format(hours, cd.key == "t" and ", shared by all transmutes" or "") or ""))
    state.lines = CraftLines(id)
    local L = state.lines
    -- foot: what is short, how many to make, shopping list, checklist
    d.make:Refresh()
    if L.mats == 0 then
        d.status:SetText("")
    elseif #L.short == 0 then
        d.status:SetText(L.bankHelps > 0 and ("Enough with the guild bank's help (%d of the materials)."):format(L.bankHelps) or "Your characters have everything for this.")
        d.status:SetTextColor(T.green[1], T.green[2], T.green[3])
    else
        d.status:SetText(("Short on %d of %d materials, counting every character and the guild bank."):format(#L.short, L.mats))
        d.status:SetTextColor(T.warn[1], T.warn[2], T.warn[3])
    end
    d.shop:SetShown(#L.short > 0)
    d.guild:SetShown(#L.short == 0 and L.others > 0 and #A.Makers(id) == 0)
    d.goal:SetPoint("BOTTOMRIGHT", (d.shop:IsShown() or d.guild:IsShown()) and -154 or 0, 0)
    d.goal:SetLabel(A.IsGoal(id) and "Off my checklist" or "Add to checklist")
    PaintCard()
end

function Paint()
    if not panel or not panel:IsShown() then return end
    state.list = List()
    local sel, first
    for _, x in ipairs(state.list) do
        if x.k ~= "head" then
            first = first or x
            if x.key == state.sel then sel = x end
        end
    end
    -- the picked line can sit under a closed header: keep showing it
    if not sel and state.pick and state.pick.key == state.sel and state.query == "" then sel = state.pick end
    sel = sel or first
    state.pick, state.sel = sel, sel and sel.key
    PaintList()
    PaintDetail(sel)
    panel.share:Refresh()
end
UI.Paint = Paint

local paintTimer
function UI.PaintSoon()
    if not panel or not panel:IsShown() or paintTimer then return end
    paintTimer = C_Timer.NewTimer(0.3, function() paintTimer = nil; Paint() end)
end
for _, m in ipairs({ "CRAFTS", "DATA", "NAMES", "INDEX", "ROSTER", "GBANK" }) do GH.Listen(m, UI.PaintSoon) end

-- open the page on one cooldown (Home)
function UI.SelectCd(full, cd)
    GH.Window.Open(nil, "mine")
    if not panel then return end
    if GH.db.settings.craftFold then GH.db.settings.craftFold.cds = nil end
    panel.search:SetText("")
    state.sel, state.offset = "c" .. cd.key .. full, 0
    Paint()
end

--------------------------------------------------------------------------------
-- Build (called by the main window once)
--------------------------------------------------------------------------------
local function MatTip(r)
    local x = r.data
    GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(x.id)
    GameTooltip:AddLine(" ")
    for _, w in ipairs(x.where) do
        GameTooltip:AddDoubleLine(Colored(w.c), (w.bag > 0 and ("bags " .. w.bag) or "") .. (w.bag > 0 and w.bank > 0 and ", " or "") .. (w.bank > 0 and ("bank " .. w.bank) or ""), 1, 1, 1, 1, 1, 1)
    end
    if #x.where == 0 then GameTooltip:AddLine("None of your characters has any.", SOFT[1], SOFT[2], SOFT[3]) end
    if x.gb > 0 then GameTooltip:AddDoubleLine("Guild bank", tostring(x.gb), 0.44, 0.72, 1, 1, 1, 1) end
    GameTooltip:Show()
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
    local tick
    panel:SetScript("OnShow", function()
        Paint()
        tick = tick or C_Timer.NewTicker(30, function() if panel:IsShown() then Paint() end end)   -- timers count down
    end)
    panel:SetScript("OnHide", function()
        if tick then tick:Cancel(); tick = nil end
        GameTooltip:Hide()
    end)

    local search = S.EditBox(panel, LIST_W, 24)
    search:SetPoint("TOPLEFT", 8, -4)
    search:SetSearch()
    search.hint:SetText("Find a craft to check or add...")
    search:SetScript("OnTextChanged", function(e)
        e.hint:SetShown(e:GetText() == "")
        state.query, state.offset = e:GetText() or "", 0
        Paint()
    end)
    panel.search = search

    local share = S.Check(panel, "Tell the guild when my cooldowns are ready", function() return GH.db.settings.cdShare end, A.SetShare)
    share:SetPoint("LEFT", search, "RIGHT", 14, 0)
    share:HookScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Share my cooldowns", 1, 1, 1)
        GameTooltip:AddLine("Guildmates looking at Mooncloth or a transmute on the Crafting page see whether yours is ready. Only the timers are shared, never your materials. Off until you turn it on.", SOFT[1], SOFT[2], SOFT[3], true)
        GameTooltip:Show()
    end)
    share:HookScript("OnLeave", function() GameTooltip:Hide() end)
    panel.share = share
    local shop = S.Button(panel, 100, 24, "Shopping list")
    shop:SetPoint("TOPRIGHT", -8, -4)
    shop:SetScript("OnClick", function() GH.Mats.ShowShop() end)

    -- list
    local box = S.Panel(panel, T.field)
    box:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 0, -8)
    box:SetSize(LIST_W, ROWS * ROW_H + 4)
    box:EnableMouseWheel(true)
    box:SetScript("OnMouseWheel", function(_, delta)
        state.offset = state.offset - delta * 3
        PaintList()
    end)
    panel.sb = S.ScrollBar(box, function(off) state.offset = off; PaintList() end)
    panel.sb:SetPoint("TOPRIGHT", -1, -3)
    panel.sb:SetPoint("BOTTOMRIGHT", -1, 3)
    panel.empty = S.Text(box, 12, SOFT, "CENTER")
    panel.empty:SetPoint("CENTER")
    panel.rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, box)
        r:SetHeight(ROW_H)
        r:SetPoint("TOPLEFT", 2, -2 - (i - 1) * ROW_H)
        r:SetPoint("TOPRIGHT", -8, -2 - (i - 1) * ROW_H)
        r.band = S.Tex(r, "BACKGROUND", { T.brand[1], T.brand[2], T.brand[3], 0.05 })
        r.band:SetAllPoints()
        r.hl = S.Tex(r, "BACKGROUND", T.cardHover)
        r.hl:SetAllPoints()
        r.hl:Hide()
        r.sel = S.Selection(r)
        r.sel:Hide()
        r.fold = S.Text(r, 14, T.brand, "CENTER")
        r.fold:SetPoint("LEFT", 8, 0)
        r.fold:SetWidth(12)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(20, 20)
        r.icon:SetPoint("LEFT", 7, 0)
        r.right = S.Text(r, 11, SOFT, "RIGHT")
        r.right:SetPoint("RIGHT", -8, 0)
        r.text = S.Text(r, 13, T.text)
        r.text:SetWordWrap(false)
        r.prof = {}
        for k = 1, 5 do
            local t = r:CreateTexture(nil, "ARTWORK")
            t:SetSize(16, 16)
            t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            r.prof[k] = t
        end
        r:SetScript("OnClick", function(s)
            local x = s.data
            if not x then return end
            if x.k == "head" then
                local set = GH.db.settings
                set.craftFold = set.craftFold or {}
                set.craftFold[x.key] = not x.closed or nil
            else
                state.sel = x.key
            end
            Paint()
        end)
        r:SetScript("OnEnter", function(s)
            s.hl:Show()
            local x = s.data
            local o = x and x.id and A.Craft(x.id).o
            if not o then return end
            GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
            GameTooltip:SetItemByID(o)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function(s) s.hl:Hide(); GameTooltip:Hide() end)
        panel.rows[i] = r
    end

    -- card
    local d = S.Panel(panel, T.card)
    d:SetPoint("TOPLEFT", search, "BOTTOMRIGHT", 10, -8)
    d:SetPoint("BOTTOMRIGHT", -8, 8)
    panel.detail = d
    S.Watermark(d)
    local body = CreateFrame("Frame", nil, d)
    body:SetAllPoints()
    body:EnableMouseWheel(true)
    body:SetScript("OnMouseWheel", function(_, delta)
        if state.max <= 0 then return end
        state.off = state.off - delta * 2
        PaintCard()
    end)
    d.body = body
    d.icon = body:CreateTexture(nil, "ARTWORK")
    d.icon:SetSize(36, 36)
    d.icon:SetPoint("TOPLEFT", 12, -12)
    local hit = CreateFrame("Frame", nil, body)
    hit:SetAllPoints(d.icon)
    hit:EnableMouse(true)
    hit:SetScript("OnEnter", function(s)
        if not d.icon.itemID then return end
        GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(d.icon.itemID)
        GameTooltip:Show()
    end)
    hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    d.name = S.Text(body, 15, T.text)
    d.name:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", 10, 0)
    d.name:SetPoint("RIGHT", body, "RIGHT", -120, 0)
    d.name:SetWordWrap(false)
    d.sub = S.Text(body, 12, SOFT)
    d.sub:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -5)
    d.probe = S.Text(body, 12, T.text)
    d.probe:SetPoint("TOPLEFT")
    d.probe:SetAlpha(0)
    d.rows = {}
    for i = 1, LINES do
        local r = CreateFrame("Button", nil, body)
        r.bar = S.Tex(r, "ARTWORK", T.brand)
        r.bar:SetSize(2, 11)
        r.bar:SetPoint("LEFT")
        r.hl = S.Tex(r, "BACKGROUND", T.cardHover, 1)
        r.hl:SetAllPoints()
        r.hl:Hide()
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(18, 18)
        r.icon:SetPoint("LEFT", 4, 0)
        r.right = S.Text(r, 12, SOFT, "RIGHT")
        r.right:SetPoint("RIGHT", -6, 0)
        r.text = S.Text(r, 12, T.text)
        r.text:SetWordWrap(false)
        r.mid = S.Text(r, 11, SOFT, "RIGHT")
        r.mid:SetPoint("LEFT", r.text, "RIGHT", 10, 0)
        r.mid:SetPoint("RIGHT", r.right, "LEFT", -12, 0)
        r.mid:SetWordWrap(false)
        r.note = S.Text(r, 12, SOFT)
        r.note:SetPoint("TOPLEFT", 4, -4)
        r.note:SetPoint("RIGHT", -4, 0)
        r:SetScript("OnClick", function(s)
            local x = s.data
            if not x then return end
            if x.k == "who" then
                state.sel = "p" .. x.c.full
                state.pick = { k = "char", key = state.sel, c = x.c }
                Paint()
            elseif x.k == "cd" then
                state.sel = "g" .. x.id
                state.pick = { k = "craft", key = state.sel, id = x.id, name = A.CraftName(x.id) }
                Paint()
            end
        end)
        r:SetScript("OnEnter", function(s)
            local x = s.data
            if not x or x.k == "head" or x.k == "note" or x.k == "prof" then return end
            s.hl:Show()
            if x.k == "mat" then MatTip(s) end
        end)
        r:SetScript("OnLeave", function(s) s.hl:Hide(); GameTooltip:Hide() end)
        d.rows[i] = r
    end
    d.sb = S.ScrollBar(body, function(off) state.off = off; PaintCard() end)
    d.sb:SetPoint("TOPRIGHT", -5, -CARD_TOP)
    d.sb:SetPoint("BOTTOMRIGHT", -5, FOOT)

    d.hide = S.Button(body, 100, 22, "Hide character")
    d.hide:SetPoint("TOPRIGHT", -12, -12)
    d.hide:SetScript("OnClick", function()
        local x = d.pick
        if x and x.k == "char" then
            A.Hide(x.c.full)
            state.pick, state.sel = nil, nil
            GH.Print(GH.Short(x.c.full) .. " is hidden from My Crafts. Logging in on it brings it back.")
            Paint()
        end
    end)

    local foot = CreateFrame("Frame", nil, body)
    foot:SetPoint("BOTTOMLEFT", 12, 10)
    foot:SetPoint("BOTTOMRIGHT", -12, 10)
    foot:SetHeight(FOOT - 16)
    d.foot = foot
    local line = S.Tex(foot, "ARTWORK", T.line)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT")
    line:SetPoint("TOPRIGHT")
    d.status = S.Text(foot, 12, SOFT)
    d.status:SetPoint("TOPLEFT", 0, -9)
    d.status:SetPoint("RIGHT")
    d.status:SetWordWrap(false)
    d.make = S.Stepper(foot, "Make", MAKE, function() return state.make end, function(v) state.make = v; Paint() end, tostring)
    d.make:SetWidth(130)
    d.make:SetPoint("BOTTOMLEFT", 0, 2)
    d.shop = S.Primary(S.Button(foot, 146, 26, "Add to shopping list"))
    d.shop:SetPoint("BOTTOMRIGHT")
    d.shop:SetScript("OnClick", function()
        local x = d.pick
        if not (x and x.id) then return end
        GH.Mats.ShopAdd(x.id, state.make, function(item)
            local _, sum, gb = A.Stock(item)
            return sum + gb
        end, A.Craft(x.id).r, A.CraftName(x.id))
    end)
    d.guild = S.Primary(S.Button(foot, 146, 26, "Ask the guild"))
    d.guild:SetPoint("BOTTOMRIGHT")
    d.guild:SetScript("OnClick", function() if d.pick and d.pick.id then GH.Window.OpenRecipe(d.pick.id) end end)
    d.goal = S.Button(foot, 118, 26, "")
    d.goal:SetPoint("BOTTOMRIGHT", -154, 0)
    d.goal:SetScript("OnClick", function()
        local x = d.pick
        if x and x.id then A.SetGoal(x.id, not A.IsGoal(x.id)); Paint() end
    end)
    return panel
end
