--------------------------------------------------------------------------------
-- Cys's Guild Hall - Raid prep page
-- Left: what the raid needs, under a header per due date (click to open / close), finished
-- ones last. Right: the picked target: progress, what it takes (the item + its materials;
-- the picked part lists who is on it), and your own part at the bottom: claim, made,
-- handed in. Officers: New target, or Edit on a target, opens the form on the right side.
--------------------------------------------------------------------------------
local GH = CysGuildHall
local S = GH.Style
local UI = {}
GH.PrepPanel = UI

local SOFT = { 0.84, 0.77, 0.62, 1 }
local LIST_W, ROWS, ROW_H = 300, 13, 28      -- same list as on Crafting
local CARD_TOP, CARD_BOTTOM, CARD_H = 126, 92, 24

local panel
local state = { sel = nil, focus = nil, offset = 0, query = "", show = "all", list = {}, fold = {},
    card = {}, cardOff = 0, formOpen = false, form = {} }

local Paint, PaintList, PaintCard, OpenForm, CloseForm

local function Hex(r, g, b) return ("%02x%02x%02x"):format(math.floor(r * 255), math.floor(g * 255), math.floor(b * 255)) end
local function Soft(t) return "|cffb3a78c" .. t .. "|r" end

local function Name(id) return GH.Prof.ItemName(id) or ("Item " .. id) end

local function Icon(id)
    local ok, tex = pcall(C_Item.GetItemIconByID, id)
    return ok and tex or 134400
end

local function QualityName(id)
    local q = C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
    if q then GH.db.quality[id] = q else q = GH.db.quality[id] end
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c then return "|cff" .. Hex(c.r, c.g, c.b) .. Name(id) .. "|r" end
    return Name(id)
end

local function Ago(t)
    local d = GetServerTime() - (t or 0)
    if d < 3600 then return math.max(1, math.floor(d / 60)) .. " min ago" end
    if d < 86400 then return math.floor(d / 3600) .. " h ago" end
    local n = math.floor(d / 86400)
    return n == 1 and "1 day ago" or (n .. " days ago")
end

local function Count(id) return C_Item.GetItemCount(id, true, false, true) or 0 end

-- the guild raid on a due day (its title), nil when there is none
local function RaidOn(du)
    local C = GH.CalPanel
    return C and C.RaidOn and C.RaidOn(du) or nil
end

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

-- Number box: digits only; Enter or clicking away saves, Escape puts the old number back
local function NumBox(parent, w, commit)
    local e = S.EditBox(parent, w, 22)
    e:SetNumeric(true)
    e:SetMaxLetters(4)
    e:SetJustifyH("CENTER")
    e:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
    e:SetScript("OnEscapePressed", function(s) s.cancel = true; s:ClearFocus() end)
    e:HookScript("OnEditFocusLost", function(s)
        if s.cancel then
            s.cancel = nil
            if s.num then s:SetText(tostring(s.num)) end
            return
        end
        local v = tonumber(s:GetText())
        if v and v ~= s.num then commit(v) end
        UI.PaintSoon()
    end)
    function e:SetNumber(v)
        self.num = v
        if not self:HasFocus() then self:SetText(tostring(v or 0)) end
    end
    return e
end

-- "First Last" typed by an officer -> stored "First-Last" (nil when empty)
local function ParseName(text)
    local name = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then return nil end
    if not name:find("-", 1, true) then
        local first, last = name:match("^(%S+)%s+(%S+)$")
        name = first and (first .. "-" .. last) or GH.Canon(name)
    end
    return name
end

-- Due date choices: none, then the next 14 days (plus the current one when it is older or
-- later), with that day's raid beside it
local function DueItems(cur)
    local P = GH.Prep
    local items = { { 0, "No due date" } }
    local found = not cur or cur <= 0
    for i = 0, 13 do
        local v = P.DayEnd(i)
        items[#items + 1] = { v, i == 0 and "Today" or i == 1 and "Tomorrow" or P.DayName(v), RaidOn(v) }
        if v == cur then found = true end
    end
    if not found then table.insert(items, 2, { cur, P.DayName(cur), RaidOn(cur) }) end
    return items
end

--------------------------------------------------------------------------------
-- List
--------------------------------------------------------------------------------
local function Done(t) return t._deliv >= t.n end

local function Mine(t, parts)
    for _, p in ipairs(parts) do
        local cl = GH.Prep.MyClaim(t.id, p.item)
        if cl and math.max(cl.a or 0, cl.m or 0, cl.d or 0) > 0 then return true end
    end
    return false
end

local function NeedsHelp(t, parts)
    if Done(t) then return false end
    for _, p in ipairs(parts) do if p.claimed < p.need then return true end end
    return false
end

-- the targets in view, and how many there are per Show choice
local function Targets()
    local q = state.query:lower()
    local out, n = {}, { all = 0, mine = 0, help = 0, done = 0 }
    for _, t in ipairs(GH.Prep.All()) do
        local parts = GH.Prep.Parts(t)
        local mine, help = Mine(t, parts), NeedsHelp(t, parts)
        n.all = n.all + 1
        if mine then n.mine = n.mine + 1 end
        if help then n.help = n.help + 1 end
        if Done(t) then n.done = n.done + 1 end
        local hit = q == ""
        if not hit then
            for _, p in ipairs(parts) do if Name(p.item):lower():find(q, 1, true) then hit = true end end
        end
        if hit and (state.show == "all" or (state.show == "mine" and mine) or (state.show == "help" and help)) then out[#out + 1] = t end
    end
    return out, n
end

-- which header a target sits under: key, title
local function GroupOf(t)
    if Done(t) then return "done", "Finished" end
    local du = t.du or 0
    if du <= 0 then return "none", "No due date" end
    local left = GH.Prep.DaysLeft(du)
    if left < 0 then return "late", "|cffff7066Overdue|r" end
    local title = left == 0 and "Today" or left == 1 and "Tomorrow" or GH.Prep.DayName(du)
    local raid = RaidOn(du)
    return "d" .. date("%Y%m%d", du), title .. (raid and ("  |cffb3a78c" .. raid .. "|r") or "")
end

local function Rows(targets)
    local groups, by = {}, {}
    for _, t in ipairs(targets) do
        local key, title = GroupOf(t)
        local g = by[key]
        if not g then
            g = { key = key, title = title, items = {} }
            by[key] = g
            groups[#groups + 1] = g
        end
        g.items[#g.items + 1] = t
    end
    local out = {}
    for _, g in ipairs(groups) do
        local open = state.fold[g.key]
        if open == nil then open = g.key ~= "done" or #groups == 1 end
        if state.query ~= "" then open = true end
        out[#out + 1] = { head = true, key = g.key, title = g.title, n = #g.items, open = open }
        if open then for _, t in ipairs(g.items) do out[#out + 1] = t end end
    end
    return out
end

function PaintList()
    local T, list = S.T(), state.list
    if state.reveal then
        state.reveal = nil
        for i, t in ipairs(list) do
            if t.id == state.sel and not t.head and (i <= state.offset or i > state.offset + ROWS) then state.offset = i - 2 end
        end
    end
    local max = math.max(0, #list - ROWS)
    state.offset = math.max(0, math.min(state.offset, max))
    for i, r in ipairs(panel.rows) do
        local t = list[state.offset + i]
        r.data = t
        r:SetShown(t and true or false)
        if t then
            local head = t.head
            r.band:SetShown(head and true or false)
            r.fold:SetShown(head and true or false)
            r.icon:SetShown(not head)
            r.text:ClearAllPoints()
            r.text:SetPoint("LEFT", head and 24 or 34, 0)
            r.text:SetPoint("RIGHT", r.right, "LEFT", -8, 0)
            if head then
                r.fold:SetText(t.open and "-" or "+")
                r.text:SetText(t.title)
                r.text:SetTextColor(T.brand[1], T.brand[2], T.brand[3])
                r.right:SetText(Soft(t.n .. (t.n == 1 and " target" or " targets")))
                r.sel:Hide()
            else
                r.icon:SetTexture(Icon(t.it))
                r.text:SetText(QualityName(t.it))
                r.text:SetTextColor(T.text[1], T.text[2], T.text[3])
                r.right:SetText(Done(t) and "|cff58d873Done|r" or ("%d / %d"):format(t._made, t.n))
                r.sel:SetShown(not state.formOpen and t.id == state.sel or state.formOpen and t.id == state.form.id)
            end
        end
    end
    panel.sb:Update(state.offset, max, ROWS, #list)
end

--------------------------------------------------------------------------------
-- The picked target
--------------------------------------------------------------------------------
local VERB = { craft = "made", bring = "brought", gather = "gathered" }
local WILL = { craft = "I'll make", bring = "I'll bring", gather = "I'll gather" }

-- the lines under "What it takes": every part, and under the picked one who is on it
local function CardLines(t, parts, focus)
    local out, at = {}, 1
    for i, p in ipairs(parts) do
        out[#out + 1] = { k = "part", p = p, first = i == 1 }
        if p == focus then
            at = #out
            local who = GH.Prep.ClaimsOn(t.id, p.item)
            for _, cl in ipairs(who) do out[#out + 1] = { k = "who", cl = cl, kind = p.kind } end
            if #who == 0 then out[#out + 1] = { k = "note", text = "Nobody is on this yet." } end
        end
    end
    if #parts == 1 and parts[1].kind == "bring" then
        out[#out + 1] = { k = "note", text = "No one in the guild has a recipe for this, so it's brought in as is." }
    end
    return out, at
end

function PaintCard()
    local d, list = panel.detail, state.card
    local room = math.max(1, math.floor((d:GetHeight() - CARD_TOP - CARD_BOTTOM) / CARD_H))
    local n = math.min(room, #d.rows)
    local max = math.max(0, #list - n)
    if state.cardTo then
        -- keep the picked part and the first names under it in view
        local at = state.cardTo
        state.cardTo = nil
        if at <= state.cardOff then state.cardOff = at - 1 end
        if at + 2 > state.cardOff + n then state.cardOff = at + 2 - n end
    end
    state.cardOff = math.max(0, math.min(state.cardOff, max))
    state.cardMax = max
    for i, r in ipairs(d.rows) do
        local x = i <= n and list[state.cardOff + i] or nil
        r.data = x
        r:SetShown(x and true or false)
        if x then
            local part = x.k == "part"
            r.icon:SetShown(part)
            r.sel:SetShown(part and x.p.item == state.focus)
            r.text:ClearAllPoints()
            r.text:SetPoint("LEFT", 32, 0)
            r.text:SetPoint("RIGHT", r.tag, "LEFT", -8, 0)
            if part then
                local p = x.p
                r.icon:SetTexture(Icon(p.item))
                r.text:SetText(QualityName(p.item) .. (x.first and Soft(p.kind == "craft" and "   craft it" or "   bring it") or ""))
                local full = (x.first and p.deliv or p.made) >= p.need
                r.right:SetText((full and "|cff58d873%d / %d|r" or "%d / %d"):format(p.made, p.need))
                local open = p.need - p.claimed
                r.tag:SetText(full and "" or open > 0 and ("|cfff0a04b%d open|r"):format(open) or Soft("all claimed"))
            elseif x.k == "who" then
                local cl = x.cl
                local on = GH.IsOnline(cl.w) or cl.w == GH.Me()
                local a, dl, m = cl.a or 0, cl.d or 0, math.max(cl.m or 0, cl.d or 0)
                if on then
                    r.text:SetText("|cff" .. Hex(GH.ClassColor(cl.w)) .. GH.Short(cl.w) .. "|r")
                else
                    r.text:SetText(Soft(GH.Short(cl.w)))
                end
                r.tag:SetText("")
                if dl >= math.max(a, m) then
                    r.right:SetText(("|cff58d873%d handed in|r"):format(dl))
                else
                    r.right:SetText(("%d / %d %s%s"):format(m, math.max(a, m), VERB[x.kind], dl > 0 and (", " .. dl .. " handed in") or ""))
                end
            else
                r.tag:SetText("")
                r.right:SetText("")
                r.text:SetText(Soft(x.text))
            end
        end
    end
    d.sb:Update(state.cardOff, max, n, math.max(1, #list))
end

-- your own part on the picked item: what you can do next, one main button
local function PaintYours(t, focus)
    local d, P = panel.detail, GH.Prep
    local can = focus.kind ~= "craft" or P.ICanMake(focus.item)
    local cl = P.MyClaim(t.id, focus.item)
    local a, dl = cl and cl.a or 0, cl and cl.d or 0
    local m = math.max(cl and cl.m or 0, dl)
    local claimed = math.max(a, m) > 0
    local open = math.max(0, focus.need - focus.claimed)
    local full = (focus.item == t.it and focus.deliv or focus.made) >= focus.need
    local owe = math.max(a, m) - dl
    d.yourItem:SetText(QualityName(focus.item))

    local bank = GH.Bank and GH.Bank.HasData and GH.Bank.HasData() and GH.Bank.Count(focus.item) or 0
    local have = ("You have |cfff4f1ea%d|r"):format(Count(focus.item)) .. (bank > 0 and (", the guild bank |cfff4f1ea%d|r"):format(bank) or "") .. "."
    local note
    if claimed and owe <= 0 then
        note = "|cff58d873Yours is all handed in. Thank you!|r"
    elseif full and not claimed then
        note = "|cff58d873Done, nothing left to do here.|r"
    elseif not can and not claimed then
        note = "You can't craft this one. Pick a material above to gather instead."
    elseif open <= 0 and not claimed then
        note = "Others have all of it. " .. have
    elseif focus.kind ~= "gather" then
        local kind, who = P.HandIn(t)
        note = have .. (kind == "bank" and " Put them in the guild bank." or who ~= GH.Me() and (" Send them to " .. P.HandInText(t) .. ".") or "")
    else
        local crafters = {}
        for _, c in ipairs(P.ClaimsOn(t.id, t.it)) do
            if c.w ~= GH.Me() then crafters[#crafters + 1] = GH.Short(c.w) end
        end
        note = have .. (#crafters > 0 and (" Send them to " .. table.concat(crafters, " or ") .. ".") or "")
    end
    d.yourNote:SetText(note)

    -- nothing claimed: one amount and Claim. Claimed: your three numbers
    local ask = not claimed and can and not full
    d.will:SetShown(ask)
    d.amount:SetShown(ask)
    for _, w in ipairs(d.mine) do w:SetShown(claimed) end
    d.drop:SetShown(claimed and owe > 0)
    if ask then
        d.will:SetText(WILL[focus.kind])
        local key = t.id .. ":" .. focus.item .. ":" .. open
        if d.amount.key ~= key and not d.amount:HasFocus() then
            d.amount.key = key
            d.amount:SetText(open > 0 and tostring(open) or "")
        end
    elseif claimed then
        d.claim:SetNumber(a)
        d.made:SetNumber(m)
        d.deliv:SetNumber(dl)
        d.madeLabel:SetText(focus.kind == "gather" and "Gathered" or focus.kind == "bring" and "Got" or "Made")
    end
    local act = ask and "claim" or claimed and owe > 0 and "in" or claimed and can and open > 0 and "more" or nil
    d.main.act, d.main.to = act, act == "more" and (math.max(a, m) + open) or nil
    d.main:SetShown(act ~= nil)
    if act then
        d.main:SetLabel(act == "claim" and (open > 0 and "Claim" or "Claim anyway") or act == "in" and "All handed in" or ("Claim %d more"):format(open))
        if act == "claim" and open <= 0 then S.Plain(d.main) else S.Primary(d.main) end
    end
end

local function PaintDetail(t)
    local d, P = panel.detail, GH.Prep
    local officer = P.IAmOfficer()
    d.body:SetShown(t and not state.formOpen or false)
    if not t or state.formOpen then
        d.none:SetText(state.formOpen and "" or #P.All() > 0 and "Nothing here matches.\nPick All targets in the dropdown above to see everything."
            or officer and "Nothing to prepare yet.\n\nClick New target, pick an item and how many the raid needs.\nThe guild sees it right away and can claim a part."
            or "Nothing to prepare yet.\n\nOfficers set what the raid needs. It shows here,\nand you can claim how much you'll make or gather.")
        return
    end
    d.none:SetText("")
    local parts = P.Parts(t)
    local main, focus = parts[1], nil
    for _, p in ipairs(parts) do if p.item == state.focus then focus = focus or p end end
    if not focus then focus = main; state.focus = main.item end

    d.icon:SetTexture(Icon(t.it))
    d.name:SetText(QualityName(t.it))
    d.sub:SetText(("Set by %s, %s"):format(GH.Short(t.by), Ago(t.at)))
    d.edit:SetShown(officer)

    -- progress
    local w = d.barBg:GetWidth()
    if not w or w <= 0 then w = 440 end
    local made, claimed = math.min(main.made, t.n), math.min(main.claimed, t.n)
    d.barClaim:SetWidth(math.max(0.01, w * claimed / t.n))
    d.barMade:SetWidth(math.max(0.01, w * made / t.n))
    d.barClaim:SetShown(claimed > 0)
    d.barMade:SetShown(made > 0)
    local full = main.deliv >= t.n
    d.hint:SetShown(not full)
    if full then
        d.progress:SetText(("|cff58d873All %d handed in|r"):format(t.n))
    else
        d.progress:SetText(("%d of %d %s%s"):format(main.made, t.n, VERB[main.kind], main.deliv > 0 and (", " .. main.deliv .. " handed in") or ""))
    end
    local due, col = P.DueText(t)
    if due and not full then
        local raid = RaidOn(t.du)
        d.due:SetText(("|cff%s%s|r%s"):format(col, (due:gsub("^due", "Due")), raid and Soft(" for " .. raid) or ""))
    else
        d.due:SetText(Soft(full and "" or "No due date"))
    end
    d.handIn:SetText(Soft("Hand in to ") .. P.HandInText(t))

    local at
    state.card, at = CardLines(t, parts, focus)
    local key = t.id .. ":" .. focus.item
    if state.cardKey ~= key then state.cardKey, state.cardTo = key, at end
    PaintCard()
    PaintYours(t, focus)
end

--------------------------------------------------------------------------------
-- Officers: the form for a new target, or to change one
--------------------------------------------------------------------------------
local function ResolveItem(text)
    text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return nil end
    local box = panel.itemBox
    if box.linkID and box.linkName == text then return box.linkID end
    local id = tonumber(text:match("|Hitem:(%d+)"))
    if id then return id end
    local low = text:lower()
    for iid, n in pairs(GH.db.names) do
        if n:lower() == low then return iid end
    end
    if C_Item.GetItemInfoInstant then
        local ok, iid = pcall(C_Item.GetItemInfoInstant, text)
        if ok and type(iid) == "number" then return iid end
    end
    return nil
end

local function FormMsg(text) panel.formMsg:SetText(text and ("|cffff7066" .. text .. "|r") or "") end

local function PaintForm()
    local f = state.form
    panel.formBox:SetShown(state.formOpen)
    if not state.formOpen then return end
    local t = f.id and GH.Prep.Get(f.id)
    panel.formHead:SetText(t and "Edit target" or "New target")
    panel.itemBox:SetShown(not t)
    local typed = panel.itemBox:GetText() or ""
    local id = t and t.it or ResolveItem(typed)
    panel.prevIcon:ClearAllPoints()
    panel.prevIcon:SetPoint("TOPLEFT", 92, t and -43 or -71)
    panel.prevIcon:SetShown(id ~= nil)
    if id then
        panel.prevIcon:SetTexture(Icon(id))
        local rid = GH.Prep.RecipeFor(id)
        panel.prev:SetText(QualityName(id) .. Soft(rid and "   its materials get listed too" or "   no known recipe: brought in as is"))
    else
        panel.prev:SetText(Soft(typed == "" and "Shift-click it in your bags or in chat, or type its exact name."
            or "No item with that exact name yet. Shift-clicking it always works."))
    end
    panel.prev:ClearAllPoints()
    panel.prev:SetPoint("LEFT", panel.prevIcon, id and "RIGHT" or "LEFT", id and 8 or 0, 0)
    panel.prev:SetPoint("RIGHT", panel.formBox, "RIGHT", -10, 0)
    panel.toDrop:Refresh()
    panel.dueDrop:Refresh()
    panel.toName:SetShown(f.to == "r")
    panel.save:SetLabel(t and "Save" or "Add target")
    panel.remove:SetShown(t ~= nil)
end

function OpenForm(t)
    if not GH.Prep.IAmOfficer() then return end
    local f = { id = t and t.id, du = t and t.du or 0 }
    panel.toName:SetText("")
    if t then
        local to = t.to or "s"
        if to == t.by then to = "s" end
        if to ~= "s" and to ~= "b" and to ~= GH.Me() then
            panel.toName:SetText(GH.Short(to))
            to = "r"
        end
        f.to = to
    else
        f.to = GH.db.settings.prepTo or "s"
    end
    state.form, state.formOpen = f, true
    panel.itemBox.linkID, panel.itemBox.linkName = nil, nil
    panel.itemBox:SetText("")
    panel.countBox:SetText(tostring(t and t.n or 20))
    panel.remove.armed = nil
    panel.remove:SetLabel("Remove")
    FormMsg()
    Paint()
    if not t then panel.itemBox:SetFocus() end
end

function CloseForm()
    state.formOpen, state.form = false, {}
    for _, e in ipairs({ panel.itemBox, panel.countBox, panel.toName }) do e:ClearFocus() end
end

local function SaveForm()
    local f, P = state.form, GH.Prep
    local n = tonumber(panel.countBox:GetText()) or 0
    local id = not f.id and ResolveItem(panel.itemBox:GetText())
    if not f.id and not id then return FormMsg("Pick an item first: shift-click it, or type its exact name.") end
    if n < 1 then return FormMsg("Set how many the raid needs.") end
    local to = f.to
    if to == "r" then
        to = ParseName(panel.toName:GetText())
        if not to then return FormMsg("Type the raider's name (First Last).") end
    end
    if f.id then
        P.SetCount(f.id, n)
        P.SetHandIn(f.id, to)
        P.SetDue(f.id, f.du)
    else
        local t = P.New(id, n, to, f.du)
        if not t then return FormMsg("Couldn't add it. Only officers can set targets.") end
        state.sel, state.focus = t.id, t.it
        -- a new target is always in view
        state.show, state.reveal = "all", true
        state.fold[(GroupOf(setmetatable({ _deliv = 0 }, { __index = t })))] = true
        panel.search:SetText("")
    end
    CloseForm()
    Paint()
end

-- open the page on one target, with one of its parts picked (Home)
function UI.Select(tid, item)
    if not panel then return end
    if state.formOpen then CloseForm() end
    state.sel, state.focus, state.show, state.reveal = tid, item, "all", true
    panel.search:SetText("")
    for _, t in ipairs(GH.Prep.All()) do
        if t.id == tid then state.fold[(GroupOf(t))] = true end
    end
    if GH.Window and GH.Window.Open then GH.Window.Open(nil, "prep") end
    Paint()
end

-- From Crafting (officers): a new target with this item filled in
function UI.Prefill(itemID)
    if not panel or not itemID then return end
    OpenForm()
    if not state.formOpen then return end
    local name = GH.Prof.ItemName(itemID) or (C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID)) or ("Item " .. itemID)
    panel.itemBox.linkID, panel.itemBox.linkName = itemID, name
    panel.itemBox:SetText(name)
    PaintForm()
    panel.countBox:SetFocus()
    panel.countBox:HighlightText()
end

if ChatEdit_InsertLink then
    hooksecurefunc("ChatEdit_InsertLink", function(link)
        if not panel or not panel:IsShown() or not panel.itemBox:HasFocus() or type(link) ~= "string" then return end
        local id = tonumber(link:match("|Hitem:(%d+)"))
        local name = link:match("%[(.-)%]")
        if id and name then
            panel.itemBox.linkID, panel.itemBox.linkName = id, name
            panel.itemBox:SetText(name)
        end
    end)
end

--------------------------------------------------------------------------------
-- Painting
--------------------------------------------------------------------------------
function Paint()
    if not panel or not panel:IsShown() then return end
    local officer = GH.Prep.IAmOfficer()
    if state.formOpen then
        local t = state.form.id and GH.Prep.Get(state.form.id)
        -- no longer an officer, or someone else removed the target
        if not officer or (state.form.id and not GH.Prep.IsActive(t)) then CloseForm() end
    end
    local targets, n = Targets()
    local sel
    for _, t in ipairs(targets) do if t.id == state.sel then sel = t end end
    if not sel then
        sel = targets[1]
        state.sel, state.focus = sel and sel.id, sel and sel.it
    end
    state.list = Rows(targets)
    PaintList()
    panel.showDD:Refresh()
    panel.newBtn:SetShown(officer and not state.formOpen)
    panel.empty:SetText(#targets > 0 and "" or n.all == 0 and "No raid prep targets yet." or state.query ~= "" and "No target or material matches."
        or state.show == "mine" and "You haven't claimed anything yet." or "Everything is claimed.")
    panel.count:SetText(n.all == 0 and "" or ("%d %s, %d finished"):format(n.all, n.all == 1 and "target" or "targets", n.done))
    PaintDetail(sel)
    PaintForm()
end
UI.Paint = function() Paint() end

local paintTimer
function UI.PaintSoon()
    if not panel or not panel:IsShown() or paintTimer then return end
    paintTimer = C_Timer.NewTimer(0.2, function()
        paintTimer = nil
        Paint()
    end)
end
GH.Listen("PREP", UI.PaintSoon)
GH.Listen("ROSTER", UI.PaintSoon)
GH.Listen("NAMES", UI.PaintSoon)
GH.Listen("DATA", UI.PaintSoon)
GH.Listen("GBANK", UI.PaintSoon)
GH.On("BAG_UPDATE_DELAYED", UI.PaintSoon)

--------------------------------------------------------------------------------
-- Build (called by the main window once)
--------------------------------------------------------------------------------
local function BuildCard(d)
    local T = S.T()
    local body = CreateFrame("Frame", nil, d)
    body:SetAllPoints()
    body:EnableMouseWheel(true)
    body:SetScript("OnMouseWheel", function(_, delta)
        if (state.cardMax or 0) <= 0 then return end
        state.cardOff = state.cardOff - delta * 2
        PaintCard()
    end)
    d.body = body

    local hit = CreateFrame("Frame", nil, body)
    hit:SetSize(36, 36)
    hit:SetPoint("TOPLEFT", 12, -12)
    S.Border(hit, T.line)
    hit:EnableMouse(true)
    hit:SetScript("OnEnter", function(s)
        local t = state.sel and GH.Prep.Get(state.sel)
        if t then ItemTip(s, t.it) end
    end)
    hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    d.icon = hit:CreateTexture(nil, "ARTWORK")
    d.icon:SetAllPoints()
    d.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    d.name = S.Text(body, 14, T.text)
    d.name:SetPoint("TOPLEFT", hit, "TOPRIGHT", 10, -2)
    d.name:SetWidth(320)
    d.name:SetWordWrap(false)
    d.sub = S.Text(body, 11, SOFT)
    d.sub:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -4)
    d.edit = S.Button(body, 60, 22, "Edit")
    d.edit:SetPoint("TOPRIGHT", -12, -10)
    d.edit:SetScript("OnClick", function()
        local t = state.sel and GH.Prep.Get(state.sel)
        if t then OpenForm(t) end
    end)
    Tip(d.edit, "Change this target", "How many, where it goes, when it's due, or remove it.")

    -- progress: claimed (faint) and made
    d.barBg = S.Tex(body, "ARTWORK", { 1, 1, 1, 0.08 })
    d.barBg:SetPoint("TOPLEFT", 12, -58)
    d.barBg:SetPoint("TOPRIGHT", -12, -58)
    d.barBg:SetHeight(6)
    d.barClaim = S.Tex(body, "ARTWORK", { T.soft[1], T.soft[2], T.soft[3], 0.35 }, 1)
    d.barClaim:SetPoint("TOPLEFT", d.barBg, "TOPLEFT")
    d.barClaim:SetHeight(6)
    d.barMade = S.Tex(body, "ARTWORK", T.green, 2)
    d.barMade:SetPoint("TOPLEFT", d.barBg, "TOPLEFT")
    d.barMade:SetHeight(6)
    d.progress = S.Text(body, 12, T.text)
    d.progress:SetPoint("TOPLEFT", 12, -70)
    d.handIn = S.Text(body, 12, T.text, "RIGHT")
    d.handIn:SetPoint("TOPRIGHT", -12, -70)
    d.due = S.Text(body, 12, T.text)
    d.due:SetPoint("TOPLEFT", 12, -87)
    d.due:SetPoint("RIGHT", body, "RIGHT", -12, 0)
    d.due:SetWordWrap(false)

    -- what it takes
    local head = S.Heading(body, "What it takes")
    head:SetPoint("TOPLEFT", 19, -108)
    local hint = S.Text(body, 11, T.dim, "RIGHT")
    hint:SetPoint("TOPRIGHT", -18, -108)
    hint:SetText("Pick one to help with it")
    d.hint = hint
    d.rows = {}
    for i = 1, 14 do
        local r = CreateFrame("Button", nil, body)
        r:SetHeight(CARD_H)
        r:SetPoint("TOPLEFT", 12, -CARD_TOP - (i - 1) * CARD_H)
        r:SetPoint("RIGHT", body, "RIGHT", -18, 0)
        r.hl = S.Tex(r, "BACKGROUND", T.cardHover)
        r.hl:SetAllPoints()
        r.hl:Hide()
        r.sel = S.Selection(r)
        r.sel:Hide()
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(18, 18)
        r.icon:SetPoint("LEFT", 7, 0)
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.right = S.Text(r, 12, T.text, "RIGHT")
        r.right:SetPoint("RIGHT", -6, 0)
        r.tag = S.Text(r, 11, SOFT, "RIGHT")
        r.tag:SetPoint("RIGHT", r.right, "LEFT", -12, 0)
        r.text = S.Text(r, 12, T.text)
        r.text:SetWordWrap(false)
        r:SetScript("OnClick", function(s)
            local x = s.data
            if not x or x.k ~= "part" then return end
            for _, e in ipairs({ d.amount, d.claim, d.made, d.deliv }) do e:ClearFocus() end
            state.focus = x.p.item
            Paint()
        end)
        r:SetScript("OnEnter", function(s)
            local x = s.data
            if x and x.k == "part" then s.hl:Show(); ItemTip(s, x.p.item) end
        end)
        r:SetScript("OnLeave", function(s) s.hl:Hide(); GameTooltip:Hide() end)
        d.rows[i] = r
    end
    d.sb = S.ScrollBar(body, function(off) state.cardOff = off; PaintCard() end)
    d.sb:SetPoint("TOPRIGHT", -5, -CARD_TOP)
    d.sb:SetPoint("BOTTOMRIGHT", -5, CARD_BOTTOM)

    -- your part
    local line = S.Tex(body, "ARTWORK", T.line)
    line:SetPoint("BOTTOMLEFT", 12, 84)
    line:SetPoint("BOTTOMRIGHT", -12, 84)
    line:SetHeight(1)
    local yh = S.Heading(body, "Your part")
    yh:SetPoint("BOTTOMLEFT", 19, 62)
    d.yourItem = S.Text(body, 12, T.text)
    d.yourItem:SetPoint("LEFT", yh, "RIGHT", 10, 0)
    d.yourItem:SetWidth(270)
    d.yourItem:SetWordWrap(false)
    d.yourNote = S.Text(body, 12, SOFT)
    d.yourNote:SetPoint("BOTTOMLEFT", 12, 42)
    d.yourNote:SetPoint("RIGHT", body, "RIGHT", -12, 0)
    d.yourNote:SetWordWrap(false)

    local function Set(claimed, deliv, made)
        if state.sel and state.focus then GH.Prep.SetMine(state.sel, state.focus, claimed, deliv, made) end
    end
    d.main = S.Primary(S.Button(body, 112, 24, "Claim"))
    d.main:SetPoint("BOTTOMRIGHT", -12, 10)
    local function Claim()
        local n = tonumber(d.amount:GetText()) or 0
        d.amount:ClearFocus()
        if n > 0 then Set(n) end
        d.amount.key = nil
        Paint()
    end
    d.main:SetScript("OnClick", function(s)
        if s.act == "claim" then return Claim() end
        for _, e in ipairs({ d.claim, d.made, d.deliv }) do e:ClearFocus() end
        if s.act == "more" then
            Set(s.to)
        elseif s.act == "in" and state.sel and state.focus then
            local cl = GH.Prep.MyClaim(state.sel, state.focus)
            if cl then Set(nil, math.max(cl.a or 0, cl.m or 0, cl.d or 0)) end
        end
        Paint()
    end)
    d.main:HookScript("OnEnter", function(s)
        if s.act ~= "in" then return end
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        GameTooltip:SetText("Mark everything you claimed as handed in", 1, 1, 1)
        GameTooltip:AddLine("Only updates the numbers: send or deposit the items yourself. Handed in a part of it? Type that number in the box.", 0.84, 0.77, 0.62, true)
        GameTooltip:Show()
    end)
    d.main:HookScript("OnLeave", function() GameTooltip:Hide() end)

    d.will = S.Text(body, 12, T.text)
    d.will:SetPoint("BOTTOMLEFT", 12, 16)
    d.amount = S.EditBox(body, 52, 22)
    d.amount:SetPoint("LEFT", d.will, "RIGHT", 8, 0)
    d.amount:SetNumeric(true)
    d.amount:SetMaxLetters(4)
    d.amount:SetJustifyH("CENTER")
    d.amount:SetScript("OnEnterPressed", Claim)

    local l1 = S.Text(body, 12, T.text)
    l1:SetPoint("BOTTOMLEFT", 12, 16)
    l1:SetText("Claimed")
    d.claim = NumBox(body, 40, function(v) Set(v) end)
    d.claim:SetPoint("LEFT", l1, "RIGHT", 6, 0)
    d.madeLabel = S.Text(body, 12, T.text)
    d.madeLabel:SetPoint("LEFT", d.claim, "RIGHT", 12, 0)
    d.made = NumBox(body, 40, function(v) Set(nil, nil, v) end)
    d.made:SetPoint("LEFT", d.madeLabel, "RIGHT", 6, 0)
    Tip(d.made, "So far", "Crafting the item counts here by itself, up to your claim. Gatherers type what they have.")
    local l3 = S.Text(body, 12, T.text)
    l3:SetPoint("LEFT", d.made, "RIGHT", 12, 0)
    l3:SetText("Handed in")
    d.deliv = NumBox(body, 40, function(v) Set(nil, v) end)
    d.deliv:SetPoint("LEFT", l3, "RIGHT", 6, 0)
    d.mine = { l1, d.claim, d.madeLabel, d.made, l3, d.deliv }

    -- give back what you haven't handed in
    d.drop = S.Button(body, 76, 20, "Drop claim")
    d.drop:SetPoint("BOTTOMRIGHT", -12, 58)
    d.drop:SetScript("OnClick", function()
        local cl = state.sel and state.focus and GH.Prep.MyClaim(state.sel, state.focus)
        for _, e in ipairs({ d.claim, d.made, d.deliv }) do e:ClearFocus() end
        if cl then Set(cl.d or 0, nil, cl.d or 0) end
        Paint()
    end)
    Tip(d.drop, "Can't do it after all?", "Puts the part you haven't handed in back up for someone else.")
end

local function BuildForm(d)
    local T = S.T()
    local box = CreateFrame("Frame", nil, d)
    box:SetAllPoints()
    box:Hide()
    panel.formBox = box
    local X = 92
    panel.formHead = S.Heading(box, "New target")
    panel.formHead:SetPoint("TOPLEFT", 19, -14)
    local function Row(text, y)
        local l = S.Text(box, 12, SOFT)
        l:SetPoint("TOPLEFT", 12, y - 5)
        l:SetText(text)
    end

    Row("Item", -40)
    local item = S.EditBox(box, 282, 24)
    item:SetPoint("TOPLEFT", X, -40)
    item.hint:SetText("Shift-click or type an item")
    item:SetScript("OnTextChanged", function(e)
        e.hint:SetShown(e:GetText() == "")
        if e.linkName and e:GetText() ~= e.linkName then e.linkID, e.linkName = nil, nil end
        FormMsg()
        if state.formOpen then PaintForm() end
    end)
    item:SetScript("OnEnterPressed", SaveForm)
    panel.itemBox = item
    panel.prevIcon = box:CreateTexture(nil, "ARTWORK")
    panel.prevIcon:SetSize(18, 18)
    panel.prevIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    panel.prev = S.Text(box, 12, T.text)
    panel.prev:SetWordWrap(false)

    Row("How many", -100)
    local count = S.EditBox(box, 60, 24)
    count:SetPoint("TOPLEFT", X, -100)
    count:SetNumeric(true)
    count:SetMaxLetters(4)
    count:SetJustifyH("CENTER")
    count:SetScript("OnEnterPressed", SaveForm)
    panel.countBox = count

    Row("Hand in to", -132)
    local to = S.Dropdown(box, 140, 24, function()
        local t = state.form.id and GH.Prep.Get(state.form.id)
        local me = GH.Me()
        local items = { { "s", t and t.by ~= me and GH.Short(t.by) or "Me" }, { "b", "Guild bank" } }
        if t and t.by ~= me then items[#items + 1] = { me, "Me" } end
        items[#items + 1] = { "r", "A raider" }
        return items
    end, function() return state.form.to or "s" end, function(v)
        state.form.to = v
        if not state.form.id then GH.db.settings.prepTo = v end
        PaintForm()
        if v == "r" then panel.toName:SetFocus() end
    end)
    to:SetPoint("TOPLEFT", X, -132)
    Tip(to, "Where finished items go", "Crafters see it on the target. Gatherers send their materials to the crafters.")
    panel.toDrop = to
    local toName = S.EditBox(box, 136, 24)
    toName:SetPoint("LEFT", to, "RIGHT", 6, 0)
    toName.hint:SetText("First Last")
    toName:SetScript("OnTextChanged", function(e) e.hint:SetShown(e:GetText() == ""); FormMsg() end)
    toName:SetScript("OnEnterPressed", SaveForm)
    panel.toName = toName

    Row("Needed by", -164)
    local due = S.Dropdown(box, 140, 24, function() return DueItems(state.form.du) end,
        function() return state.form.du or 0 end, function(v) state.form.du = v end)
    due:SetPoint("TOPLEFT", X, -164)
    Tip(due, "When the raid needs it", "Optional. The list shows your guild's raids beside their day, and the target shows on that raid's page.")
    panel.dueDrop = due

    local save = S.Primary(S.Button(box, 110, 26, "Add target"))
    save:SetPoint("TOPLEFT", X, -206)
    save:SetScript("OnClick", SaveForm)
    panel.save = save
    local cancel = S.Button(box, 80, 26, "Cancel")
    cancel:SetPoint("LEFT", save, "RIGHT", 6, 0)
    cancel:SetScript("OnClick", function() CloseForm(); Paint() end)
    -- two clicks: "Remove" then "Sure?" (resets after 3 seconds)
    local remove = S.Button(box, 80, 26, "Remove")
    remove:SetPoint("LEFT", cancel, "RIGHT", 6, 0)
    remove:SetScript("OnClick", function(b)
        local id = state.form.id
        if not id then return end
        if b.armed == id then
            b.armed = nil
            GH.Prep.Remove(id)
            CloseForm()
            Paint()
        else
            b.armed = id
            b:SetLabel("|cffff4040Sure?|r")
            C_Timer.After(3, function() b.armed = nil; b:SetLabel("Remove") end)
        end
    end)
    Tip(remove, "Remove this target", "Takes it off the list for the whole guild, with everyone's claims.")
    panel.remove = remove
    panel.formMsg = S.Text(box, 12, T.text)
    panel.formMsg:SetPoint("TOPLEFT", X, -242)
    panel.formMsg:SetPoint("RIGHT", box, "RIGHT", -12, 0)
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
    panel:SetScript("OnShow", function() Paint() end)

    -- filter row (same spots as on Crafting)
    local search = S.EditBox(panel, LIST_W, 24)
    search:SetPoint("TOPLEFT", 8, -4)
    search:SetSearch()
    search.hint:SetText("Search targets and materials...")
    search:SetScript("OnTextChanged", function(e)
        e.hint:SetShown(e:GetText() == "")
        state.query = e:GetText() or ""
        state.offset = 0
        Paint()
    end)
    panel.search = search
    local show = S.Dropdown(panel, 148, 24, function(open)
        local n = {}
        if open then _, n = Targets() end
        return { { "all", "All targets", n.all }, { "help", "Still needs help", n.help }, { "mine", "My parts", n.mine } }
    end, function() return state.show end, function(v) state.show = v; state.offset = 0; Paint() end)
    show:SetPoint("LEFT", search, "RIGHT", 10, 0)
    Tip(show, "Which targets to list")
    panel.showDD = show
    local new = S.Button(panel, 96, 24, "New target")
    new:SetPoint("TOPRIGHT", -8, -4)
    new:SetScript("OnClick", function() OpenForm() end)
    Tip(new, "New target", "Officers: an item the raid needs and how many. Everyone sees it and can claim a part.")
    panel.newBtn = new

    -- targets
    local box = S.Panel(panel, T.field)
    box:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 0, -8)
    box:SetSize(LIST_W, ROWS * ROW_H + 4)
    box:EnableMouseWheel(true)
    box:SetScript("OnMouseWheel", function(_, delta)
        state.offset = math.max(0, state.offset - delta * 3)
        PaintList()
    end)
    panel.sb = S.ScrollBar(box, function(off)
        state.offset = off
        PaintList()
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
        r.text = S.Text(r, 13, T.text)
        r.text:SetWordWrap(false)
        r:SetScript("OnClick", function(s)
            local t = s.data
            if not t then return end
            if t.head then
                state.fold[t.key] = not t.open
            else
                if state.formOpen then CloseForm() end
                state.sel, state.focus = t.id, t.it
            end
            Paint()
        end)
        r:SetScript("OnEnter", function(s)
            s.hl:Show()
            if s.data and not s.data.head then ItemTip(s, s.data.it) end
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
    d.none:SetWidth(360)
    BuildCard(d)
    BuildForm(d)
    return panel
end
