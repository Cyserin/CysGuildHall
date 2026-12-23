--------------------------------------------------------------------------------
-- Cys's Guild Hall - Guild history (officers)
-- Compares the roster with the last one it saw, so it also knows what happened while you
-- were offline: who joined, left or was removed, promotions, levels and note changes. Per
-- member it keeps the join date, ranks, a note for officers and "do not invite".
--
-- Saved per guild in g.hist = {
--   p    = { [full] = { j joined, left, by, cls, lvl, rank, ranks = { { name, time } newest first }, note, ban = { t, by, why }, rev } }
--   log  = { { t, k kind, n name, c class, a, b, by } } newest first
--   snap = { [full] = { r rank index, rn rank name, l level, c class, pn note, on officer note, h hours away, g guid } }
--   old  = { "line", ... } the log imported from Guild Roster Manager
-- }
-- Join dates, notes and "do not invite" are shared with the other officers' Guild Hall through
-- the game's officer channel (g.hist.p[x].rev: the newest edit wins). The log stays your own.
--------------------------------------------------------------------------------
local GH = CysGuildHall
local H = {}
GH.History = H

local LOG_MAX, NOTE_MAX, WHY_MAX, AWAY = 800, 90, 60, 30 * 24
local PREFIX = "CysGHO"
local floor, max, min = math.floor, math.max, math.min

local function Now() return (GetServerTime and GetServerTime()) or time() end
local function Secret(v) return issecretvalue and issecretvalue(v) or false end
local function Norm(name) return type(name) == "string" and (name:lower():gsub("[%s%-]", "")) or "" end
local function Clean(s, n)
    s = tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[~|\r\n]", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if #s > n then
        s = s:sub(1, n)
        while #s > 0 and s:byte(-1) >= 128 do s = s:sub(1, -2) end -- never half a letter
    end
    return s
end

function H.Store()
    local g = GH.Guild()
    if not g then return nil end
    local h = g.hist
    if not h then h = {}; g.hist = h end
    h.p, h.log = h.p or {}, h.log or {}
    return h
end
function H.Allowed() return GH.RosterPanel ~= nil and GH.RosterPanel.CanOfficer() end
function H.Person(full, make)
    local h = H.Store()
    if not h then return nil end
    if make and not h.p[full] then h.p[full] = {} end
    return h.p[full]
end

--------------------------------------------------------------------------------
-- Dates
--------------------------------------------------------------------------------
function H.Date(t)
    if not t then return "" end
    return (date("%b %d, %Y", t):gsub(" 0", " "))
end
-- "3 days", "5 weeks", "7 months", "2 years"
function H.Span(t)
    local d = max(0, floor((Now() - (t or Now())) / 86400))
    local n, w
    if d < 1 then return "today" elseif d < 21 then n, w = d, "day" elseif d < 91 then n, w = floor(d / 7), "week"
    elseif d < 730 then n, w = floor(d / 30.4), "month" else n, w = floor(d / 365), "year" end
    return n .. " " .. w .. (n == 1 and "" or "s")
end
-- "11/19/2026", "11/19/26" or "11/19" (the last one that was) -> time, or nil
function H.ReadDate(text)
    local m, d, y = tostring(text or ""):match("^%s*(%d%d?)[/%.%-](%d%d?)[/%.%-](%d%d%d?%d?)%s*$")
    if not m then m, d = tostring(text or ""):match("^%s*(%d%d?)[/%.%-](%d%d?)%s*$") end
    m, d, y = tonumber(m), tonumber(d), tonumber(y)
    if not m or m < 1 or m > 12 or d < 1 or d > 31 then return nil end
    if y and y < 100 then y = y + 2000 end
    local year = y or tonumber(date("%Y", Now()))
    local t = time({ year = year, month = m, day = d, hour = 12 })
    if not y and t > Now() then t = time({ year = year - 1, month = m, day = d, hour = 12 }) end
    if not t or t > Now() + 86400 or year < 2004 or tonumber(date("%d", t)) ~= d then return nil end
    return t
end

--------------------------------------------------------------------------------
-- Who did it: the game's own chat lines while you are online, its guild log for the rest
--------------------------------------------------------------------------------
local hints = {} -- [kind .. norm name] = { by, t }
local function Pattern(fmt)
    if type(fmt) ~= "string" then return nil end
    local order = {}
    for n in fmt:gmatch("%%(%d?)%$?s") do order[#order + 1] = tonumber(n) or #order + 1 end
    local p = fmt:gsub("%%%d?%$?s", "\1"):gsub("[%(%)%.%+%-%*%?%[%]%^%$%%]", "%%%0"):gsub("\1", "(.-)")
    return "^" .. p .. "$", order
end
local LINES = {}
for _, x in ipairs({ { ERR_GUILD_REMOVE_SS, "left", 1, 2 }, { ERR_GUILD_PROMOTE_SSS, "up", 2, 1 }, { ERR_GUILD_DEMOTE_SSS, "down", 2, 1 } }) do
    local p, order = Pattern(x[1])
    if p then LINES[#LINES + 1] = { p = p, order = order, k = x[2], who = x[3], by = x[4] } end
end
local function OnSystem(msg)
    if type(msg) ~= "string" or Secret(msg) then return end
    for _, l in ipairs(LINES) do
        local got = { msg:match(l.p) }
        if got[1] then
            local a = {}
            for i, pos in ipairs(l.order) do a[pos] = got[i] end
            if a[l.who] and a[l.by] then hints[l.k .. Norm(a[l.who])] = { by = GH.Canon((a[l.by]:gsub(" ", "-"))), t = Now() } end
            return
        end
    end
end
local EVENT = { remove = "left", quit = "left", promote = "up", demote = "down", join = "join" }
-- the game's guild log knows who did what and when: fill it in on entries that lack it
local function Enrich()
    local h = H.Store()
    if not h or not (GetNumGuildEvents and GetGuildEventInfo) then return end
    local changed
    for i = 1, GetNumGuildEvents() or 0 do
        local ok, kind, p1, p2, _, y, m, d, hr = pcall(GetGuildEventInfo, i)
        local k = ok and not Secret(kind) and EVENT[kind]
        if k and not Secret(p1) and not Secret(p2) then
            local who, by = p2, p1
            if kind == "quit" or kind == "join" then who, by = p1, nil end
            local t = Now() - ((((y or 0) * 365 + (m or 0) * 30 + (d or 0)) * 24) + (hr or 0)) * 3600
            local n = Norm(who)
            for j = 1, min(#h.log, 60) do
                local e = h.log[j]
                -- found while comparing rosters (e.w = the time before it), and not filled in yet
                if e.w and e.k == k and Norm(e.n) == n and t >= e.w - 7200 and t <= e.t + 7200 then
                    e.t, e.w = t, nil
                    if by and not e.by then e.by = GH.Canon((by:gsub(" ", "-"))) end
                    local p = h.p[e.n]
                    if p and k == "left" and p.left then p.left, p.by = t, e.by end
                    if p and k == "join" and p.auto then p.j = t end
                    changed = true
                    break
                end
            end
        end
    end
    if changed then
        table.sort(h.log, function(a, b) return a.t > b.t end)
        GH.Fire("HIST")
    end
end

--------------------------------------------------------------------------------
-- Comparing rosters
--------------------------------------------------------------------------------
local fresh -- what this session's first look found: { join = 2, left = 1, ... }
local function Log(h, k, full, class, a, b, since)
    local hint = hints[k .. Norm(full)]
    local e = { t = Now(), k = k, n = full, c = class, a = a, b = b }
    if hint and Now() - hint.t < 120 then e.by = hint.by
    elseif since and Now() - since > 300 then e.w = since end
    table.insert(h.log, 1, e)
    while #h.log > LOG_MAX do table.remove(h.log) end
    if fresh then fresh[k] = (fresh[k] or 0) + 1 end
    return e
end
local LEVEL_STEP = { all = 1, ten = 10, cap = 60 }
local function LevelCounts(old, new)
    local step = LEVEL_STEP[GH.db.settings.histLevels or "ten"]
    return step and floor(new / step) > floor(old / step) or false
end

local function Snap(e, guid)
    return { r = e.rank, rn = e.rankName, l = e.level, c = e.class, pn = e.note, on = e.onote, h = e.online and 0 or e.lastH, g = guid }
end
function H.Scan()
    if not H.Allowed() or GH.rosterCount == 0 then return end
    local h = H.Store()
    if not h then return end
    local guidOf, byGuid = {}, {}
    for guid, e in pairs(GH.rosterGuid) do guidOf[e.full] = guid end
    local new = {}
    for full, e in pairs(GH.roster) do new[full] = Snap(e, guidOf[full]) end
    if not h.snap then -- first look: nothing to compare with yet
        h.snap, h.n, h.at, h.since = new, GH.rosterCount, Now(), Now()
        GH.Fire("HIST")
        return
    end
    -- a roster that hasn't fully arrived is not a guild that fell apart
    local gone = {}
    for full in pairs(h.snap) do if not new[full] then gone[#gone + 1] = full end end
    if GH.rosterCount < (h.n or 0) * 0.5 or (#gone > 10 and #gone > (h.n or 0) * 0.25) then return end
    local since, changed = h.at, false
    for _, full in ipairs(gone) do local g = h.snap[full].g; if g then byGuid[g] = full end end

    for full, s in pairs(new) do
        local old = h.snap[full]
        if not old and s.g and byGuid[s.g] then -- same character, new name
            local was = byGuid[s.g]
            old = h.snap[was]
            if h.p[was] and not h.p[full] then h.p[full], h.p[was] = h.p[was], nil end
            byGuid[s.g], h.snap[was] = nil, nil
            Log(h, "name", full, s.c, was, nil, since)
            changed = true
        end
        if not old then
            local p = H.Person(full, true)
            local back = p.left ~= nil
            Log(h, "join", full, s.c, back and H.Date(p.left) or nil, nil, since)
            p.j, p.auto, p.left, p.by = Now(), true, nil, nil
            changed = true
            if p.ban then
                GH.Print("|cffff6060" .. GH.Short(full) .. " joined, and is on the do not invite list|r" .. ((p.ban.why or "") ~= "" and (": " .. p.ban.why) or ".") .. "  /guildhall history")
            end
        else
            -- (same rank name, other position: the ranks were put in another order, nobody was promoted)
            if old.r and s.r and old.r ~= s.r and old.rn ~= s.rn then
                Log(h, s.r < old.r and "up" or "down", full, s.c, old.rn, s.rn, since)
                local p = H.Person(full, true)
                p.ranks = p.ranks or {}
                table.insert(p.ranks, 1, { s.rn, Now() })
                while #p.ranks > 8 do table.remove(p.ranks) end
                changed = true
            end
            if old.l and s.l and s.l > old.l and LevelCounts(old.l, s.l) then Log(h, "level", full, s.c, s.l, nil, since); changed = true end
            if old.pn and s.pn and old.pn ~= s.pn then Log(h, "note", full, s.c, s.pn, old.pn, since); changed = true end
            if old.on and s.on and old.on ~= s.on then Log(h, "onote", full, s.c, s.on, old.on, since); changed = true end
            if old.h and s.h and old.h >= AWAY and s.h < 24 then Log(h, "back", full, s.c, floor(old.h / 24), nil, since); changed = true end
            -- a note the game didn't give this time isn't an empty one
            s.pn, s.on = s.pn or old.pn, s.on or old.on
        end
    end
    for _, full in ipairs(gone) do
        local s = h.snap[full]
        if s then
            local e = Log(h, "left", full, s.c, s.rn, s.l, since)
            local p = H.Person(full, true)
            p.left, p.by, p.cls, p.lvl, p.rank = Now(), e.by, s.c, s.l, s.rn
            p.main = GH.altMainAll and GH.altMainAll[full] or nil
            changed = true
        end
    end
    h.snap, h.n, h.at = new, GH.rosterCount, Now()
    if changed then GH.Fire("HIST") end
end

--------------------------------------------------------------------------------
-- Edits, shared with the other officers
--------------------------------------------------------------------------------
local Share -- below
local function Edited(full, p)
    p.rev = max(Now(), (p.rev or 0) + 1)
    Share(full)
    GH.Fire("HIST")
end
local function Can()
    if H.Allowed() then return true end
    return false, "only officers can change this."
end
function H.SetNote(full, text)
    local ok, why = Can()
    if not ok then return nil, why end
    local p = H.Person(full, true)
    text = Clean(text, NOTE_MAX)
    if (p.note or "") == text then return true end
    p.note = text ~= "" and text or nil
    Edited(full, p)
    return true
end
function H.SetJoined(full, text)
    local ok, why = Can()
    if not ok then return nil, why end
    local t
    if tostring(text or ""):find("%S") then
        t = H.ReadDate(text)
        if not t then return nil, "write the date like 11/19/2026." end
    end
    local p = H.Person(full, true)
    p.j, p.auto = t, nil
    Edited(full, p)
    return true
end
function H.SetBan(full, on, reason)
    local ok, why = Can()
    if not ok then return nil, why end
    local p = H.Person(full, true)
    if on then
        p.ban = { t = p.ban and p.ban.t or Now(), by = p.ban and p.ban.by or GH.Me(), why = Clean(reason, WHY_MAX) }
    else p.ban = nil end
    Edited(full, p)
    return true
end
-- Is this player on the do not invite list? Returns the entry and whether the whole name matched (else only the
-- first name did). Cys's recruiter asks this too, so nobody on the list gets a whisper.
function H.Banned(name)
    local h = H.Store()
    if not h or type(name) ~= "string" or Secret(name) then return nil end
    local want, first = Norm(name), name:match("^[^%s%-]+")
    first = first and first:lower()
    local maybe
    for full, p in pairs(h.p) do
        if p.ban then
            if Norm(full) == want then return p.ban, true, full end
            if first == want and full:match("^[^%-]+"):lower() == first then maybe = maybe or { p.ban, full } end
        end
    end
    if maybe then return maybe[1], false, maybe[2] end
end

-- Messages (officer channel): "P~name~rev~joined~class~ban time~ban by~why~note" and "H~newest rev~how many" at login.
-- Someone who has newer ones, or more of them, answers with those; whoever is first wins, the others stand down.
local queue, waiting, helloAt = {}, {}, -1000
local function Safe() return not (C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()) end
local function T36(n) return n and GH.To36(n) or "" end
local function Line(full)
    local p = H.Person(full)
    if not p or not p.rev then return nil end
    local b = p.ban or {}
    return table.concat({ "P", full, T36(p.rev), T36(p.j), p.cls or "", T36(b.t), b.by or "", b.why or "", p.note or "" }, "~")
end
function Share(full)
    if waiting[full] then return end
    waiting[full] = true
    queue[#queue + 1] = full
end
local function Send(text)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return true end
    local ok, r = pcall(C_ChatInfo.SendAddonMessage, PREFIX, text:sub(1, 255), "OFFICER")
    return not ok or (r ~= 3 and r ~= 8 and r ~= 9) -- throttled: try again
end
local function Pump()
    if #queue == 0 or InCombatLockdown() or not Safe() or not IsInGuild() then return end
    local full = queue[1]
    local text = waiting[full] and (full == "#hello" and H.HelloLine() or full ~= "#hello" and Line(full))
    if text and not Send(text) then return end
    waiting[full] = nil
    table.remove(queue, 1)
end
local function Newest()
    local h, rev, n = H.Store(), 0, 0
    for _, p in pairs(h and h.p or {}) do if p.rev then n = n + 1; rev = max(rev, p.rev) end end
    return rev, n
end
function H.HelloLine()
    local rev, n = Newest()
    return "H~" .. GH.To36(rev) .. "~" .. GH.To36(n)
end
local function Hello()
    if GetTime() - helloAt < 60 then return end
    helloAt = GetTime()
    if not waiting["#hello"] then waiting["#hello"] = true; table.insert(queue, 1, "#hello") end
end
local function OnMessage(text, sender)
    if type(text) ~= "string" or Secret(text) or Secret(sender) or not H.Allowed() then return end
    if GH.Canon(sender) == GH.Me() then return end
    local h = H.Store()
    if not h then return end
    local rev36, n36 = text:match("^H~(%w+)~(%w+)$")
    if rev36 then
        local rev, n = GH.From36(rev36) or 0, GH.From36(n36) or 0
        local mine, have = Newest()
        if mine < rev or have < n then Hello() end -- they know more: say what we have, so they answer
        if mine > rev or have > n then
            C_Timer.After(1 + math.random() * 6, function()
                for full, p in pairs(h.p) do
                    if p.rev and (p.rev > rev or have > n) then Share(full) end
                end
            end)
        end
        return
    end
    local name, rev, j, cls, bt, by, why, note = text:match("^P~([^~]+)~(%w+)~(%w*)~(%a*)~(%w*)~([^~]*)~([^~]*)~([^~]*)$")
    rev = rev and GH.From36(rev)
    if not rev or rev > Now() + 86400 then return end
    local p = H.Person(name, true)
    if (p.rev or 0) >= rev then return end
    waiting[name] = nil -- theirs is newer: ours needn't go out
    p.rev = rev
    if j ~= "" then p.j, p.auto = GH.From36(j), nil end
    if cls ~= "" and not p.cls then p.cls = cls end
    p.ban = bt ~= "" and { t = GH.From36(bt), by = by ~= "" and by or nil, why = why } or nil
    p.note = note ~= "" and note or nil
    if H.soon then return end
    H.soon = true
    C_Timer.After(0.5, function() H.soon = nil; GH.Fire("HIST") end)
end

--------------------------------------------------------------------------------
-- Import from Guild Roster Manager (its saved data, read while that addon is still on)
--------------------------------------------------------------------------------
local function GRMTable(t)
    if type(t) ~= "table" then return nil end
    local gname = GetGuildInfo("player")
    if not gname then return nil end
    if type(t[gname]) == "table" then return t[gname] end
    for k, v in pairs(t) do
        if type(k) == "string" and type(v) == "table" and k:sub(1, #gname + 1) == gname .. "-" then return v end
    end
end
function H.CanImport() return GRMTable(_G.GRM_GuildMemberHistory_Save) ~= nil end
local function GRMName(name)
    if type(name) ~= "string" then return nil end
    return GH.Canon((name:gsub("^(%S+) (%S+)$", "%1-%2")))
end
-- { day, month, year, ... } -> time
local function GRMTime(d)
    if type(d) ~= "table" or type(d[1]) ~= "number" or type(d[2]) ~= "number" or type(d[3]) ~= "number" then return nil end
    if d[1] < 1 or d[2] < 1 or d[2] > 12 or d[3] < 2004 then return nil end
    return time({ year = d[3], month = d[2], day = d[1], hour = 12 })
end
local function TakePerson(x, left, count)
    local full = GRMName(x.name)
    if not full or full == "" then return end
    local p = H.Person(full, true)
    local touched
    for _, d in ipairs(type(x.joinDateHist) == "table" and x.joinDateHist or {}) do
        local t = GRMTime(d)
        if t and (d[7] == 1 or d[7] == nil) and (not p.j or (p.auto and t < p.j)) then p.j, p.auto, touched = t, nil, true; count.joined = count.joined + 1 end
        if t and d[7] == 2 and left and not p.left then p.left = t end
    end
    if type(x.rankHist) == "table" and not p.ranks then
        local list = {}
        for _, d in ipairs(x.rankHist) do
            local t = type(d) == "table" and d[8] ~= 3 and type(d[1]) == "string" and GRMTime({ d[2], d[3], d[4] })
            if t and #list < 8 then list[#list + 1] = { d[1], t } end
        end
        if #list > 0 then p.ranks = list end
    end
    local note = type(x.customNote) == "table" and x.customNote[4]
    if type(note) == "string" and note ~= "" and not p.note then p.note, touched = Clean(note, NOTE_MAX), true; count.notes = count.notes + 1 end
    if type(x.bannedInfo) == "table" and x.bannedInfo[1] == true and not p.ban then
        local by = GRMName(Clean(x.bannedInfo[4], 40))
        p.ban = { t = type(x.bannedInfo[2]) == "number" and x.bannedInfo[2] > 0 and x.bannedInfo[2] or Now(), by = by ~= "" and by or nil,
            why = Clean(x.reasonBanned, WHY_MAX) }
        touched, count.bans = true, count.bans + 1
    end
    if left and not GH.roster[full] then
        p.left = p.left or Now()
        p.cls = p.cls or (type(x.class) == "string" and x.class:upper()) or nil
        p.lvl, p.rank = p.lvl or tonumber(x.level), p.rank or (type(x.rankName) == "string" and x.rankName or nil)
        count.former = count.former + 1
    end
    if touched then p.rev = max(Now(), (p.rev or 0) + 1); Share(full) end
end
-- Only fills in what Guild Hall doesn't know yet, so running it twice changes nothing.
function H.Import()
    local ok, why = Can()
    if not ok then return nil, why end
    local members = GRMTable(_G.GRM_GuildMemberHistory_Save)
    local h = H.Store()
    if not members or not h then return nil, "Guild Roster Manager isn't on, or it has nothing saved for this guild." end
    if GH.rosterCount == 0 then return nil, "the guild roster is still loading, try again in a moment." end
    local count = { joined = 0, notes = 0, bans = 0, former = 0, alts = 0, lines = 0 }
    for _, x in pairs(members) do if type(x) == "table" then TakePerson(x, false, count) end end
    for _, x in pairs(GRMTable(_G.GRM_PlayersThatLeftHistory_Save) or {}) do if type(x) == "table" then TakePerson(x, true, count) end end
    -- alt groups become officer links, for members nobody has linked yet
    for _, group in pairs(GRMTable(_G.GRM_Alts) or {}) do
        local main = type(group) == "table" and GRMName(group.main)
        if main and GH.roster[main] then
            for _, a in ipairs(group) do
                local alt = type(a) == "table" and GRMName(a.name)
                if alt and alt ~= main and GH.roster[alt] and not GH.altMainAll[alt] and GH.altMainAll[main] == nil then
                    if GH.SetOfficerLink(alt, GH.Short(main)) then count.alts = count.alts + 1 end
                end
            end
        end
    end
    if not h.old then
        h.old = {}
        local log = GRMTable(_G.GRM_LogReport_Save) or {}
        for i = #log, 1, -1 do -- newest first
            local line = type(log[i]) == "table" and log[i][2]
            if type(line) == "string" and line ~= "" and #h.old < 1500 then h.old[#h.old + 1] = Clean(line, 300) end
        end
        count.lines = #h.old
    end
    GH.Fire("HIST")
    return count
end

--------------------------------------------------------------------------------
-- The member list as text, for a spreadsheet
--------------------------------------------------------------------------------
function H.Export()
    local h = H.Store()
    if not h then return "" end
    local function Q(v) v = tostring(v or ""); return v:find('[",]') and ('"' .. v:gsub('"', '""') .. '"') or v end
    local names, out = {}, { "Name,Class,Level,Rank,Joined,Main,Days away,Note,Officer note,Guild Hall note" }
    for full in pairs(GH.roster) do names[#names + 1] = full end
    table.sort(names)
    for _, full in ipairs(names) do
        local e, p, main = GH.roster[full], h.p[full] or {}, GH.altMainAll[full]
        out[#out + 1] = table.concat({ Q(GH.Short(full)), Q(e.class), e.level or "", Q(e.rankName), p.j and date("%m/%d/%Y", p.j) or "",
            Q(main and GH.Short(main)), e.online and 0 or e.lastH and floor(e.lastH / 24) or "", Q(e.note), Q(e.onote), Q(p.note) }, ",")
    end
    return table.concat(out, "\n")
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------
local first = true
GH.Listen("ROSTER", function()
    if not H.Allowed() then return end
    if first then
        first, fresh = false, {}
        H.Scan()
        local got = fresh
        fresh = nil
        C_Timer.After(6, function()
            local ask = QueryGuildEventLog or (C_GuildInfo and C_GuildInfo.QueryGuildEventLog)
            if ask then pcall(ask) end
            Hello()
            local parts = {}
            for _, x in ipairs({ { "join", "joined" }, { "left", "left" }, { "up", "promoted" }, { "down", "demoted" }, { "back", "came back" } }) do
                if got[x[1]] then parts[#parts + 1] = got[x[1]] .. " " .. x[2] end
            end
            if #parts > 0 and GH.db.settings.histTell ~= false then
                GH.Print("Since you were last on: " .. table.concat(parts, ", ") .. ".  /guildhall history")
            end
        end)
    else H.Scan() end
end)
GH.On("CHAT_MSG_SYSTEM", function(...)
    -- (the event's name may or may not come first)
    local a, b = ...
    OnSystem(a == "CHAT_MSG_SYSTEM" and b or a)
end)
GH.On("GUILD_EVENT_LOG_UPDATE", function() if H.Allowed() then Enrich() end end)

if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(PREFIX) end
local ev = CreateFrame("Frame")
ev:RegisterEvent("CHAT_MSG_ADDON")
ev:SetScript("OnEvent", function(_, _, prefix, text, channel, sender)
    if prefix == PREFIX and channel == "OFFICER" then OnMessage(text, sender) end
end)
C_Timer.NewTicker(1.2, Pump)
