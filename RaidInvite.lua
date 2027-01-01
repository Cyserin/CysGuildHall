--------------------------------------------------------------------------------
-- Cys's Guild Hall - Invite + groups (Raids page, officers and raid leaders)
-- Left: everyone who answered an event (Guild Hall, the game's calendar and Discord, one
-- list from CalendarPanel) with a tick for who to invite and where they are now.
-- Right: the planned groups. Suggest fills them, click or drag to change them, Sort moves
-- the raid into them.
-- Invites and moves go out a few at a time from a ticker. When the game wants a click for
-- one of them, the job waits and its button says Continue.
--------------------------------------------------------------------------------
local GH = CysGuildHall
local S = GH.Style
local R = {}
GH.RaidInvite = R

local SOFT = { 0.84, 0.77, 0.62, 1 }
local ROWS, ROW_H = 14, 22
local PER, SLOT_H = 5, 14
local ANSWER = 60        -- seconds an invite stays open before it counts as no answer
local TRIES = 3          -- moves tried per player before giving up

local panel
local state = { key = nil, off = 0, pick = nil }
local Paint

local function Secret(v) return issecretvalue and issecretvalue(v) or false end
local function Norm(name) return (name:gsub("^(%S+) (%S+)$", "%1-%2")):lower() end
local function First(full) return GH.Short(full):match("^%S+") or GH.Short(full) end

local function Msg(text, bad)
    if not panel then return end
    panel.said = text ~= nil and text ~= ""
    panel.msg:SetText(text or "")
    local c = bad and { 1, 0.38, 0.38 } or SOFT
    panel.msg:SetTextColor(c[1], c[2], c[3])
end

--------------------------------------------------------------------------------
-- The party / raid you are in: { list = { { full, id, sub, class, online, role } }, by[lower name], n, raid, lead, move }
--------------------------------------------------------------------------------
local lastGroup
local function Group()
    local out = { list = {}, by = {}, n = 1, raid = IsInRaid() and true or false }
    local me = GH.Me()
    local solo = not IsInGroup()
    out.lead = solo or (UnitIsGroupLeader("player") and true or false)
    out.move = out.raid and (out.lead or (UnitIsGroupAssistant("player") and true or false)) or false
    out.invite = out.lead or out.move
    local function Add(unit, id)
        local name, last = UnitName(unit)
        local guid = UnitGUID(unit)
        if Secret(name) or Secret(last) or Secret(guid) then out.locked = true; return end
        if not name or name == "" or name == UNKNOWNOBJECT then return end
        local r = guid and GH.rosterGuid[guid]
        local full = unit == "player" and me or r and r.full or GH.Full(name, last and last ~= "" and last or nil)
        if UnitIsUnit and unit ~= "player" and UnitIsUnit(unit, "player") == true then full = me end
        local _, class = UnitClass(unit)
        local role = UnitGroupRolesAssigned and UnitGroupRolesAssigned(unit)
        if Secret(class) then class = nil end
        if Secret(role) then role = nil end
        local p = { full = full, id = id, class = class, role = role }
        if id then
            local _, _, sub = GetRaidRosterInfo(id)
            if Secret(sub) then out.locked = true; return end
            p.sub = sub
        end
        out.list[#out.list + 1] = p
        out.by[full:lower()] = p
    end
    if out.raid then
        out.n = GetNumGroupMembers()
        for i = 1, out.n do Add("raid" .. i, i) end
    else
        Add("player")
        if not solo then
            out.n = GetNumGroupMembers()
            for i = 1, out.n - 1 do Add("party" .. i) end
        end
    end
    -- names can't be read right now (a boss fight): keep the last list
    if out.locked and lastGroup and lastGroup.raid == out.raid then return lastGroup end
    lastGroup = out
    return out
end

function R.Allowed()
    if GH.Prep and GH.Prep.IAmOfficer() then return true end
    return IsInGroup() and (UnitIsGroupLeader("player") or (IsInRaid() and UnitIsGroupAssistant("player"))) and true or false
end

--------------------------------------------------------------------------------
-- Raid teams and Discord sign-ups come from DiscordSignups.lua, which only the PC with the
-- Discord poster has. An officer's Guild Hall passes them on, so everyone sees the seats:
-- "I~rev~officer~i~n~body" (rev = CysGuildHall_DiscordTime, base 36), hello item "*S=rev" (1.9.5+).
-- Saved as guild.seats = { rev, by, body }.
--   body = characters^event^event...
--   characters = name,team,c|m|,role;...   (c core, m main, nothing = bench or no team)
--   event = key,team,size,tanks,healers,cut;name,class,role,answer,time;...;!name,time (late)
--     and #melee,ranged when the event says how many of each (1.12.0+, older versions skip it)
--------------------------------------------------------------------------------
local D = {}
GH.Seats = D
local MARK = { going = "g", tentative = "t", out = "o", removed = "r" }
local ANSWER_OF = { g = "going", t = "tentative", o = "out", r = "removed" }

local function Own()
    local t = _G.CysGuildHall_RaidTeams
    if type(t) == "table" and type(t.plans) == "table" and type(t.chars) == "table" then
        return t, tonumber(_G.CysGuildHall_DiscordTime) or 0
    end
end

local function Field(v) return (tostring(v or ""):gsub("[~%^;,|%c]", " ")) end

local function Encode(list)
    local t = Own()
    local dc = type(_G.CysGuildHall_DiscordSignups) == "table" and _G.CysGuildHall_DiscordSignups or {}
    local parts, chars = {}, {}
    for _, e in ipairs(list) do
        local p = t.plans[e.key]
        if e.ct == "GUILD_EVENT" and not e.over and p and Field(e.key) == e.key then
            local ev = { table.concat({ e.key, Field(p.team), p.size or 0, p.tanks or 0, p.healers or 0, GH.To36(p.cut) }, ",") }
            if p.melee then ev[2] = ("#%d,%d"):format(p.melee, p.ranged or 0) end
            for _, s in ipairs(dc[e.key] or {}) do
                if s.n and MARK[s.b] then
                    ev[#ev + 1] = table.concat({ Field(s.n), Field(s.c), Field(s.r), MARK[s.b], GH.To36(s.o or s.t) }, ",")
                end
            end
            local late = {}
            for n, at in pairs(p.late or {}) do late[#late + 1] = "!" .. Field(n) .. "," .. GH.To36(at) end
            table.sort(late)
            for _, l in ipairs(late) do ev[#ev + 1] = l end
            parts[#parts + 1] = table.concat(ev, ";")
        end
    end
    if #parts == 0 then return nil end
    for n, c in pairs(t.chars) do
        chars[#chars + 1] = table.concat({ Field(n), Field(c.team), c.core and "c" or c.main and "m" or "", Field(c.r) }, ",")
    end
    table.sort(chars)
    return table.concat(chars, ";") .. "^" .. table.concat(parts, "^")
end

local function Text(v) return v ~= "" and v or nil end
local function Decode(body)
    local out = { plans = {}, chars = {}, dc = {} }
    local first = true
    for part in (body .. "^"):gmatch("([^%^]*)%^") do
        if first then
            first = false
            for n, team, mark, r in part:gmatch("([^,;]+),([^,;]*),([cm]?),([^,;]*)") do
                out.chars[n] = { team = Text(team), core = mark == "c", main = mark ~= "", r = Text(r) }
            end
        else
            local key, team, size, tanks, healers, cut, rest = part:match("^([^,;]+),([^,;]*),(%d+),(%d+),(%d+),(%w+)(.*)$")
            if key and tonumber(size) <= 40 then
                local late, dc = {}, {}
                local melee, ranged = rest:match(";#(%d+),(%d+)")
                for item in rest:gmatch("[^;]+") do
                    local ln, lt = item:match("^!([^,]+),(%w+)$")
                    local n, c, r, b, o = item:match("^([^,!]+),([^,]*),([^,]*),([gtor]),(%w+)$")
                    if ln then
                        late[ln] = GH.From36(lt)
                    elseif n then
                        dc[#dc + 1] = { n = n, c = Text(c), r = Text(r), b = ANSWER_OF[b], o = GH.From36(o) or 0 }
                    end
                end
                out.plans[key] = { team = Text(team), size = tonumber(size), tanks = tonumber(tanks), healers = tonumber(healers),
                    melee = tonumber(melee), ranged = tonumber(ranged), cut = GH.From36(cut) or 0, late = late }
                out.dc[key] = dc
            end
        end
    end
    return out
end
D.Encode, D.Decode = Encode, Decode

local cache = {}
local function Stored() local g = GH.Guild(); return g and type(g.seats) == "table" and g.seats.body and g.seats or nil end
-- the guild's copy when it is newer than this PC's own file
local function Shared()
    local s = Stored()
    local own, t = Own()
    if not s or (own and t >= (s.rev or 0)) then return nil end
    if cache.body ~= s.body then cache = { body = s.body, data = Decode(s.body) } end
    return cache.data
end

-- raid teams for the seats: { plans, chars }
function D.Teams() return Shared() or (Own()) end
-- Discord sign-ups of an event
function D.Discord(key)
    if not key then return nil end
    local s = Shared()
    if s and s.dc[key] then return s.dc[key] end
    local all = _G.CysGuildHall_DiscordSignups
    return type(all) == "table" and type(all[key]) == "table" and all[key] or nil
end

local pend   -- { rev, started }: our copy waiting to go out
function D.Send(delay)
    local s = Stored()
    if not s or (pend and pend.rev >= s.rev) then return end
    local p = { rev = s.rev }
    pend = p
    C_Timer.After(delay or 0, function()
        local cur = Stored()
        if pend ~= p then return end
        if not cur or cur.rev ~= p.rev then pend = nil; return end
        -- pieces of up to 200 bytes, never cut inside a letter
        local pieces, at = {}, 1
        while at <= #cur.body do
            local to = math.min(at + 199, #cur.body)
            while to > at and to < #cur.body and (cur.body:byte(to + 1) or 0) >= 128 and cur.body:byte(to + 1) < 192 do to = to - 1 end
            pieces[#pieces + 1] = cur.body:sub(at, to)
            at = to + 1
        end
        if #pieces > 30 then pend = nil; return end
        local head = "I~" .. GH.To36(p.rev) .. "~" .. cur.by .. "~"
        for i, piece in ipairs(pieces) do
            GH.Comm.Push(head .. i .. "~" .. #pieces .. "~" .. piece, function() return pend == p end,
                i == #pieces and function() pend = nil end or nil, i == 1 and function() p.started = true end or nil)
        end
    end)
end

local incoming = {}
function D.Receive(text)
    local rev, by, i, n, piece = text:match("^I~(%w+)~([^~]+)~(%d+)~(%d+)~(.*)$")
    rev, i, n = GH.From36(rev), tonumber(i), tonumber(n)
    if not rev or n < 1 or n > 30 or i < 1 or i > n or rev > GetServerTime() + 3600 then return end
    by = GH.Canon(by)
    if not (GH.Prep and GH.Prep.IsOfficer(by)) then return end
    if pend and not pend.started and pend.rev <= rev then pend = nil end   -- somebody else is sending it
    local g = GH.Guild()
    local s = Stored()
    if not g or (s and s.rev >= rev) then return end
    local a = incoming
    if a.rev ~= rev or a.by ~= by or a.n ~= n then
        a = { rev = rev, by = by, n = n, got = 0, parts = {} }
        incoming = a
    end
    if not a.parts[i] then a.parts[i] = piece; a.got = a.got + 1 end
    if a.got < n then return end
    incoming = {}
    local body = table.concat(a.parts)
    local new = not s or s.body ~= body
    g.seats = { rev = rev, by = by, body = body }
    if new then GH.Fire("SEATS") end
end

function D.HelloItems(items)
    local s = Stored()
    items[#items + 1] = "*S=" .. GH.To36(s and s.rev or 0)
end
function D.Answer(theirs)
    local s = Stored()
    if s and theirs["*S"] and theirs["*S"] < s.rev then
        D.Send(s.by == GH.Me() and (2 + math.random() * 3) or (6 + math.random() * 12))
    end
end

-- after every look at the calendar: something new in our file goes to the guild
GH.Listen("CALSCAN", function(list)
    local own, t = Own()
    local g = GH.Guild()
    if not own or t == 0 or not g or not (GH.Prep and GH.Prep.IAmOfficer()) then return end
    local s = Stored()
    if s and s.rev >= t then return end
    local body = Encode(list)
    if not body or (s and s.body == body) then return end
    g.seats = { rev = t, by = GH.Me(), body = body }
    D.Send(3)
end)

--------------------------------------------------------------------------------
-- The people of the picked event
--------------------------------------------------------------------------------
local WHO = { { "going", "Everyone going" }, { "tent", "Going + tentative" }, { "all", "Going, tentative, standby" } }
local WHO_SEATS = { { "going", "Everyone with a seat" }, { "tent", "Fill with tentative" }, { "all", "Fill with standby too" },
    { "every", "Everyone going" } }

-- Seats of a raid (the picked one without key), from the raid audit page over the Discord bot
-- and the PC poster: plan, characters; nil without core raiders
local function SeatPlan(key)
    key = key or state.key
    local t = D.Teams()
    local plan = t and key and t.plans[key]
    if not plan or (plan.size or 0) < 1 then return nil end
    for _, c in pairs(t.chars) do if c.core and c.team == plan.team then return plan, t.chars end end
end

local function WhoMode()
    local mode = GH.db.settings.invWho or "going"
    if mode == "every" and not SeatPlan() then return "going" end
    return mode
end

local picks = {}     -- [event key][lower name] = true / false: ticked or unticked by hand
local res = {}       -- [lower name] = { s = "sent" / "declined" / "group" / "nofind" / "noanswer", t }

local function Event()
    for _, e in ipairs(GH.CalPanel.Upcoming()) do if e.key == state.key then return e end end
end

local function Hand(p) return picks[state.key] and picks[state.key][p.low] end

-- Hands out the seats to a list of { p, i, k, r, own }: core (k below 1), ticked by hand, tanks and
-- healers up to the numbers wanted, then damage. With plan.melee / plan.ranged, damage is seated up to
-- those numbers and the seats nobody fits stay open until plan.cut; then any damage takes them.
-- Returns who got one, how many, open, the rest, roles.
local function Fill(plan, people)
    local rest, got = {}, {}
    for i, x in ipairs(people) do rest[i] = x end
    table.sort(rest, function(a, b) if a.k ~= b.k then return a.k < b.k end return a.i < b.i end)
    local seated, has = 0, { T = 0, H = 0, F = 0, M = 0, R = 0 }
    local function Take(f, max)
        local n, keep = 0, {}
        for _, x in ipairs(rest) do
            if n < max and seated < plan.size and f(x) then
                n, seated, got[x] = n + 1, seated + 1, true
                if has[x.r] then has[x.r] = has[x.r] + 1 end
            else
                keep[#keep + 1] = x
            end
        end
        rest = keep
        return n
    end
    Take(function(x) return x.k < 1 end, 99)
    Take(function(x) return x.own end, 99)
    local open, spare = { T = 0, H = 0, M = 0, R = 0, D = 0 }, has.F
    for _, want in ipairs({ { "T", plan.tanks or 0 }, { "H", plan.healers or 0 } }) do
        local r = want[1]
        local need = math.max(0, want[2] - has[r])
        for k = 1, 25 do
            -- late core (5) only where no core flex covers it already
            local cover = k == 5 and spare or 0
            if need > cover then need = need - Take(function(x) return x.k == k and x.r == r end, need - cover) end
            if need > cover then need = need - Take(function(x) return x.k == k and x.r == "F" end, need - cover) end
        end
        local cover = math.min(spare, need)
        spare, need = spare - cover, need - cover
        open[r] = need
    end
    open.T = math.min(open.T, plan.size - seated)
    open.H = math.min(open.H, plan.size - seated - open.T)
    local function Damage(x) return x.r ~= "T" and x.r ~= "H" end
    local function Left() return math.max(0, plan.size - seated - open.T - open.H) end
    if plan.melee and GetServerTime() < (plan.cut or 0) then
        local left = { M = plan.melee, R = plan.ranged or 0 }
        -- seats for any damage
        local more = math.max(0, plan.size - (plan.tanks or 0) - (plan.healers or 0) - left.M - left.R)
        local function Use(r) if left[r] > 0 then left[r] = left[r] - 1 else more = math.max(0, more - 1) end end
        for r in pairs(left) do for _ = 1, has[r] do Use(r) end end
        Take(function(x)
            if not Damage(x) or Left() <= 0 or (left[x.r] and left[x.r] + more <= 0) then return false end
            if left[x.r] then Use(x.r) end
            return true
        end, 99)
        while left.M + left.R > Left() do
            local r = left.M >= left.R and "M" or "R"
            left[r] = left[r] - 1
        end
        open.M, open.R = left.M, left.R
    else
        Take(Damage, Left())
    end
    open.D = Left() - open.M - open.R
    return got, seated, open, rest, has
end

-- when a tentative core raider changed the answer after the held seats opened up; else nil
local function LateAt(plan, low)
    if not plan or not plan.late or GetServerTime() < (plan.cut or 0) then return nil end
    return plan.late[(low:gsub("%-", " "))]
end

-- Who gets a seat. Same rules as seat() in DiscordPoster/worker.js and the raid planner on the
-- audit page: change all three. Core first, then the held seats of tentative core (until plan.cut,
-- 24 hours before the raid), then tanks and healers up to the numbers wanted, then damage; within
-- each step raiders of the team, its bench, reserves, other teams, earlier sign-ups first. Late core
-- never takes the seat of someone who signed up before, but keeps one that was still free then.
-- Tentative and standby (when picked) only fill what is left after everyone going.
-- Sets p.core, p.seat, p.held, p.sr (role of the seat), p.wait (place on the waitlist), p.why; returns
-- taken, open = { T, H, M, R, D }, plan. With key: that event, without the ticks and Who to tick of this page.
local function Seats(people, key)
    local plan, chars = SeatPlan(key)
    local mode = key and "going" or WhoMode()
    if not plan then return nil end
    for _, p in ipairs(people) do
        local c = chars[(p.low:gsub("%-", " "))]
        p.team = c
        p.core = c and c.core and c.team == plan.team or nil
    end
    if mode == "every" then return nil end
    local most = mode == "all" and 3 or mode == "tent" and 2 or 1
    local hold = GetServerTime() < (plan.cut or 0)
    local all = {}
    for _, p in ipairs(people) do
        local own, c = nil, p.team
        if not key then own = Hand(p) end
        local b = p.b
        if p.core and b == 2 and p.clash == 101 then b = 1 end   -- confirmed on Discord
        local held = p.core and b == 2 and hold and own == nil and p.clash ~= 103
        local late = p.core and b == 1 and LateAt(plan, p.low)
        if own or held or (own == nil and b <= most and p.clash ~= 103) then
            local k = (not c or not c.team) and 3 or c.team ~= plan.team and 4 or c.core and 0 or c.main and 1 or 2
            k = held and 0.5 or late and 5 or k + (b - 1) * 10
            all[#all + 1] = { p = p, i = p.si, k = k, r = p.role or c and c.r, own = own, late = late, held = held }
        end
    end
    table.sort(all, function(a, b) return a.i < b.i end)
    for _, x in ipairs(all) do
        if x.late then
            local before = {}
            for _, y in ipairs(all) do if y.i <= x.i then before[#before + 1] = y end end
            if Fill(plan, before)[x] then x.k = 0.7 end
        end
    end
    local got, seated, open, left, has = Fill(plan, all)
    for x in pairs(got) do x.p.seat, x.p.held, x.p.sr = true, x.held or nil, x.r end
    local free, n = plan.size - seated, 0
    for _, x in ipairs(left) do
        if not x.held then   -- no seat left to hold: simply tentative
            n = n + 1
            x.p.wait = n
            x.p.why = x.k == 0 and "every seat is taken by core raiders" or x.r == "T" and has.T >= (plan.tanks or 0) and "there are enough tanks"
                or x.r == "H" and has.H >= (plan.healers or 0) and "there are enough healers"
                or free > 0 and (x.r == "M" or x.r == "R") and open.M + open.R > 0 and "there are enough " .. (x.r == "M" and "melee" or "ranged")
                or free > 0 and "the open seats are held for a tank or healer" or "the raid is full"
        end
    end
    return seated, open, plan, n
end

local function Wanted(p, seats)
    local own = Hand(p)
    if own ~= nil then return own end
    if p.unknown then return false end
    if seats then return p.seat or false end
    if p.clash and p.clash == 103 then return false end   -- says no on Discord
    local mode = WhoMode()
    return p.b == 1 or (p.b == 2 and mode ~= "going") or (p.b == 3 and mode == "all")
end

-- characters under the same main as this one
local function MainKey(full) return (GH.MainOfAny(full) or full):lower() end

-- where someone is now: kind, text, color
local function Where(p, g)
    if p.me then return "here", "You", "4fd66b" end
    if g.by[p.low] then return "here", "In the " .. (g.raid and "raid" or "group"), "4fd66b" end
    if p.hereAs then return "here", "Here as " .. First(p.hereAs), "4fd66b" end
    if p.unknown then return "check", "Not in the guild?", "ff6060" end
    local r = res[p.low]
    if r and r.s == "sent" and GetTime() - r.t > ANSWER then r.s = "noanswer" end
    if r then
        if r.s == "sent" then return "sent", "Invited", "ffd100" end
        if r.s == "declined" then return "no", "Declined", "ff6060" end
        if r.s == "nofind" then return "no", "Not found", "ff6060" end
    end
    if p.online == false then
        if p.altOn then return "alt", "On " .. First(p.altOn), "f0a04b" end
        return "off", "Offline", "8c8474"
    end
    if r and r.s == "group" then return "again", "In a group", "f0a04b" end
    if r and r.s == "noanswer" then return "again", "No answer", "f0a04b" end
    return "ready", p.online == nil and "Not in the guild" or "Online", "d6c49e"
end

-- place in line like in the Discord post: the game's list first, then Discord by time
local function Places(list, plan)
    local line, place = {}, {}
    for i, p in ipairs(list) do
        line[i] = { p = p, i = i, at = LateAt(plan, Norm(p.full or p.name)) or p.dc and (tonumber(p.at) or 0) or -1 }
    end
    table.sort(line, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.i < b.i end)
    for i, x in ipairs(line) do place[x.p] = i end
    return place
end

-- For the Raids page: who has a seat of this event, by the same rules as the Discord post.
-- by[person of list] = { core, seat, held, sr, wait, why }, { taken, size, open, wait }; nil without raid teams
function R.SeatsOf(key, list)
    local plan = key and list and SeatPlan(key)
    if not plan then return nil end
    local place, people, by, low = Places(list, plan), {}, {}, {}
    for _, p in ipairs(list) do
        local l = Norm(p.full or p.name)
        if p.b <= 3 and not low[l] then
            low[l] = { low = l, si = place[p], role = p.role, b = p.b, clash = p.clash }
            people[#people + 1] = low[l]
        end
        by[p] = low[l]
    end
    local taken, open, _, wait = Seats(people, key)
    if not taken then return nil end
    return by, { taken = taken, size = plan.size, open = open, wait = wait, plan = plan }
end

local function People()
    local list, age = GH.CalPanel.People(state.key)
    local g = Group()
    if not list then return nil, g end
    local hereMain, onMain = {}, {}
    for _, m in ipairs(g.list) do hereMain[MainKey(m.full)] = m.full end
    for full, e in pairs(GH.roster) do if e.online then onMain[MainKey(full)] = full end end
    local out, byLow = {}, {}
    local place = Places(list, SeatPlan())
    for _, p in ipairs(list) do
        if p.b <= 3 then
            local low = Norm(p.full or p.name)
            local e = GH.rosterLower[low]
            local q = { si = place[p], name = p.name, low = low, full = e and e.full or p.full or p.name, class = p.class or e and e.class, role = p.role, b = p.b,
                st = p.st, clash = p.clash, dc = p.dc, lvl = p.lvl or e and e.level }
            q.raw = e and e.raw or GH.Short(q.full)
            -- typed in on Discord and nobody in the guild has that name
            q.unknown = not e and p.dc and not g.by[low] or nil
            if e then q.online = e.online end
            local mk = MainKey(q.full)
            if not g.by[low] and hereMain[mk] then q.hereAs = hereMain[mk] end
            if q.online == false and onMain[mk] and onMain[mk]:lower() ~= low then q.altOn = onMain[mk] end
            if low == GH.Me():lower() then q.me = true end
            if not byLow[low] then
                byLow[low] = q
                q.kind, q.text, q.hex = Where(q, g)
                out[#out + 1] = q
            end
        end
    end
    local taken, open, plan, waiting = Seats(out)
    for _, q in ipairs(out) do q.on = Wanted(q, taken) end
    state.seats = taken and { taken = taken, open = open, size = plan.size, wait = waiting } or nil
    local RO = { T = 1, H = 2, M = 3, R = 4, F = 5 }
    table.sort(out, function(a, b)
        local ha, hb = a.kind == "here" and 1 or 0, b.kind == "here" and 1 or 0
        if ha ~= hb then return ha < hb end          -- who is still missing comes first
        if a.b ~= b.b then return a.b < b.b end
        if (a.wait or 0) ~= (b.wait or 0) then return (a.wait or 0) < (b.wait or 0) end   -- the waitlist, in order
        local ra, rb = RO[a.role] or 6, RO[b.role] or 6
        if ra ~= rb then return ra < rb end
        return a.low < b.low
    end)
    return out, g, age, byLow
end
R.People = People
function R.Info() return state.seats end   -- { taken, size, wait, open = { T, H, M, R, D } }; nil without raid teams

--------------------------------------------------------------------------------
-- Jobs: a list of things to do, a few per tick. The game may want a click for some of
-- them: then job.hold is set and the button carries on, one step per click.
--------------------------------------------------------------------------------
local inv, sort        -- the running jobs
local acting           -- job whose game call is running right now
local ticker
local Tick

local function Call(job, fn, ...)
    acting = job
    job.refused = nil
    local ok, err = pcall(fn, ...)
    -- "blocked" can arrive a moment after the call
    C_Timer.After(0.1, function() if acting == job then acting = nil end end)
    return ok and not job.refused, err
end

local function Blocked(addon, fn)
    if addon ~= "CysGuildHall" or not acting then return end
    fn = tostring(fn)
    if fn:find("Invite") or fn:find("ConvertToRaid") or fn:find("Subgroup") then
        acting.refused, acting.hold = true, true
        if acting.undo then acting.undo(); acting.undo = nil end
        Paint()
    end
end
GH.On("ADDON_ACTION_BLOCKED", Blocked)
GH.On("ADDON_ACTION_FORBIDDEN", Blocked)

local function Start()
    if not ticker then ticker = C_Timer.NewTicker(0.7, function() Tick(false) end) end
end
local function StopTicker()
    if ticker and not inv and not sort then ticker:Cancel(); ticker = nil end
end

local function EndInvite(text, bad)
    inv = nil
    StopTicker()
    Msg(text, bad)
    Paint()
end
local function EndSort(text, bad)
    sort = nil
    StopTicker()
    Msg(text, bad)
    Paint()
end

--------------------------------------------------------------------------------
-- Invites
--------------------------------------------------------------------------------
local function OpenInvites(g)
    local n = 0
    for low, r in pairs(res) do
        if r.s == "sent" and GetTime() - r.t <= ANSWER and not g.by[low] then n = n + 1 end
    end
    return n
end

local function InviteStep(click)
    local j = inv
    if not j or (j.hold and not click) then return end
    if InCombatLockdown() then Msg("Waiting for the fight to end.") return end
    local g = Group()
    if not g.invite then EndInvite("Only the leader or an assistant can invite.", true); return end
    for i = #j.q, 1, -1 do if g.by[j.q[i].low] then table.remove(j.q, i) end end
    if #j.q == 0 then
        EndInvite(("%d invited. Their answers show in the list."):format(j.sent))
        return
    end
    local open = OpenInvites(g)
    -- a party holds five: make it a raid as soon as someone is in it
    if not g.raid and g.n >= 2 and g.n + open + #j.q > PER then
        if g.lead and (not j.conv or GetTime() - j.conv > 2) then
            j.convN = (j.convN or 0) + 1
            if j.convN > 5 then EndInvite("The game won't make this a raid. Try Convert to raid in the raid window.", true); return end
            j.conv = GetTime()
            Call(j, C_PartyInfo.ConvertToRaid)
        end
        return
    end
    local room = math.min((g.raid and 40 or PER) - g.n - open, 4)
    if room <= 0 then
        Msg(g.raid and "The raid is full." or "Waiting for someone to join, then it becomes a raid and the rest go out.")
        if g.raid and g.n >= 40 then EndInvite("The raid is full: 40 players.", true) end
        return
    end
    for _ = 1, room do
        local p = table.remove(j.q, 1)
        if not p then break end
        res[p.low] = { s = "sent", t = GetTime(), p = p }
        j.sent = j.sent + 1
        j.undo = function()
            res[p.low] = nil
            j.sent = j.sent - 1
            table.insert(j.q, 1, p)
        end
        local ok, err = Call(j, C_PartyInfo.InviteUnit, p.dash and p.raw:gsub(" ", "-", 1) or p.raw)
        if j.hold and not ok then break end
        if not ok then
            res[p.low] = { s = "nofind", t = GetTime(), p = p }
            j.sent = j.sent - 1
            GH.Print(("could not invite %s: %s"):format(p.raw, tostring(err)))
        end
    end
    if inv and not j.hold then Msg(("Inviting... %d sent, %d to go."):format(j.sent, #j.q)) end
end

-- who the Invite button would invite now
local function Ready(list)
    local out = {}
    for _, p in ipairs(list or {}) do
        if p.on and not p.me and (p.kind == "ready" or p.kind == "again") then out[#out + 1] = p end
    end
    return out
end

function R.Invite(only)
    local list, g = People()
    if inv and not only then
        if inv.hold then Tick(true) else EndInvite("Stopped.") end
        return
    end
    if not g.invite then Msg("Only the leader or an assistant can invite.", true); return end
    local q = only and { only } or Ready(list)
    if #q == 0 then Msg("Nobody on the list is online and still missing."); return end
    if inv then
        table.insert(inv.q, 1, only)
    else
        inv = { q = q, sent = 0 }
        Start()
    end
    InviteStep(true)
    Paint()
end

-- the game's answers ("X declines your group invitation.")
local function Pattern(s)
    if type(s) ~= "string" then return nil end
    s = s:gsub("%%%d?%$?s", "\1"):gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("\1", "(.+)")
    return "^" .. s .. "$"
end
local ANSWERS = {
    { Pattern(ERR_DECLINE_GROUP_S), "declined" },
    { Pattern(ERR_ALREADY_IN_GROUP_S), "group" },
    { Pattern(ERR_BAD_PLAYER_NAME_S), "nofind" },
}
local function FindSent(name)
    local low = Norm(name)
    if res[low] then return low end
    local bare, hit = low:match("^[^%s%-]+")
    for k, r in pairs(res) do
        if r.s == "sent" and k:match("^[^%s%-]+") == bare then
            if hit then return nil end   -- two with this first name
            hit = k
        end
    end
    return hit
end
GH.On("CHAT_MSG_SYSTEM", function(text)
    if not next(res) or Secret(text) or type(text) ~= "string" then return end
    for i = 1, 3 do
        local a = ANSWERS[i]
        local name = a[1] and text:match(a[1])
        local low = name and FindSent(name)
        if low then
            local p = res[low].p
            if a[2] == "nofind" and p and not p.dash and p.raw:find(" ", 1, true) then
                -- some game calls want First-Last: one more try that way
                p.dash = true
                res[low] = nil
                if inv then table.insert(inv.q, 1, p) else inv = { q = { p }, sent = 0 }; Start() end
            else
                res[low] = { s = a[2], t = GetTime(), p = p }
            end
            if R.PaintSoon then R.PaintSoon() end
            return
        end
    end
end)

--------------------------------------------------------------------------------
-- The plan: g.raidPlan[event key] = { t, { full, full, ... }, { ... } } (groups 1-8)
--------------------------------------------------------------------------------
local function Plan(make)
    local gd = GH.Guild()
    if not gd or not state.key then return nil end
    gd.raidPlan = gd.raidPlan or {}
    local p = gd.raidPlan[state.key]
    if not p and make then
        for k, old in pairs(gd.raidPlan) do if (old.t or 0) < time() - 30 * 86400 then gd.raidPlan[k] = nil end end
        p = { t = time() }
        for i = 1, 8 do p[i] = {} end
        gd.raidPlan[state.key] = p
    end
    return p
end

local RANGED = { MAGE = true, WARLOCK = true, HUNTER = true, PRIEST = true }
local MELEE = { WARRIOR = true, ROGUE = true }
local function RoleFor(p, m)
    if p and p.role then return p.role end
    if m and m.role == "TANK" then return "T" elseif m and m.role == "HEALER" then return "H" end
    local c = p and p.class or m and m.class
    return RANGED[c] and "R" or MELEE[c] and "M" or "F"
end

-- everyone who needs a spot: ticked in the list, and whoever is in the raid
local function Members(list, g, byLow)
    local out, have = {}, {}
    for _, m in ipairs(g.raid and g.list or {}) do
        local low = m.full:lower()
        have[low] = true
        out[#out + 1] = { full = m.full, low = low, class = m.class, role = RoleFor(byLow and byLow[low], m), here = true }
    end
    for _, p in ipairs(list or {}) do
        if p.on and not have[p.low] and not p.hereAs and #out < 40 then
            have[p.low] = true
            out[#out + 1] = { full = p.full, low = p.low, class = p.class, role = RoleFor(p), here = p.kind == "here" }
        end
    end
    return out, have
end

-- tanks and healers spread over the groups, melee from group 1 up, ranged from the last one down
function R.Arrange(members)
    local k = math.max(1, math.ceil(#members / PER))
    local groups = {}
    for i = 1, 8 do groups[i] = {} end
    local by = { T = {}, H = {}, M = {}, R = {}, F = {} }
    for _, m in ipairs(members) do table.insert(by[m.role] or by.F, m) end
    for _, l in pairs(by) do table.sort(l, function(a, b) return a.low < b.low end) end
    -- shaman healers first: they land with the melee
    table.sort(by.H, function(a, b)
        local sa, sb = a.class == "SHAMAN", b.class == "SHAMAN"
        if sa ~= sb then return sa end
        return a.low < b.low
    end)
    local function Spread(l)
        local g = 1
        for _, m in ipairs(l) do
            while #groups[g] >= PER do g = g % k + 1 end
            table.insert(groups[g], m.full)
            g = g % k + 1
        end
    end
    local function Fill(l, from, to, step)
        local g = from
        for _, m in ipairs(l) do
            while #groups[g] >= PER and g ~= to do g = g + step end
            table.insert(groups[g], m.full)
        end
    end
    Spread(by.T)
    Spread(by.H)
    Fill(by.M, 1, k, 1)
    Fill(by.R, k, 1, -1)
    Fill(by.F, 1, k, 1)
    return groups
end

-- keep a plan in step with the list: people who dropped out leave it, new ones take the first free spot
local function SyncPlan(members, have)
    local p = Plan()
    if not p then return nil end
    local placed = {}
    for i = 1, 8 do
        for s = #p[i], 1, -1 do
            local low = p[i][s]:lower()
            if not have[low] or placed[low] then table.remove(p[i], s) else placed[low] = true end
        end
    end
    for _, m in ipairs(members) do
        if not placed[m.low] then
            for i = 1, 8 do
                if #p[i] < PER then table.insert(p[i], m.full); break end
            end
        end
    end
    return p
end

function R.Suggest()
    local list, g, _, byLow = People()
    local members = Members(list, g, byLow)
    if #members == 0 then Msg("Nobody to put in groups yet."); return end
    local p = Plan(true)
    local groups = R.Arrange(members)
    for i = 1, 8 do p[i] = groups[i] end
    state.pick = nil
    Msg("Click a name, then a spot or another name, to change the groups. Dragging works too.")
    Paint()
end

local function Find(p, full)
    for i = 1, 8 do for s, f in ipairs(p[i]) do if f == full then return i, s end end end
end

-- move a player to a group, or swap with another player
function R.Move(full, group, other)
    local p = Plan()
    local i, s = nil, nil
    if p then i, s = Find(p, full) end
    if not i then return end
    if other and other ~= full then
        local i2, s2 = Find(p, other)
        if i2 then p[i][s], p[i2][s2] = other, full end
    elseif group ~= i then
        if #p[group] >= PER then Msg("Group " .. group .. " is full. Pick a player in it to swap."); return end
        table.remove(p[i], s)
        table.insert(p[group], full)
    end
end

--------------------------------------------------------------------------------
-- Sorting the raid into the plan: one move, wait for the roster, next move
--------------------------------------------------------------------------------
-- the next move for raid members where = { full, id, sub } and want[full] = group
function R.NextMove(list, want, tries)
    local count = { 0, 0, 0, 0, 0, 0, 0, 0 }
    for _, m in ipairs(list) do if m.sub then count[m.sub] = count[m.sub] + 1 end end
    local left = 0
    for _, m in ipairs(list) do
        local to = want[m.full]
        if to and m.sub ~= to then
            left = left + 1
            if (tries[m.full] or 0) < TRIES then
                if count[to] < PER then return "move", m, to end
                local swap
                for _, o in ipairs(list) do
                    if o.sub == to and want[o.full] ~= to and (tries[o.full] or 0) < TRIES then
                        if want[o.full] == m.sub then swap = o; break end
                        swap = swap or o
                    end
                end
                if swap then return "swap", m, swap end
            end
        end
    end
    return nil, left
end

local function Want()
    local p, out = Plan(), {}
    for i = 1, p and 8 or 0 do for _, f in ipairs(p[i]) do out[f] = i end end
    return out
end

local function Layout(g)
    local t = {}
    for _, m in ipairs(g.list) do t[#t + 1] = m.full .. (m.sub or 0) end
    table.sort(t)
    return table.concat(t, ",")
end

local function SortStep(click)
    local j = sort
    if not j or (j.hold and not click) then return end
    if InCombatLockdown() then Msg("Waiting for the fight to end.") return end
    local g = Group()
    if not g.raid then EndSort("You're not in a raid any more.", true); return end
    if not g.move then EndSort("Only the leader or an assistant can move players.", true); return end
    if g.locked then return end
    -- wait for the last move to show in the roster (two seconds at most)
    if j.was and Layout(g) == j.was and GetTime() - j.at < 2 then return end
    j.was = nil
    local act, a, b = R.NextMove(g.list, Want(), j.tries)
    if not act then
        if a == 0 then EndSort(j.n == 0 and "The raid is already sorted." or ("Sorted: %d moves."):format(j.n))
        else
            local names = {}
            local want = Want()
            for _, m in ipairs(g.list) do if want[m.full] and want[m.full] ~= m.sub then names[#names + 1] = First(m.full) end end
            EndSort("Could not move " .. table.concat(names, ", ") .. ".", true)
        end
        return
    end
    j.was, j.at, j.n = Layout(g), GetTime(), j.n + 1
    j.tries[a.full] = (j.tries[a.full] or 0) + 1
    j.undo = function() j.was, j.n = nil, j.n - 1; j.tries[a.full] = j.tries[a.full] - 1 end
    if act == "move" then Call(j, SetRaidSubgroup, a.id, b) else Call(j, SwapRaidSubgroup, a.id, b.id) end
    if not j.hold then Msg("Sorting the raid... " .. j.n .. (j.n == 1 and " move." or " moves.")) end
end

function R.Sort()
    if sort then
        if sort.hold then Tick(true) else EndSort("Stopped.") end
        return
    end
    local g = Group()
    if not g.raid then Msg("Groups can be sorted once you're in a raid."); return end
    if not g.move then Msg("Only the leader or an assistant can move players.", true); return end
    if not Plan() then R.Suggest() end
    sort = { n = 0, tries = {} }
    Start()
    SortStep(true)
    Paint()
end

function Tick(click)
    InviteStep(click)
    SortStep(click)
    Paint()
end

--------------------------------------------------------------------------------
-- Page
--------------------------------------------------------------------------------
local soon
function R.PaintSoon()
    if soon or not panel or not panel:IsShown() then return end
    soon = true
    C_Timer.After(0.2, function() soon = nil; Paint() end)
end

local STAR = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:11:11|t "

-- "9 of 10 seats taken. Still open: 1 healer. 2 on the waitlist."
local function SeatLine()
    local s = state.seats
    if not s then return "" end
    local need = {}
    for _, o in ipairs({ { "T", "tank", "tanks" }, { "H", "healer", "healers" }, { "M", "melee", "melee" }, { "R", "ranged", "ranged" }, { "D", "any damage", "any damage" } }) do
        local n = s.open[o[1]]
        if n > 0 then need[#need + 1] = n .. " " .. (n == 1 and o[2] or o[3]) end
    end
    return ("%d of %d seats taken."):format(s.taken, s.size) .. (#need > 0 and " Still open: " .. table.concat(need, ", ") .. "." or "")
        .. (s.wait > 0 and " " .. s.wait .. " on the waitlist." or "")
end

local function PaintRow(r, p)
    r.data = p
    r:SetShown(p ~= nil)
    if not p then return end
    local C = GH.CalPanel
    r.mark:SetShown(p.on)
    r.fill:SetShown(p.on)
    C.SetClassIcon(r.cls, p.class)
    C.SetRoleIcon(r.role, p.role)
    r.name:SetText((p.core and STAR or "") .. (p.clash and "|cfff0a04b!|r " or "") .. GH.Short(p.full) .. (p.wait and "  |cffd6c49ewait " .. p.wait .. "|r" or "") .. (p.held and "  |cffffd100held|r" or p.b == 2 and "  |cffffd100maybe|r" or p.b == 3 and "  |cffffd100standby|r" or ""))
    r.name:SetTextColor(C.NameColor(p))
    r.where:SetText("|cff" .. p.hex .. p.text .. "|r")
    r:SetAlpha(p.on and 1 or 0.55)
    local can = not p.me and (p.kind == "ready" or p.kind == "again" or p.kind == "no")
    r.inv:SetShown(can)
    r.inv:SetLabel(p.kind == "ready" and "Invite" or "Again")
    r.where:ClearAllPoints()
    if can then r.where:SetPoint("RIGHT", r.inv, "LEFT", -6, 0) else r.where:SetPoint("RIGHT", -6, 0) end
end

local function PaintGroups(members, plan, g)
    local info = {}
    for _, m in ipairs(members) do info[m.full] = m end
    local most = math.max(2, math.min(8, math.ceil(#members / PER) + 1))
    for i = 1, plan and 8 or 0 do if #plan[i] > 0 then most = math.max(most, i) end end
    if state.pick and not info[state.pick] then state.pick = nil end
    for i, b in ipairs(panel.boxes) do
        b:SetShown(plan ~= nil and i <= most)
        if plan and i <= most then
            b.title:SetText(("Group %d  |cffd6c49e%d|r"):format(i, #plan[i]))
            for s, slot in ipairs(b.slots) do
                local full = plan[i][s]
                slot.full = full
                local m = full and info[full]
                slot.sel:SetShown(full ~= nil and full == state.pick)
                if m then
                    GH.CalPanel.SetRoleIcon(slot.role, m.role)
                    slot.name:SetText(GH.Short(full))
                    slot.name:SetTextColor(GH.CalPanel.NameColor(m))
                    slot:SetAlpha((m.here or not g.raid) and 1 or 0.5)
                else
                    slot.role:Hide()
                    slot.name:SetText("")
                    slot:SetAlpha(1)
                end
            end
        end
    end
    panel.noPlan:SetShown(plan == nil)
end

function Paint()
    if not panel or not panel:IsShown() then return end
    local C = GH.CalPanel
    local ev = Event()
    if not ev then
        local up = C.Upcoming()
        state.key = nil
        for _, e in ipairs(up) do if e.key == C.Picked() then ev = e end end
        for _, e in ipairs(up) do if not ev and e.type == 0 then ev = e end end
        ev = ev or up[1]
        state.key = ev and ev.key
    end
    panel.event:Refresh()
    panel.who:Refresh()
    local list, g, age, byLow = People()
    if ev and (not list or age > 60) and not state.loading then
        -- read the sign-ups (again) in the background
        if C.Load(ev) then
            state.loading = true
            C_Timer.After(5, function() state.loading = nil; R.PaintSoon() end)
        end
    end
    local n = list and #list or 0
    state.max = math.max(0, n - ROWS)
    state.off = math.min(state.off, state.max)
    for i, r in ipairs(panel.rows) do PaintRow(r, list and list[state.off + i]) end
    panel.sb:Update(state.off, state.max, ROWS, n)
    local here, on, alts = 0, 0, 0
    for _, p in ipairs(list or {}) do
        if p.on then
            on = on + 1
            if p.kind == "here" then here = here + 1 end
        end
    end
    panel.head:SetText(list and ("Invite list  |cffd6c49e%d of %d here|r"):format(here, on) or "Invite list")
    panel.empty:SetText(not ev and "No raid coming up.\nAdd one on the Calendar view first."
        or not list and (CalendarFrame and CalendarFrame:IsShown() and "Close the game's calendar to read the sign-ups." or "Reading the sign-ups...")
        or n == 0 and "Nobody has signed up yet." or "")
    -- Discord sign-ups come in at login / reload only
    local disc = ev and D.Discord(ev.key)
    panel.disc:SetShown(disc and true or false)
    if disc then
        local t = tonumber(_G.CysGuildHall_DiscordTime)
        panel.disc.text:SetText(t and ("Discord sign-ups as of " .. date("%a %I:%M %p", t):gsub(" 0", " ")) or "Discord sign-ups from your last reload")
    end
    local ready = #Ready(list)
    panel.inv:SetLabel(inv and (inv.hold and "Continue" or "Stop") or ready > 0 and "Invite " .. ready or "Invite")
    panel.inv:SetActive(inv ~= nil or ready > 0)
    local members, have = Members(list, g, byLow)
    -- before the list is read a saved plan would lose everyone
    local plan = list and SyncPlan(members, have) or nil
    PaintGroups(list and members or {}, plan, g)
    panel.sort:SetLabel(sort and (sort.hold and "Continue" or "Stop") or "Sort the raid")
    panel.sort:SetActive(sort ~= nil or (g.raid and g.move) or false)
    panel.sug:SetActive(#members > 0 and not sort)
    if not panel.said then
        panel.msg:SetText(SeatLine())
        panel.msg:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
    end
    if (inv and inv.hold) or (sort and sort.hold) then Msg("The game wants a click for each step: press Continue.") end
end
R.Paint = function() Paint() end

function R.Open(key)
    state.key, state.off, state.pick = key, 0, nil
    if GH.Window and GH.Window.Open then GH.Window.Open(nil, "invite") end
    Paint()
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

local function RowTip(s)
    s.hl:Show()
    local p = s.data
    if not p then return end
    local C = GH.CalPanel
    GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
    GameTooltip:SetText(GH.Short(p.full), C.NameColor(p))
    if p.lvl and p.lvl > 0 then GameTooltip:AddLine("Level " .. p.lvl, 1, 1, 1) end
    GameTooltip:AddLine(p.dc and "Signed up on Discord" or C.StatusOf(p), 0.84, 0.77, 0.62)
    if p.core then GameTooltip:AddLine("Core raider: seated first", 1, 0.82, 0) end
    if p.held then GameTooltip:AddLine("Tentative: the seat is held until 24 hours before the raid.", 1, 0.82, 0, true) end
    if p.wait then GameTooltip:AddLine(("Number %d on the waitlist: %s."):format(p.wait, p.why), 1, 0.82, 0, true) end
    if p.clash then GameTooltip:AddLine("Different answer on Discord: " .. C.ClashText(p) .. ". The calendar doesn't say which is newer.", 0.94, 0.63, 0.29, true) end
    if p.unknown then GameTooltip:AddLine("This name was typed in on Discord and nobody in the guild has it. Ask who it is, then invite them by hand.", 1, 0.38, 0.38, true) end
    if p.kind == "alt" then GameTooltip:AddLine("Online on another character: " .. GH.Short(p.altOn), 0.94, 0.63, 0.29, true) end
    GameTooltip:AddLine(p.on and "Click to leave them out." or "Click to put them on the invite list.", 0.6, 0.56, 0.47)
    GameTooltip:Show()
end

local function BuildRow(box, i)
    local T = S.T()
    local r = CreateFrame("Button", nil, box)
    r:SetHeight(ROW_H)
    r:SetPoint("TOPLEFT", 1, -2 - (i - 1) * ROW_H)
    r:SetPoint("RIGHT", box, "RIGHT", -12, 0)
    r.hl = S.Tex(r, "BACKGROUND", T.cardHover)
    r.hl:SetAllPoints()
    r.hl:Hide()
    local tick = CreateFrame("Frame", nil, r)
    tick:SetSize(12, 12)
    tick:SetPoint("LEFT", 6, 0)
    S.Tex(tick, "BACKGROUND", T.bg):SetAllPoints()
    S.Border(tick, T.border)
    r.fill = S.Tex(tick, "BACKGROUND", { T.brand[1], T.brand[2], T.brand[3], 0.16 }, 1)
    r.fill:SetPoint("TOPLEFT", 1, -1)
    r.fill:SetPoint("BOTTOMRIGHT", -1, 1)
    r.mark = tick:CreateTexture(nil, "ARTWORK")
    r.mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    r.mark:SetSize(17, 17)
    r.mark:SetPoint("CENTER", 1, 1)
    r.mark:SetVertexColor(T.glow[1], T.glow[2], T.glow[3])
    r.role = r:CreateTexture(nil, "ARTWORK")
    r.role:SetSize(14, 14)
    r.role:SetPoint("LEFT", 25, 0)
    r.cls = r:CreateTexture(nil, "ARTWORK")
    r.cls:SetSize(14, 14)
    r.cls:SetPoint("LEFT", 43, 0)
    r.inv = S.Button(r, 46, 17, "Invite")
    r.inv:SetPoint("RIGHT", -4, 0)
    r.inv:SetScript("OnClick", function() if r.data then R.Invite(r.data) end end)
    r.where = S.Text(r, 11, SOFT, "RIGHT")
    r.where:SetWordWrap(false)
    r.name = S.Text(r, 12, T.text)
    r.name:SetPoint("LEFT", 62, 0)
    r.name:SetPoint("RIGHT", r.where, "LEFT", -6, 0)
    r.name:SetWordWrap(false)
    r:SetScript("OnClick", function(s)
        local p = s.data
        if not p or not state.key then return end
        picks[state.key] = picks[state.key] or {}
        picks[state.key][p.low] = not p.on
        Paint()
        if s:IsMouseOver() then RowTip(s) end
    end)
    r:SetScript("OnEnter", RowTip)
    r:SetScript("OnLeave", function(s) s.hl:Hide(); GameTooltip:Hide() end)
    return r
end

-- a name was clicked or dropped somewhere: pick it, move it, or swap
local function Use(group, full)
    if sort then return end
    if not state.pick then
        state.pick = full
    else
        local who = state.pick
        state.pick = nil
        if full ~= who then R.Move(who, group, full) end
    end
    Paint()
end

local function DropAt()
    for i, b in ipairs(panel.boxes) do
        if b:IsShown() and b:IsMouseOver() then
            for _, s in ipairs(b.slots) do if s:IsMouseOver() then return i, s.full end end
            return i
        end
    end
end

local function BuildBox(i)
    local T = S.T()
    local W, H = 183, 22 + PER * SLOT_H
    local b = CreateFrame("Button", nil, panel.right)
    b:SetSize(W, H)
    b:SetPoint("TOPLEFT", 8 + ((i - 1) % 2) * (W + 6), -36 - math.floor((i - 1) / 2) * (H + 5))
    S.Tex(b, "BACKGROUND", T.bg):SetAllPoints()
    b.edges = S.Border(b, T.line)
    b.title = S.Text(b, 10, T.accent)
    b.title:SetPoint("TOPLEFT", 6, -4)
    b:SetScript("OnClick", function() if state.pick then Use(i, nil) end end)
    b.slots = {}
    for s = 1, PER do
        local t = CreateFrame("Button", nil, b)
        t:SetSize(W - 4, SLOT_H)
        t:SetPoint("TOPLEFT", 2, -18 - (s - 1) * SLOT_H)
        t.hl = S.Tex(t, "BACKGROUND", T.cardHover)
        t.hl:SetAllPoints()
        t.hl:Hide()
        t.sel = S.Tex(t, "BACKGROUND", T.selected, 1)
        t.sel:SetAllPoints()
        t.sel:Hide()
        t.role = t:CreateTexture(nil, "ARTWORK")
        t.role:SetSize(12, 12)
        t.role:SetPoint("LEFT", 4, 0)
        t.name = S.Text(t, 11, T.text)
        t.name:SetPoint("LEFT", 20, 0)
        t.name:SetPoint("RIGHT", -2, 0)
        t.name:SetWordWrap(false)
        t:SetScript("OnClick", function(f) if f.full or state.pick then Use(i, f.full) end end)
        t:SetScript("OnEnter", function(f) if f.full or state.pick then f.hl:Show() end end)
        t:SetScript("OnLeave", function(f) f.hl:Hide() end)
        t:RegisterForDrag("LeftButton")
        t:SetScript("OnDragStart", function(f)
            if not f.full or sort then return end
            state.pick, state.drag = f.full, true
            Paint()
        end)
        t:SetScript("OnDragStop", function()
            if not state.drag then return end
            state.drag = nil
            local group, full = DropAt()
            if group then Use(group, full) else state.pick = nil; Paint() end
        end)
        b.slots[s] = t
    end
    return b
end

function R.Build(frame)
    local T = S.T()
    panel = CreateFrame("Frame", nil, frame)
    panel:SetPoint("TOPLEFT", frame.body, "TOPLEFT", 2, 0)
    panel:SetPoint("BOTTOMRIGHT", frame.body, "BOTTOMRIGHT", -2, 2)
    panel:SetFrameLevel(frame:GetFrameLevel() + 30)
    panel:EnableMouse(true)
    S.Tex(panel, "BACKGROUND", { T.bg[1], T.bg[2], T.bg[3], 1 }):SetAllPoints()
    panel:Hide()
    panel:SetScript("OnShow", function()
        Msg("")
        Paint()
        -- people log in, sign up and answer while this is open
        if not panel.tick then panel.tick = C_Timer.NewTicker(5, function() if panel:IsShown() then Paint() end end) end
    end)
    panel:SetScript("OnHide", function()
        if panel.tick then panel.tick:Cancel(); panel.tick = nil end
        state.pick, state.drag = nil, nil
    end)

    panel.event = S.Dropdown(panel, 226, 22, function()
        local items = {}
        for _, e in ipairs(GH.CalPanel.Upcoming()) do items[#items + 1] = { e.key, e.title .. "  |cffd6c49e" .. GH.CalPanel.WhenText(e.t) .. "|r" } end
        return items
    end, function() return state.key end, function(v)
        state.key, state.off, state.pick = v, 0, nil
        Msg("")
        Paint()
    end)
    panel.event.placeholder = "No raid coming up"
    panel.event:SetPoint("TOPLEFT", 10, -8)
    panel.who = S.Dropdown(panel, 146, 22, function() return SeatPlan() and WHO_SEATS or WHO end, WhoMode, function(v)
        GH.db.settings.invWho = v
        if state.key then picks[state.key] = nil end
        Paint()
    end)
    panel.who:SetPoint("LEFT", panel.event, "RIGHT", 6, 0)
    Tip(panel.who, "Who to tick", "Sets the ticks in the list below. Click a name to change one. With raid teams set up, seats go to core raiders first (a tentative one's seat is held until 24 hours before the raid), then the tanks and healers still needed, then damage (melee and ranged apart when the event says how many of each). Taking the tick off someone gives the seat to the next in line.")

    panel.head = S.Heading(panel, "Invite list")
    panel.head:SetPoint("TOPLEFT", 17, -40)
    local box = S.Panel(panel, T.field)
    box:SetPoint("TOPLEFT", 10, -58)
    box:SetSize(378, ROWS * ROW_H + 4)
    box:EnableMouseWheel(true)
    box:SetScript("OnMouseWheel", function(_, d)
        state.off = math.max(0, math.min(state.max or 0, state.off - d))
        Paint()
    end)
    panel.sb = S.ScrollBar(box, function(off) state.off = off; Paint() end)
    panel.sb:SetPoint("TOPRIGHT", -2, -3)
    panel.sb:SetPoint("BOTTOMRIGHT", -2, 3)
    panel.empty = S.Text(box, 12, SOFT, "CENTER")
    panel.empty:SetPoint("CENTER")
    panel.empty:SetWidth(300)
    panel.rows = {}
    for i = 1, ROWS do panel.rows[i] = BuildRow(box, i) end

    -- Discord: the poster's file is read by the game at login / reload only
    local disc = CreateFrame("Frame", nil, panel)
    disc:SetPoint("TOPRIGHT", box, "TOPRIGHT", 0, 21)
    disc:SetSize(250, 18)
    disc.btn = S.Button(disc, 50, 17, "Reload")
    disc.btn:SetPoint("RIGHT")
    disc.btn:SetScript("OnClick", function() ReloadUI() end)
    Tip(disc.btn, "Get newer Discord sign-ups", "The game only reads them when it loads. The Discord poster on this PC fetches them every two minutes.")
    disc.text = S.Text(disc, 10, SOFT, "RIGHT")
    disc.text:SetPoint("RIGHT", disc.btn, "LEFT", -6, 0)
    disc:Hide()
    panel.disc = disc

    panel.inv = S.Primary(S.Button(panel, 96, 26, "Invite"))
    panel.inv:SetPoint("BOTTOMLEFT", 10, 10)
    panel.inv:SetScript("OnClick", function() R.Invite() end)
    Tip(panel.inv, "Invite the raid", "Everyone ticked who is online and not here yet. The group turns into a raid by itself when it needs to.")
    panel.msg = S.Text(panel, 11, SOFT)
    panel.msg:SetPoint("LEFT", panel.inv, "RIGHT", 10, 0)
    panel.msg:SetWidth(268)
    if panel.msg.SetMaxLines then panel.msg:SetMaxLines(2) end

    local right = S.Panel(panel, T.field)
    right:SetPoint("TOPLEFT", 398, -10)
    right:SetPoint("BOTTOMRIGHT", -10, 10)
    panel.right = right
    local h = S.Heading(right, "Groups")
    h:SetPoint("TOPLEFT", 18, -12)
    panel.sort = S.Primary(S.Button(right, 100, 22, "Sort the raid"))
    panel.sort:SetPoint("TOPRIGHT", -8, -7)
    panel.sort:SetScript("OnClick", function() R.Sort() end)
    Tip(panel.sort, "Sort the raid", "Moves everyone in the raid to the group shown here. Out of combat, leader or assistant.")
    panel.sug = S.Button(right, 100, 22, "Suggest groups")
    panel.sug:SetPoint("RIGHT", panel.sort, "LEFT", -6, 0)
    panel.sug:SetScript("OnClick", function() R.Suggest() end)
    Tip(panel.sug, "Suggest groups", "Tanks and healers spread out, melee together, ranged together. Replaces the groups below; change them as you like after that.")
    panel.noPlan = S.Text(right, 12, SOFT, "CENTER")
    panel.noPlan:SetPoint("CENTER")
    panel.noPlan:SetWidth(280)
    panel.noPlan:SetText("Suggest groups puts everyone ticked on the left into groups. You can change them before anyone is moved.")
    panel.boxes = {}
    for i = 1, 8 do panel.boxes[i] = BuildBox(i) end
    return panel
end

GH.On("GROUP_ROSTER_UPDATE", function() R.PaintSoon() end)
GH.Listen("ROSTER", function() R.PaintSoon() end)
GH.Listen("CALREAD", function() R.PaintSoon() end)
