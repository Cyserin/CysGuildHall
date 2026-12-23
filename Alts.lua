--------------------------------------------------------------------------------
-- Cys's Guild Hall - your own characters (the data behind the My Crafts page)
--   * professions + skill, craft cooldowns and materials (bags + bank) of every character
--     on this account, read whenever you play one; saved in CysGuildHallDB.chars
--   * the checklist of crafts you want to be able to make yourself (CysGuildHallDB.goals)
--   * opt-in: tells the guild when your cooldowns are ready ("O" messages, 1.9.0+)
-- Works without a guild too.
--------------------------------------------------------------------------------
local GH = CysGuildHall
local P = GH.Prof
local A = {}
GH.Alts = A

local H = 3600

--------------------------------------------------------------------------------
-- Crafts with a long cooldown. ids = recipe spells that share it, in the order they are
-- offered, with their length in hours. The game's own timer is used whenever it can be
-- read; the hours only fill in when it can't.
--------------------------------------------------------------------------------
A.CDS = {
    { key = "t", name = "Transmute", pid = 171, ids = { { 17187, 47 }, { 1317279, 47 }, { 17559, 23 }, { 17566, 23 }, { 17561, 23 },
        { 17560, 23 }, { 17565, 23 }, { 17563, 23 }, { 17562, 23 }, { 17564, 23 }, { 22430, 2 }, { 25146, 1 / 6 } } },
    { key = "m", name = "Mooncloth", pid = 197, ids = { { 18560, 95 } } },
    -- not a recipe: anyone with Leatherworking 250 and the Salt Shaker item can do it
    { key = "s", name = "Salt Shaker", pid = 165, ids = { { 19567, 71 }, { 19566, 71 } }, tool = 15846, skill = 250 },
}
local byKey, bySpell = {}, {}
for _, cd in ipairs(A.CDS) do
    byKey[cd.key] = cd
    for _, s in ipairs(cd.ids) do bySpell[s[1]] = { cd = cd, h = s[2] } end
end
function A.CdOf(recipeID) return bySpell[recipeID] and bySpell[recipeID].cd end

-- What we know about a craft before the game tells more: item made, profession, skill needed
local FACTS = {
    [18560] = { o = 14342, p = 197, s = 230 }, [17187] = { o = 12360, p = 171, s = 275 },
    [19567] = { o = 15409, p = 165, s = 250, n = "Refined Deeprock Salt", r = { { 8150, 1 } } },
    [17635] = { o = 13510, p = 171 }, [17637] = { o = 13512, p = 171 }, [17636] = { o = 13511, p = 171 },
    [17556] = { o = 13446, p = 171 }, [17580] = { o = 13444, p = 171 }, [17571] = { o = 13452, p = 171 },
    [18630] = { o = 14530, p = 129 },
}
local START = { 18560, 17187, 19567, 17635, 17637, 17636, 17556, 17580, 17571, 18630 }

-- { o = item, p = profession, s = skill needed (when known), n = name, r = reagents, src, t }
function A.Craft(id)
    local f = FACTS[id] or {}
    if f.r then return f end
    local c = P.Resolve(id) or {}
    return { o = c.o or f.o, p = c.p or f.p, s = f.s, n = c.n, r = c.r, q = c.q, src = c.src, t = c.t }
end
function A.CraftName(id)
    local c = A.Craft(id)
    return c.o and P.ItemName(c.o) or c.n or ("Recipe " .. id)
end

--------------------------------------------------------------------------------
-- Saved characters: db.chars[full] = { cls, lvl, fac, realm, t = last read, sk = { [profID] = { s, m } },
--   profs = { [profID] = { s, m, r } }, bag = { [itemID] = n }, bank = { ... }, cds = { [key] = ready at, 0 = ready } }
--------------------------------------------------------------------------------
local function Secret(v) return issecretvalue and issecretvalue(v) and true or false end

local function Mine()
    if not GH.db then return nil end
    GH.db.chars = GH.db.chars or {}
    local me = GH.Me()
    if not me then return nil end
    local ch = GH.db.chars[me]
    if not ch then ch = { cds = {} }; GH.db.chars[me] = ch end
    ch.cds = ch.cds or {}
    return ch, me
end

local function Members(full)
    local g = GH.Guild()
    local m = g and g.members and g.members[full]
    return m and m.profs
end

-- Professions of one of your characters: { [profID] = { s, m, r, x } }
function A.Profs(full)
    local ch = GH.db.chars and GH.db.chars[full]
    local out = {}
    for pid, p in pairs(ch and ch.profs or {}) do out[pid] = { s = p.s, m = p.m, r = p.r } end
    for pid, p in pairs(Members(full) or {}) do
        out[pid] = { s = math.max(p.s or 0, out[pid] and out[pid].s or 0), m = math.max(p.m or 0, out[pid] and out[pid].m or 0),
            r = (out[pid] and out[pid].r and #out[pid].r > #(p.r or {})) and out[pid].r or p.r, x = p.x }
    end
    local sk = ch and ch.sk
    if sk then
        for pid in pairs(out) do if P.PRIMARY[pid] and not sk[pid] then out[pid] = nil end end   -- dropped since
        for pid, s in pairs(sk) do
            out[pid] = out[pid] or {}
            out[pid].s, out[pid].m = s[1], s[2]
        end
    end
    return out
end

-- Your characters on this side of this realm: the one you play first, then by level
function A.Chars()
    local out = {}
    local _, me = Mine()
    if not me then return out end
    local fac, realm = UnitFactionGroup("player"), GetRealmName()
    local seen = {}
    local function Add(full)
        if seen[full] then return end
        seen[full] = true
        local ch = GH.db.chars[full]
        if ch and (ch.hide or (ch.realm and (ch.realm ~= realm or ch.fac ~= fac))) and full ~= me then return end
        if not ch and not Members(full) then return end
        local e = GH.RosterEntry(full)
        local d = ch or {}
        out[#out + 1] = { full = full, me = full == me, ch = d, cls = d.cls or (e and e.class), lvl = math.max(d.lvl or 0, e and e.level or 0) }
    end
    for full in pairs(GH.db.chars) do Add(full) end
    for full in pairs(GH.db.mine) do Add(full) end   -- played before 1.9.0: professions only
    table.sort(out, function(a, b)
        if a.me ~= b.me then return a.me end
        if a.lvl ~= b.lvl then return a.lvl > b.lvl end
        return a.full < b.full
    end)
    return out
end

function A.Hide(full)
    if not GH.db.chars or full == GH.Me() then return end
    local ch = GH.db.chars[full] or { cds = {} }
    GH.db.chars[full] = ch
    ch.hide = true          -- playing the character brings it back
    GH.Fire("CRAFTS")
end

--------------------------------------------------------------------------------
-- Who can make what
--------------------------------------------------------------------------------
local known          -- [full] = { [recipeID] = true }
local function Forget() known = nil end
GH.Listen("DATA", Forget)
GH.Listen("CRAFTS", Forget)

local function Knows(full, id)
    known = known or {}
    local set = known[full]
    if not set then
        set = {}
        for _, p in pairs(A.Profs(full)) do for _, r in ipairs(p.r or {}) do
            set[r] = true
            local c = GH.db.recipes[r]
            if c and c.o then set["i" .. c.o] = true end   -- the same item from another recipe counts too
        end end
        known[full] = set
    end
    return set[id]
end

local function Holds(full, itemID)
    if full == GH.Me() then return (C_Item.GetItemCount(itemID, true, false, true) or 0) > 0 end
    local ch = GH.db.chars[full] or {}
    return ((ch.bag and ch.bag[itemID] or 0) + (ch.bank and ch.bank[itemID] or 0)) > 0
end

-- Can this character use this cooldown at all?
function A.Has(full, cd)
    if cd.tool then
        local p = A.Profs(full)[cd.pid]
        return p and (p.s or 0) >= cd.skill and Holds(full, cd.tool) or false
    end
    for _, s in ipairs(cd.ids) do if Knows(full, s[1]) then return true end end
    return false
end

-- Your characters that can make a craft
function A.Makers(id)
    local cd, item = A.CdOf(id), A.Craft(id).o
    local out = {}
    for _, c in ipairs(A.Chars()) do
        if cd and cd.tool then
            if A.Has(c.full, cd) then out[#out + 1] = c end
        elseif Knows(c.full, id) or (item and Knows(c.full, "i" .. item)) then
            out[#out + 1] = c
        end
    end
    return out
end

-- Your characters with a profession, best skill first: { c, s, m }
function A.WithProf(pid)
    local out = {}
    for _, c in ipairs(A.Chars()) do
        local p = A.Profs(c.full)[pid]
        if p then out[#out + 1] = { c = c, s = p.s or 0, m = p.m or 0 } end
    end
    table.sort(out, function(a, b) return a.s > b.s end)
    return out
end

--------------------------------------------------------------------------------
-- Cooldowns
--------------------------------------------------------------------------------
-- When it is ready: 0 = now, a server time, or nil = not read yet
function A.ReadyAt(full, cd)
    local ch = GH.db.chars and GH.db.chars[full]
    local t = ch and ch.cds and ch.cds[cd.key]
    if t and t <= GetServerTime() then return 0 end
    return t
end

-- Every cooldown of every character: { c, cd, at }, ready first, then the soonest
function A.Cooldowns()
    local out = {}
    for _, c in ipairs(A.Chars()) do
        for _, cd in ipairs(A.CDS) do
            if A.Has(c.full, cd) then out[#out + 1] = { c = c, cd = cd, at = A.ReadyAt(c.full, cd) } end
        end
    end
    for i, x in ipairs(out) do x.i = i end
    table.sort(out, function(a, b)
        local x, y = a.at or 1e12, b.at or 1e12
        if x ~= y then return x < y end
        return a.i < b.i
    end)
    return out
end

-- "1 d 14 h", "3 h 20 m", "12 m"
function A.Span(sec)
    sec = math.max(60, sec)
    if sec >= 86400 then return ("%d d %d h"):format(math.floor(sec / 86400), math.floor(sec % 86400 / H)) end
    if sec >= H then return ("%d h %d m"):format(math.floor(sec / H), math.floor(sec % H / 60)) end
    return math.floor(sec / 60) .. " m"
end
function A.AtText(at)
    if not at then return "|cffb3a78clog in once|r" end
    if at == 0 or at <= GetServerTime() then return "|cff58d873Ready|r" end
    return A.Span(at - GetServerTime())
end

-- The recipe a cooldown is mostly used for on this character (what its line opens)
function A.MainCraft(full, cd)
    for _, s in ipairs(cd.ids) do if Knows(full, s[1]) then return s[1] end end
    return cd.ids[1][1]
end

local function Left(start, dur)
    if type(start) ~= "number" or type(dur) ~= "number" or dur <= 0 then return 0 end
    local now = GetTime()
    if start > now + 1 then start = start - 4294967.296 end   -- begun before the computer's last restart
    return math.max(0, start + dur - now)
end

-- Seconds left by the game (0 = none), and whether the answer can be trusted when it is 0
local function GameLeft(cd, full)
    local best, sure = 0, false
    if cd.tool then
        local f = (C_Item and C_Item.GetItemCooldown) or (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
        if f then
            local ok, s, d = pcall(f, cd.tool)
            if ok and not Secret(s) and not Secret(d) then best = Left(s, d) end
        end
        return best, sure
    end
    local T = C_TradeSkillUI or {}
    for _, sp in ipairs(cd.ids) do
        if Knows(full, sp[1]) then
            if T.GetRecipeCooldown then
                local ok, sec = pcall(T.GetRecipeCooldown, sp[1])
                if ok and not Secret(sec) then
                    if type(sec) == "number" then best = math.max(best, sec) end
                    if P.IsOpen(cd.pid) then sure = true end
                end
            end
            if C_Spell and C_Spell.GetSpellCooldown then
                local ok, info = pcall(C_Spell.GetSpellCooldown, sp[1])
                if ok and type(info) == "table" and not Secret(info.startTime) and not Secret(info.duration) then
                    best = math.max(best, Left(info.startTime, info.duration))
                end
            end
        end
    end
    return best, sure
end

local waiting = false   -- something to read once combat is over
function A.ReadCooldowns(cast)
    if InCombatLockdown() then waiting = true; return end
    local ch, me = Mine()
    if not ch then return end
    local now, changed = GetServerTime(), false
    for _, cd in ipairs(A.CDS) do
        if A.Has(me, cd) then
            local left, sure = GameLeft(cd, me)
            local old, new = ch.cds[cd.key], nil
            if left > 60 and left < 12 * 86400 then
                new = math.floor(now + left)
            elseif cast and cast.cd == cd then
                new = math.floor(now + cast.h * H)          -- just made it and the game shows no timer
            elseif old and old > now and not sure then
                new = old                                   -- "none" right after login isn't proof
            else
                new = 0
            end
            if new ~= old and not (old and old > 0 and new > 0 and math.abs(new - old) < 120) then
                if not (new == 0 and old and old <= now and old > 0) then changed = true end
                ch.cds[cd.key] = new
            end
        end
    end
    if changed then
        GH.Fire("CRAFTS")
        A.Share(1)
    end
end

GH.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, id)
    if Secret(unit) or unit ~= "player" or Secret(id) then return end
    local s = id and bySpell[id]
    if s then C_Timer.After(1.5, function() A.ReadCooldowns(s) end) end
end)

--------------------------------------------------------------------------------
-- Materials: how many of each reagent (and each thing on your checklist) you carry and bank
--------------------------------------------------------------------------------
local wanted    -- [itemID] = true
GH.Listen("DATA", function() wanted = nil end)
GH.Listen("INDEX", function() wanted = nil end)
local function Wanted()
    if wanted then return wanted end
    wanted = {}
    for _, c in pairs(GH.db.recipes) do
        if c.o then wanted[c.o] = true end
        for _, r in ipairs(c.r or {}) do wanted[r[1]] = true end
    end
    for _, f in pairs(FACTS) do
        wanted[f.o] = true
        for _, r in ipairs(f.r or {}) do wanted[r[1]] = true end
    end
    for _, cd in ipairs(A.CDS) do if cd.tool then wanted[cd.tool] = true end end
    return wanted
end

local function ReadItems(ch)
    local bag, bank = {}, {}
    for id in pairs(Wanted()) do
        local b = C_Item.GetItemCount(id, false) or 0
        local all = C_Item.GetItemCount(id, true, false, true) or 0
        if b > 0 then bag[id] = b end
        if all > b then bank[id] = all - b end
    end
    ch.bag, ch.bank = bag, bank
end

local function ReadSkills(ch)
    if not GetProfessions or not GetProfessionInfo then return end
    local ok, a, b, c, d, e, f = pcall(GetProfessions)
    if not ok then return end
    local sk, any = {}, false
    for _, idx in pairs({ a, b, c, d, e, f }) do
        local ok2, _, _, s, m, _, _, line = pcall(GetProfessionInfo, idx)
        if ok2 and type(line) == "number" and line > 0 then
            sk[line] = { s or 0, m or 0 }
            if P.PRIMARY[line] then any = true end
        end
    end
    if any then ch.sk = sk end   -- an empty answer can just mean the data isn't loaded yet
end

function A.Read()
    if InCombatLockdown() then waiting = true; return end
    local ch = Mine()
    if not ch then return end
    ch.cls = select(2, UnitClass("player"))
    ch.lvl = UnitLevel("player")
    ch.fac, ch.realm = UnitFactionGroup("player"), GetRealmName()
    ch.hide = nil
    ch.t = GetServerTime()
    ReadSkills(ch)
    ReadItems(ch)
    A.ReadCooldowns()
    GH.Fire("CRAFTS")
end

-- a profession window was read (from Professions.lua; also when you are in no guild)
function A.SaveProf(pid, skill, max, learned, partial)
    local ch = Mine()
    if not ch then return end
    ch.profs = ch.profs or {}
    local old = ch.profs[pid]
    local list, have = {}, {}
    for _, id in ipairs(learned) do have[id] = true; list[#list + 1] = id end
    if partial and old then for _, id in ipairs(old.r or {}) do if not have[id] then list[#list + 1] = id end end end
    ch.profs[pid] = { s = skill, m = max, r = list }
    if ch.sk and ch.sk[pid] and skill > 0 then ch.sk[pid] = { skill, max } end
    Forget()
    C_Timer.After(0.5, function() A.ReadCooldowns() end)
    GH.Fire("CRAFTS")
end

local readTimer
local function ReadSoon(delay)
    if readTimer then return end
    readTimer = C_Timer.NewTimer(delay, function() readTimer = nil; A.Read() end)
end
GH.On("PLAYER_LOGIN", function() ReadSoon(7) end)
GH.On("BAG_UPDATE_DELAYED", function() ReadSoon(5) end)
GH.On("BANKFRAME_CLOSED", function() ReadSoon(1) end)
GH.On("SKILL_LINES_CHANGED", function() ReadSoon(5) end)
GH.On("PLAYER_REGEN_ENABLED", function()
    if waiting then waiting = false; ReadSoon(2) end
end)

-- Where an item is: { { c, bag, bank } }, yours in all, guild bank
function A.Stock(id)
    local out, sum = {}, 0
    for _, c in ipairs(A.Chars()) do
        local bag, bank
        if c.me then
            bag = C_Item.GetItemCount(id, false) or 0
            bank = math.max(0, (C_Item.GetItemCount(id, true, false, true) or 0) - bag)
        else
            bag, bank = c.ch.bag and c.ch.bag[id] or 0, c.ch.bank and c.ch.bank[id] or 0
        end
        if bag + bank > 0 then
            out[#out + 1] = { c = c, bag = bag, bank = bank }
            sum = sum + bag + bank
        end
    end
    table.sort(out, function(a, b) return a.bag + a.bank > b.bag + b.bank end)
    return out, sum, GH.Bank and GH.Bank.Count(id) or 0
end

--------------------------------------------------------------------------------
-- Checklist
--------------------------------------------------------------------------------
function A.Goals()
    if not GH.db.goals then
        GH.db.goals = {}
        for i, id in ipairs(START) do GH.db.goals[i] = id end
    end
    return GH.db.goals
end
function A.IsGoal(id)
    for i, g in ipairs(A.Goals()) do if g == id then return i end end
end
function A.SetGoal(id, on)
    local i = A.IsGoal(id)
    if on and not i then table.insert(GH.db.goals, id) elseif i and not on then table.remove(GH.db.goals, i) end
    GH.Fire("CRAFTS")
end

--------------------------------------------------------------------------------
-- Sharing (opt-in): "O~name~t=0,m=<time>" per character, base 36, 0 = ready. An empty list
-- means that player stopped sharing. Older versions skip the message.
--------------------------------------------------------------------------------
local shareTimer
function A.Share(delay, stop)
    if not (GH.db and GH.Comm and (GH.db.settings.cdShare or stop)) then return end
    if shareTimer then shareTimer:Cancel() end
    shareTimer = C_Timer.NewTimer(delay or 1, function()
        shareTimer = nil
        if not GH.Guild() then return end
        for _, c in ipairs(A.Chars()) do
            local parts = {}
            if GH.db.settings.cdShare and GH.RosterEntry(c.full) then
                for _, cd in ipairs(A.CDS) do
                    local at = A.Has(c.full, cd) and A.ReadyAt(c.full, cd)
                    if at then parts[#parts + 1] = cd.key .. "=" .. GH.To36(at) end
                end
            end
            if #parts > 0 or (stop and GH.RosterEntry(c.full) and next(c.ch.cds or {})) then
                GH.Comm.Push("O~" .. c.full .. "~" .. table.concat(parts, ","))
            end
        end
    end)
end
function A.SetShare(on)
    GH.db.settings.cdShare = on and true or false
    A.Share(1, not on)
end

local function Player(full) return GH.MainOfAny(full) or GH.RosterName(full) end
function A.Receive(text, sender)
    local nm, body = text:match("^O~([^~]+)~([%w=,]*)$")
    local g = nm and GH.Guild()
    if not g then return end
    local name = GH.Canon(nm)
    -- only the player's own word counts, for any of their characters
    if name ~= sender and Player(name) ~= Player(sender) then return end
    g.cds = g.cds or {}
    local list
    for k, v in body:gmatch("(%w+)=(%w+)") do
        local at = GH.From36(v)
        if byKey[k] and at and at < GetServerTime() + 12 * 86400 then list = list or {}; list[k] = at end
    end
    g.cds[name] = list
    GH.Fire("DATA")
end

-- Crafting page: "ready" / "in 14 h" for a crafter line, or nil (no cooldown, or not shared)
function A.CrafterNote(id, cr)
    local cd = A.CdOf(id)
    if not cd then return nil end
    local g = GH.Guild()
    local now, best = GetServerTime(), nil
    for _, o in ipairs(cr.chars or { cr }) do
        local at
        if GH.db.chars and GH.db.chars[o.name] then
            at = A.ReadyAt(o.name, cd)
        else
            at = g and g.cds and g.cds[o.name] and g.cds[o.name][cd.key]
        end
        if at then
            if at <= now then at = 0 end
            best = math.min(best or at, at)
        end
    end
    if not best then return nil end
    return best == 0 and "|cff58d873cooldown ready|r" or ("|cffd6c49eready in %s|r"):format(A.Span(best - now))
end
