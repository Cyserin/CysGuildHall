--------------------------------------------------------------------------------
-- Cys's Guild Hall - Raids page (calendar)
-- Left: a month grid with the guild's events on their days (from the game's own calendar).
-- Right: the picked event, your answer (role + sign up) and who is coming, one column per
-- role. Officers get a New event button; its form takes the right side while it is open.
-- Everything goes through C_Calendar, so players without the addon see the same
-- events in the game's calendar. Event creators / moderators can edit or delete from
-- here; Raid Prep targets due that day show on the event; a pop-up reminds you 15
-- minutes before an event you said yes / maybe to.
--------------------------------------------------------------------------------
local GH = CysGuildHall
local S = GH.Style
local UI = {}
GH.CalPanel = UI

local SOFT = { 0.84, 0.77, 0.62, 1 }
local CELL_W, GRID_H = 54, 336   -- one day; all weeks together
local CHIPS = 3                  -- events shown per day (the mouse wheel shows the rest)
local ROW_H = 16                 -- one name in Who is coming
local DETAIL_H = 417

local panel
-- view = the month shown, counted from this one (-1, 0 or 1); formOpen = New event / Edit is open
local state = { sel = nil, view = 0, formOpen = false, whoOff = 0, events = {}, opened = nil, info = nil, invites = nil, locked = false,
    form = { kind = "s", type = 0, day = 0, hour = 7, min = 0, ampm = "PM", raid = "", team = 0, size = 0, T = 0, H = 0, M = 0, R = 0 } }

local WD = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" }
local MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }
local MON = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
local TYPES = { [0] = "Raid", "Dungeon", "PvP", "Meeting", "Other" }
local ICONS = { [0] = 236454, 237021, 236396, 133734, 134400 }

-- CalendarStatus: name, color, bucket (1 going, 2 tentative, 3 standby, 4 not going, 5 no answer)
local STATUS = {
    [0] = { "Invited", "d6c49e", 5 }, [1] = { "Accepted", "4fd66b", 1 }, [2] = { "Declined", "ff6060", 4 },
    [3] = { "Confirmed", "4fd66b", 1 }, [4] = { "Out", "ff6060", 4 }, [5] = { "Standby", "ffd100", 3 },
    [6] = { "Signed up", "4fd66b", 1 }, [7] = { "Not signed up", "d6c49e", 5 }, [8] = { "Tentative", "ffd100", 2 },
    -- sign-ups made in Discord (not in the game's calendar)
    [101] = { "Discord", "7f8cff", 1 }, [102] = { "Discord: tentative", "ffd100", 2 }, [103] = { "Discord: can't come", "ff6060", 4 },
}
local BUCKETS = { "going", "tentative", "standby", "not going", "no answer" }

local SIGNUP = Enum and Enum.CalendarInviteType and Enum.CalendarInviteType.Signup or 1

-- Roles: picked per event by each player, shared with guildmates who run the addon
-- (E~event~role; F~event asks everyone to resend theirs). Saved per guild in calRoles.
local ROLE_TEX = "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES"
local ROLE = {
    T = { "Tank", { 0, 19 / 64, 22 / 64, 41 / 64 }, 1 },
    H = { "Healer", { 20 / 64, 39 / 64, 1 / 64, 20 / 64 }, 2 },
    M = { "Melee", { 20 / 64, 39 / 64, 22 / 64, 41 / 64 }, 3 },
    R = { "Ranged", { 0.08, 0.92, 0.08, 0.92 }, 4, "Interface\\Icons\\Ability_Marksmanship" },
    F = { "Flex", { 0, 1, 0, 1 }, 5, "Interface\\Buttons\\UI-RefreshButton" },   -- plays what the raid needs
}
-- "D" (DPS) from 1.4 and older, or from guildmates still on it, counts as Melee
local ROLE_ITEMS = { { "T", "Tank" }, { "H", "Healer" }, { "M", "Melee" }, { "R", "Ranged" }, { "F", "Flex" } }
local COLUMNS = { { "T", "Tanks" }, { "H", "Healers" }, { "M", "Melee" }, { "R", "Ranged" } }
local function NormRole(r)
    if r == "D" then return "M" end
    return ROLE[r or ""] and r or nil
end
local CLASS_TEX = "Interface\\TargetingFrame\\UI-Classes-Circles"

local function SetRoleIcon(tex, role)
    local r = role and ROLE[role]
    if r then
        tex:SetTexture(r[4] or ROLE_TEX)
        tex:SetTexCoord(unpack(r[2]))
        tex:Show()
    else
        tex:Hide()
    end
end

local function SetClassIcon(tex, class)
    local c = class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    if c then
        tex:SetTexture(CLASS_TEX)
        tex:SetTexCoord(unpack(c))
        tex:Show()
    else
        tex:Hide()
    end
end

local function Roles(key, make)
    local g = GH.Guild()
    if not g or not key then return nil end
    g.calRoles = g.calRoles or {}
    local r = g.calRoles[key]
    if not r and make then r = {}; g.calRoles[key] = r end
    return r
end

local function RoleOf(key, name)
    local r = Roles(key)
    local e = r and name and r[name]
    return e and NormRole(e.r)
end

local function SetRole(key, name, role)
    local r = Roles(key, role and true)
    if not r or not name then return end
    r[name] = role and { r = role, t = time() } or nil
end

local function SendRole(key)
    if not GH.Comm or not GH.Comm.Push then return end
    GH.Comm.Push("E~" .. key .. "~" .. (RoleOf(key, GH.Me()) or ""))
end

local function SetMyRole(key, role)
    SetRole(key, GH.Me(), role)
    if role then
        GH.db.calLastRole = GH.db.calLastRole or {}
        GH.db.calLastRole[GH.Me()] = role
    end
    SendRole(key)
end

-- answering an event: use the role you picked last time when none is set for it yet
local function AutoRole(key)
    if RoleOf(key, GH.Me()) then return end
    local last = GH.db.calLastRole and GH.db.calLastRole[GH.Me()]
    if NormRole(last) then SetMyRole(key, NormRole(last)) end
end

local function LastRole()
    local db = GH.db
    return db and db.calLastRole and NormRole(db.calLastRole[GH.Me()]) or nil
end

local asked, answering = {}, {}
local function AskRoles(key)
    if asked[key] or not GH.Comm or not GH.Comm.Push then return end
    asked[key] = true
    GH.Comm.Push("F~" .. key)
end

local pruned
local function Prune()
    local g = GH.Guild()
    if pruned or not g or not g.calRoles then return end
    pruned = true
    local old = time() - 40 * 86400
    for k, ev in pairs(GH.db.calYou or {}) do
        for n, a in pairs(ev) do if (a.t or 0) < old then ev[n] = nil end end
        if not next(ev) then GH.db.calYou[k] = nil end
    end
    for k, r in pairs(g.calRoles) do
        for n, e in pairs(r) do
            if (e.t or 0) < old then r[n] = nil end
        end
        if not next(r) then g.calRoles[k] = nil end
    end
end

local Paint

local function Label(parent, text) return S.Heading(parent, text) end

--------------------------------------------------------------------------------
-- Raid team and seats of an event. Both are plain text in the game's calendar, so everyone has them:
-- the team at the end of the title ("Hyjal Summit - Team 2"), the seats as the last line of the
-- description ("Team 2, 20 seats: 2 tanks, 4 healers, 8 melee, 6 ranged"). worker.js reads the same line.
--------------------------------------------------------------------------------
local RAIDS = { { "Barrow Deeps", 10, "barrow" }, { "Hyjal Summit", 20, "hyjal" }, { "Onyxia's Lair", 40, "onyxia" } }
local DEFAULT_SEATS = { [10] = { 2, 2, 3, 3 }, [15] = { 2, 3, 5, 5 }, [20] = { 2, 4, 7, 7 }, [25] = { 3, 5, 9, 8 }, [40] = { 4, 10, 13, 13 } }
local TEAM_HEX = { "e8b54a", "4fa3ff", "b884ff", "ff9a4a" }
local TITLE_MAX, DESC_MAX = 31, 255
local SEAT_PATTERN = "(%d+) seats: (%d+) tanks?, (%d+) healers?, (%d+) melee, (%d+) ranged"

local function SeatLine(f)
    local team = (f.team or 0) > 0 and "Team " .. f.team or nil
    if (f.size or 0) < 1 then return team or "" end
    return ("%s%d seats: %d tank%s, %d healer%s, %d melee, %d ranged"):format(team and team .. ", " or "", f.size,
        f.T, f.T == 1 and "" or "s", f.H, f.H == 1 and "" or "s", f.M, f.R)
end

-- a description -> the text without that line, { team, size, T, H, M, R } (nil without one)
local function ReadLine(desc)
    desc = desc or ""
    local at, to, size, t, h, m, r = desc:find(SEAT_PATTERN)
    if at then
        local before = desc:sub(1, at - 1)
        local team = before:match("Team (%d+), $")
        if team then before = before:gsub("Team %d+, $", "") end
        local rest = (before .. desc:sub(to + 1)):gsub("^%s+", ""):gsub("%s+$", "")
        return rest, { team = tonumber(team) or 0, size = tonumber(size), T = tonumber(t), H = tonumber(h), M = tonumber(m), R = tonumber(r) }
    end
    local rest, team = ("\n" .. desc):match("^(.*)\nTeam (%d+)%s*$")
    if team then return (rest:gsub("^%s+", ""):gsub("%s+$", "")), { team = tonumber(team), size = 0 } end
    return desc, nil
end

-- "Hyjal Summit - Team 2" -> "Hyjal Summit", 2
local function SplitTitle(title)
    local at, _, team = title:find("%s*[%-,:]?%s*%f[%a][Tt]eam%s+(%d+)%s*$")
    if not at or tonumber(team) < 1 or tonumber(team) > 9 then return title, 0 end
    local rest = title:sub(1, at - 1):gsub("%s+[Rr]aid$", ""):gsub("%s*[%-,:]$", "")
    if rest == "" then return title, tonumber(team) end
    return rest, tonumber(team)
end
UI.SeatLine, UI.ReadLine, UI.SplitTitle = SeatLine, ReadLine, SplitTitle

-- the guild has more than one raid team on its raid audit page
local function ManyTeams()
    local t = GH.Seats and GH.Seats.Teams()
    local first
    for _, c in pairs(t and t.chars or {}) do
        if c.team then
            if first and first ~= c.team then return true end
            first = c.team
        end
    end
    return false
end

-- an event's title without the team, and its team (0 = none)
local function TitleTeam(e)
    if e.type ~= 0 then return e.title, 0 end
    local title, team = SplitTitle(e.title)
    if team == 0 and state.opened == e.key and state.info then
        local _, f = ReadLine(state.info.description)
        team = f and f.team or 0
    end
    if team == 0 then
        local t = GH.Seats and GH.Seats.Teams()
        local plan = t and t.plans[e.key]
        if plan and ManyTeams() then team = tonumber(plan.team) or 0 end
    end
    return title, team
end
local function TeamText(team, long)
    return ("|cff%s%s%d|r"):format(TEAM_HEX[team] or "d6c49e", long and "Team " or "T", team)
end

local function StatusText(st)
    local s = STATUS[st]
    if not s then return "" end
    return "|cff" .. s[2] .. s[1] .. "|r"
end

--------------------------------------------------------------------------------
-- Are you in? The game only knows the character you're on, so a sign-up from another
-- of your characters, or from the Discord post, counts here too.
-- GH.db.calYou[event key][full] = { st, t }: what each of your characters answered.
--------------------------------------------------------------------------------
local ANSWERED = { [1] = true, [2] = true, [3] = true, [4] = true, [5] = true, [6] = true, [8] = true }

-- this account's characters, and everyone under the same main as you
local function IsMine(full)
    if not full then return false end
    local me = GH.Me()
    if full == me or (GH.db.mine and GH.db.mine[full]) then return true end
    return (GH.MainOfAny(full) or full) == (GH.MainOfAny(me) or me)
end

local function SaveYou(key, full, st)
    local all = GH.db.calYou or {}
    GH.db.calYou = all
    local ev = all[key]
    if ANSWERED[st] then
        if not ev then ev = {}; all[key] = ev end
        if not ev[full] or ev[full].st ~= st then ev[full] = { st = st, t = time() } end
    elseif ev and ev[full] then
        ev[full] = nil
        if not next(ev) then all[key] = nil end
    end
end

-- sign-ups made with the Discord buttons (DiscordSignups.lua, written by the Discord poster, or
-- the guild's copy of it: GH.Seats in RaidInvite.lua)
local DSTATUS = { going = 101, tentative = 102, out = 103 }
local function DiscordFor(key)
    return GH.Seats and GH.Seats.Discord(key) or nil
end

-- your answer to an event (nil = none yet) and the character it came from
local function You(e)
    if not e then return nil end
    if ANSWERED[e.st] then return e.st, GH.Me() end
    local best, who
    local function Try(st, full)
        if not STATUS[st] then return end
        local b = STATUS[st][3]
        local old = best and STATUS[best][3] or 9
        if b < old or (b == old and full < who) then best, who = st, full end
    end
    for full, a in pairs(GH.db.calYou and GH.db.calYou[e.key] or {}) do
        if IsMine(full) then Try(a.st, full) end
    end
    for _, d in ipairs(DiscordFor(e.key) or {}) do
        local n = d.n and d.n:lower()
        local st = DSTATUS[d.b]
        if n and st then
            local full
            for c in pairs(GH.db.mine or {}) do if GH.Short(c):lower() == n then full = c end end
            full = full or GH.Canon((d.n:gsub(" ", "-", 1)))
            if IsMine(full) then Try(st, full) end
        end
    end
    return best, who
end

local YOU_AS = { "Signed up as %s", "Tentative as %s", "Standby as %s", "%s can't come" }
local YOU_DISC = { [101] = "Signed up (Discord)", [102] = "Tentative (Discord)", [103] = "Can't come (Discord)" }
local function YouHex(e)
    local st = You(e)
    if st == 101 then return "4fd66b" end
    return (STATUS[st or e.st] or STATUS[7])[2]
end
local function YouText(e)
    local st, who = You(e)
    if not st then return StatusText(e.st or 7) end
    local text = STATUS[st][1]
    if who ~= GH.Me() then
        text = YOU_AS[STATUS[st][3]]:format(GH.Short(who):match("^%S+") or GH.Short(who))
    elseif YOU_DISC[st] then
        text = YOU_DISC[st]
    end
    return "|cff" .. YouHex(e) .. text .. "|r"
end

local function H12(h, m)
    local hh = h % 12
    if hh == 0 then hh = 12 end
    return ("%d:%02d %s"):format(hh, m or 0, h >= 12 and "PM" or "AM")
end

local function Key(y, m, d) return y * 10000 + m * 100 + d end

local function Noon(t) return time({ year = t.year, month = t.month, day = t.monthDay or t.day, hour = 12 }) end

-- n days after the calendar time t: year, month, day, wday
local function DayAfter(t, n)
    local d = date("*t", Noon(t) + n * 86400)
    return d.year, d.month, d.day, d.wday
end

local function DayLabel(y, m, d, wday)
    local now = C_DateAndTime.GetCurrentCalendarTime()
    local k = Key(y, m, d)
    if k == Key(now.year, now.month, now.monthDay) then return "Today" end
    local ty, tm, td = DayAfter(now, 1)
    if k == Key(ty, tm, td) then return "Tomorrow" end
    wday = wday or date("*t", time({ year = y, month = m, day = d, hour = 12 })).wday
    return ("%s %s %d"):format(WD[wday] or "", MON[m] or "", d)
end

local function WhenText(t)
    return DayLabel(t.year, t.month, t.monthDay, t.weekday) .. ", " .. H12(t.hour, t.minute)
end

local function Who(name)
    if not name or name == "" then return "?" end
    return GH.Short(GH.Canon(name) or name)
end

local function Msg(text, err)
    if not panel then return end
    panel.msg:SetText(text or "")
    local c = err and { 1, 0.38, 0.38 } or SOFT
    panel.msg:SetTextColor(c[1], c[2], c[3])
end

--------------------------------------------------------------------------------
-- Reading the game's calendar
--------------------------------------------------------------------------------
local function Scan()
    local now = C_DateAndTime.GetCurrentCalendarTime()
    local cur = C_Calendar.GetMonthInfo(0)
    if cur.month ~= now.month or cur.year ~= now.year then C_Calendar.SetAbsMonth(now.month, now.year) end
    local nowK = Key(now.year, now.month, now.monthDay) * 10000 + now.hour * 100 + now.minute
    local out = {}
    local function Month(off)
        local mi = C_Calendar.GetMonthInfo(off)
        for day = 1, mi.numDays do
            for i = 1, C_Calendar.GetNumDayEvents(off, day) do
                local e = C_Calendar.GetDayEvent(off, day, i)
                local ct = e and e.calendarType
                if (ct == "GUILD_EVENT" or ct == "GUILD_ANNOUNCEMENT") and e.sequenceType ~= "END" and e.sequenceType ~= "ONGOING" then
                    local st = e.startTime
                    local k = Key(st.year, st.month, st.monthDay) * 10000 + st.hour * 100 + st.minute
                    out[#out + 1] = {
                        key = (tostring(e.eventID or ((e.title or "") .. k)):gsub("~", ""):sub(1, 40)), off = off, day = day, idx = i, k = k,
                        title = e.title or "?", t = st, type = e.eventType, ct = ct, it = e.inviteType,
                        st = e.inviteStatus, by = e.invitedBy, icon = e.iconTexture, mod = e.modStatus,
                        past = k < nowK,
                        -- over: started more than an hour ago
                        over = k < nowK - 100,
                    }
                end
            end
        end
    end
    Month(0)
    Month(1)
    -- last month, and the days of the months around it that the grid shows
    for _, off in ipairs({ -1, -2, 2 }) do pcall(Month, off) end
    table.sort(out, function(a, b)
        if a.k ~= b.k then return a.k < b.k end
        if a.title ~= b.title then return a.title < b.title end
        return a.key < b.key
    end)
    return out
end

local Added
local function Rescan()
    local ok, list = pcall(Scan)
    state.locked = not ok
    state.read = true
    if ok then
        state.events = list
        local me = GH.Me()
        for _, e in ipairs(list) do
            if me and e.ct == "GUILD_EVENT" then SaveYou(e.key, me, e.st) end
        end
        if state.added then Added() end
        GH.Fire("CALSCAN", list)
    end
end

local function Selected()
    for _, e in ipairs(state.events) do if e.key == state.sel then return e end end
end

--------------------------------------------------------------------------------
-- Discord: an officer picks "Post to Discord" on an event. Its sign-ups are kept in
-- CysGuildHallDB.discord and written out as one JSON line at logout / reload. The
-- Discord poster (DiscordPoster folder in the GitHub repo) reads that, posts the
-- event to a channel and keeps the same post up to date.
--------------------------------------------------------------------------------
local BUCKET_KEY = { "going", "tentative", "standby", "out", "none" }

local function Disc(make)
    local db = GH.db
    if not db then return nil end
    if type(db.discord) ~= "table" then
        if not make then return nil end
        db.discord = {}
    end
    db.discord.ev = db.discord.ev or {}
    return db.discord
end

local function Posted(key)
    local d = Disc()
    return (d and key and d.ev[key] ~= nil) and true or false
end

-- realm calendar time -> unix seconds (the server clock is unix; the calendar shows realm time)
-- The two clocks can be a few minutes apart. Time zones only differ by quarter hours, so the
-- gap between them is rounded to one; otherwise a 7:00 event came out as 7:02.
local function Unix(t)
    local now = C_DateAndTime.GetCurrentCalendarTime()
    local a = time({ year = t.year, month = t.month, day = t.monthDay, hour = t.hour, min = t.minute, sec = 0 })
    local b = time({ year = now.year, month = now.month, day = now.monthDay, hour = now.hour, min = now.minute, sec = 0 })
    local gap = math.floor((GetServerTime() - b) / 900 + 0.5) * 900
    return a + gap
end

-- mark an event for Discord with the basics right away, so it goes out even when its sign-up
-- list has not been read yet (Snap fills in the rest)
local function Mark(e)
    local d = Disc(true)
    local s = d.ev[e.key] or {}
    d.ev[e.key] = s
    s.sent = nil
    if not s.at then
        s.title, s.kind, s.at, s.desc = e.title, TYPES[e.type] or "Event", Unix(e.t), ""
        s.by = e.mod == "CREATOR" and GH.Short(GH.Me()) or nil
        s.signup = e.it == SIGNUP
        s.guild = GetGuildInfo("player")
        s.who, s.upd = {}, GetServerTime()
    end
end

-- "Post to Discord" in the New event form: remembered; starts on if you have posted before
local function WantDisc()
    local v = GH.db.settings.calDisc
    if v == nil then v = Disc() ~= nil end
    return v
end

-- the event you just added shows up in the calendar a moment later: find it, then set your
-- role and mark it for Discord (state.added = { title, k, role, disc, at })
function Added()
    local a = state.added
    if GetTime() - a.at > 600 then state.added = nil; return end
    for _, e in ipairs(state.events) do
        if e.ct == "GUILD_EVENT" and e.title == a.title and e.k == a.k and not a.old[e.key] then
            state.added = nil
            if a.role then SetMyRole(e.key, a.role) end
            if GH.GuildChat then GH.GuildChat.Made(e) end
            if a.disc then
                Mark(e)
            end
            state.sel, state.tried = e.key, nil
            if e.off >= -1 and e.off <= 1 then state.view = e.off end
            state.tellDisc = a.disc and e.key or nil
            Msg(a.disc and ("Added " .. a.title .. ". Getting it ready for Discord...") or ("Added " .. a.title .. "."))
            return
        end
    end
end

local function ReadInvites(e)
    local list = {}
    local yours = {}
    local dc, seen = DiscordFor(e and e.key), {}
    local byName = {}
    for _, s in ipairs(dc or {}) do if s.n then byName[s.n:lower()] = s end end
    for i = 1, C_Calendar.GetNumInvites() do
        local inv = C_Calendar.EventGetInvite(i)
        if inv and inv.name then
            local s = STATUS[inv.inviteStatus]
            local full = GH.Canon(inv.name) or inv.name
            if e and IsMine(full) then
                yours[full] = true
                SaveYou(e.key, full, inv.inviteStatus)
            end
            local role = e and RoleOf(e.key, full)
            local d = byName[Who(inv.name):lower()]
            if d then seen[d] = true end
            if not role and d then role = NormRole(d.r) end
            local st, b, clash = inv.inviteStatus, s and s[3] or 5, nil
            -- in both lists: the calendar doesn't say when somebody answered, so a different answer
            -- on Discord is shown beside it. No answer in the calendar yet: Discord's counts.
            local ds = d and (DSTATUS[d.b] or d.b == "removed" and 103)
            if ds and STATUS[ds][3] ~= b then
                if b == 5 then st, b = ds, STATUS[ds][3] else clash = ds end
            end
            list[#list + 1] = { name = inv.name, full = full, lvl = inv.level, class = inv.classFilename, st = st,
                b = b, clash = clash, mine = inv.inviteIsMine, role = role, ro = role and ROLE[role][3] or 6 }
        end
    end
    -- a character of yours that is no longer on the list took itself off
    if e and next(list) and GH.db.calYou and GH.db.calYou[e.key] then
        for full in pairs(GH.db.calYou[e.key]) do
            if not yours[full] and full ~= GH.Me() then SaveYou(e.key, full, nil) end
        end
    end
    -- Discord sign-ups not in the game's list (yet)
    for _, d in ipairs(dc or {}) do
        local st = DSTATUS[d.b]
        if st and d.n and not seen[d] then
            local role = NormRole(d.r)
            list[#list + 1] = { name = d.n, class = d.c, st = st, b = STATUS[st][3], role = role,
                ro = role and ROLE[role][3] or 6, dc = true, at = d.o or d.t }
        end
    end
    table.sort(list, function(a, b)
        if a.b ~= b.b then return a.b < b.b end
        if a.ro ~= b.ro then return a.ro < b.ro end
        return a.name < b.name
    end)
    return list
end

-- copy an event's details and sign-ups into its Discord entry (only events marked for Discord)
local function Snap(e, info, list)
    local d = Disc()
    local s = d and e and d.ev[e.key]
    if not s or not info or not list then return end
    s.title = e.title
    s.kind = TYPES[e.type] or "Event"
    s.at = Unix(e.t)
    s.desc = info.description or ""
    s.by = info.creator and Who(info.creator) or s.by
    s.signup = e.it == SIGNUP
    s.guild = GetGuildInfo("player") or s.guild
    s.cancelled = nil
    local who = {}
    for _, p in ipairs(list) do
        -- Discord sign-ups are the bot's own; only send the game's list
        if not p.dc then who[#who + 1] = { n = Who(p.name), f = p.full, c = p.class, r = p.role, lvl = p.lvl,
            b = BUCKET_KEY[p.b] or "none", st = STATUS[p.st] and STATUS[p.st][1] or nil } end
    end
    s.who = who
    s.upd = GetServerTime()
end

-- JSON with no quote or backslash inside strings (those become \u escapes), so the line
-- comes out of SavedVariables unchanged apart from the game's own \" escaping
local function J(v)
    local t = type(v)
    if t == "string" then
        return '"' .. (v:gsub('[%c"\\]', function(c) return ("\\u%04x"):format(c:byte()) end)) .. '"'
    elseif t == "number" then
        return ("%d"):format(math.floor(v))
    elseif t == "boolean" then
        return v and "true" or "false"
    elseif t == "table" then
        if #v > 0 or next(v) == nil then
            local out = {}
            for i = 1, #v do out[i] = J(v[i]) end
            return "[" .. table.concat(out, ",") .. "]"
        end
        local keys, out = {}, {}
        for k in pairs(v) do if type(k) == "string" then keys[#keys + 1] = k end end
        table.sort(keys)
        for _, k in ipairs(keys) do out[#out + 1] = J(k) .. ":" .. J(v[k]) end
        return "{" .. table.concat(out, ",") .. "}"
    end
    return "null"
end

-- SavedVariables are written right after this
GH.On("PLAYER_LOGOUT", function()
    local d = Disc()
    if not d then return end
    local now, list = GetServerTime(), {}
    for key, s in pairs(d.ev) do
        if s.at and s.at < now - 2 * 86400 then
            d.ev[key] = nil
        elseif s.at then
            local out = { key = key }
            for k, v in pairs(s) do out[k] = v end
            -- roles that came in after the last read
            for _, p in ipairs(s.who or {}) do p.r = RoleOf(key, p.f) or p.r end
            out.who = s.who or {}
            list[#list + 1] = out
            s.sent = now
        end
    end
    table.sort(list, function(a, b) return a.at < b.at end)
    -- guild roster, so the Discord bot can match a typed character name and show its class
    local roster = {}
    if IsInGuild() and GetNumGuildMembers then
        for i = 1, (GetNumGuildMembers()) do
            local name, _, _, _, _, _, _, _, _, _, class = GetGuildRosterInfo(i)
            if name then roster[#roster + 1] = { n = Who(name), c = class } end
        end
    end
    local out = { v = 1, saved = now, events = list, roster = roster }
    -- birthdays, for the bot's happy birthday post; n = 0: nobody set one. zone = realm time minus UTC
    if GH.Birthdays and GH.rosterCount > 0 then
        out.bdays = { n = 0, zone = GH.Birthdays.Zone(), guild = GetGuildInfo("player"), list = {} }
        for i, x in ipairs(GH.Birthdays.List()) do
            local e = GH.RosterEntry(x.who)
            out.bdays.n = i
            out.bdays.list[i] = { n = GH.Short(x.who), c = e and e.class, d = x.d }
        end
    end
    d.posterJSON = J(out)
end)

-- the game keeps one "open" event; actions act on it
local function OpenSel()
    local e = Selected()
    if not e then return end
    state.info, state.invites, state.whoOff = nil, nil, 0
    state.opened, state.tried = nil, e.key
    local ok, res = pcall(C_Calendar.OpenEvent, e.off, e.day, e.idx)
    if ok and res ~= false then state.opened = e.key end
end

-- role counts of the people going, kept per event for the Home page
-- and the list itself for Invite + groups: lists[event key] = { list, t = GetTime() }
local tally, lists = {}, {}
local function Count(e, list)
    if not e or not list then return end
    lists[e.key] = { list = list, t = GetTime() }
    local n = { T = 0, H = 0, M = 0, R = 0, F = 0, none = 0, going = 0 }
    for _, p in ipairs(list) do
        if p.b == 1 then
            n.going = n.going + 1
            local r = p.role or "none"
            n[r] = (n[r] or 0) + 1
        end
    end
    tally[e.key] = n
    GH.Fire("CALREAD")
end

-- raids often share a title from week to week: then the day has to match too
local function OtherDay(e, info)
    local t = info.time
    if type(t) ~= "table" or not t.monthDay then return false end
    for _, x in ipairs(state.events) do
        if x ~= e and x.title == e.title then return t.monthDay ~= e.t.monthDay or t.month ~= e.t.month end
    end
    return false
end

local function ReadOpen()
    if not state.opened or not C_Calendar.IsEventOpen() then return end
    local ok = pcall(function()
        local info = C_Calendar.GetEventInfo()
        local e = Selected()
        -- another addon / the game's calendar opened a different event
        if not info or (e and (info.title ~= e.title or OtherDay(e, info))) then state.opened = nil; return end
        state.info = info
        -- you are coming (or made the event) without a role yet: use the one you picked last time
        if e and not e.past and e.ct == "GUILD_EVENT" and (e.st == 1 or e.st == 3 or e.st == 6) then AutoRole(e.key) end
        local list = ReadInvites(e)
        state.invites = list
        if e then
            AskRoles(e.key)
            Snap(e, info, list)
            Count(e, list)
            if state.tellDisc == e.key then
                state.tellDisc = nil
                Msg(e.title .. " is ready: /reload sends it to Discord.")
            end
        end
    end)
    if not ok then state.locked = true end
end

--------------------------------------------------------------------------------
-- Your answer
--------------------------------------------------------------------------------
local function Act(fn)
    local e = Selected()
    if not e or state.opened ~= e.key or not C_Calendar.IsEventOpen() then
        OpenSel()
        Msg("Loading the event, press again in a moment.")
        return
    end
    if C_Calendar.IsActionPending() then return end
    local ok, err = pcall(fn)
    if not ok then Msg("The game would not take that: " .. tostring(err), true) else Msg("") end
end

-- your role, the gold button (Sign up / Accept) and the plain ones, in a row at y.
-- Returns false when there is nothing to answer.
local function Buttons(e, y)
    local d = panel.detail
    d.main:Hide()
    d.roleDrop:Hide()
    for _, b in ipairs(d.acts) do b:Hide() end
    if not e or e.ct == "GUILD_ANNOUNCEMENT" or e.past then return false end
    local st = e.st
    local set = {}
    if e.it == SIGNUP then
        if st == 7 or st == nil then
            set = { { "Sign up", C_Calendar.EventSignUp }, { "Tentative", C_Calendar.EventTentative } }
        elseif e.mod ~= "CREATOR" then
            set = { { "Remove me", C_Calendar.RemoveEvent } }
        end
    elseif st == 0 or st == 1 or st == 2 or st == 8 then
        if st ~= 1 then set[#set + 1] = { "Accept", C_Calendar.EventAvailable } end
        if st ~= 8 then set[#set + 1] = { "Tentative", C_Calendar.EventTentative } end
        if st ~= 2 then set[#set + 1] = { "Decline", C_Calendar.EventDecline } end
    end
    d.roleDrop:ClearAllPoints()
    d.roleDrop:SetPoint("TOPLEFT", d.body, "TOPLEFT", 12, y)
    d.roleDrop:Refresh()
    d.roleDrop:Show()
    local prev, plain = d.roleDrop, 0
    -- already in on another character: signing this one up too is no longer the main thing to do
    local _, who = You(e)
    local other = who and not ANSWERED[st] and GH.Short(who):match("^%S+") or nil
    for _, a in ipairs(set) do
        local label, fn = a[1], a[2]
        local b
        local go = label == "Sign up" or label == "Accept"
        if go and not other then
            b = d.main
        else
            plain = plain + 1
            b = d.acts[plain]
            b.tip = go and other and ("You already answered as " .. other .. ". This signs up the character you're on as well.") or nil
        end
        b:SetLabel(label)
        local yes = label == "Sign up" or label == "Tentative" or label == "Accept"
        b:SetScript("OnClick", function()
            Act(fn)
            if yes then AutoRole(e.key) end
        end)
        b:ClearAllPoints()
        b:SetPoint("LEFT", prev, "RIGHT", 6, 0)
        b:Show()
        prev = b
    end
    return true
end

--------------------------------------------------------------------------------
-- New event (officers)
--------------------------------------------------------------------------------
local function DayItems()
    local now = C_DateAndTime.GetCurrentCalendarTime()
    local items = {}
    for i = 0, math.max(13, state.form.day or 0) do
        local y, m, d, wd = DayAfter(now, i)
        items[#items + 1] = { i, DayLabel(y, m, d, wd) }
    end
    return items
end

local ExitEdit

local function IsRaid() return state.form.type == 0 and (state.form.kind ~= "a" or state.edit ~= nil) end

-- the title and description as they go to the game's calendar; nil and why when something is off
local function FormText()
    local f = state.form
    local title = (panel.titleBox:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if title == "" then return nil, "Give the event a title." end
    local desc = (panel.descBox:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if not IsRaid() then return title, desc end
    if f.size > 0 and f.T + f.H + f.M + f.R > f.size then
        return nil, ("That's %d people for %d seats. Take some off."):format(f.T + f.H + f.M + f.R, f.size)
    end
    title = SplitTitle(title)
    -- a long title has no room for the team: then it is only in the description
    if f.team > 0 and #title + 9 <= TITLE_MAX then title = title .. " - Team " .. f.team end
    local line = SeatLine(f)
    if line ~= "" then
        if #desc + #line + 1 > DESC_MAX then return nil, "The description is too long, shorten it a little." end
        desc = desc == "" and line or desc .. "\n" .. line
    end
    GH.db.settings.calTeam = f.team
    if f.size > 0 then
        GH.db.settings.calSeats = GH.db.settings.calSeats or {}
        GH.db.settings.calSeats[f.size] = { f.T, f.H, f.M, f.R }
    end
    return title, desc
end

local function Save()
    local f = state.form
    local e
    for _, x in ipairs(state.events) do if x.key == state.edit then e = x end end
    if not e then ExitEdit(); Msg("That event is gone from the calendar.", true); return end
    local title, desc = FormText()
    if not title then Msg(desc, true); return end
    if state.opened ~= e.key or not C_Calendar.IsEventOpen() then
        state.sel = e.key
        OpenSel()
        Msg("Loading the event, press Save again in a moment.")
        return
    end
    local now = C_DateAndTime.GetCurrentCalendarTime()
    local y, m, d = DayAfter(now, f.day)
    local h = (f.hour % 12) + (f.ampm == "PM" and 12 or 0)
    if f.day == 0 and h * 60 + f.min <= now.hour * 60 + now.minute then
        Msg("That time has already passed today.", true)
        return
    end
    local ok, err = pcall(function()
        C_Calendar.EventSetType(f.type)
        C_Calendar.EventSetTitle(title)
        C_Calendar.EventSetDescription(desc)
        C_Calendar.EventSetDate(m, d, y)
        C_Calendar.EventSetTime(h, f.min)
        if C_Calendar.EventHaveSettingsChanged() then C_Calendar.UpdateEvent() end
    end)
    if not ok then Msg("The game would not take it: " .. tostring(err), true); return end
    state.view = math.max(-1, math.min(1, (y - now.year) * 12 + m - now.month))
    ExitEdit()
    Msg("Saved " .. title .. ".")
end

local function Create()
    if state.edit then return Save() end
    local f = state.form
    local title, desc = FormText()
    if not title then Msg(desc, true); return end
    local now = C_DateAndTime.GetCurrentCalendarTime()
    local y, m, d = DayAfter(now, f.day)
    local h = (f.hour % 12) + (f.ampm == "PM" and 12 or 0)
    if f.day == 0 and h * 60 + f.min <= now.hour * 60 + now.minute then
        Msg("That time has already passed today.", true)
        return
    end
    local ok, err = pcall(function()
        if C_Calendar.IsEventOpen() then C_Calendar.CloseEvent() end
        state.opened, state.tried = nil, nil
        if f.kind == "a" then C_Calendar.CreateGuildAnnouncementEvent() else C_Calendar.CreateGuildSignUpEvent() end
        C_Calendar.EventSetType(f.type)
        C_Calendar.EventSetTitle(title)
        C_Calendar.EventSetDescription(desc)
        C_Calendar.EventSetDate(m, d, y)
        C_Calendar.EventSetTime(h, f.min)
        if not C_Calendar.CanAddEvent() then
            C_Calendar.CloseEvent()
            error("not allowed", 0)
        end
        C_Calendar.AddEvent()
    end)
    if not ok then
        Msg(err == "not allowed" and "The game won't add it: check your guild rank can create events." or ("The game would not take it: " .. tostring(err)), true)
        return
    end
    if f.kind ~= "a" then
        local old = {}
        for _, e in ipairs(state.events) do old[e.key] = true end
        state.added = { title = title, k = Key(y, m, d) * 10000 + h * 100 + f.min, role = LastRole(), disc = WantDisc(), at = GetTime(), old = old }
    end
    state.view = math.max(-1, math.min(1, (y - now.year) * 12 + m - now.month))
    ExitEdit()
    Msg("Added " .. title .. ". It shows up in a moment.")
end

--------------------------------------------------------------------------------
-- Paint
--------------------------------------------------------------------------------
local function Short12(t)
    local h = t.hour % 12
    if h == 0 then h = 12 end
    return (t.minute > 0 and ("%d:%02d"):format(h, t.minute) or tostring(h)) .. (t.hour >= 12 and " PM" or " AM")
end

local function StatusColor(e)
    if e.ct == "GUILD_ANNOUNCEMENT" then return 0.61, 0.77, 1 end
    local hex = YouHex(e)
    return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end

-- days from today to a date (negative = before today)
local function DaysTo(y, m, d)
    local now = C_DateAndTime.GetCurrentCalendarTime()
    return math.floor((Noon({ year = y, month = m, day = d }) - Noon(now)) / 86400 + 0.5)
end

-- the month shown, as year, month
local function ViewMonth(v)
    local now = C_DateAndTime.GetCurrentCalendarTime()
    local n = now.year * 12 + now.month - 1 + (v or state.view)
    return math.floor(n / 12), n % 12 + 1
end

local function MonthItems()
    local out = {}
    for v = -1, 1 do
        local y, m = ViewMonth(v)
        local n = 0
        for _, e in ipairs(state.events) do if e.t.year == y and e.t.month == m then n = n + 1 end end
        out[#out + 1] = { v, MONTHS[m] .. " " .. y, n > 0 and (n == 1 and "1 event" or n .. " events") or nil }
    end
    return out
end

local BORN_H = 15   -- the birthday line at the bottom of a day
local function PaintCell(c, sel)
    local T = S.T()
    local list = c.list
    local extra = math.max(0, #list - CHIPS)
    c.off = math.min(c.off or 0, extra)
    local shown = math.min(#list, CHIPS)
    local top = 17
    local h = shown > 0 and math.floor((c:GetHeight() - top - 2 - (c.born and #c.born > 0 and BORN_H or 0)) / shown) or 0
    local picked = false
    for i = 1, CHIPS do
        local chip = c.chips[i]
        local e = i <= shown and list[c.off + i] or nil
        chip.data = e
        if e then
            chip:ClearAllPoints()
            chip:SetPoint("TOPLEFT", 2, -top - (i - 1) * h)
            chip:SetPoint("TOPRIGHT", -2, -top - (i - 1) * h)
            chip:SetHeight(h - 1)
            local r, g, b = StatusColor(e)
            chip.bar:SetColorTexture(r, g, b, 1)
            local on = e.key == state.sel and not state.formOpen
            picked = picked or on
            chip.sel:SetShown(on)
            -- alone on its day: two lines of title and the time
            local roomy = shown == 1
            chip.text:SetWordWrap(roomy and #c.born == 0)   -- a birthday below leaves one line for the title
            chip.text:SetHeight(roomy and 0 or h - 1)   -- 0 = as tall as the title
            local title, team = TitleTeam(e)
            -- the team goes beside the time, or in front of the title when there is no time line
            chip.text:SetText((team > 0 and not roomy) and TeamText(team) .. " " .. title or title)
            -- a longer title is cut at two lines: keep the time right under them
            if roomy and #c.born > 0 then chip.text:SetHeight(12) elseif roomy and chip.text:GetStringHeight() > 26 then chip.text:SetHeight(24) end
            chip.time:SetText(roomy and Short12(e.t) .. (team > 0 and " " .. TeamText(team) or "") or "")
            chip:SetAlpha(e.over and 0.5 or 1)
            chip:Show()
        else
            chip:Hide()
        end
    end
    c.more:SetText(extra > 0 and ("+" .. extra) or "")
    local formDay = state.formOpen and c.days == state.form.day
    if sel or picked or formDay then
        S.SetBorder(c.edges, { T.brand[1], T.brand[2], T.brand[3], 0.75 })
    else
        S.SetBorder(c.edges, c.days == 0 and T.soft or T.line)
    end
end

local function PaintGrid()
    local T = S.T()
    local y, m = ViewMonth()
    panel.month:Refresh()
    local first = time({ year = y, month = m, day = 1, hour = 12 })
    local lead = date("*t", first).wday - 1
    local ny, nm = ViewMonth(state.view + 1)
    local numDays = math.floor((time({ year = ny, month = nm, day = 1, hour = 12 }) - first) / 86400 + 0.5)
    local weeks = math.ceil((lead + numDays) / 7)
    local h = math.floor(GRID_H / weeks)
    local byDay = {}
    for _, e in ipairs(state.events) do
        local k = Key(e.t.year, e.t.month, e.t.monthDay)
        byDay[k] = byDay[k] or {}
        table.insert(byDay[k], e)
    end
    for i, c in ipairs(panel.cells) do
        if i <= weeks * 7 then
            local dt = date("*t", first + (i - 1 - lead) * 86400)
            local k = Key(dt.year, dt.month, dt.day)
            if c.k ~= k then c.k, c.off = k, 0 end
            c.y, c.m, c.d = dt.year, dt.month, dt.day
            c.days = DaysTo(dt.year, dt.month, dt.day)
            c.list = byDay[k] or {}
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", panel.grid, "TOPLEFT", ((i - 1) % 7) * CELL_W, -math.floor((i - 1) / 7) * h)
            c:SetSize(CELL_W - 2, h - 2)
            local inside = dt.month == m
            c.num:SetText(c.days == 0 and (dt.day .. " |cffd6c49eToday|r") or inside and dt.day or (MON[dt.month] .. " " .. dt.day))
            local col = (c.days >= 0 and inside) and T.text or T.dim
            c.num:SetTextColor(col[1], col[2], col[3])
            c.bg:SetAlpha(inside and 1 or 0.35)
            c.born = GH.Birthdays and GH.Birthdays.On(dt.year, dt.month, dt.day) or {}
            c.gift:SetShown(#c.born > 0)
            c.gift:SetAlpha(inside and 1 or 0.4)
            if #c.born > 0 then
                c.gift.text:SetText(#c.born > 1 and "x " .. #c.born or (GH.Short(c.born[1]):match("^%S+")))
            end
            PaintCell(c)
            c:Show()
        else
            c:Hide()
        end
    end
    panel.empty:SetText(state.locked and "The calendar can't be read right now.\nIt comes back after combat." or "")
    panel.emptyBox:SetShown(state.locked)
end

local function NameColor(p)
    local c = p.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[p.class]
    if c then return c.r, c.g, c.b end
    return 0.88, 0.88, 0.88
end

-- first names fit the columns; two people sharing one get their last initial ("Cys V.").
-- Hovering shows the full name.
local function FirstNames(list)
    local seen, out = {}, {}
    for _, p in ipairs(list) do
        local first = Who(p.name):match("^%S+") or "?"
        seen[first] = (seen[first] or 0) + 1
    end
    for _, p in ipairs(list) do
        local first, last = Who(p.name):match("^(%S+)%s*(%S*)")
        first = first or "?"
        out[p] = (seen[first] > 1 and last and last ~= "") and (first .. " " .. last:sub(1, 1) .. ".") or first
    end
    return out
end

local STAR = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1"

-- your own seat, for the line under your answer
local function SeatText(e, list, by)
    local _, who = You(e)
    who = who and who:lower()
    for _, p in ipairs(who and by and list or {}) do
        local q = by[p]
        if q and q.low == who then
            if q.held then
                -- held until a day before the raid
                local _, _, _, wday = DayAfter(e.t, -1)
                return ("|cffffd100Seat held until %s %s|r"):format(WD[wday] or "", H12(e.t.hour, e.t.minute))
            end
            if q.seat then return "|cff4fd66bYou have a seat|r" end
            if q.wait then return ("|cffffd100Number %d on the waitlist|r"):format(q.wait) end
            if q.core and p.b == 2 then return "|cffffd100Your seat isn't held anymore|r" end
        end
    end
    return ""
end

-- who is coming, from y down: totals, classes, a column per role, then one line per other group
local function PaintWho(y, bottom)
    local d = panel.detail
    local list = state.invites
    d.whoHead:ClearAllPoints()
    d.whoHead:SetPoint("TOPLEFT", 12, y)
    d.invBtn:ClearAllPoints()
    d.invBtn:SetPoint("TOPRIGHT", -12, y + 4)
    for _, l in ipairs(d.lines) do l:Hide() end
    for _, s in ipairs(d.mk.classes) do s:Hide() end
    d.who:SetShown(list ~= nil)
    if not list then
        d.whoHead:SetText("Who is coming" .. (state.opened and "  |cffd6c49eLoading...|r" or ""))
        d.whoMore:SetText("")
        return
    end
    local short = FirstNames(list)
    local n = { 0, 0, 0, 0, 0 }
    local discord = 0
    local classes, order, classWho = {}, {}, {}
    local roles = { T = {}, H = {}, M = {}, R = {}, F = {}, none = {} }
    local rest = { {}, {}, {}, {}, {} }
    local wait, by, info = {}, state.seatBy, state.seatInfo   -- with raid teams: seats like on the Discord post
    for _, p in ipairs(list) do
        n[p.b] = n[p.b] + 1
        local q = by and by[p]
        if p.b == 1 and p.dc then discord = discord + 1 end
        if q and q.wait then
            table.insert(wait, p)
        elseif p.b == 1 or (q and q.seat) then
            table.insert(roles[NormRole(q and q.sr or p.role) or "none"], p)
            if p.class then
                if not classes[p.class] then classes[p.class] = 0; order[#order + 1] = p.class; classWho[p.class] = {} end
                classes[p.class] = classes[p.class] + 1
                table.insert(classWho[p.class], p)
            end
        else
            table.insert(rest[p.b], p)
        end
    end
    table.sort(order, function(a, b)
        if classes[a] ~= classes[b] then return classes[a] > classes[b] end
        return a < b
    end)
    table.sort(wait, function(a, b) return by[a].wait < by[b].wait end)
    local aim = state.want
    if not aim and info and info.plan then
        aim = { size = info.size, T = info.plan.tanks, H = info.plan.healers, M = info.plan.melee, R = info.plan.ranged }
    end
    local total = info and ("%d of %d seats, %d going"):format(info.taken, info.size, n[1])
        or aim and ("%d going, %d seats"):format(n[1], aim.size)
        or n[1] .. " going" .. (discord > 0 and (" (%d from Discord)"):format(discord) or "")
    d.whoHead:SetText("Who is coming  |cffd6c49e" .. total .. "|r")
    y = y - 18

    -- classes of the people going
    if #order > 0 then
        d.mk:ClearAllPoints()
        d.mk:SetPoint("TOPLEFT", 12, y)
        for i, s in ipairs(d.mk.classes) do
            local c = order[i]
            if c then
                SetClassIcon(s.icon, c)
                s.text:SetText(classes[c])
                s.title = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[c]) or (c:sub(1, 1) .. c:sub(2):lower())
                s.who = classWho[c]
                s:Show()
            end
        end
        y = y - 22
    end

    -- the other groups sit at the bottom, one line each, only when there is someone in them
    local groups = { { "Flex", roles.F, "F" }, { "No role picked", roles.none }, { "Waitlist", wait }, { "Tentative", rest[2] }, { "Standby", rest[3] },
        { "Not coming", rest[4] }, { "No answer", rest[5] } }
    local used = {}
    for _, g in ipairs(groups) do if #g[2] > 0 then used[#used + 1] = g end end
    for i = #used, 1, -1 do
        local l, g = d.lines[i], used[i]
        l:ClearAllPoints()
        l:SetPoint("BOTTOMLEFT", d.body, "BOTTOMLEFT", 12, bottom + (#used - i) * 18)
        l:SetPoint("RIGHT", d.body, "RIGHT", -12, 0)
        l.title, l.who = g[1], g[2]
        SetRoleIcon(l.icon, g[3])
        l.text:SetPoint("LEFT", g[3] and 18 or 0, 0)
        local names = {}
        for k, p in ipairs(g[2]) do
            local r, gr, b = NameColor(p)
            names[k] = (g[2] == wait and by[p].wait .. ". " or "") .. ("|cff%02x%02x%02x%s|r"):format(math.floor(r * 255 + 0.5), math.floor(gr * 255 + 0.5), math.floor(b * 255 + 0.5), short[p])
        end
        l.text:SetText(("%s |cffd6c49e%d|r   %s"):format(g[1], #g[2], table.concat(names, ", ")))
        l:Show()
    end

    -- role columns fill what is left
    local height = d:GetHeight()
    if not height or height < 100 then height = DETAIL_H end
    local space = height + y - bottom - #used * 18 - 8
    d.who:ClearAllPoints()
    d.who:SetPoint("TOPLEFT", 10, y)
    d.who:SetPoint("RIGHT", d.body, "RIGHT", -10, 0)
    d.who:SetHeight(math.max(40, space))
    local rows = math.max(1, math.floor((space - 24) / ROW_H))
    local most = 0
    for _, c in ipairs(d.cols) do most = math.max(most, #roles[c.role]) end
    local cut = most > rows
    if cut then rows = math.max(1, rows - 1) end   -- room for the scroll note
    state.whoMax = math.max(0, most - rows)
    state.whoOff = math.min(state.whoOff, state.whoMax)
    for _, c in ipairs(d.cols) do
        local people = roles[c.role]
        -- "Melee 3/8": how many of the number wanted
        local max = aim and aim[c.role]
        c.head:SetText(("%s |cff%s%d%s|r"):format(c.title, max and #people >= max and "4fd66b" or "d6c49e", #people, max and "/" .. max or ""))
        for i = 1, math.max(rows, #c.rows) do
            local p = i <= rows and people[state.whoOff + i] or nil
            local r = c.rows[i]
            if p and not r then r = c:NewRow(i) end
            if r then
                r.data = p
                if p then
                    SetClassIcon(r.cls, p.class)
                    r.name:SetText((p.clash and "|cfff0a04b!|r " or "") .. short[p])
                    r.name:SetTextColor(NameColor(p))
                    local q = by and by[p]
                    r.seat = q
                    r.star:SetShown(q and q.core or false)
                    r.tag:SetText(q and q.held and "held" or "")
                    r.name:SetPoint("RIGHT", q and q.held and -24 or 0, 0)
                end
                r:SetShown(p ~= nil)
            end
        end
    end
    d.whoMore:SetText(cut and "Scroll for more" or "")
end

local function PaintDetail(e)
    local d = panel.detail
    d.body:SetShown(e and true or false)
    d.none:SetShown(not e)
    if not e then
        d.none:SetText(state.locked and "" or GH.Prep.IAmOfficer() and "Nothing coming up.\nClick a day, or New event, to plan a raid."
            or "Nothing coming up.\nRaids show here when an officer adds one.")
        return
    end
    local announce = e.ct == "GUILD_ANNOUNCEMENT"
    local title, team = TitleTeam(e)
    d.title:SetText(title .. (team > 0 and "  " .. TeamText(team, true) or ""))
    d.you:SetText(announce and "" or YouText(e))
    local list = not announce and state.invites or nil
    state.seatBy, state.seatInfo = nil, nil
    if list and GH.RaidInvite then state.seatBy, state.seatInfo = GH.RaidInvite.SeatsOf(e.key, list) end
    d.seat:SetText(SeatText(e, list, state.seatBy))
    d.when:SetText((announce and "Announcement" or (TYPES[e.type] or "Event")) .. "  -  " .. WhenText(e.t)
        .. "  |cffb3a78c(" .. (e.past and "started" or "realm time") .. ")|r")
    local info = state.info
    local by = info and info.creator
    if announce then
        d.by:SetText(by and ("Posted by " .. Who(by)) or "")
    elseif e.it == SIGNUP then
        d.by:SetText("Sign-up event" .. (by and (" by " .. Who(by)) or ""))
    else
        d.by:SetText("Invite" .. ((e.by and e.by ~= "") and (" from " .. Who(e.by)) or (by and (" from " .. Who(by)) or "")))
    end
    local y = -70
    local desc, want = info and info.description or "", nil
    if e.type == 0 and not announce then desc, want = ReadLine(desc) end
    state.want = want and want.size > 0 and want or nil
    d.desc:SetText(desc)
    d.desc:SetShown(desc ~= "")
    if desc ~= "" then
        local tall = announce and 200 or d.desc:GetStringWidth() > 360 and 28 or 14
        d.desc:SetHeight(tall)
        if d.desc.SetMaxLines then d.desc:SetMaxLines(announce and 14 or 2) end
        y = y - tall - 6
    end
    -- raid prep targets due that day
    local prep = UI.PrepFor(e)
    d.prep.list = prep
    if prep and #prep > 0 then
        local done, names = 0, {}
        for _, t in ipairs(prep) do
            if (t._deliv or 0) >= t.n then done = done + 1 end
            names[#names + 1] = GH.Prof.ItemName(t.it) or ("Item " .. t.it)
        end
        d.prep.text:SetText(("|cffe8b54aRaid prep:|r %d due, %d done  |cffd6c49e%s|r"):format(#prep, done, table.concat(names, ", ")))
        d.prep:ClearAllPoints()
        d.prep:SetPoint("TOPLEFT", 12, y)
        d.prep:SetPoint("RIGHT", d.body, "RIGHT", -12, 0)
        d.prep:Show()
        y = y - 22
    else
        d.prep:Hide()
    end
    if Buttons(e, y) then y = y - 34 end
    -- edit / delete (creator or moderator)
    local ok, can = pcall(C_Calendar.ContextMenuEventCanEdit, e.off, e.day, e.idx)
    local canEdit = ok and can and not e.past and true or false
    d.editBtn:SetShown(canEdit)
    d.delBtn:SetShown(canEdit)
    -- Post to Discord (officers, upcoming sign-up / invite events)
    local canDisc = GH.Prep.IAmOfficer() and not announce and not e.past
    d.discBtn:SetShown(canDisc)
    if canDisc then
        d.discBtn:ClearAllPoints()
        if canEdit then
            d.discBtn:SetPoint("LEFT", d.delBtn, "RIGHT", 4, 0)
        else
            d.discBtn:SetPoint("BOTTOMLEFT", d.body, "BOTTOMLEFT", 10, 10)
        end
        -- Post to Discord -> Reload to send (stays until you do) -> Update Discord
        local s = Posted(e.key) and Disc().ev[e.key]
        local sent = s and s.sent
        d.discBtn:SetLabel(not s and "Post to Discord" or sent and "Update Discord" or "|cff4fd66bReload to send|r")
        if not s then d.discNote:SetText("")
        elseif not sent then d.discNote:SetText("|cfff0a04bNot sent yet|r")
        elseif DiscordFor(e.key) then d.discNote:SetText("|cff4fd66bOn Discord|r")
        else d.discNote:SetText("|cff4fd66bSent|r " .. date("%a %I:%M %p", sent):gsub(" 0", " ")) end
    end
    d.discNote:SetShown(canDisc)
    d.whoHead:SetShown(not announce)
    d.invBtn:SetShown(not announce and not e.over and GH.RaidInvite ~= nil and GH.RaidInvite.Allowed())
    d.mk:SetShown(not announce)
    if announce then
        d.who:Hide()
        d.whoHead:SetText("")
        for _, l in ipairs(d.lines) do l:Hide() end
    else
        PaintWho(y, (canEdit or canDisc) and 38 or 10)
    end
end

local function PaintForm()
    local edit = state.edit ~= nil
    panel.formHead:SetText(edit and "Edit event" or "New event")
    panel.formNote:SetText(edit and "Change what you need, then Save." or "Click a day on the calendar to pick it.")
    panel.addBtn:SetLabel(edit and "Save" or "Add event")
    panel.LayoutForm()
    panel.kindDrop:SetShown(not edit)
    panel.kindDrop:Refresh()
    panel.extra:SetShown(not edit and state.form.kind ~= "a")
    panel.dayDrop:Refresh()
    panel.roleNew:Refresh()
    panel.discNew:Refresh()
    panel.tellNew:Refresh()
end

function Paint()
    if not panel or not panel:IsShown() then return end
    local e = Selected()
    if not e then
        -- the next one coming up
        for _, x in ipairs(state.events) do
            if not x.over then e = x; break end
        end
        state.sel = e and e.key or nil
    end
    if e and state.tried ~= e.key then OpenSel() end
    PaintGrid()
    panel.newBtn:SetShown(GH.Prep.IAmOfficer() and not state.formOpen)
    panel.detail:SetShown(not state.formOpen)
    panel.formBox:SetShown(state.formOpen)
    if state.formOpen then PaintForm() else PaintDetail(e) end
end
UI.Paint = Paint

-- Raid Prep targets whose due day is the event's day (realm date vs your local due day)
function UI.PrepFor(e)
    if not e or not GH.Prep or not GH.Prep.All then return nil end
    local ok, list = pcall(GH.Prep.All)
    if not ok or not list then return nil end
    local out = {}
    for _, t in ipairs(list) do
        if t.du and t.du > 0 then
            local d = date("*t", t.du - 60)
            if d.year == e.t.year and d.month == e.t.month and d.day == e.t.monthDay then out[#out + 1] = t end
        end
    end
    return out
end

-- the guild raid (else any guild event) on a Raid Prep due day: its title, nil when none
function UI.RaidOn(du)
    if not du or du <= 0 then return nil end
    if not state.read and not (CalendarFrame and CalendarFrame:IsShown()) then Rescan() end
    local d = date("*t", du - 60)
    local title
    for _, e in ipairs(state.events) do
        if e.ct == "GUILD_EVENT" and d.year == e.t.year and d.month == e.t.month and d.day == e.t.monthDay then
            if e.type == 0 then return e.title end
            title = title or e.title
        end
    end
    return title
end

-- open the tab on one event (reminder pop-up)
function UI.Select(key)
    state.sel = key
    if state.formOpen then ExitEdit() end
    local e = Selected()
    if e and e.off >= -1 and e.off <= 1 then state.view = e.off end
    if GH.Window and GH.Window.Open then GH.Window.Open(nil, "cal") end
    Paint()
end

-- the usual numbers for a raid of this size: the ones you used last time
local function FillSeats(size)
    local f = state.form
    f.size = size
    local n = GH.db.settings.calSeats and GH.db.settings.calSeats[size] or DEFAULT_SEATS[size] or { 0, 0, 0, 0 }
    f.T, f.H, f.M, f.R = n[1], n[2], n[3], n[4]
end
local function RaidOf(title)
    title = (title or ""):lower()
    local hit
    for _, r in ipairs(RAIDS) do
        if title:find(r[3], 1, true) then
            if hit then return nil end   -- "Barrow Deeps or Hyjal"
            hit = r
        end
    end
    return hit
end
local function PickRaid(name)
    local f = state.form
    f.raid = name
    for _, r in ipairs(RAIDS) do
        if r[1] == name then
            panel.titleBox:SetText(name)
            FillSeats(r[2])
        end
    end
    Paint()
end

local function FillForm(e)
    local f = state.form
    local now = C_DateAndTime.GetCurrentCalendarTime()
    f.day = math.max(0, math.floor((Noon(e.t) - Noon(now)) / 86400 + 0.5))
    f.type = e.type or 4
    f.hour = e.t.hour % 12 == 0 and 12 or e.t.hour % 12
    f.min = e.t.minute - e.t.minute % 15
    f.ampm = e.t.hour >= 12 and "PM" or "AM"
    local title, desc = e.title or "", state.opened == e.key and state.info and state.info.description or ""
    f.raid, f.team, f.size = "", 0, 0
    if f.type == 0 then
        local _, team = TitleTeam(e)
        local line
        title = SplitTitle(title)
        desc, line = ReadLine(desc)
        local r = RaidOf(title)
        f.raid, f.team = r and r[1] or "", team
        if line and line.size > 0 then
            f.size, f.T, f.H, f.M, f.R = line.size, line.T, line.H, line.M, line.R
        else
            FillSeats(0)   -- made without seats: stays like that until a number is picked
        end
    end
    panel.titleBox:SetText(title)
    panel.descBox:SetText(desc)
    for _, dd in ipairs(panel.formDrops) do dd:Refresh() end
end

-- open the form empty, on a day (days from today)
local function OpenNew(day)
    state.edit, state.formOpen = nil, true
    state.form.day = day or 0
    state.form.raid = ""
    state.form.team = GH.db.settings.calTeam or (ManyTeams() and 1 or 0)
    FillSeats(0)
    for _, dd in ipairs(panel.formDrops) do dd:Refresh() end
    Msg("")
    Paint()
end

local function EnterEdit(e)
    -- without its description, Save would take the text and the seats off the event
    if state.opened ~= e.key or not state.info then
        state.sel = e.key
        OpenSel()
        Msg("Loading the event, press Edit again in a moment.")
        return
    end
    state.edit, state.formOpen = e.key, true
    FillForm(e)
    Msg("")
    Paint()
end

-- close the form (new or edit)
function ExitEdit()
    state.edit, state.formOpen = nil, false
    panel.titleBox:SetText("")
    panel.descBox:SetText("")
    panel.titleBox:ClearFocus()
    panel.descBox:ClearFocus()
    Paint()
end

local function Delete(e)
    local ok, err = pcall(function()
        C_Calendar.ContextMenuSelectEvent(e.off, e.day, e.idx)
        C_Calendar.ContextMenuEventRemove()
    end)
    if not ok then Msg("The game would not delete it: " .. tostring(err), true); return end
    if state.edit == e.key then ExitEdit() end
    -- its Discord post turns into "Cancelled" at the next reload / logout
    local dc = Disc()
    if dc and dc.ev[e.key] then dc.ev[e.key].cancelled = true end
    state.sel, state.tried, state.opened = nil, nil, nil
    Msg("Deleted " .. e.title .. ".")
    UI.PaintSoon(true)
end
UI.EnterEdit, UI.Delete = EnterEdit, Delete

-- from Comm: a guildmate's role for an event, and a request to resend ours
function UI.OnRole(text, sender)
    local key, role = text:match("^E~([^~]+)~(%a?)$")
    if not key or not sender then return end
    SetRole(key, sender, NormRole(role))
    if state.opened == key then ReadOpen() end
    UI.PaintSoon()
end

function UI.OnAsk(text)
    local key = text:match("^F~([^~]+)$")
    if not key or answering[key] or not RoleOf(key, GH.Me()) then return end
    answering[key] = true
    -- spread the answers out a little
    C_Timer.After(1 + math.random() * 4, function()
        answering[key] = nil
        SendRole(key)
    end)
end

local paintTimer
function UI.PaintSoon(rescan)
    if rescan then state.dirty = true end
    if not panel or not panel:IsShown() or paintTimer then return end
    paintTimer = C_Timer.NewTimer(0.2, function()
        paintTimer = nil
        if state.dirty then state.dirty = false; Rescan() end
        Paint()
    end)
end

GH.On("CALENDAR_UPDATE_EVENT_LIST", function() UI.PaintSoon(true) end)
GH.On("CALENDAR_UPDATE_GUILD_EVENTS", function() UI.PaintSoon(true) end)
GH.On("CALENDAR_NEW_EVENT", function() UI.PaintSoon(true) end)
GH.On("CALENDAR_OPEN_EVENT", function() ReadOpen(); UI.PaintSoon(true) end)
GH.On("CALENDAR_UPDATE_EVENT", function() ReadOpen(); UI.PaintSoon(true) end)
GH.On("CALENDAR_UPDATE_INVITE_LIST", function() ReadOpen(); UI.PaintSoon(true) end)
GH.On("CALENDAR_CLOSE_EVENT", function() state.opened = nil end)
GH.On("CALENDAR_UPDATE_ERROR", function(reason)
    if panel and panel:IsShown() and type(reason) == "string" then Msg(reason, true) end
end)
GH.On("PLAYER_REGEN_ENABLED", function() if state.locked then UI.PaintSoon(true) end end)

--------------------------------------------------------------------------------
-- Reminder: a pop-up 15 minutes before an event you said yes / maybe to
--------------------------------------------------------------------------------
local REMIND_MIN = 15
local YES = { [1] = true, [3] = true, [5] = true, [6] = true, [8] = true, [101] = true, [102] = true }
local reminded = {}
local function CheckReminders()
    if not GH.db or InCombatLockdown() or not IsInGuild() then return end
    -- don't move the game's calendar while someone is browsing it
    if CalendarFrame and CalendarFrame:IsShown() then return end
    Rescan()
    if not GH.db.settings.calRemind then return end
    local now = C_DateAndTime.GetCurrentCalendarTime()
    local nowT = time({ year = now.year, month = now.month, day = now.monthDay, hour = now.hour, min = now.minute })
    for _, e in ipairs(state.events) do
        if YES[You(e) or 7] and not reminded[e.key] and e.ct == "GUILD_EVENT" then
            local t = time({ year = e.t.year, month = e.t.month, day = e.t.monthDay, hour = e.t.hour, min = e.t.minute })
            local mins = (t - nowT) / 60
            if mins >= 0 and mins <= REMIND_MIN then
                reminded[e.key] = true
                if GH.Toast and GH.Toast.Add then
                    local text = mins < 1 and (e.title .. " starts now.")
                        or ("%s starts in %d min (%s)."):format(e.title, math.floor(mins + 0.5), H12(e.t.hour, e.t.minute))
                    local key = e.key
                    GH.Toast.Add(text, e.icon or ICONS[e.type] or 134400, nil, function() UI.Select(key) end)
                end
            end
        end
    end
    if panel and panel:IsShown() then Paint() end
end
--------------------------------------------------------------------------------
-- Discord: every few minutes, quietly re-read the events marked for Discord so the
-- post is current at the next reload / logout, even if nobody opened the Calendar tab.
-- Only while no calendar (ours or the game's) is open, and never in combat.
--------------------------------------------------------------------------------
local BG_EVERY = 300
local bg = { q = nil, cur = nil, last = -BG_EVERY }

local function BgFree()
    return not (panel and panel:IsShown()) and not (CalendarFrame and CalendarFrame:IsShown()) and not InCombatLockdown()
end

local function BgRead(e)
    if not C_Calendar.IsEventOpen() then return end
    pcall(function()
        local info = C_Calendar.GetEventInfo()
        if info and info.title == e.title and not OtherDay(e, info) then
            local list = ReadInvites(e)
            Snap(e, info, list)
            Count(e, list)
        end
    end)
end

local function BgNext()
    bg.cur = nil
    local e = bg.q and table.remove(bg.q, 1)
    if not e or not BgFree() then bg.q = nil; return end
    local ok, res = pcall(C_Calendar.OpenEvent, e.off, e.day, e.idx)
    if not ok or res == false then return BgNext() end
    bg.cur = e
    AskRoles(e.key)
    C_Timer.After(2.5, function()
        if bg.cur ~= e then return end
        if BgFree() then
            BgRead(e)
            pcall(C_Calendar.CloseEvent)
        end
        BgNext()
    end)
end

local function BgRefresh(force)
    local d = Disc()
    if bg.q or bg.cur or not d or not next(d.ev) or not IsInGuild() or not BgFree() then return end
    if not force and GetTime() - bg.last < BG_EVERY then return end
    bg.last = GetTime()
    Rescan()
    local q = {}
    for _, e in ipairs(state.events) do
        if d.ev[e.key] and e.ct == "GUILD_EVENT" and not e.past then q[#q + 1] = e end
    end
    if #q > 0 then bg.q = q; BgNext() end
end

--------------------------------------------------------------------------------
-- For the Home page: the next raid (else the next event) and its role counts
--------------------------------------------------------------------------------
UI.SetRoleIcon, UI.WhenText, UI.YouText = SetRoleIcon, WhenText, YouText
UI.ICONS = ICONS

-- returns the event, its role counts (nil until read) and whether the calendar is locked
function UI.Next(rescan)
    -- don't move the game's calendar while someone is browsing it
    if rescan and not (CalendarFrame and CalendarFrame:IsShown()) then Rescan() end
    local first
    for _, e in ipairs(state.events) do
        if e.ct == "GUILD_EVENT" and not e.past then
            if e.type == 0 then return e, tally[e.key], state.locked end
            first = first or e
        end
    end
    return first, first and tally[first.key], state.locked
end

-- quietly open that event to count its sign-ups (at most every 2 minutes per event)
local readAt = {}
function UI.ReadRoles(e)
    if not e or bg.q or bg.cur or not BgFree() then return end
    if readAt[e.key] and GetTime() - readAt[e.key] < 120 then return end
    readAt[e.key] = GetTime()
    bg.q = { e }
    BgNext()
end

-- the guild's raid teams or Discord sign-ups changed
GH.Listen("BDAY", function() UI.PaintSoon() end)
GH.Listen("SEATS", function()
    if not panel or not panel:IsVisible() then return end
    ReadOpen()
    Paint()
end)

-- For Invite + groups (RaidInvite.lua) and the guild chat line (GuildChat.lua)
UI.SetClassIcon, UI.NameColor, UI.Who, UI.H12, UI.IsMine = SetClassIcon, NameColor, Who, H12, IsMine
function UI.ClashText(p) return ({ "going", "tentative", "standby", "can't come" })[STATUS[p.clash][3]] end
function UI.StatusOf(p) return STATUS[p.st] and STATUS[p.st][1] or "" end
function UI.Type(e) return TYPES[e.type] or "Event" end
function UI.DaysTo(e) return DaysTo(e.t.year, e.t.month, e.t.monthDay) end

-- upcoming guild events (soonest first)
function UI.Upcoming()
    if not state.read and not (CalendarFrame and CalendarFrame:IsShown()) then Rescan() end
    local out = {}
    for _, e in ipairs(state.events) do if e.ct == "GUILD_EVENT" and not e.over then out[#out + 1] = e end end
    return out
end
function UI.Picked() return state.sel end

-- who answered an event, as last read: list, seconds ago
function UI.People(key)
    local l = key and lists[key]
    if l then return l.list, GetTime() - l.t end
end

-- read that list again; false while the calendar is busy or in use
function UI.Load(e)
    if not e or bg.q or bg.cur or not BgFree() then return false end
    readAt[e.key] = GetTime()
    bg.q = { e }
    BgNext()
    return true
end

-- look for new events now (does nothing in combat or while a calendar is in use)
local pollAt
function UI.PollSoon(ask)
    if pollAt then return end
    pollAt = true
    if ask and BgFree() then pcall(C_Calendar.OpenCalendar) end
    C_Timer.After(3, function()
        pollAt = nil
        if BgFree() and IsInGuild() then Rescan() end
    end)
end
GH.On("CALENDAR_NEW_EVENT", function() UI.PollSoon() end)
GH.On("CALENDAR_UPDATE_GUILD_EVENTS", function() UI.PollSoon() end)

-- what the sign-up button should offer: true while you have not answered
function UI.NeedsAnswer(e)
    return e and not You(e) and true or false
end

GH.On("PLAYER_LOGIN", function()
    C_Timer.After(15, function()
        pcall(C_Calendar.OpenCalendar)
        C_Timer.After(5, CheckReminders)
        C_Timer.NewTicker(60, CheckReminders)
        -- ask the server for events added by others
        C_Timer.NewTicker(300, function() if IsInGuild() then UI.PollSoon(true) end end)
        C_Timer.After(15, function() BgRefresh(true) end)
        C_Timer.NewTicker(60, function() BgRefresh() end)
    end)
end)

--------------------------------------------------------------------------------
-- Build (called by the main window once)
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

-- hover on a class icon or a group line: everyone in it
local function PeopleTip(f)
    if not f.who then return end
    GameTooltip:SetOwner(f, "ANCHOR_TOP")
    GameTooltip:SetText(("%s  |cffd6c49e%d|r"):format(f.title or "", #f.who), 1, 0.82, 0)
    for _, p in ipairs(f.who) do
        local r, g, b = NameColor(p)
        GameTooltip:AddDoubleLine(Who(p.name), p.role and ROLE[p.role] and ROLE[p.role][1] or "", r, g, b, 0.84, 0.77, 0.62)
    end
    GameTooltip:Show()
end
local function HideTip() GameTooltip:Hide() end

-- a day was clicked: with the form open it sets the form's day, else officers start a new event
local function ClickDay(c)
    if c.days < 0 then return end
    if state.formOpen then
        state.form.day = c.days
        Paint()
    elseif GH.Prep.IAmOfficer() then
        OpenNew(c.days)
    end
end

local function BuildCell(parent)
    local T = S.T()
    local c = CreateFrame("Button", nil, parent)
    c.bg = S.Tex(c, "BACKGROUND", T.card)
    c.bg:SetAllPoints()
    c.hl = S.Tex(c, "BACKGROUND", T.cardHover, 1)
    c.hl:SetAllPoints()
    c.hl:Hide()
    c.edges = S.Border(c, T.line)
    c.num = S.Text(c, 10, T.text)
    c.num:SetPoint("TOPLEFT", 4, -3)
    c.num:SetWordWrap(false)
    c.more = S.Text(c, 10, T.soft, "RIGHT")
    c.more:SetPoint("TOPRIGHT", -3, -3)
    -- birthdays: one line at the bottom of the day
    local g = CreateFrame("Button", nil, c)
    g:SetPoint("BOTTOMLEFT", 2, 2)
    g:SetPoint("BOTTOMRIGHT", -2, 2)
    g:SetHeight(BORN_H - 1)
    g.hl = S.Tex(g, "BACKGROUND", { 1, 1, 1, 0.07 })
    g.hl:SetAllPoints()
    g.hl:Hide()
    g.icon = g:CreateTexture(nil, "ARTWORK")
    g.icon:SetSize(12, 12)
    g.icon:SetPoint("LEFT", 2, 0)
    g.icon:SetTexture("Interface\\Icons\\INV_Misc_Gift_01")
    g.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    g.text = S.Text(g, 10, T.accent)
    g.text:SetPoint("LEFT", g.icon, "RIGHT", 4, 0)
    g.text:SetPoint("RIGHT", -1, 0)
    g.text:SetWordWrap(false)
    g:SetScript("OnClick", function()
        if state.formOpen then ClickDay(c)
        elseif #c.born == 1 and GH.RosterPanel then GH.RosterPanel.Select(c.born[1])
        else GH.Window.Open(nil, "birthdays") end
    end)
    g:SetScript("OnEnter", function(s)
        s.hl:Show()
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        GameTooltip:SetText(#c.born == 1 and "Birthday" or "Birthdays", 1, 1, 1)
        for _, who in ipairs(c.born) do GameTooltip:AddLine(GH.Short(who), 0.91, 0.71, 0.29) end
        GameTooltip:AddLine(DayLabel(c.y, c.m, c.d), 0.84, 0.77, 0.62)
        GameTooltip:Show()
    end)
    g:SetScript("OnLeave", function(s) s.hl:Hide(); GameTooltip:Hide() end)
    c.gift = g
    c.list, c.off, c.chips, c.born = {}, 0, {}, {}
    c:SetScript("OnClick", ClickDay)
    c:SetScript("OnEnter", function(s)
        s.hl:Show()
        local add = s.days >= 0 and (state.formOpen or GH.Prep.IAmOfficer())
        if not add and #s.born == 0 then return end
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        GameTooltip:SetText(DayLabel(s.y, s.m, s.d), 1, 1, 1)
        for _, who in ipairs(s.born) do GameTooltip:AddLine("Birthday: " .. GH.Short(who), 0.91, 0.71, 0.29) end
        if add then GameTooltip:AddLine(state.formOpen and "Click to use this day." or "Click to add an event on this day.", 0.84, 0.77, 0.62) end
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function(s) s.hl:Hide(); GameTooltip:Hide() end)
    c:EnableMouseWheel(true)
    c:SetScript("OnMouseWheel", function(s, delta)
        s.off = math.max(0, math.min(math.max(0, #s.list - CHIPS), s.off - delta))
        PaintCell(s)
    end)
    for i = 1, CHIPS do
        local b = CreateFrame("Button", nil, c)
        b.hl = S.Tex(b, "BACKGROUND", { 1, 1, 1, 0.07 })
        b.hl:SetAllPoints()
        b.hl:Hide()
        b.sel = S.Tex(b, "BACKGROUND", T.selected, 1)
        b.sel:SetAllPoints()
        b.bar = S.Tex(b, "ARTWORK", T.soft)
        b.bar:SetWidth(2)
        b.bar:SetPoint("TOPLEFT", 1, -1)
        b.bar:SetPoint("BOTTOMLEFT", 1, 1)
        b.text = S.Text(b, 10, T.text)
        b.text:SetPoint("TOPLEFT", 6, 0)
        b.text:SetPoint("RIGHT", -1, 0)
        b.text:SetJustifyV("TOP")
        if b.text.SetMaxLines then b.text:SetMaxLines(2) end
        b.time = S.Text(b, 10, SOFT)
        b.time:SetPoint("TOPLEFT", b.text, "BOTTOMLEFT", 0, -1)
        b:SetScript("OnClick", function(s)
            if not s.data then return end
            if state.formOpen then ClickDay(c); return end
            if state.sel ~= s.data.key then
                state.sel = s.data.key
                Msg("")
                OpenSel()
            end
            Paint()
        end)
        b:SetScript("OnEnter", function(s)
            s.hl:Show()
            local e = s.data
            if not e then return end
            GameTooltip:SetOwner(s, "ANCHOR_TOP")
            local title, team = TitleTeam(e)
            GameTooltip:SetText(title, 1, 1, 1)
            if team > 0 then GameTooltip:AddLine(TeamText(team, true), 1, 1, 1) end
            GameTooltip:AddLine(WhenText(e.t), 0.84, 0.77, 0.62)
            if e.ct ~= "GUILD_ANNOUNCEMENT" then GameTooltip:AddLine(YouText(e)) end
            if #c.list > CHIPS then GameTooltip:AddLine("Mouse wheel: more events this day.", 0.84, 0.77, 0.62) end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function(s) s.hl:Hide(); GameTooltip:Hide() end)
        b:Hide()
        c.chips[i] = b
    end
    return c
end

local function BuildForm()
    local T = S.T()
    local f = state.form
    local box = S.Panel(panel, T.field)
    box:SetPoint("TOPLEFT", 398, -10)
    box:SetPoint("BOTTOMRIGHT", -10, 10)
    box:Hide()
    panel.formBox = box
    panel.formHead = Label(box, "New event")
    panel.formHead:SetPoint("TOPLEFT", 18, -16)
    panel.formNote = S.Text(box, 11, SOFT)
    panel.formNote:SetPoint("TOPLEFT", 12, -36)
    local X = 92
    -- every line of the form is a frame of its own, so the raid lines can come and go (LayoutForm)
    local lines = {}
    local function Row(text, parent)
        local line = parent
        if not line then
            line = CreateFrame("Frame", nil, box)
            line:SetSize(380, 24)
            lines[#lines + 1] = line
        end
        local l = S.Text(line, 12, SOFT)
        l:SetPoint("TOPLEFT", 12, -5)
        l:SetText(text)
        return line
    end

    local what = Row("What")
    local typ = S.Dropdown(what, 100, 24, function()
        local items = {}
        for i = 0, 4 do items[#items + 1] = { i, TYPES[i] } end
        return items
    end, function() return f.type end, function(v) f.type = v; Paint() end)
    typ:SetPoint("TOPLEFT", X, 0)
    local kind = S.Dropdown(what, 130, 24, function()
        return { { "s", "Sign-up event" }, { "a", "Announcement" } }
    end, function() return f.kind end, function(v) f.kind = v; Paint() end)
    kind:SetPoint("LEFT", typ, "RIGHT", 6, 0)
    panel.kindDrop = kind
    Tip(kind, "Sign-up event or announcement", "Sign-up: guildmates sign up or say tentative. Announcement: a note on the calendar, no answers.")

    -- raids: which one, how many seats, which team
    local raidLine = Row("Raid")
    raidLine.raid = true
    local raid = S.Dropdown(raidLine, 122, 24, function()
        local items = {}
        for _, r in ipairs(RAIDS) do items[#items + 1] = { r[1], r[1], r[2] .. " man" } end
        items[#items + 1] = { "", "Another raid" }
        return items
    end, function() return f.raid end, PickRaid)
    raid:SetPoint("TOPLEFT", X, 0)
    Tip(raid, "Which raid", "Fills in the title and the seats. You can change both.")
    local size = S.Dropdown(raidLine, 78, 24, function()
        local items, have = { { 0, "No seats" } }, f.size == 0
        for _, n in ipairs({ 10, 15, 20, 25, 40 }) do
            items[#items + 1] = { n, n .. " man" }
            have = have or n == f.size
        end
        if not have then items[#items + 1] = { f.size, f.size .. " man" } end
        return items
    end, function() return f.size end, function(v) FillSeats(v); Paint() end)
    size:SetPoint("LEFT", raid, "RIGHT", 4, 0)
    Tip(size, "How many seats", "Everyone sees the numbers on the event. With the Discord bot and a raid audit page, the seats are given out by them: core raiders first, the rest wait in line.")
    local teamDrop = S.Dropdown(raidLine, 74, 24, function()
        local items = { { 0, "No team" } }
        for i = 1, math.max(4, f.team) do items[#items + 1] = { i, "Team " .. i } end
        return items
    end, function() return f.team end, function(v) f.team = v; Paint() end)
    teamDrop:SetPoint("LEFT", size, "RIGHT", 4, 0)
    Tip(teamDrop, "Which raid team", "Goes at the end of the title, so it also shows in the game's own calendar and on Discord. That team gets its seats first.")

    local seatRow = Row("Seats")
    seatRow.raid, seatRow.seats = true, true
    local seatDrops, prev = {}, nil
    for _, o in ipairs({ { "T", "tank", "tanks", 8, 63 }, { "H", "healer", "healers", 15, 78 }, { "M", "melee", "melee", 30, 68 }, { "R", "ranged", "ranged", 30, 74 } }) do
        local dd = S.Dropdown(seatRow, o[5], 24, function()
            local items = {}
            for i = 0, math.max(o[4], f[o[1]]) do items[#items + 1] = { i, i .. " " .. (i == 1 and o[2] or o[3]) } end
            return items
        end, function() return f[o[1]] end, function(v) f[o[1]] = v; Paint() end)
        if prev then dd:SetPoint("LEFT", prev, "RIGHT", 2, 0) else dd:SetPoint("TOPLEFT", X, 0) end
        prev = dd
        seatDrops[#seatDrops + 1] = dd
        Tip(dd, "How many " .. o[3], (o[1] == "M" or o[1] == "R")
            and "Seats nobody fits stay open for them until 24 hours before the raid. Then any damage can take them, next in line first."
            or "Seats nobody fits stay open for them.")
    end
    seatRow.note = S.Text(seatRow, 11, SOFT)
    seatRow.note:SetPoint("TOPLEFT", X + 2, -27)

    local titleLine = Row("Title")
    local title = S.EditBox(titleLine, 282, 24)
    title:SetPoint("TOPLEFT", X, 0)
    title:SetMaxLetters(TITLE_MAX)
    title.hint:SetText("Like Barrow Deeps")
    title:SetScript("OnTextChanged", function(e) e.hint:SetShown(e:GetText() == "") end)
    title:SetScript("OnEnterPressed", function(e) e:ClearFocus() end)
    panel.titleBox = title

    local dayLine = Row("Day")
    local day = S.Dropdown(dayLine, 130, 24, DayItems, function() return f.day end, function(v)
        f.day = v
        -- show the month it is in
        local now = C_DateAndTime.GetCurrentCalendarTime()
        local y, m = DayAfter(now, v)
        state.view = math.max(-1, math.min(1, (y - now.year) * 12 + m - now.month))
        Paint()
    end)
    day:SetPoint("TOPLEFT", X, 0)
    panel.dayDrop = day

    local startLine = Row("Start")
    local hour = S.Dropdown(startLine, 50, 24, function()
        local items = {}
        for i = 1, 12 do items[#items + 1] = { i, tostring(i) } end
        return items
    end, function() return f.hour end, function(v) f.hour = v end)
    hour:SetPoint("TOPLEFT", X, 0)
    local min = S.Dropdown(startLine, 54, 24, function()
        return { { 0, ":00" }, { 15, ":15" }, { 30, ":30" }, { 45, ":45" } }
    end, function() return f.min end, function(v) f.min = v end)
    min:SetPoint("LEFT", hour, "RIGHT", 4, 0)
    local ampm = S.Dropdown(startLine, 54, 24, function()
        return { { "AM", "AM" }, { "PM", "PM" } }
    end, function() return f.ampm end, function(v) f.ampm = v end)
    ampm:SetPoint("LEFT", min, "RIGHT", 4, 0)
    local rt = S.Text(startLine, 11, T.dim)
    rt:SetPoint("LEFT", ampm, "RIGHT", 10, 0)
    rt:SetText("realm time")
    panel.formDrops = { typ, raid, size, teamDrop, day, hour, min, ampm }
    for _, dd in ipairs(seatDrops) do panel.formDrops[#panel.formDrops + 1] = dd end

    local descLine = Row("Description")
    local desc = S.EditBox(descLine, 282, 24)
    desc:SetPoint("TOPLEFT", X, 0)
    desc:SetMaxLetters(DESC_MAX)
    desc.hint:SetText("Optional")
    desc:SetScript("OnTextChanged", function(e) e.hint:SetShown(e:GetText() == "") end)
    desc:SetScript("OnEnterPressed", function(e) e:ClearFocus() end)
    panel.descBox = desc

    -- your role and Discord, both remembered for the next event
    local extra = CreateFrame("Frame", nil, box)
    extra:SetSize(380, 50)
    panel.extra = extra
    Row("Your role", extra)
    local role = S.Dropdown(extra, 100, 24, function()
        return ROLE_ITEMS
    end, LastRole, function(v)
        GH.db.calLastRole = GH.db.calLastRole or {}
        GH.db.calLastRole[GH.Me()] = v
    end)
    role.placeholder = "Pick role"
    role:Refresh()
    role:SetPoint("TOPLEFT", X, 0)
    panel.roleNew = role
    Tip(role, "Your role", "Set on the event when you add it, and remembered for the next one.")
    local disc = S.Check(extra, "Post to Discord", WantDisc, function(v) GH.db.settings.calDisc = v end)
    disc:SetPoint("LEFT", role, "RIGHT", 16, 0)
    panel.discNew = disc
    Tip(disc, "Post to Discord", "Marks the new event for Discord by itself. It goes out at your next /reload or logout, with the Discord poster from the Guild Hall GitHub running on this PC.")

    local tell = S.Check(extra, "Tell the guild in guild chat", function() return GH.db.settings.calTell end, function(v) GH.db.settings.calTell = v end)
    tell:SetPoint("TOPLEFT", X, -32)
    panel.tellNew = tell
    Tip(tell, "Tell the guild", "Writes one line in guild chat when a new event is on the calendar, also for events you add in the game's own calendar. Same switch as on the Options page.")

    local add = S.Primary(S.Button(box, 110, 26, "Add event"))
    add:SetScript("OnClick", Create)
    panel.addBtn = add
    Tip(add, "Guild calendar", "Everyone in the guild sees it in the game's calendar too, with or without this addon.")
    local cancel = S.Button(box, 80, 26, "Cancel")
    cancel:SetPoint("LEFT", add, "RIGHT", 6, 0)
    cancel:SetScript("OnClick", function() ExitEdit(); Msg("") end)
    panel.cancelBtn = cancel

    -- puts the lines under each other; the raid ones only for a raid people sign up for
    function panel.LayoutForm()
        local isRaid = IsRaid()
        local y, step = isRaid and -56 or -66, isRaid and 31 or 34
        for _, line in ipairs(lines) do
            local on = (not line.raid or isRaid) and (not line.seats or f.size > 0)
            line:SetShown(on)
            if on then
                line:ClearAllPoints()
                line:SetPoint("TOPLEFT", 0, y)
                y = y - step - (line.seats and 15 or 0)
            end
        end
        local left = f.size - f.T - f.H - f.M - f.R
        seatRow.note:SetText(left < 0 and ("|cffff6060%d too many for %d seats|r"):format(-left, f.size)
            or left > 0 and ("%d of %d set, %d for any damage"):format(f.size - left, f.size, left)
            or ("|cff4fd66bAll %d seats set|r"):format(f.size))
        extra:ClearAllPoints()
        extra:SetPoint("TOPLEFT", 0, y)
        add:ClearAllPoints()
        add:SetPoint("TOPLEFT", X, y - 62)
        for _, dd in ipairs(panel.formDrops) do dd:Refresh() end
    end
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
    panel:SetScript("OnShow", function()
        Prune()
        pcall(C_Calendar.OpenCalendar)
        -- open the picked event again (the Discord refresh may have opened another one)
        state.tried = nil
        Rescan()
        -- a raid that is over by now: go back to the next one
        local e = Selected()
        if e and e.over and not state.formOpen then state.sel = nil end
        Msg("")
        Paint()
    end)

    -- month grid
    panel.month = S.Dropdown(panel, 140, 22, MonthItems, function() return state.view end, function(v) state.view = v; Paint() end)
    panel.month:SetPoint("TOPLEFT", 10, -8)
    local legend = S.Text(panel, 10, SOFT, "RIGHT")
    legend:SetPoint("RIGHT", panel, "TOPLEFT", 386, -19)
    legend:SetText("|cff4fd66bGreen|r you're in   |cffffd100Yellow|r maybe   Tan not signed up")
    local grid = CreateFrame("Frame", nil, panel)
    grid:SetPoint("TOPLEFT", 10, -54)
    grid:SetSize(CELL_W * 7, GRID_H)
    panel.grid = grid
    for i = 1, 7 do
        local w = S.Text(panel, 10, T.dim, "CENTER")
        w:SetPoint("BOTTOMLEFT", grid, "TOPLEFT", (i - 1) * CELL_W, 3)
        w:SetWidth(CELL_W - 2)
        w:SetText(WD[i])
    end
    panel.cells = {}
    for i = 1, 42 do panel.cells[i] = BuildCell(grid) end
    local eb = S.Panel(panel, T.bg, T.border)
    eb:SetPoint("CENTER", grid, "CENTER")
    eb:SetSize(300, 50)
    eb:SetFrameLevel(grid:GetFrameLevel() + 20)
    eb:Hide()
    panel.emptyBox = eb
    panel.empty = S.Text(eb, 11, T.text, "CENTER")
    panel.empty:SetPoint("CENTER")
    panel.empty:SetWidth(280)

    -- New event (officers) and the message line
    local new = S.Button(panel, 100, 26, "New event")
    new:SetPoint("BOTTOMLEFT", 10, 10)
    new:SetScript("OnClick", function() OpenNew(0) end)
    panel.newBtn = new
    Tip(new, "Plan a raid or another event", "You can also click a day on the calendar.")
    panel.msg = S.Text(panel, 11, SOFT)
    panel.msg:SetPoint("LEFT", new, "RIGHT", 10, 0)
    panel.msg:SetWidth(266)
    if panel.msg.SetMaxLines then panel.msg:SetMaxLines(2) end

    BuildForm()

    -- the picked event
    local d = S.Panel(panel, T.field)
    d:SetPoint("TOPLEFT", 398, -10)
    d:SetPoint("BOTTOMRIGHT", -10, 10)
    S.Watermark(d)
    panel.detail = d
    d.none = S.Text(d, 12, SOFT, "CENTER")
    d.none:SetPoint("CENTER")
    d.none:SetWidth(280)
    local body = CreateFrame("Frame", nil, d)
    body:SetAllPoints()
    d.body = body

    d.you = S.Text(body, 12, T.text, "RIGHT")
    d.you:SetPoint("TOPRIGHT", -12, -14)
    d.title = S.Text(body, 16, T.accent)
    d.title:SetPoint("TOPLEFT", 12, -12)
    d.title:SetPoint("RIGHT", d.you, "LEFT", -10, 0)
    d.title:SetWordWrap(false)
    d.when = S.Text(body, 11, T.text)
    d.when:SetPoint("TOPLEFT", 12, -34)
    d.by = S.Text(body, 11, SOFT)
    d.by:SetPoint("TOPLEFT", 12, -50)
    d.seat = S.Text(body, 11, T.text, "RIGHT")
    d.seat:SetPoint("TOPRIGHT", -12, -50)
    d.desc = S.Text(body, 11, T.text)
    d.desc:SetPoint("TOPLEFT", 12, -70)
    d.desc:SetPoint("RIGHT", body, "RIGHT", -12, 0)
    d.desc:SetHeight(28)
    d.desc:SetJustifyV("TOP")
    d.desc:SetWordWrap(true)
    -- raid prep due that day (click: Raid Prep tab)
    local prep = CreateFrame("Button", nil, body)
    prep:SetHeight(16)
    prep.text = S.Text(prep, 11, T.text)
    prep.text:SetAllPoints()
    prep.text:SetWordWrap(false)
    prep:SetScript("OnClick", function() if GH.Window and GH.Window.Open then GH.Window.Open(nil, "prep") end end)
    prep:SetScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Raid prep due this day", 1, 1, 1)
        for _, t in ipairs(s.list or {}) do
            local left = GH.Prof.ItemName(t.it) or ("Item " .. t.it)
            GameTooltip:AddDoubleLine(left, ("%d / %d handed in"):format(t._deliv or 0, t.n), 0.84, 0.77, 0.62, 1, 1, 1)
        end
        GameTooltip:AddLine("Click to open Raid prep.", 0.84, 0.77, 0.62)
        GameTooltip:Show()
    end)
    prep:SetScript("OnLeave", HideTip)
    prep:Hide()
    d.prep = prep

    -- your answer: role, then the gold button, then the plain ones
    d.roleDrop = S.Dropdown(body, 92, 26, function()
        return ROLE_ITEMS
    end, function()
        local e = Selected()
        -- not picked here yet: the role signing up will use
        return e and (RoleOf(e.key, GH.Me()) or LastRole())
    end, function(v)
        local e = Selected()
        if not e then return end
        SetMyRole(e.key, v)
        ReadOpen()
        Paint()
    end)
    d.roleDrop.placeholder = "Pick role"
    Tip(d.roleDrop, "Your role for this event", "Flex: you play what the raid needs (heal or DPS, for example). Guildmates who run Cys's Guild Hall see it.")
    d.main = S.Primary(S.Button(body, 84, 26, "Sign up"))
    d.acts = {}
    for i = 1, 3 do
        local b = S.Button(body, 80, 26, "")
        b:HookScript("OnEnter", function(s)
            if not s.tip then return end
            GameTooltip:SetOwner(s, "ANCHOR_TOP")
            GameTooltip:SetText(s.tip, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:HookScript("OnLeave", function() GameTooltip:Hide() end)
        d.acts[i] = b
    end

    -- who is coming
    d.whoHead = Label(body, "Who is coming")
    d.whoHead:SetPoint("TOPLEFT", 12, -100)
    d.invBtn = S.Button(body, 104, 20, "Invite + groups")
    d.invBtn:SetScript("OnClick", function()
        local e = Selected()
        if e then GH.RaidInvite.Open(e.key) end
    end)
    Tip(d.invBtn, "Invite + groups", "Invite everyone who signed up here, in the game's calendar or on Discord, and sort them into groups.")
    d.invBtn:Hide()
    local mk = CreateFrame("Frame", nil, body)
    mk:SetSize(360, 18)
    mk.classes = {}
    for i = 1, 10 do
        local s = CreateFrame("Frame", nil, mk)
        s:SetSize(32, 18)
        s:SetPoint("LEFT", (i - 1) * 34, 0)
        s.icon = s:CreateTexture(nil, "ARTWORK")
        s.icon:SetSize(15, 15)
        s.icon:SetPoint("LEFT")
        s.text = S.Text(s, 11, T.text)
        s.text:SetPoint("LEFT", s.icon, "RIGHT", 3, 0)
        s:EnableMouse(true)
        s:SetScript("OnEnter", PeopleTip)
        s:SetScript("OnLeave", HideTip)
        s:Hide()
        mk.classes[i] = s
    end
    d.mk = mk

    local who = S.Panel(body, T.bg)
    who:EnableMouseWheel(true)
    who:SetScript("OnMouseWheel", function(_, delta)
        state.whoOff = math.max(0, math.min(state.whoMax or 0, state.whoOff - delta * 2))
        Paint()
    end)
    d.who = who
    d.cols = {}
    local CW = 91
    for i, ro in ipairs(COLUMNS) do
        local c = CreateFrame("Frame", nil, who)
        c:SetPoint("TOPLEFT", 2 + (i - 1) * CW, 0)
        c:SetPoint("BOTTOM", who, "BOTTOM")
        c:SetWidth(CW)
        c.role, c.title, c.rows = ro[1], ro[2], {}
        local ic = c:CreateTexture(nil, "ARTWORK")
        ic:SetSize(14, 14)
        ic:SetPoint("TOPLEFT", 5, -4)
        SetRoleIcon(ic, ro[1])
        c.head = S.Text(c, 11, T.text)
        c.head:SetPoint("LEFT", ic, "RIGHT", 4, 0)
        if i > 1 then
            local l = S.Tex(c, "ARTWORK", T.line)
            l:SetWidth(1)
            l:SetPoint("TOPLEFT", 0, -1)
            l:SetPoint("BOTTOMLEFT", 0, 1)
        end
        function c:NewRow(k)
            local r = CreateFrame("Frame", nil, self)
            r:SetHeight(ROW_H)
            r:SetPoint("TOPLEFT", 5, -22 - (k - 1) * ROW_H)
            r:SetPoint("RIGHT", self, "RIGHT", -2, 0)
            r.cls = r:CreateTexture(nil, "ARTWORK")
            r.cls:SetSize(14, 14)
            r.cls:SetPoint("LEFT")
            -- core raider: a small star on the corner of the class icon, so names keep their room
            r.star = r:CreateTexture(nil, "OVERLAY")
            r.star:SetTexture(STAR)
            r.star:SetSize(9, 9)
            r.star:SetPoint("BOTTOMRIGHT", r.cls, "BOTTOMRIGHT", 3, -2)
            r.star:Hide()
            r.tag = S.Text(r, 9, { 1, 0.82, 0, 1 }, "RIGHT")
            r.tag:SetPoint("RIGHT", -1, 0)
            r.name = S.Text(r, 11, T.text)
            r.name:SetPoint("LEFT", 18, 0)
            r.name:SetPoint("RIGHT")
            r.name:SetWordWrap(false)
            r:EnableMouse(true)
            r:SetScript("OnEnter", function(s)
                local p = s.data
                if not p then return end
                GameTooltip:SetOwner(s, "ANCHOR_TOP")
                GameTooltip:SetText(Who(p.name), NameColor(p))
                if p.lvl and p.lvl > 0 then GameTooltip:AddLine("Level " .. p.lvl, 1, 1, 1) end
                GameTooltip:AddLine(p.dc and "Signed up on Discord" or StatusText(p.st), 0.84, 0.77, 0.62)
                if p.clash then GameTooltip:AddLine("Different answer on Discord: " .. UI.ClashText(p), 0.94, 0.63, 0.29, true) end
                if s.seat and s.seat.core then GameTooltip:AddLine("Core raider: seated first", 1, 0.82, 0) end
                if s.seat and s.seat.held then GameTooltip:AddLine("Tentative: the seat is held until 24 hours before the raid.", 1, 0.82, 0, true) end
                GameTooltip:Show()
            end)
            r:SetScript("OnLeave", HideTip)
            self.rows[k] = r
            return r
        end
        d.cols[i] = c
    end
    d.whoMore = S.Text(who, 10, T.dim, "RIGHT")
    d.whoMore:SetPoint("BOTTOMRIGHT", -6, 4)
    -- Flex, no role, tentative...: one line each under the columns
    d.lines = {}
    for i = 1, 7 do
        local l = CreateFrame("Frame", nil, body)
        l:SetHeight(18)
        l.icon = l:CreateTexture(nil, "ARTWORK")
        l.icon:SetSize(14, 14)
        l.icon:SetPoint("LEFT")
        l.text = S.Text(l, 11, T.text)
        l.text:SetPoint("LEFT")
        l.text:SetPoint("RIGHT")
        l.text:SetWordWrap(false)
        l:EnableMouse(true)
        l:SetScript("OnEnter", PeopleTip)
        l:SetScript("OnLeave", HideTip)
        l:Hide()
        d.lines[i] = l
    end

    d.editBtn = S.Button(body, 56, 20, "Edit")
    d.editBtn:SetPoint("BOTTOMLEFT", 10, 10)
    d.editBtn:SetScript("OnClick", function()
        local e = Selected()
        if e then EnterEdit(e) end
    end)
    Tip(d.editBtn, "Edit this event", "Save sends your changes to the game's calendar.")
    d.delBtn = S.Button(body, 56, 20, "Delete")
    d.delBtn:SetPoint("LEFT", d.editBtn, "RIGHT", 4, 0)
    d.delBtn:SetScript("OnClick", function(b)
        local e = Selected()
        if not e then return end
        if b.armed ~= e.key then
            b.armed = e.key
            b:SetLabel("|cffff6060Sure?|r")
            C_Timer.After(3, function() b.armed = nil; b:SetLabel("Delete") end)
            return
        end
        b.armed = nil
        b:SetLabel("Delete")
        Delete(e)
    end)
    Tip(d.delBtn, "Delete this event", "Click twice. It is removed from the guild calendar for everyone.")
    d.editBtn:Hide()
    d.delBtn:Hide()

    -- Post to Discord: click marks the event, the next click reloads to send it
    d.discBtn = S.Button(body, 112, 20, "Post to Discord")
    d.discBtn:SetScript("OnClick", function(b)
        local e = Selected()
        if not e then return end
        local dc = Disc(true)
        if IsShiftKeyDown() then
            if dc.ev[e.key] then
                dc.ev[e.key] = nil
                Msg(e.title .. " is no longer updated in Discord. The post stays; delete it there if you want it gone.")
            end
            Paint()
            return
        end
        if dc.ev[e.key] and not dc.ev[e.key].sent then
            ReloadUI()
            return
        end
        Mark(e)
        if state.opened == e.key and state.info and state.invites then Snap(e, state.info, state.invites) end
        Msg("Ready for Discord. Click Reload to send, or it goes at logout.")
        Paint()
    end)
    d.discNote = S.Text(body, 11, SOFT)
    d.discNote:SetPoint("LEFT", d.discBtn, "RIGHT", 10, 0)
    Tip(d.discBtn, "Post to Discord",
        "Click once to mark this event, then click Reload to send. After that every /reload or logout keeps the post up to date. Sent means it was handed to the Discord poster from the Guild Hall GitHub, which has to be running on this PC. Shift-click to stop updating it.")
    d.discBtn:Hide()

    return panel
end
