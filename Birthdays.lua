--------------------------------------------------------------------------------
-- Cys's Guild Hall - birthdays
-- Day and month only, never a year. You set your own; officers can fill in members who don't
-- run Guild Hall. What a player sets (or removes) always beats what an officer entered.
--   g.bday[name] = { r = revision, d = month * 100 + day (0 = removed), by = officer or nil = their own }
--   g.bdaySaid   = { day = yyyymmdd, [name] = true }: already announced in guild chat today
-- Messages (1.10.0+, older versions skip them; hello "*Z=newest revision", "*Zn=how many"):
--   M~name:rev:day:officer;...   (rev and day base 36)
--   Z~yyyymmdd~name;name         announced
-- On the day one line goes to guild chat, from one player who has the switch on (off by default).
--------------------------------------------------------------------------------
local GH = CysGuildHall
local B = {}
GH.Birthdays = B

local FROM = 9          -- realm time: no announcement before this hour, so people are there to see it
local SETTLE = 40       -- seconds after login: others first tell us what was announced already
local MAX_MSG = 240

B.ICON = "Interface\\Icons\\INV_Misc_Gift_01"
B.MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }
local LEN = { 31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }

function B.DaysIn(m) return LEN[m] or 31 end
function B.Valid(d)
    if type(d) ~= "number" or d ~= math.floor(d) then return false end
    local m, day = math.floor(d / 100), d % 100
    return LEN[m] ~= nil and day >= 1 and day <= LEN[m]
end
function B.Text(d) return B.MONTHS[math.floor(d / 100)] .. " " .. d % 100 end

local function Now() return C_DateAndTime.GetCurrentCalendarTime() end
local function DayKey(t) return t.year * 10000 + t.month * 100 + t.monthDay end
local function Leap(y) return y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0) end
-- February 29 is on the 28th in other years
function B.In(d, year) return d == 229 and not Leap(year) and 228 or d end

-- Realm time minus UTC in seconds (time zones go by quarter hours)
function B.Zone()
    local t, u = Now(), date("!*t", GetServerTime())
    local a = time({ year = t.year, month = t.month, day = t.monthDay, hour = t.hour, min = t.minute, sec = 0, isdst = false })
    local b = time({ year = u.year, month = u.month, day = u.day, hour = u.hour, min = u.min, sec = 0, isdst = false })
    return math.floor((a - b) / 900 + 0.5) * 900
end

-- Days until the next one, 0 = today
function B.Days(d)
    local t = Now()
    local year = t.year
    if B.In(d, year) < t.month * 100 + t.monthDay then year = year + 1 end
    local x = B.In(d, year)
    local a = time({ year = t.year, month = t.month, day = t.monthDay, hour = 12 })
    local b = time({ year = year, month = math.floor(x / 100), day = x % 100, hour = 12 })
    return math.floor((b - a) / 86400 + 0.5)
end
function B.When(days)
    return days == 0 and "|cffe8b54aToday|r" or days == 1 and "Tomorrow" or ("in %d days"):format(days)
end

local function Store()
    local g = GH.Guild()
    if not g then return nil end
    g.bday = g.bday or {}
    return g.bday, g
end
local function Player(full) return GH.MainOfAny(full) or GH.RosterName(full) end

-- members only, and an officer's entry only while that officer still is one
local function Live(name, e)
    return GH.RosterEntry(name) ~= nil and (not e.by or GH.MemberIsOfficer(e.by))
end
local function Beats(a, b)
    if not b then return true end
    if (a.by == nil) ~= (b.by == nil) then return a.by == nil end
    return (a.r or 0) > (b.r or 0)
end

--------------------------------------------------------------------------------
-- One entry per player (their characters count as one)
--------------------------------------------------------------------------------
local index
local function Forget() index = nil end
GH.Listen("ROSTER", Forget)
GH.Listen("ALTS", Forget)

local function Index()
    if index then return index end
    local out = {}
    for name, e in pairs(Store() or {}) do
        if Live(name, e) then
            local who = Player(name)
            if Beats(e, out[who]) then out[who] = e end
        end
    end
    if GH.rosterCount > 0 then index = out end
    return out
end

-- The player's entry, or nil: day, officer who set it, and whether they removed it themselves
function B.Of(full)
    local e = full and Index()[Player(full)]
    if not e then return nil end
    if e.d == 0 then return nil, nil, e.by == nil end
    return e.d, e.by
end

-- Everyone, the next one first: { who, d, by, days }
function B.List()
    local out = {}
    for who, e in pairs(Index()) do
        if e.d ~= 0 then out[#out + 1] = { who = who, d = e.d, by = e.by, days = B.Days(e.d) } end
    end
    table.sort(out, function(a, b)
        if a.days ~= b.days then return a.days < b.days end
        return a.who < b.who
    end)
    return out
end
function B.Today()
    local out = {}
    for _, x in ipairs(B.List()) do if x.days == 0 then out[#out + 1] = x end end
    return out
end
-- Whose birthday falls on a date (the calendar)
function B.On(year, month, day)
    local out = {}
    for who, e in pairs(Index()) do
        if e.d ~= 0 and B.In(e.d, year) == month * 100 + day then out[#out + 1] = who end
    end
    table.sort(out)
    return out
end

--------------------------------------------------------------------------------
-- Setting one: d = month * 100 + day, or 0 to remove
--------------------------------------------------------------------------------
local Send, Soon
local function Changed()
    Forget()
    GH.Fire("BDAY")
    Soon()
end

local function Put(name, d, by)
    local s = Store()
    local old = Index()[Player(name)]
    s[name] = { r = math.max(GetServerTime(), (old and old.r or 0) + 1, (s[name] and s[name].r or 0) + 1), d = d, by = by }
    Changed()
    Send({ [name] = s[name] })
end

function B.SetMine(d)
    if not Store() then return nil, "You are not in a guild." end
    if GH.rosterCount == 0 then return nil, "The guild roster isn't read yet. Try again in a moment." end
    if d ~= 0 and not B.Valid(d) then return nil, "Pick a month and a day." end
    Put(GH.MyMain(), d)
    return true
end

function B.SetFor(full, d)
    if not Store() then return nil, "You are not in a guild." end
    if not GH.IsOfficer() then return nil, "Only officers can do that." end
    if d ~= 0 and not B.Valid(d) then return nil, "Pick a month and a day." end
    if Player(full) == Player(GH.Me()) then return B.SetMine(d) end
    local e = Index()[Player(full)]
    if e and not e.by then
        return nil, GH.Short(Player(full)) .. (e.d == 0 and " doesn't want theirs listed." or " set their own.")
    end
    Put(Player(full), d, GH.Me())
    return true
end

--------------------------------------------------------------------------------
-- Sync
--------------------------------------------------------------------------------
local heard = {}      -- [name] = newest revision somebody sent: no need to send it again

function Send(list, check)
    if not GH.Comm then return end
    local names, cur = {}, ""
    for name in pairs(list) do names[#names + 1] = name end
    table.sort(names)
    local function Out()
        if cur ~= "" then GH.Comm.Push("M~" .. cur, check) end
        cur = ""
    end
    for _, name in ipairs(names) do
        local e = list[name]
        local s = ("%s:%s:%s:%s"):format(name, GH.To36(e.r), GH.To36(e.d), e.by or "")
        if #cur + #s + 1 > MAX_MSG then Out() end
        cur = cur == "" and s or cur .. ";" .. s
    end
    Out()
end

local function Newest()
    local rev, n = 0, 0
    for name, e in pairs(Store() or {}) do
        if Live(name, e) then rev, n = math.max(rev, e.r or 0), n + 1 end
    end
    return rev, n
end

function B.HelloItems(items)
    local rev, n = Newest()
    items[#items + 1] = "*Z=" .. GH.To36(rev)
    items[#items + 1] = "*Zn=" .. GH.To36(n)
end

local function SaidToday()
    local _, g = Store()
    if not g then return nil end
    local day = DayKey(Now())
    if not g.bdaySaid or g.bdaySaid.day ~= day then g.bdaySaid = { day = day } end
    return g.bdaySaid
end
local function PushSaid(names)
    local cur = ""
    local head = "Z~" .. DayKey(Now()) .. "~"
    for _, name in ipairs(names) do
        if cur ~= "" and #head + #cur + #name + 1 > MAX_MSG then GH.Comm.Push(head .. cur); cur = "" end
        cur = cur == "" and name or cur .. ";" .. name
    end
    if cur ~= "" then GH.Comm.Push(head .. cur) end
end

local saidTimer
function B.Answer(theirs)
    if not theirs["*Z"] then return end
    local rev, n = Newest()
    local since = theirs["*Z"]
    -- they have the newest one but fewer of them: something was missed, send them all
    if rev <= since and n > (theirs["*Zn"] or 0) then since = -1 end
    if rev > since then
        heard = {}
        C_Timer.After(3 + math.random() * 9, function()
            local list = {}
            for name, e in pairs(Store() or {}) do
                if Live(name, e) and (e.r or 0) > since and (heard[name] or -1) < (e.r or 0) then list[name] = e end
            end
            Send(list)
        end)
    end
    -- who was announced today, so nobody says it twice
    if not saidTimer then
        saidTimer = C_Timer.NewTimer(1 + math.random() * 6, function()
            saidTimer = nil
            local names = {}
            for name in pairs(SaidToday() or {}) do if name ~= "day" then names[#names + 1] = name end end
            table.sort(names)
            PushSaid(names)
        end)
    end
end

-- A guildmate added theirs: one pop-up, a few seconds later so several at once (login) share it
local added, addTimer = {}, nil
local function TellAdded()
    addTimer = nil
    local list, me = {}, Player(GH.Me())
    for who in pairs(added) do
        local d, by = B.Of(who)
        if d and who ~= me then list[#list + 1] = { who = who, d = d, by = by } end
    end
    added = {}
    if #list == 0 or not GH.Toast then return end
    table.sort(list, function(a, b) return a.who < b.who end)
    local text
    if #list == 1 then
        local x = list[1]
        text = x.by and ("|cffffd100%s|r added |cffffd100%s|r's birthday: %s."):format(GH.Short(x.by), GH.Short(x.who), B.Text(x.d))
            or ("|cffffd100%s|r added their birthday: %s."):format(GH.Short(x.who), B.Text(x.d))
    else
        local n = {}
        for i = 1, math.min(3, #list) do n[i] = GH.Short(list[i].who) end
        text = ("|cffffd100%d new birthdays|r in Guild Hall: %s%s."):format(#list, table.concat(n, ", "), #list > 3 and (" and %d more"):format(#list - 3) or "")
    end
    GH.Toast.Add(text, B.ICON, nil, function() if GH.Window then GH.Window.Open(nil, "birthdays") end end)
end
local function Added(name)
    added[Player(name)] = true
    if not addTimer then addTimer = C_Timer.NewTimer(4, TellAdded) end
end

function B.Receive(text)
    local s = Store()
    if not s then return end
    local changed
    for nm, rev, d, by in text:sub(3):gmatch("([^:;]+):(%w+):(%w+):([^:;]*)") do
        rev, d = GH.From36(rev), GH.From36(d)
        local name = GH.Canon(nm)
        if rev and d and (d == 0 or B.Valid(d)) and rev < GetServerTime() + 86400 then
            local e = { r = rev, d = d, by = by ~= "" and GH.Canon(by) or nil }
            heard[name] = math.max(heard[name] or 0, rev)
            if (not e.by or GH.MemberIsOfficer(e.by)) and Beats(e, s[name]) then
                if d ~= 0 and not B.Of(name) then Added(name) end   -- a changed date is no news
                s[name] = e
                Forget()
                changed = true
            end
        end
    end
    if changed then Changed() end
end

function B.ReceiveSaid(text)
    local day, list = text:match("^Z~(%d+)~(.+)$")
    local said = SaidToday()
    if not said or tonumber(day) ~= said.day then return end
    if saidTimer then saidTimer:Cancel(); saidTimer = nil end
    for nm in list:gmatch("[^;]+") do said[Player(GH.Canon(nm))] = true end
end

--------------------------------------------------------------------------------
-- The day itself: one line in guild chat, and a pop-up for you
--------------------------------------------------------------------------------
local function Names(list)
    local n = {}
    for i, x in ipairs(list) do n[i] = GH.Short(x.who) .. "'s" end
    if #n > 5 then
        local more = #n - 5
        for i = #n, 6, -1 do n[i] = nil end
        n[6] = more == 1 and "1 other member's" or more .. " other members'"
    end
    if #n == 1 then return n[1] .. " birthday" end
    return table.concat(n, ", ", 1, #n - 1) .. " and " .. n[#n] .. " birthdays"
end
function B.Line(list)
    return #list == 1 and ("It's %s today. Happy birthday!"):format(Names(list)) or ("Today we celebrate %s. Happy birthday!"):format(Names(list))
end

local function Pending()
    local said = SaidToday()
    local out = {}
    if not said or not GH.db.settings.bdayTell or GH.rosterCount == 0 or Now().hour < FROM then return out end
    for _, x in ipairs(B.Today()) do if not said[x.who] then out[#out + 1] = x end end
    return out
end

local ready, timer = false, nil
local function Announce()
    timer = nil
    local list = Pending()
    if #list == 0 or not GH.GuildChat then return end
    local said, names = SaidToday(), {}
    for i, x in ipairs(list) do said[x.who] = true; names[i] = x.who end
    PushSaid(names)
    GH.GuildChat.Say(B.Line(list))
end

local function Pop()
    local _, g = Store()
    if not g or not GH.Toast or not GH.db.settings.toasts then return end
    local day = DayKey(Now())
    if not g.bdayPop or g.bdayPop.day ~= day then g.bdayPop = { day = day } end
    local me = Player(GH.Me())
    local others = {}
    for _, x in ipairs(B.Today()) do
        if not g.bdayPop[x.who] then
            g.bdayPop[x.who] = true
            if x.who == me then GH.Toast.Add("|cffffd100Happy birthday, " .. GH.Short(x.who) .. "!|r", B.ICON)
            else others[#others + 1] = x end
        end
    end
    if #others > 0 then
        GH.Toast.Add("Today is |cffffd100" .. Names(others) .. "|r.", B.ICON, nil, function()
            if GH.Window then GH.Window.Open(nil, "birthdays") end
        end)
    end
end

-- a random wait, so the first one to speak stops the others
function Soon()
    if not ready or not GH.db then return end
    Pop()
    if not timer and #Pending() > 0 then timer = C_Timer.NewTimer(10 + math.random() * 80, Announce) end
end

GH.Listen("BDAYTELL", function() Soon() end)

local today
GH.On("PLAYER_LOGIN", function()
    C_Timer.After(SETTLE, function() ready = true; Soon() end)
    C_Timer.NewTicker(60, function()
        local day = DayKey(Now())
        if today and today ~= day then GH.Fire("BDAY") end   -- past midnight: the lists count from the new day
        today = day
        Soon()
    end)
end)
