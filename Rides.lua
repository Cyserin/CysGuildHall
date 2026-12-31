--------------------------------------------------------------------------------
-- Cys's Guild Hall - rides: guildmates ask the guild's Warlocks for a summon and its Mages for a
-- portal or food and water. Free, between guildmates. Page + pop-up: RidePanel.lua.
--   g.rides[id] = { id, k = "s" summon | "p" portal | "f" food, by, at, rev, st, cr = helper, n, w = where / what, note, tk }
--   st: "o" open, "t" somebody does it, "d" done, "x" taken back. An open one runs out after 15 minutes.
--   db.rideHelp[character] = letters of what you help with ("s", "pf"): only then you get the pop-up
-- Messages (1.11.0+, older versions skip them). The whole ask is sent each time; the newest revision wins:
--   a~id~kind~by~at~rev~st~helper~n~where~note   (at, rev and n base 36)
--   a!letters     what the sender helps with right now ("-" = nothing)
-- Nothing of it is in the hello: whoever hears one sends their own ask and what they help with again.
--------------------------------------------------------------------------------
local GH = CysGuildHall
local R = {}
GH.Rides = R

local OPEN_FOR, TAKEN_FOR = 900, 1800
local WHERE_MAX, NOTE_MAX = 40, 60

R.KINDS = {
    s = { name = "Summon", class = "WARLOCK", icon = "Interface\\Icons\\Spell_Shadow_Twilight" },
    p = { name = "Portal", class = "MAGE", icon = "Interface\\Icons\\Spell_Arcane_PortalIronForge" },
    f = { name = "Food and water", class = "MAGE", icon = "Interface\\Icons\\INV_Drink_18" },
}
R.ORDER = { "s", "p", "f" }
R.FOOD = { { "b", "Food and water" }, { "w", "Water" }, { "f", "Food" } }
local FOOD = { b = "food and water", w = "water", f = "food" }
function R.Cities()
    if UnitFactionGroup("player") == "Horde" then return { "Orgrimmar", "Undercity", "Thunder Bluff" } end
    return { "Stormwind", "Ironforge", "Darnassus" }
end

local function Secret(v) return issecretvalue and issecretvalue(v) or false end
-- the game often gives a sender's first name only
local function Same(a, b) return a ~= nil and b ~= nil and (a == b or GH.Bare(a) == GH.Bare(b) and (not a:find("-", 1, true) or not b:find("-", 1, true))) end

-- one line, no message signs, at most max bytes and never half a letter
local function Clean(s, max)
    s = (s or ""):gsub("[~|%c]", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if #s > max then
        s = s:sub(1, max + 1)
        while #s > 0 and s:byte(#s) >= 128 and s:byte(#s) < 192 do s = s:sub(1, -2) end
        s = s:sub(1, -2)
    end
    return s
end

local heard = {}   -- [id] = GetTime() we last heard of it this session
local function Alive(r)
    local now = GetServerTime()
    if r.st == "o" then return now - r.at < OPEN_FOR end
    if r.st == "t" then return now - (r.tk or r.at) < TAKEN_FOR end
    return false
end
local function Store()
    local g = GH.Guild()
    if not g then return nil end
    g.rides = g.rides or {}
    return g.rides
end

function R.Get(id) local s = Store(); return s and s[id] end

-- What is going on now: yours and what you took first, then the oldest
function R.List()
    local out, me = {}, GH.Me()
    for id, r in pairs(Store() or {}) do
        if Alive(r) then
            local mine = r.by == me or r.cr == me and r.st == "t"
            -- the roster can be a minute behind: somebody we just heard from is online
            if mine or GH.IsOnline(r.by) or heard[id] and GetTime() - heard[id] < 90 then out[#out + 1] = r end
        end
    end
    local function Rank(r) return r.cr == me and r.st == "t" and 1 or r.by == me and 2 or r.st == "o" and (R.CanHelp(r) and 3 or 4) or 5 end
    table.sort(out, function(a, b)
        local x, y = Rank(a), Rank(b)
        if x ~= y then return x < y end
        if a.at ~= b.at then return a.at < b.at end
        return a.id < b.id
    end)
    return out
end

function R.Mine() for _, r in ipairs(R.List()) do if r.by == GH.Me() then return r end end end
function R.Job() for _, r in ipairs(R.List()) do if r.st == "t" and r.cr == GH.Me() then return r end end end

--------------------------------------------------------------------------------
-- Words
--------------------------------------------------------------------------------
function R.What(r)
    if r.k == "f" then
        return ("%s of %s"):format(r.n > 1 and r.n .. " stacks" or "a stack", FOOD[r.w] or FOOD.b)
    end
    return ("%s to %s%s"):format(r.k == "s" and "a summon" or "a portal", r.w, r.k == "s" and r.n > 1 and (" for %d people"):format(r.n) or "")
end
function R.ChatLine(r)
    return ("I need %s%s"):format(R.What(r), r.note ~= "" and (". " .. r.note) or ".")
end
local function Hex(full)
    local r, g, b = GH.ClassColor(full)
    return ("|cff%02x%02x%02x%s|r"):format(math.floor(r * 255), math.floor(g * 255), math.floor(b * 255), GH.Short(full))
end
R.Hex = Hex
local function Tell(text, k)
    if GH.db.settings.toasts and GH.Toast then
        GH.Toast.Add(text, R.KINDS[k].icon, nil, function() GH.Window.Open(nil, "rides") end)
    else
        GH.Print(text)
    end
end

--------------------------------------------------------------------------------
-- Who helps
--------------------------------------------------------------------------------
local avail = {}   -- [full] = letters, as they told us this session

function R.Class() return select(2, UnitClass("player")) end
-- what this character's class can do at all
function R.Could()
    local out, c = {}, R.Class()
    for _, k in ipairs(R.ORDER) do if R.KINDS[k].class == c then out[#out + 1] = k end end
    return out
end
function R.Helping(k)
    local s = GH.db.rideHelp and GH.db.rideHelp[GH.Me()] or ""
    return R.KINDS[k].class == R.Class() and s:find(k, 1, true) ~= nil
end
local function Letters()
    local s = ""
    for _, k in ipairs(R.ORDER) do if R.Helping(k) then s = s .. k end end
    return s
end
local function SendHelp() if GH.Comm then GH.Comm.Push("a!" .. (Letters() == "" and "-" or Letters()), nil, nil, nil, true) end end
function R.SetHelping(k, on)
    GH.db.rideHelp = GH.db.rideHelp or {}
    local s = (GH.db.rideHelp[GH.Me()] or ""):gsub(k, "")
    GH.db.rideHelp[GH.Me()] = on and s .. k or s
    SendHelp()
    GH.Fire("RIDES")
end

function R.CanHelp(r)
    return r.st == "o" and r.by ~= GH.Me() and R.KINDS[r.k].class == R.Class()
end

-- Everybody online of the right class, the ones who said they help first: { who, zone, yes }
function R.Helpers(k)
    local out, me = {}, GH.Me()
    for full, e in pairs(GH.roster) do
        if e.online and e.class == R.KINDS[k].class and full ~= me then
            local a = avail[full]
            -- too low to have the spell and never said they help: not worth a whisper
            if (a and a:find(k, 1, true)) or (e.level or 0) >= (k == "p" and 40 or k == "s" and 20 or 4) then
                out[#out + 1] = { who = full, zone = e.zone, yes = a and a:find(k, 1, true) and true or false }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.yes ~= b.yes then return a.yes end
        return a.who < b.who
    end)
    return out
end

--------------------------------------------------------------------------------
-- Changing one
--------------------------------------------------------------------------------
local function Send(r)
    if not GH.Comm then return end
    local rev = r.rev
    GH.Comm.Push(table.concat({ "a", r.id, r.k, r.by, GH.To36(r.at), GH.To36(rev), r.st, r.cr or "", GH.To36(r.n), r.w, r.note }, "~"),
        function() return r.rev == rev end, nil, nil, true)
end
local function Changed(r)
    r.rev = r.rev + 1
    Send(r)
    GH.Fire("RIDES")
end

-- k, where / what, how many, note. Returns the ask, or nil and why not
function R.Ask(k, w, n, note)
    local s = Store()
    if not s then return nil, "You are not in a guild." end
    if R.Mine() then return nil, "You already asked for something. Take that one back first." end
    w = k == "f" and (FOOD[w] and w or "b") or Clean(w, WHERE_MAX)
    if w == "" then return nil, k == "s" and "Where do you want to go?" or "Pick a city." end
    local at = GetServerTime()
    local r = { id = GH.To36(at) .. GH.To36(math.random(1296, 46655)), k = k, by = GH.Me(), at = at, rev = 1, st = "o",
        n = k == "p" and 1 or math.max(1, math.min(10, n or 1)), w = w, note = Clean(note, NOTE_MAX) }
    s[r.id] = r
    Send(r)
    if GH.db.settings.rideTell and GH.GuildChat then GH.GuildChat.Say(R.ChatLine(r)) end
    GH.Fire("RIDES")
    return r
end

function R.Take(r)
    if not Alive(r) or not R.CanHelp(r) then return nil, "Somebody else has it already, or it is over." end
    if R.Job() then return nil, "Finish the one you took first." end
    r.st, r.cr, r.tk = "t", GH.Me(), GetServerTime()
    Changed(r)
    return true
end
-- the helper can't after all: open again, with the full time
function R.Release(r)
    if r.st ~= "t" or r.cr ~= GH.Me() then return end
    r.st, r.cr, r.tk, r.at, r.no = "o", nil, nil, GetServerTime(), true
    Changed(r)
end
function R.Done(r)
    if r.st ~= "t" or not (r.cr == GH.Me() or r.by == GH.Me()) then return end
    r.st = "d"
    Changed(r)
end
function R.Cancel(r)
    if r.by ~= GH.Me() or not Alive(r) then return end
    r.st = "x"
    Changed(r)
end

-- The unit of somebody in your group
function R.UnitOf(full)
    if not IsInGroup or not IsInGroup() then return nil end
    local raid = IsInRaid and IsInRaid()
    for i = 1, raid and 40 or 4 do
        local u = (raid and "raid" or "party") .. i
        local guid = UnitGUID(u)
        if guid and not Secret(guid) then
            local e = GH.rosterGuid[guid]
            if e and e.full == full then return u end
        end
    end
end

-- Invite: some game calls want "First Last", some First-Last. A second press tries the other way.
local tries = {}
function R.Invite(r)
    if InCombatLockdown() then return nil, "Not in a fight." end
    if IsInGroup() and not (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) then
        return nil, "Only the leader of your group can invite."
    end
    local e = GH.RosterEntry(r.by)
    local name = e and e.raw or r.by
    tries[r.id] = (tries[r.id] or 0) + 1
    if tries[r.id] % 2 == 0 then name = name:gsub(" ", "-", 1) end
    local ok = pcall(C_PartyInfo.InviteUnit, name)
    if not ok then return nil, "The game didn't take the invite. Invite them by hand." end
    return true
end

function R.Whisper(full)
    local send = ChatFrame_SendTell or ChatFrameUtil and ChatFrameUtil.SendTell
    if send then send(GH.RosterName(full)) end
end

-- What you can do with one: { label, fn, main }, the main one first
function R.Actions(r)
    local me = GH.Me()
    if r.st == "t" and r.cr == me then
        local out = {}
        -- food is handed over in a trade: no group needed
        if r.k ~= "f" and not R.UnitOf(r.by) then
            out[1] = { "Invite", function() return R.Invite(r) end, true }
        elseif r.k == "f" then
            out[1] = { "Whisper", function() R.Whisper(r.by) end }
        end
        out[#out + 1] = { "Done", function() R.Done(r) end, #out == 0 or r.k == "f" }
        out[#out + 1] = { "I can't", function() R.Release(r) end }
        return out
    elseif r.by == me then
        if r.st == "t" then return { { "Done", function() R.Done(r) end, true }, { "Take it back", function() R.Cancel(r) end } } end
        return { { "Take it back", function() R.Cancel(r) end } }
    elseif R.CanHelp(r) then
        return { { "I'll do it", function() return R.Take(r) end, true } }
    end
    return {}
end

-- One line about where it stands
function R.State(r)
    local me = GH.Me()
    if r.st == "o" then
        local left = math.max(1, math.ceil((OPEN_FOR - (GetServerTime() - r.at)) / 60))
        return r.by == me and ("Waiting for a %s. %d min left"):format(R.KINDS[r.k].class == "MAGE" and "Mage" or "Warlock", left) or ("%d min left"):format(left)
    end
    if r.cr == me then
        if r.k == "f" then return "Open a trade with them, then press Done" end
        if not R.UnitOf(r.by) then return "Invite them to your group" end
        return r.k == "s" and "In your group. Target them and summon (needs 2 clickers)"
            or "In your group. Open it once they are with you"
    end
    return (r.by == me and "%s is on it" or "%s does it"):format(Hex(r.cr))
end

--------------------------------------------------------------------------------
-- Hearing one
--------------------------------------------------------------------------------
local RANK = { o = 1, t = 2, d = 3, x = 3 }
local function Newer(e, old)
    if e.rev ~= old.rev then return e.rev > old.rev end
    -- two people at the same moment: everybody comes to the same answer
    if RANK[e.st] ~= RANK[old.st] then return RANK[e.st] > RANK[old.st] end
    return e.st == "t" and e.cr < old.cr
end
-- may this sender say that?
local function May(e, old, who)
    if Same(who, e.by) then return true end
    if e.st == "t" then return Same(who, e.cr) end
    if e.st == "o" or e.st == "d" then return old ~= nil and Same(who, old.cr) end
    return false
end

local function News(r, old)
    local me = GH.Me()
    if r.by == me then
        if r.st == "t" and not (old.st == "t" and old.cr == r.cr) then
            Tell(("%s is on it: %s."):format(Hex(r.cr), R.What(r)), r.k)
        elseif r.st == "o" and old.st == "t" then
            Tell(("%s can't make it after all. Your ask is open again."):format(Hex(old.cr)), r.k)
        elseif r.st == "d" and old.st == "t" then
            Tell(("%s marked it done: %s."):format(Hex(old.cr), R.What(r)), r.k)
        end
    elseif old and old.st == "t" and old.cr == me then
        if r.st == "t" and r.cr ~= me then Tell(("%s was a moment faster. You're free again."):format(Hex(r.cr)), r.k)
        elseif r.st == "d" then Tell(("%s says thanks!"):format(Hex(r.by)), r.k)
        elseif r.st == "x" then Tell(("%s doesn't need it anymore."):format(Hex(r.by)), r.k) end
    end
end

function R.Receive(text, sender)
    if text:sub(1, 2) == "a!" then
        local s = text:match("^a!([%a%-]+)$")
        if s then
            avail[GH.RosterName(sender)] = s
            GH.Fire("RIDES")
        end
        return
    end
    local id, k, by, at, rev, st, cr, n, w, note = text:match("^a~(%w+)~(%a)~([^~]+)~(%w+)~(%w+)~(%a)~([^~]*)~(%w+)~([^~]+)~([^~]*)$")
    local s = Store()
    if not s or not id or not R.KINDS[k] or not RANK[st] or (st == "t") ~= (cr ~= "") then return end
    at, rev, n = GH.From36(at), GH.From36(rev), GH.From36(n)
    local now = GetServerTime()
    if not at or not rev or not n or rev > 100 or n < 1 or n > 10 or at > now + 300 or at < now - 3600 then return end
    local old = s[id]
    local e = { id = id, k = k, by = GH.Canon(by), at = at, rev = rev, st = st, cr = cr ~= "" and GH.Canon(cr) or nil, n = n,
        w = Clean(w, WHERE_MAX), note = Clean(note, NOTE_MAX) }
    if not May(e, old, sender) then return end
    if old and (old.by ~= e.by or old.k ~= e.k) then return end
    heard[id] = GetTime()
    if old and not Newer(e, old) then return end
    -- one we never heard of matters only while it is going on; nobody else can start one in our name
    if not old and (st == "d" or st == "x" or e.by == GH.Me()) then return end
    if st == "t" then e.tk = old and old.cr == e.cr and old.tk or now end
    if old then e.no = old.no end
    s[id] = e
    if old or e.cr == GH.Me() then News(e, old) end
    GH.Fire("RIDES")
end

local helloTimer
function R.OnHello()
    if helloTimer then return end
    helloTimer = C_Timer.NewTimer(2 + math.random() * 8, function()
        helloTimer = nil
        if Letters() ~= "" then SendHelp() end
        for _, r in ipairs({ R.Mine() or false, R.Job() or false }) do if r then Send(r) end end
    end)
end

--------------------------------------------------------------------------------
-- Login, and time running out
--------------------------------------------------------------------------------
GH.On("PLAYER_LOGIN", function()
    C_Timer.After(12, function()
        for id, r in pairs(Store() or {}) do if not Alive(r) then Store()[id] = nil end end
        if IsInGuild() and Letters() ~= "" then SendHelp() end
    end)
    -- a Mage or Warlock hears about it once
    C_Timer.After(50, function()
        local db, me = GH.db, GH.Me()
        db.rideAsked = db.rideAsked or {}
        if db.rideAsked[me] or not IsInGuild() or #R.Could() == 0 or UnitLevel("player") < 20 or not db.settings.toasts then return end
        db.rideAsked[me] = true
        if Letters() ~= "" then return end
        GH.Toast.Add(R.Class() == "MAGE" and "Guildmates can ask Mages for portals and food now. Click here to say you'll help."
            or "Guildmates can ask Warlocks for summons now. Click here to say you'll help.", R.KINDS[R.Could()[1]].icon, nil,
            function() GH.Window.Open(nil, "rides") end)
    end)
end)

C_Timer.NewTicker(20, function()
    if not GH.db then return end
    local s, me = Store(), GH.Me()
    local any
    for id, r in pairs(s or {}) do
        any = true
        if not Alive(r) and r.st ~= "d" and r.st ~= "x" then
            if r.by == me and r.st == "o" then Tell(("Nobody was free for %s. You can ask again."):format(R.What(r)), r.k) end
            r.st = "x"
        elseif (r.st == "d" or r.st == "x") and GetServerTime() - r.at > 3700 then
            s[id] = nil
        end
    end
    if any then GH.Fire("RIDES") end
end)
