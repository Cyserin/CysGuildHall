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
    if r.cr ~= old then r.ms, r.mp = nil, nil end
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
    -- local-only fields: the crafter's reagent counts + pop-up shown, kept while the crafter is the same
    if have and have.cr and have.cr == r.cr then r.ms, r.mp = have.ms, have.mp end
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
