--------------------------------------------------------------------------------
-- Cys's Guild Hall - craft requests
-- open -> claimed (a crafter takes it) -> ready (requester has the mats ready)
--      -> done; the requester can cancel any time before done.
-- Shared with the guild through Comm ("R" messages); the newest revision wins.
--------------------------------------------------------------------------------
local GH = CysGuildHall
local R = {}
GH.Requests = R

local ACTIVE = { open = true, claimed = true, ready = true }
local VALID = { open = true, claimed = true, ready = true, done = true, cancelled = true }
local DAY = 86400

local function List()
    local g = GH.Guild()
    if not g then return nil end
    g.requests = g.requests or {}
    return g.requests
end

function R.IsActive(r) return r and ACTIVE[r.st] or false end

-- Can the current character make this recipe?
function R.ICanMake(recipeID)
    local g = GH.Guild()
    local me = g and g.members[GH.Me()]
    if not me then return false end
    for _, p in pairs(me.profs or {}) do
        for _, id in ipairs(p.r or {}) do
            if id == recipeID then return true end
        end
    end
    return false
end

-- Does this character (any member) know the recipe?
local function Knows(full, recipeID)
    local g = GH.Guild()
    local m = g and g.members[full]
    for _, p in pairs(m and m.profs or {}) do
        for _, id in ipairs(p.r or {}) do
            if id == recipeID then return true end
        end
    end
    return false
end

-- Who of yours can make it, as a short note for pop-ups and the request detail:
-- "you can make it on this alt" / "your alt Bob Smith can make it - log over to craft".
-- Returns text, whether it is the current character, and the character; nil = none of yours.
function R.MakerNote(recipeID)
    local me = GH.Me()
    local chars = GH.MyChars()
    local main = chars[1]
    if R.ICanMake(recipeID) then
        if #chars < 2 then return "you can make it", true, me end
        return (main == me) and "you can make it on your main" or "you can make it on this alt", true, me
    end
    for _, c in ipairs(chars) do
        if c ~= me and Knows(c, recipeID) then
            return ("your %s %s can make it - log over to craft"):format(c == main and "main" or "alt", GH.Short(c)), false, c
        end
    end
    return nil
end

-- Requests sorted: active first, then newest
function R.All()
    local out = {}
    for _, r in pairs(List() or {}) do out[#out + 1] = r end
    table.sort(out, function(a, b)
        local aa, ba = R.IsActive(a), R.IsActive(b)
        if aa ~= ba then return aa end
        if a.at ~= b.at then return a.at > b.at end
        return a.id < b.id
    end)
    return out
end

function R.Get(id)
    local l = List()
    return l and l[id]
end

-- Active requests waiting on the current character: { r, why = "craft" | "make" | "send" },
-- mats ready for you to craft first, then ones you can make, then yours waiting for mats
local WHY = { craft = 1, make = 2, send = 3 }
function R.Waiting()
    local me = GH.Me()
    local out = {}
    for _, r in pairs(List() or {}) do
        local why
        if r.st == "open" and r.by ~= me and R.ICanMake(r.rc) then why = "make"
        elseif r.st == "ready" and r.cr == me then why = "craft"
        elseif r.st == "claimed" and r.by == me then why = "send" end
        if why then out[#out + 1] = { r = r, why = why } end
    end
    table.sort(out, function(a, b)
        if a.why ~= b.why then return WHY[a.why] < WHY[b.why] end
        if a.r.at ~= b.r.at then return (a.r.at or 0) > (b.r.at or 0) end
        return a.r.id < b.r.id
    end)
    return out
end
function R.ForMe() return #R.Waiting() end

function R.ActiveCount()
    local n = 0
    for _, r in pairs(List() or {}) do if R.IsActive(r) then n = n + 1 end end
    return n
end

-- Does the current character have everything for it (bags + bank)?
function R.HasMats(recipeID, n)
    local c = GH.Prof.Resolve(recipeID)
    if not c or not c.r or #c.r == 0 then return false end
    for _, rg in ipairs(c.r) do
        if (C_Item.GetItemCount(rg[1], true) or 0) < rg[2] * (n or 1) then return false end
    end
    return true
end

local function Changed(r)
    GH.Fire("REQUESTS", r.id)
    if GH.Comm then GH.Comm.SendRequest(r) end
end

-- Delivery: "m" = mail it to me, "t" = meet to trade
R.DELIVERY = { m = "Mail it to me", t = "Meet to trade" }
function R.DeliveryText(r)
    if r.dl == "m" then return "wants it mailed" elseif r.dl == "t" then return "meet to trade" end
end

function R.New(recipeID, qty, dl)
    local l = List()
    if not l or not recipeID then return nil end
    GH.db.reqSeq = ((GH.db.reqSeq or 0) + 1) % 1296
    local now = GetServerTime()
    local id = GH.To36(now) .. GH.To36(GH.db.reqSeq) .. "." .. GH.Bare(GH.Me())
    local r = { id = id, rc = recipeID, n = math.max(1, qty or 1), by = GH.Me(), at = now, st = "open", rev = now,
        dl = R.DELIVERY[dl or ""] and dl or nil,
        hm = R.HasMats(recipeID, math.max(1, qty or 1)) or nil }   -- the requester has the materials
    r.hmAuto = r.hm   -- seen in your bags, not said with the button
    l[id] = r
    Changed(r)
    -- how many of each material I have, for the crafters
    C_Timer.After(1, function() if GH.Mats then GH.Mats.Resend() end end)
    return r
end

function R.Set(id, state, crafter)
    local r = R.Get(id)
    if not r or not VALID[state] then return end
    local old = r.cr
    r.st = state
    if crafter == false then r.cr = nil elseif crafter then r.cr = crafter end
    if r.cr ~= old then r.ms, r.mp, r.tr = nil, nil, nil end
    r.rev = math.max(GetServerTime(), (r.rev or 0) + 1)
    Changed(r)
    if GH.db.settings.reqTell and GH.GuildChat then
        local text = R.ChatLine(r)
        if text then GH.GuildChat.Say(text) end
    end
end

-- guild chat line for a request you just claimed or marked done (Options, off by default)
function R.ChatLine(r)
    local me = GH.Me()
    if r.st ~= "claimed" and r.st ~= "done" then return nil end
    local what = ("%dx %s"):format(r.n or 1, GH.Index and GH.Index.RecipeName(r.rc) or ("recipe " .. r.rc))
    if r.st == "claimed" then return r.cr == me and ("Claimed: %s for %s."):format(what, GH.Short(r.by)) or nil end
    if not r.cr then return nil end
    if r.by == me then return ("Done: %s, made by %s."):format(what, GH.Short(r.cr)) end
    return ("Done: %s for %s."):format(what, GH.Short(r.by))
end

-- What the current character may do with a request: list of { label, fn }
function R.Actions(r)
    local me = GH.Me()
    local acts = {}
    local mine = r.by == me
    local crafter = r.cr == me
    local can = R.ICanMake(r.rc)
    if r.st == "open" then
        if can and not mine then acts[#acts + 1] = { "Claim", function() R.Set(r.id, "claimed", me) end } end
        if mine and not r.hm then acts[#acts + 1] = { "I have the materials", function() R.ChangeMats(r.id, true) end } end
        if mine then acts[#acts + 1] = { "Cancel", function() R.Set(r.id, "cancelled") end } end
        if mine and r.hm then acts[#acts + 1] = { "I don't have the materials", function() R.ChangeMats(r.id, false) end } end
    elseif r.st == "claimed" then
        if mine then acts[#acts + 1] = { "Mats ready", function() R.Set(r.id, "ready") end } end
        if crafter then
            acts[#acts + 1] = { "Done", function() R.Set(r.id, "done") end }
            acts[#acts + 1] = { "Unclaim", function() R.Set(r.id, "open", false) end }
        elseif mine then
            acts[#acts + 1] = { "Cancel", function() R.Set(r.id, "cancelled") end }
        end
    elseif r.st == "ready" then
        if crafter or mine then acts[#acts + 1] = { "Done", function() R.Set(r.id, "done") end } end
        if mine then acts[#acts + 1] = { "Cancel", function() R.Set(r.id, "cancelled") end } end
    end
    return acts
end

-- Who brings the reagents: the requester, unless the crafter's shared counts cover all of them.
-- Returns the character and a short tag ("Bob Smith", "Ann Lee (crafter has them)").
local function CrafterCover(r)
    local ms = r.cr and r.ms and r.ms.c
    if not ms then return nil end
    local c = GH.Prof.Resolve(r.rc) or {}
    if not c.r or #c.r == 0 then return nil end
    local all, some = true, false
    for _, rg in ipairs(c.r) do
        local n = ms[rg[1]] or 0
        if n > 0 then some = true end
        if n < rg[2] * (r.n or 1) then all = false end
    end
    return all, some
end
function R.MatsFrom(r)
    local all, some = CrafterCover(r)
    if all and r.st ~= "ready" then return r.cr, GH.Short(r.cr) .. " (crafter has them)" end
    if r.st == "ready" or r.st == "done" then return r.by, GH.Short(r.by) .. " (sent)" end
    return r.by, GH.Short(r.by) .. (r.hm and " (has them)" or some and " (crafter has some)" or "")
end
-- the requester's side is covered: they said so (or had everything when asking), or sent them
function R.Covered(r) return r and (r.hm or r.st == "ready" or r.st == "done") and true or false end
function R.MatsText(r)
    local all, some = CrafterCover(r)
    local by, cr = GH.Short(r.by), r.cr and GH.Short(r.cr)
    if all and r.st ~= "ready" then return ("Mats: %s, the crafter, already has all of them."):format(cr) end
    if r.st == "ready" or r.st == "done" then return ("Mats: %s sent them to %s."):format(by, cr or "the crafter") end
    if r.hm then return ("Mats: %s has all of them."):format(by) end
    if some then return ("Mats: %s brings them; %s has some already."):format(by, cr) end
    return ("Mats: %s brings them to the crafter."):format(by)
end

function R.StateText(r)
    local who = r.cr and GH.Short(r.cr)
    if r.st == "open" then return "Open - waiting for a crafter", "dim"
    elseif r.st == "claimed" then return "Claimed by " .. (who or "?") .. " - waiting for mats", "accent"
    elseif r.st == "ready" then return "Mats ready - " .. (who or "?") .. " to craft", "accent"
    elseif r.st == "done" then return "Done" .. (who and (" by " .. who) or ""), "green"
    else return "Cancelled", "dim" end
end

--------------------------------------------------------------------------------
-- Incoming (from Comm)
--------------------------------------------------------------------------------
local told = {}
local dlWaiting = {}   -- [id] = delivery that arrived before its request
local hmWaiting = {}   -- the same for "has the materials"

-- Requests you can make arrive in bursts at login: gathered for a moment, then one note
-- for a single request or one summary line + one pop-up for several
local canMake, canMakeTimer = {}, nil
local function FlushCanMake()
    canMakeTimer = nil
    local list = canMake
    canMake = {}
    if #list == 0 then return end
    local set = GH.db.settings
    if #list == 1 then
        local r, name, who = list[1].r, list[1].name, list[1].who
        local dl = R.DeliveryText(r)
        if set.notify then
            local notes = {}
            if dl then notes[#notes + 1] = dl end
            if r.hm then notes[#notes + 1] = "has the materials" end
            GH.Print(("%s asks for %dx %s%s - %s. |cffe8b54a/guildhall requests|r opens the list."):format(GH.Short(r.by), r.n, name,
                #notes > 0 and (" (" .. table.concat(notes, ", ") .. ")") or "", who))
        end
        -- pop-up only for requests placed in the last 30 minutes (not old ones synced at login)
        if GH.Toast and GH.Toast.Request and GetServerTime() - (r.at or 0) < 1800 then GH.Toast.Request(r, name, who) end
        return
    end
    if set.notify then
        local alts = 0
        for _, e in ipairs(list) do if not e.here then alts = alts + 1 end end
        GH.Print(("%d guild craft requests you can make%s - |cffe8b54a/guildhall requests|r opens the list."):format(#list,
            alts == #list and " on your other characters" or (alts > 0 and (" (%d on your other characters)"):format(alts) or "")))
    end
    if GH.Toast and GH.Toast.Requests then GH.Toast.Requests(list) end
end

local function Notify(r)
    if told[r.id] then return end
    local me = GH.Me()
    local name = GH.Index and GH.Index.RecipeName(r.rc) or ("recipe " .. r.rc)
    local who, here = nil, false
    if r.st == "open" and r.by ~= me then who, here = R.MakerNote(r.rc) end
    -- never for your own request placed from another of your characters
    if who and not GH.MyCharSet()[GH.RosterName(r.by)] then
        told[r.id] = true
        canMake[#canMake + 1] = { r = r, name = name, who = who, here = here }
        if not canMakeTimer then canMakeTimer = C_Timer.NewTimer(1, FlushCanMake) end
    elseif not GH.db.settings.notify then
        return
    elseif r.by == me and r.st == "claimed" and r.cr then
        told[r.id] = true
        GH.Print(("%s claimed your request for %dx %s - send the mats, then mark them ready."):format(GH.Short(r.cr), r.n, name))
    end
end

function R.SetDelivery(id, dl)
    -- "h" / "x" in the same message: the requester has the materials, or not (1.9.8+)
    if dl == "h" or dl == "x" then
        local r, hm = R.Get(id), dl == "h" or nil
        if not r then hmWaiting[id] = hm; return end
        if r.hm ~= hm then r.hm = hm; GH.Fire("REQUESTS", id) end
        return
    end
    if not R.DELIVERY[dl] then return end
    local r = R.Get(id)
    if not r then dlWaiting[id] = dl; return end
    if r.dl == dl then return end
    local old = r.dl
    r.dl = dl
    GH.Fire("REQUESTS", id)
    -- the requester switched delivery on a request you claimed
    if old and r.cr == GH.Me() and r.by ~= r.cr and R.IsActive(r) and GH.db.settings.notify then
        local name = GH.Index and GH.Index.RecipeName(r.rc) or ("recipe " .. r.rc)
        GH.Print(("%s changed delivery for %dx %s: now %s."):format(GH.Short(r.by), r.n, name, R.DeliveryText(r) or R.DELIVERY[dl]))
    end
end

-- Requester switches delivery on an active request (a new revision so the change reaches everyone)
function R.ChangeDelivery(id, dl)
    local r = R.Get(id)
    if not r or r.by ~= GH.Me() or not R.IsActive(r) or not R.DELIVERY[dl] or r.dl == dl then return end
    r.dl = dl
    r.rev = math.max(GetServerTime(), (r.rev or 0) + 1)
    Changed(r)
end

-- Requester: "I have the materials" on an open request
function R.ChangeMats(id, has)
    local r = R.Get(id)
    if not r or r.by ~= GH.Me() or not R.IsActive(r) then return end
    r.hm, r.hmAuto = has and true or nil, nil
    r.rev = math.max(GetServerTime(), (r.rev or 0) + 1)
    Changed(r)
    if not has and GH.Comm then GH.Comm.Push("Q~" .. id .. "~x", nil, nil, nil, true) end
end

function R.Receive(r)
    if not VALID[r.st] or not r.rc or not r.n or r.n < 1 then return end
    local l = List()
    if not l then return end
    local have = l[r.id]
    if have and (have.rev or 0) >= r.rev then return end
    if have and have.st ~= r.st then told[r.id] = nil end
    -- local-only fields: the crafter's reagent counts + pop-up shown + how many were traded, kept while the crafter is the same
    if have and have.cr and have.cr == r.cr then r.ms, r.mp, r.tr = have.ms, have.mp, have.tr end
    -- delivery travels in its own message (older versions ignore it)
    r.dl = r.dl or (have and have.dl) or dlWaiting[r.id]
    dlWaiting[r.id] = nil
    r.mr = have and have.mr   -- the requester's material counts
    r.hmAuto = have and have.hmAuto
    r.hm = (have and have.hm) or hmWaiting[r.id]
    hmWaiting[r.id] = nil
    l[r.id] = r
    GH.Fire("REQUESTS", r.id)
    Notify(r)
end

--------------------------------------------------------------------------------
-- Traded: a request you claimed is marked done by itself once the item changed hands
--   * crafter: what you hand over is counted per request (oldest first), so 3 of 5 now and 2 later also works
--   * an enchant on their item counts when the trade goes through, if it is the one you cast for the request
--   * requester: does the same a few seconds later, in case the crafter's Guild Hall is older or didn't see it
-- Mail does this in Mail.lua.
--------------------------------------------------------------------------------
local trade   -- { who, give = { [item] = n }, get = { [item] = n }, spell, gave, got } while a trade is open or just closed
local ENCHANT = 7   -- the "will not be traded" slot

local function Hidden(v) return issecretvalue ~= nil and issecretvalue(v) end
local function Partner()
    local first, last = UnitName("NPC")
    if Hidden(first) or Hidden(last) or not first or first == "" then return nil end
    local guid = UnitGUID and UnitGUID("NPC")
    local e = guid and not Hidden(guid) and GH.rosterGuid[guid]
    -- no last name given: by first name alone, never with ours
    return e and e.full or GH.Canon(last and last ~= "" and GH.Full(first, last) or first)
end

-- the same player, on whichever character
local function Same(a, b)
    if not a or not b then return false end
    if a == b then return true end
    local function Main(n) return GH.MainOfAny(n) or GH.RosterName(n) end
    return Main(a) == Main(b)
end

-- is this one of my characters?
local function MineSet()
    local set = GH.MyCharSet()
    return function(full) return full == GH.Me() or set[GH.RosterName(full)] end
end

-- Both sides of the window as they are now. Only read while somebody has accepted: the game takes the accept back
-- when anything changes, and empties the window before it says the trade went through.
local function Snapshot()
    local give, get = {}, {}
    for i = 1, ENCHANT - 1 do
        local name, _, n, _, _, _, _, id = GetTradePlayerItemInfo(i)
        if name and id and id > 0 then give[id] = (give[id] or 0) + math.max(1, n or 1) end
        name, _, n, _, _, _, id = GetTradeTargetItemInfo(i)
        if name and id and id > 0 then get[id] = (get[id] or 0) + math.max(1, n or 1) end
    end
    trade.give, trade.get = give, get
    local name, _, _, _, _, put = GetTradeTargetItemInfo(ENCHANT)
    trade.gave = name and put and put ~= "" and trade.spell or nil
    name, _, _, _, put = GetTradePlayerItemInfo(ENCHANT)
    trade.got = name and put and put ~= "" and true or nil
    trade.who = trade.who or Partner()
end

-- Count what changed hands on one request. True once all of it has.
local function Count(r, items, enchant)
    local c = GH.db.recipes[r.rc]
    local need, n = r.n or 1, 0
    if enchant then
        n = 1
    elseif c and c.o and (items[c.o] or 0) > 0 then
        need = need * math.max(1, c.q or 1)
        n = math.min(items[c.o], need - (r.tr or 0))
        items[c.o] = items[c.o] - n
    end
    if n <= 0 then return false end
    r.tr = (r.tr or 0) + n
    if r.tr >= need then return true end
    if GH.db.settings.notify then
        GH.Print(("%d of %d %s traded, the request stays open for the rest."):format(r.tr, need,
            GH.Index and GH.Index.RecipeName(r.rc) or ("recipe " .. r.rc)))
    end
    GH.Fire("REQUESTS", r.id)
    return false
end

local function Traded(t)
    if not (GH.db and t.who and t.give) then return end
    local Mine, list = MineSet(), {}
    for _, r in ipairs(R.All()) do
        if r.cr and (r.st == "claimed" or r.st == "ready") then list[#list + 1] = r end
    end
    table.sort(list, function(a, b) if a.at ~= b.at then return (a.at or 0) < (b.at or 0) end return a.id < b.id end)
    local gave = t.gave
    local asked   -- requests of mine this crafter made that are no item: an enchant can only be counted when it is the one
    for _, r in ipairs(list) do
        local c = GH.db.recipes[r.rc]
        if t.got and c and not c.o and Mine(r.by) and Same(r.cr, t.who) then asked = asked == nil and r or false end
    end
    for _, r in ipairs(list) do
        local name = GH.Index and GH.Index.RecipeName(r.rc) or ("recipe " .. r.rc)
        if Mine(r.cr) and not Mine(r.by) and Same(r.by, t.who) then
            local enchant = gave ~= nil and gave == r.rc
            if enchant then gave = nil end
            if Count(r, t.give, enchant) then
                R.Set(r.id, "done")
                GH.Print(("traded to %s - request for %s marked done."):format(GH.Short(t.who), name))
            end
        elseif Mine(r.by) and not Mine(r.cr) and Same(r.cr, t.who) and Count(r, t.get, asked == r) then
            local id = r.id
            C_Timer.After(8, function()
                local now = R.Get(id)
                if now and (now.st == "claimed" or now.st == "ready") then
                    R.Set(id, "done")
                    GH.Print(("got it from %s - request for %s marked done."):format(GH.Short(t.who), name))
                end
            end)
        end
    end
end

--------------------------------------------------------------------------------
-- Fill the trade: open a trade with somebody whose request you claimed and the finished items go in by themselves,
-- also the ones you craft while the window is open. You still press Trade. (Options: settings.tradeFill)
-- Never more than asked for, never something bound, and an item you take out again stays out.
--------------------------------------------------------------------------------
local fillQueued
local FillSoon

-- what this player is still owed: { { item, n }, ... }, oldest request first
local function Owed(who)
    local Mine, sum, out = MineSet(), {}, {}
    local list = R.All()
    table.sort(list, function(a, b) if a.at ~= b.at then return (a.at or 0) < (b.at or 0) end return a.id < b.id end)
    for _, r in ipairs(list) do
        local c = GH.db.recipes[r.rc]
        if (r.st == "claimed" or r.st == "ready") and r.cr and c and c.o and Mine(r.cr) and not Mine(r.by) and Same(r.by, who) then
            if not sum[c.o] then sum[c.o] = { c.o, 0 }; out[#out + 1] = sum[c.o] end
            sum[c.o][2] = sum[c.o][2] + math.max(0, (r.n or 1) * math.max(1, c.q or 1) - (r.tr or 0))
        end
    end
    return out
end

local function FromBags(item)
    local last = NUM_BAG_SLOTS or 4
    if Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag then last = math.max(last, Enum.BagIndex.ReagentBag) end
    for bag = 0, last do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID == item and not info.isLocked and not info.isBound then return bag, slot, info.stackCount or 1 end
        end
    end
end

-- One stack at a time; the next one follows a moment later.
local function Fill()
    local t = trade
    if not t or t.closed or t.stop or t.accepted or not GH.db.settings.tradeFill or InCombatLockdown() then return end
    t.who = t.who or Partner()
    if not t.who then return end
    if GetCursorInfo() then FillSoon(1); return end   -- you are holding something: wait
    local inside, free = {}, nil
    for i = 1, ENCHANT - 1 do
        local name, _, n, _, _, _, _, id = GetTradePlayerItemInfo(i)
        if name then
            if id then inside[id] = (inside[id] or 0) + math.max(1, n or 1) end
        elseif not free and not t.used[i] then
            free = i
        end
    end
    if not free then return end
    for _, o in ipairs(Owed(t.who)) do
        local item = o[1]
        local want = o[2] - math.max(inside[item] or 0, t.put[item] or 0)
        local bag, slot, count
        if want > 0 then bag, slot, count = FromBags(item) end
        if bag then
            if count > want then
                C_Container.SplitContainerItem(bag, slot, want)
                count = want
            else
                C_Container.PickupContainerItem(bag, slot)
            end
            t.used[free] = true
            t.put[item] = (t.put[item] or 0) + count
            ClickTradeButton(free)
            C_Timer.After(1.5, function()
                if trade ~= t or t.closed then return end
                t.used[free] = nil
                if not t.works and not GetTradePlayerItemInfo(free) then   -- it never arrived: hands off from here
                    t.stop = true
                    if GetCursorInfo() == "item" then ClearCursor() end
                    GH.Print("couldn't put the items in the trade window: add them yourself.")
                end
            end)
            FillSoon(0.3)
            return
        end
    end
end
function FillSoon(delay)
    if fillQueued then return end
    fillQueued = true
    C_Timer.After(delay, function() fillQueued = nil; Fill() end)
end

GH.On("TRADE_PLAYER_ITEM_CHANGED", function(slot)
    if trade and trade.used[slot] and GetTradePlayerItemInfo(slot) then trade.works = true end
end)
GH.On("BAG_UPDATE_DELAYED", function() if trade and not trade.closed then FillSoon(0.2) end end)

GH.On("TRADE_SHOW", function()
    -- used = slots filled a moment ago, put = how many of each item went in by themselves
    trade = { who = Partner(), used = {}, put = {} }
    FillSoon(0.4)
end)
GH.On("TRADE_ACCEPT_UPDATE", function(mine, theirs)
    if trade then trade.accepted = mine == 1 end
    if trade and (mine == 1 or theirs == 1) then Snapshot() end
end)
GH.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spell)
    if not trade or unit ~= "player" or Hidden(spell) then return end
    -- only casts that are a request's recipe: anything else cast during the trade changes nothing
    for _, r in pairs(List() or {}) do if r.rc == spell and R.IsActive(r) then trade.spell = spell return end end
end)
GH.On("TRADE_CLOSED", function()
    local t = trade
    if t then t.closed = true end
    -- "Trade complete" can come right after the window closes
    C_Timer.After(2, function() if trade == t then trade = nil end end)
end)
GH.On("UI_INFO_MESSAGE", function(_, text)
    if not trade or Hidden(text) or text ~= (ERR_TRADE_COMPLETE or "Trade complete.") then return end
    local t = trade
    trade = nil
    Traded(t)
end)

--------------------------------------------------------------------------------
-- Old requests fade out: finished after 3 days, unfinished after 21
--------------------------------------------------------------------------------
local function Purge()
    local l = List()
    if not l then return end
    local now = GetServerTime()
    for id, r in pairs(l) do
        local age = now - (r.rev or r.at or 0)
        if (not ACTIVE[r.st] and age > 3 * DAY) or (now - (r.at or 0) > 21 * DAY) then l[id] = nil end
    end
end

GH.Listen("ROSTER", function()
    if R.purged then return end
    R.purged = true
    Purge()
    -- reminder at login: requests waiting on you
    C_Timer.After(12, function()
        local n = R.ForMe()
        if n > 0 and GH.db.settings.notify then
            GH.Print(("%d guild craft %s waiting on you - |cffe8b54a/guildhall requests|r opens the list."):format(n, n == 1 and "request" or "requests"))
        end
    end)
end)
