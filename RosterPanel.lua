--------------------------------------------------------------------------------
-- Cys's Guild Hall - Members page
-- Left: every member (alts folded under their main when alt grouping is on): name,
-- level, and where they are or when they were last on. Right: the picked member's card:
-- rank, notes, professions, then a line per alt that opens to its professions.
-- Officer tools (Show dropdown on top): auto-promote rules (level X+ in rank A -> rank B, one
-- list) and inactive members (whole player offline N+ days). The promoting and removing
-- itself is in GuildActions.lua: the game wants a button press for it.
--------------------------------------------------------------------------------
local GH = CysGuildHall
local S = GH.Style
local UI = {}
GH.RosterPanel = UI

local SOFT = { 0.84, 0.77, 0.62, 1 }
local LIST_W, ROWS, ROW_H = 300, 13, 28      -- same list as on Crafting
local NAME_W = 130                         -- room for a name in the list
local CARD_TOP, CARD_H = 62, 23             -- lines of the member card
-- small gold "GH" coin: the full seal is too detailed to read at row size
local LOGO = "Interface\\AddOns\\CysGuildHall\\Media\\Mark"
local BAR_W = 84                           -- skill bar of a profession
local GOLD = { 1, 0.82, 0 }
local CLASS_TEX = "Interface\\TargetingFrame\\UI-Classes-Circles"
local PROF_ICON = {
    [164] = 136241, [165] = 133611, [171] = 136240, [182] = 136246, [186] = 136248, [197] = 136249,
    [202] = 136243, [333] = 136244, [393] = 134366, [185] = 133971, [129] = 135966, [356] = 136245,
}

local panel
local state = { sel = nil, offset = 0, query = "", show = "all", sort = "online", list = {}, view = "members", dueOff = 0, idleOff = 0,
    altOpen = {}, card = {}, cardOff = 0 }

local Paint, PaintList

local ScrollBar = function(parent, onScroll) return S.ScrollBar(parent, onScroll) end

local function Hex(r, g, b) return ("%02x%02x%02x"):format(math.floor(r * 255), math.floor(g * 255), math.floor(b * 255)) end

local function ClassHex(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    return c and Hex(c.r, c.g, c.b) or "e0e0e0"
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

-- zone of the character a player is on right now
local function ZoneOf(p)
    local e = p.onChar and GH.roster[p.onChar]
    return e and e.zone ~= "" and e.zone or nil
end

-- professions first (highest skill on top), then Cooking, First Aid and Fishing
local SECOND = { [185] = 1, [129] = 2, [356] = 3 }
local SKILL_MAX = 300
local function SortProfs(pids, skill)
    table.sort(pids, function(a, b)
        local x, y = SECOND[a] or 0, SECOND[b] or 0
        if x ~= y then return x < y end
        x, y = skill(a) or 0, skill(b) or 0
        if x ~= y then return x > y end
        return a < b
    end)
end

local function ProfIcon(pid)
    return PROF_ICON[pid] or 134400
end

-- "recipes [skill bar] skill" at the right end of a profession line, here and on Crafters.
-- Set(line of a profession: s, m = skill and maximum, n = recipes), or nil to hide it
local function SkillBar(row, inset)
    local b = {}
    b.skill = S.Text(row, 12, SOFT, "RIGHT")
    b.skill:SetPoint("RIGHT", -inset, 0)
    b.track = S.Tex(row, "ARTWORK", { 1, 1, 1, 0.08 })
    b.track:SetSize(BAR_W, 5)
    b.track:SetPoint("RIGHT", -inset - 64, 0)
    b.fill = S.Tex(row, "OVERLAY", GOLD)
    b.fill:SetHeight(5)
    b.fill:SetPoint("LEFT", b.track, "LEFT")
    b.count = S.Text(row, 12, { 0.70, 0.65, 0.55, 1 }, "RIGHT")
    b.count:SetPoint("RIGHT", b.track, "LEFT", -12, 0)
    function b.Set(s, m, n)
        b.track:SetShown(s ~= nil)
        b.fill:SetShown(s ~= nil and s > 0)
        if not s then b.skill:SetText(""); b.count:SetText(""); return end
        m, n = m or 0, n or 0
        local part = math.min(1, s / math.max(SKILL_MAX, m))
        local c = part >= 1 and GOLD or S.T().brand
        b.fill:SetWidth(math.max(1, BAR_W * part))
        b.fill:SetColorTexture(c[1], c[2], c[3], part >= 1 and 1 or 0.75)
        c = part >= 1 and GOLD or SOFT
        b.skill:SetTextColor(c[1], c[2], c[3])
        b.skill:SetText(m > 0 and ("%d / %d"):format(s, m) or tostring(s))
        b.count:SetText(n > 0 and (n .. (n == 1 and " recipe" or " recipes")) or "")
    end
    return b
end
UI.SkillBar, UI.SortProfs = SkillBar, SortProfs

local function LastText(e)
    if e.online then return "|cff4fd66bOnline|r" end
    local h = e.lastH
    if not h then return "" end
    if h < 1 then return "<1 h" end
    if h < 24 then return h .. " h" end
    local d = math.floor(h / 24)
    if d < 60 then return d .. " d" end
    return math.floor(d / 30) .. " mo"
end

local function Version(full)
    -- you and your own characters run this copy
    if full == GH.Me() or (GH.db and GH.db.mine and GH.db.mine[full]) then return GH.version end
    local C = GH.Comm
    local live = C and C.live and C.live[full]
    if live then return live == true and "?" or live end
    local g = GH.Guild()
    local v = g and g.vers and g.vers[full]
    return v and v.v
end

-- every profession of a character from the guild's shared data
local function Profs(full)
    local g = GH.Guild()
    local m = g and g.members and g.members[full]
    return m and m.profs
end

--------------------------------------------------------------------------------
-- Building the list: one line per player (main + alts) when alt grouping is on
--------------------------------------------------------------------------------
local function Build(grouped)
    local players, byMain = {}, {}
    local group = grouped or GH.db.settings.altGroup
    for full, e in pairs(GH.roster) do
        local main = group and (grouped and GH.MainOfAny(full) or not grouped and GH.MainOf(full)) or nil
        if main and GH.roster[main] and main ~= full then
            local p = byMain[main]
            if not p then p = { alts = {} }; byMain[main] = p end
            p.alts[#p.alts + 1] = full
        else
            local p = byMain[full]
            if not p then p = { alts = {} }; byMain[full] = p end
            p.full, p.e = full, e
        end
    end
    for _, p in pairs(byMain) do
        if p.full then
            table.sort(p.alts)
            p.online = p.e.online
            p.onChar = p.e.online and p.full or nil
            p.lastH = p.e.lastH
            local pids = {}
            for _, c in ipairs({ p.full, unpack(p.alts) }) do
                local ce = GH.roster[c]
                if ce and ce.online and not p.online then p.online, p.onChar = true, c end
                if ce and ce.lastH and (not p.lastH or ce.lastH < p.lastH) then p.lastH = ce.lastH end
                for pid, pr in pairs(Profs(c) or {}) do
                    if not pids[pid] or (pr.s or 0) > pids[pid] then pids[pid] = pr.s or 0 end
                end
            end
            p.pids = {}
            for pid in pairs(pids) do p.pids[#p.pids + 1] = pid end
            SortProfs(p.pids, function(pid) return pids[pid] end)
            p.ver = Version(p.full)
            if not p.ver then for _, a in ipairs(p.alts) do p.ver = p.ver or Version(a) end end
            players[#players + 1] = p
        end
    end
    return players
end

local function Matches(p, q)
    if q == "" then return true end
    if GH.Short(p.full):lower():find(q, 1, true) then return true end
    for _, a in ipairs(p.alts) do if GH.Short(a):lower():find(q, 1, true) then return true end end
    if p.e.rankName and p.e.rankName:lower():find(q, 1, true) then return true end
    for _, pid in ipairs(p.pids) do
        if GH.ProfName(pid):lower():find(q, 1, true) then return true end
    end
    return false
end

local SORTS = {
    online = function(a, b)
        if a.online ~= b.online then return a.online end
        local la, lb = a.lastH or 1e9, b.lastH or 1e9
        if la ~= lb then return la < lb end
        return a.full < b.full
    end,
    name = function(a, b) return a.full < b.full end,
    level = function(a, b)
        if (a.e.level or 0) ~= (b.e.level or 0) then return (a.e.level or 0) > (b.e.level or 0) end
        return a.full < b.full
    end,
    rank = function(a, b)
        if (a.e.rank or 99) ~= (b.e.rank or 99) then return (a.e.rank or 99) < (b.e.rank or 99) end
        return a.full < b.full
    end,
}

local function List()
    local out, total, on, users = {}, 0, 0, 0
    local q = state.query:lower()
    -- addon users: one per player (counted on the main, even if only an alt runs it),
    -- whether or not alts are grouped in the list
    local mains = {}
    for full in pairs(GH.roster) do
        if Version(full) then mains[(GH.altMainAll or {})[full] or full] = true end
    end
    for _ in pairs(mains) do users = users + 1 end
    for _, p in ipairs(Build()) do
        total = total + 1
        if p.online then on = on + 1 end
        if (state.show == "all" or (state.show == "online" and p.online) or (state.show == "users" and p.ver)) and Matches(p, q) then out[#out + 1] = p end
    end
    table.sort(out, SORTS[state.sort] or SORTS.online)
    return out, total, on, users
end

--------------------------------------------------------------------------------
-- Officer view: auto-promote rules + inactive members
-- Saved per guild in GH.Guild().off = { rules = { {lvl, from, to} }, days, skip, notice, keep = { [main] = true } }
-- (rank indexes: 0 = Guild Master, higher = lower rank)
--------------------------------------------------------------------------------
local LEVELS = { 5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55, 60 }
local DAYS = { 7, 14, 21, 30, 45, 60, 90 }
local MAX_RULES, DUE_ROWS, IDLE_ROWS = 5, 8, 14

local function Off()
    local g = GH.Guild()
    if not g then return nil end
    g.off = g.off or { rules = {}, days = 30, skip = -1, notice = true }
    return g.off
end
GH.Officer = Off

local function MyRank()
    local _, _, idx = GetGuildInfo("player")
    return idx
end

local function CanPromote() return CanGuildPromote and CanGuildPromote() and true or false end
local function CanRemove() return CanGuildRemove and CanGuildRemove() and true or false end

-- officer tools show for anyone who can use part of them
function UI.CanOfficer() return GH.IsOfficer() or CanPromote() or CanRemove() end

local function RankName(idx)
    for _, r in ipairs(GH.RankNames()) do if r[1] == idx then return r[2] end end
    return idx and ("Rank " .. (idx + 1)) or "?"
end

-- Rules and the "skip" setting hold rank positions. When the ranks are put in another order in Guild
-- Settings, follow them by name, so a rule never promotes to the wrong rank.
local function FollowRanks(o)
    local at, name = {}, {}
    for _, r in ipairs(GH.RankNames()) do
        name[r[1]] = r[2]
        at[r[2]] = at[r[2]] == nil and r[1] or false -- two ranks with one name: can't tell
    end
    local function Follow(t, key, saved)
        local idx = t[key]
        if not idx or idx < 0 then t[saved] = nil; return end
        if t[saved] and name[idx] ~= t[saved] and at[t[saved]] then t[key] = at[t[saved]]
        elseif name[idx] then t[saved] = name[idx] end
    end
    for _, r in ipairs(o.rules) do Follow(r, "from", "fromN"); Follow(r, "to", "toN") end
    for _, m in pairs(o.mid or {}) do Follow(m, "to", "toN") end
    Follow(o, "skip", "skipN")
end

-- members a rule moves up, A-Z
local function Due()
    local o, out = Off(), {}
    if not o then return out end
    FollowRanks(o)
    local my = MyRank()
    for full, e in pairs(GH.roster) do
        if e.rank and e.level and full ~= GH.Me() then
            local to
            for _, r in ipairs(o.rules) do
                if r.lvl and r.from and r.to and r.to < r.from and e.rank == r.from and e.level >= r.lvl then to = r.to; break end
            end
            -- promoted over several ranks and still on one in between (GuildActions.lua)
            local mid = not to and o.mid and o.mid[full]
            if mid and GetServerTime() - mid.t < 86400 and e.rank > mid.to then to = mid.to end
            -- the game only promotes to ranks below your own
            if to and (not my or to > my) then out[#out + 1] = { full = full, e = e, to = to } end
        end
    end
    -- A-Z, so they're easy to find in the guild window
    table.sort(out, function(a, b) return GH.Short(a.full):lower() < GH.Short(b.full):lower() end)
    return out
end

-- every character of players whose main and alts have all been offline N+ days (alts always count with
-- their main here, whatever the Members page shows). withKept: also the ones marked "always keep"
local function Idle(withKept)
    local o, out = Off(), {}
    if not o then return out end
    FollowRanks(o)
    local limit, my = (o.days or 30) * 24, MyRank()
    for _, p in ipairs(Build(true)) do
        local known = p.lastH ~= nil
        for _, c in ipairs({ p.full, unpack(p.alts) }) do
            if GH.roster[c] and not GH.roster[c].lastH then known = false end -- never guess how long someone is away
        end
        if not p.online and known and p.lastH >= limit and (withKept or not (o.keep and o.keep[p.full])) then
            for _, c in ipairs({ p.full, unpack(p.alts) }) do
                local e = GH.roster[c]
                if e and e.rank and e.rank ~= 0 and (not my or e.rank > my) and c ~= GH.Me() and not ((o.skip or -1) >= 0 and e.rank <= o.skip) then
                    out[#out + 1] = { full = c, e = e, main = c ~= p.full and p.full or nil, lastH = p.lastH, key = p.full }
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.lastH ~= b.lastH then return a.lastH > b.lastH end
        if a.key ~= b.key then return a.key < b.key end
        if (a.main == nil) ~= (b.main == nil) then return a.main == nil end
        return a.full < b.full
    end)
    return out
end

UI.Due, UI.Idle, UI.RankName, UI.LastText = Due, Idle, RankName, LastText

-- login notice for officers, once per session
local told = false
GH.Listen("ROSTER", function()
    if told or GH.rosterCount == 0 then return end
    told = true
    C_Timer.After(10, function()
        local o = Off()
        if not o or not o.notice then return end
        local parts = {}
        if CanPromote() and #o.rules > 0 then
            local n = #Due()
            if n > 0 then parts[#parts + 1] = n .. (n == 1 and " member is" or " members are") .. " due for promotion" end
        end
        if CanRemove() then
            local n = #Idle()
            if n > 0 then parts[#parts + 1] = n .. (n == 1 and " character has" or " characters have") .. " been offline " .. (o.days or 30) .. "+ days" end
        end
        if #parts > 0 then GH.Print(table.concat(parts, "; ") .. ". /guildhall officer") end
    end)
end)

local function PaintOfficer()
    local f = panel.off
    local o = Off()
    if not o then
        f.L:Hide(); f.R:Hide()
        f.none:SetText(GH.rosterCount == 0 and "Reading the guild roster..." or "You are not in a guild.")
        f.none:Show()
        return
    end
    f.none:Hide(); f.L:Show(); f.R:Show()
    local canP, canR = CanPromote(), CanRemove()
    FollowRanks(o)

    -- rules
    local L = f.L
    for i = 1, MAX_RULES do
        local row, r = L.rules[i], o.rules[i]
        row:SetShown(r and true or false)
        if r then row.lvl:Refresh(); row.from:Refresh(); row.to:Refresh() end
    end
    L.add:ClearAllPoints()
    L.add:SetPoint("TOPLEFT", 10, -56 - #o.rules * 26)
    L.add:SetShown(#o.rules < MAX_RULES)
    L.noRules:SetShown(#o.rules == 0)

    local due = Due()
    local maxOff = math.max(0, #due - DUE_ROWS)
    if state.dueOff > maxOff then state.dueOff = maxOff end
    L.dueHead:SetText(("Due for promotion  |cffd6c49e%d|r"):format(#due))
    for i = 1, DUE_ROWS do
        local row, d = L.due[i], due[state.dueOff + i]
        row.data = d
        row:SetShown(d and true or false)
        if d then
            row.name:SetText("|cff" .. ClassHex(d.e.class) .. GH.Short(d.full) .. "|r")
            row.lvl:SetText(d.e.level or "")
            row.rank:SetText((d.e.rankName or RankName(d.e.rank)) .. " |cffe8b54a>|r " .. RankName(d.to))
            row.btn:SetActive(canP)
        end
    end
    L.dueNote:SetText(#due == 0 and (#o.rules == 0 and "" or "Nobody is due.")
        or not canP and "|cffff6060Your rank can't promote members.|r"
        or maxOff > 0 and ("Scroll for " .. (#due - DUE_ROWS) .. " more.") or "")

    L.all:SetShown(#due > 0)
    L.all:SetLabel("Promote all " .. #due)
    L.all:SetActive(canP)

    -- inactive
    local R = f.R
    R.days:Refresh(); R.skip:Refresh(); R.notice:Refresh()
    local idle = Idle()
    maxOff = math.max(0, #idle - IDLE_ROWS)
    if state.idleOff > maxOff then state.idleOff = maxOff end
    R.head:SetText(("Inactive members  |cffd6c49e%d|r"):format(#idle))
    for i = 1, IDLE_ROWS do
        local row, d = R.rows[i], idle[state.idleOff + i]
        row.data = d
        row:SetShown(d and true or false)
        if d then
            row.name:SetText("|cff" .. ClassHex(d.e.class) .. GH.Short(d.full) .. "|r" .. (d.main and "  |cffb3a78calt|r" or ""))
            row.lvl:SetText(d.e.level or "")
            row.rank:SetText(d.e.rankName or "")
            row.last:SetText(LastText({ lastH = d.lastH }))
            row.btn:SetActive(canR)
        end
    end
    R.all:SetShown(#idle > 0)
    R.all:SetLabel("Remove all " .. #idle)
    R.all:SetActive(canR)
    R.note:SetText(#idle == 0 and "Nobody has been away that long."
        or not canR and "|cffff6060Your rank can't remove members.|r"
        or maxOff > 0 and ("Scroll for " .. (#idle - IDLE_ROWS) .. " more.") or "")
end

--------------------------------------------------------------------------------
-- Paint
--------------------------------------------------------------------------------
-- the lines of the member card: notes, professions of the main, then one line per alt
-- (click one to see its professions)
local function ProfLines(out, full, indent)
    local pr = Profs(full)
    local pids = {}
    for pid in pairs(pr or {}) do pids[#pids + 1] = pid end
    SortProfs(pids, function(pid) return pr[pid].s end)
    for _, pid in ipairs(pids) do
        local x = pr[pid]
        local n = x.r and #x.r or 0
        out[#out + 1] = { k = "prof", pid = pid, indent = indent, name = GH.ProfName(pid), spec = GH.Prof.SpecName and GH.Prof.SpecName(x.x),
            s = x.s or 0, m = x.m or 0, n = n }
    end
    return #pids, pids
end

local function CardLines(p)
    local out = {}
    local e = p.e
    if e.note and e.note ~= "" then out[#out + 1] = { k = "note", name = "Note", text = e.note } end
    if e.onote and e.onote ~= "" then out[#out + 1] = { k = "note", name = "Officer note", text = e.onote } end
    local bd = GH.Birthdays and GH.Birthdays.Of(p.full)
    if bd then out[#out + 1] = { k = "note", name = "Birthday", text = GH.Birthdays.Text(bd) .. "  |cffb3a78c" .. GH.Birthdays.When(GH.Birthdays.Days(bd)) .. "|r" } end
    local H = GH.History
    if H and H.Allowed() then
        local h = H.Person(p.full) or {}
        if h.j then out[#out + 1] = { k = "note", name = "Joined", text = H.Date(h.j) .. "  |cffb3a78c" .. H.Span(h.j) .. "|r" } end
        if h.ranks and h.ranks[1] and h.ranks[1][1] == e.rankName then out[#out + 1] = { k = "note", name = "Rank since", text = H.Date(h.ranks[1][2]) } end
        if h.note then out[#out + 1] = { k = "note", name = "History note", text = h.note } end
        if h.ban then out[#out + 1] = { k = "note", name = "Do not invite", text = "|cffff6060" .. ((h.ban.why or "") ~= "" and h.ban.why or "Yes") .. "|r" } end
    end
    -- who runs it has the seal beside the name (hover it for the version)
    if not p.ver then out[#out + 1] = { k = "note", name = "Guild Hall", text = "|cffb3a78cDoesn't run it|r" } end
    out[#out + 1] = { k = "head", name = "Professions" }
    if ProfLines(out, p.full) == 0 then
        out[#out + 1] = { k = "info", text = not p.ver and "They show for members who run Cys's Guild Hall."
            or #p.alts > 0 and "None shared for this character." or "None shared yet." }
    end
    if #p.alts > 0 then
        out[#out + 1] = { k = "head", name = ("Alts  |cffd6c49e%d|r"):format(#p.alts) }
        -- the ones with professions first, then by level
        local alts, has = {}, {}
        for i, a in ipairs(p.alts) do alts[i] = a; has[a] = next(Profs(a) or {}) ~= nil end
        table.sort(alts, function(a, b)
            if has[a] ~= has[b] then return has[a] end
            local x, y = (GH.roster[a] or {}).level or 0, (GH.roster[b] or {}).level or 0
            if x ~= y then return x > y end
            return a < b
        end)
        local q = state.query:lower()
        for _, a in ipairs(alts) do
            local open = state.altOpen[a]
            -- searching for an alt opens it
            if open == nil and q ~= "" then open = GH.Short(a):lower():find(q, 1, true) ~= nil end
            open = has[a] and open or false
            local line = { k = "alt", full = a, e = GH.roster[a] or {}, has = has[a], open = open }
            out[#out + 1] = line
            if open then
                ProfLines(out, a, true)
            elseif has[a] then
                local _, pids = ProfLines({}, a)
                line.pids = pids
            end
        end
    end
    return out
end

local function PaintCard()
    local T = S.T()
    local d = panel.detail
    local list = state.card or {}
    local n = math.min(#d.rows, math.max(1, math.floor((d:GetHeight() - CARD_TOP - (d.off:IsShown() and 42 or 10)) / CARD_H)))
    local max = math.max(0, #list - n)
    state.cardOff = math.min(state.cardOff, max)
    state.cardMax = max
    for i, r in ipairs(d.rows) do
        local x = i <= n and list[state.cardOff + i] or nil
        r.data = x
        r:SetShown(x and true or false)
        if x then
            local k = x.k
            r.bar:SetShown(k == "head")
            r.band:SetShown(k == "alt")
            r.icon:SetShown(k == "prof" or k == "alt")
            r.fold:SetText(k == "alt" and x.has and (x.open and "-" or "+") or "")
            for _, t in ipairs(r.prof) do t:Hide() end
            local left = 0
            r.mid:SetText("")
            r.skill.Set(k == "prof" and x.s or nil, x.m, x.n)
            r.right:SetText("")
            r.right:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
            r.text:SetTextColor(T.text[1], T.text[2], T.text[3])
            if k == "head" then
                left = 7
                r.text:SetText(x.name)
                r.text:SetTextColor(T.accent[1], T.accent[2], T.accent[3])
            elseif k == "note" then
                r.text:SetText(x.name)
                r.text:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
                r.mid:SetText(x.text)
            elseif k == "info" then
                r.text:SetText(x.text)
                r.text:SetTextColor(T.dim[1], T.dim[2], T.dim[3])
            elseif k == "prof" then
                left = x.indent and 40 or 0
                r.icon:SetTexture(ProfIcon(x.pid))
                r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                r.text:SetText(x.name .. (x.spec and ("  |cff9cc4ff" .. x.spec .. "|r") or ""))
            elseif k == "alt" then
                left = 20
                SetClassIcon(r.icon, x.e.class)
                r.text:SetText("|cff" .. ClassHex(x.e.class) .. GH.Short(x.full) .. "|r" .. (x.e.level and ("   |cffb3a78cLevel " .. x.e.level .. "|r") or ""))
                if x.e.online then r.right:SetText("|cff58d873Online|r") end
                for i2, pid in ipairs(x.pids or {}) do
                    local t = r.prof[i2]
                    if t then
                        t:SetTexture(ProfIcon(pid))
                        t:ClearAllPoints()
                        t:SetPoint("RIGHT", -(x.e.online and 52 or 6) - (math.min(#x.pids, #r.prof) - i2) * 19, 0)
                        t:Show()
                    end
                end
            end
            r.icon:ClearAllPoints()
            r.icon:SetPoint("LEFT", left, 0)
            r.text:ClearAllPoints()
            r.text:SetPoint("LEFT", left + (r.icon:IsShown() and 24 or 0), 0)
        end
    end
    d.sb:ClearAllPoints()
    d.sb:SetPoint("TOPRIGHT", -5, -CARD_TOP)
    d.sb:SetPoint("BOTTOMRIGHT", -5, d.off:IsShown() and 42 or 10)
    d.sb:Update(state.cardOff, max, n, math.max(1, #list))
end

local function PaintDetail(p)
    local d = panel.detail
    d.body:SetShown(p and true or false)
    d.none:SetShown(not p)
    if not p then
        d.none:SetText(GH.rosterCount == 0 and "Reading the guild roster..." or "Nobody to show.")
        return
    end
    local e = p.e
    SetClassIcon(d.cls, e.class)
    d.name:SetText("|cff" .. ClassHex(e.class) .. GH.Short(p.full) .. "|r")
    d.logo:SetShown(p.ver and true or false)
    d.logo.ver = p.ver
    d.sub:SetText(("Level %d"):format(e.level or 0) .. (e.rankName and ("  -  " .. e.rankName) or ""))
    if p.online then
        local where = ZoneOf(p)
        local who = p.onChar ~= p.full and (" on " .. GH.Short(p.onChar)) or ""
        d.where:SetText("|cff58d873Online|r" .. who .. (where and ((who ~= "" and ", in " or " in ") .. "|cffd6c49e" .. where .. "|r") or ""))
    else
        local t = LastText({ lastH = p.lastH })
        d.where:SetText(t ~= "" and ("Last on " .. t .. " ago") or "Offline")
    end
    d.whisper:SetShown(p.online and p.onChar ~= GH.Me() and true or false)
    d.whisper.who = p.onChar
    d.hist:SetShown(GH.HistoryPanel ~= nil and GH.History.Allowed())
    d.hist:ClearAllPoints()
    if d.whisper:IsShown() then d.hist:SetPoint("RIGHT", d.whisper, "LEFT", -6, 0) else d.hist:SetPoint("TOPRIGHT", -12, -10) end
    -- officers: put a member who doesn't run the addon under a main
    local off = not p.ver and GH.IsOfficer()
    d.off:SetShown(off)
    if off then
        d.off.who = p.full
        local m = GH.OfficerMainOf(p.full)
        if not d.offEdit:HasFocus() then d.offEdit:SetText(m and GH.Short(m) or "") end
        d.offEdit.hint:SetShown(d.offEdit:GetText() == "")
        d.offClear:SetShown(m and true or false)
    end
    if state.cardOf ~= p.full then state.cardOf, state.cardOff = p.full, 0 end
    state.card = CardLines(p)
    PaintCard()
end

function PaintList(list)
    local maxOff = math.max(0, #list - ROWS)
    if state.offset > maxOff then state.offset = maxOff end
    local byRank = state.sort == "rank"
    for i = 1, ROWS do
        local r = panel.rows[i]
        local p = list[state.offset + i]
        r.data = p
        r:SetShown(p and true or false)
        if p then
            local e = p.e
            SetClassIcon(r.cls, e.class)
            r.name:SetText(("|cff%s%s|r"):format(p.online and ClassHex(e.class) or "b3a78c", GH.Short(p.full)))
            r.alts:SetText(#p.alts > 0 and ("+" .. #p.alts) or "")
            -- a long name gets cut short, never the number of alts behind it
            r.name:SetWidth(0)
            local room = NAME_W - (#p.alts > 0 and r.alts:GetStringWidth() + 7 or 0)
            r.name:SetWidth(math.min(r.name:GetStringWidth() + 1, room))
            r.lvl:SetText(e.level or "")
            if byRank then r.last:SetText(e.rankName or "")
            elseif p.online then r.last:SetText("|cff58d873" .. (ZoneOf(p) or "Online") .. "|r")
            else r.last:SetText(LastText({ lastH = p.lastH })) end
            r.sel:SetShown(p.full == state.sel)
        end
    end
    panel.sb:Update(state.offset, maxOff, ROWS, math.max(1, #list))
end

function Paint()
    if not panel or not panel:IsShown() then return end
    local offView = state.view == "off"
    for _, w in ipairs(panel.memberParts) do w:SetShown(not offView) end
    panel.off:SetShown(offView)
    if offView then PaintOfficer(); return end
    panel.showDD:Refresh()
    panel.sortDD:Refresh()
    local list, total, on = List()
    state.list = list
    local sel
    for _, p in ipairs(list) do if p.full == state.sel then sel = p end end
    if not sel and list[1] then sel = list[1]; state.sel = sel.full end
    panel.count:SetText(("%d members, |cff58d873%d online|r"):format(total, on))
    panel.empty:SetText(#list == 0 and (GH.rosterCount == 0 and "Reading the guild roster..." or "Nobody matches.") or "")
    PaintList(list)
    PaintDetail(sel)
end
UI.Paint = Paint

-- "members" or "off" (officer tools); the window's Show dropdown switches between them
function UI.SetView(v)
    state.view = v
    Paint()
end

UI.ProfIcon = ProfIcon
UI.SetClassIcon = SetClassIcon

-- open the Members page on one player (Home search)
function UI.Select(full)
    if GH.Window then GH.Window.Open(nil, "roster") end
    if not panel then return end
    state.show, state.offset = "all", 0
    state.sel = GH.MainOf(full) or full
    panel.search:SetText(GH.Short(full))
    Paint()
end

local paintTimer
function UI.PaintSoon()
    if not panel or not panel:IsShown() or paintTimer then return end
    paintTimer = C_Timer.NewTimer(0.3, function()
        paintTimer = nil
        Paint()
    end)
end
GH.Listen("ROSTER", UI.PaintSoon)
GH.Listen("DATA", UI.PaintSoon)
GH.Listen("ALTS", UI.PaintSoon)
GH.Listen("BDAY", UI.PaintSoon)

--------------------------------------------------------------------------------
-- Build (called by the main window once)
--------------------------------------------------------------------------------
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
        if IsInGuild() and C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() end
        Paint()
    end)

    -- filter row (same spots as on Crafting)
    local search = S.EditBox(panel, LIST_W, 24)
    search:SetPoint("TOPLEFT", 8, -4)
    search:SetSearch()
    search.hint:SetText("Search by name, alt, rank or profession...")
    search:SetScript("OnTextChanged", function(e)
        e.hint:SetShown(e:GetText() == "")
        state.query = e:GetText() or ""
        state.offset = 0
        Paint()
    end)
    panel.search = search
    local function Tip(w, title)
        w:HookScript("OnEnter", function(s)
            GameTooltip:SetOwner(s, "ANCHOR_TOP")
            GameTooltip:SetText(title, 1, 1, 1)
            GameTooltip:Show()
        end)
        w:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end
    local show = S.Dropdown(panel, 148, 24, function(open)
        local _, total, on, users
        if open then _, total, on, users = List() end
        return { { "all", "Everyone", total }, { "online", "Online now", on }, { "users", "Run Guild Hall", users } }
    end, function() return state.show end, function(v) state.show = v; state.offset = 0; Paint() end)
    show:SetPoint("LEFT", search, "RIGHT", 10, 0)
    Tip(show, "Who to list")
    panel.showDD = show
    local sort = S.Dropdown(panel, 148, 24, function()
        return { { "online", "By last online" }, { "name", "A-Z" }, { "level", "By level" }, { "rank", "By rank" } }
    end, function() return state.sort end, function(v) state.sort = v; state.offset = 0; Paint() end)
    sort:SetPoint("LEFT", show, "RIGHT", 6, 0)
    Tip(sort, "Sort by")
    panel.sortDD = sort

    -- members list
    local box = S.Panel(panel, T.field)
    box:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 0, -8)
    box:SetSize(LIST_W, ROWS * ROW_H + 4)
    box:EnableMouseWheel(true)
    box:SetScript("OnMouseWheel", function(_, delta)
        state.offset = math.max(0, state.offset - delta * 3)
        PaintList(state.list)
    end)
    panel.sb = ScrollBar(box, function(off)
        state.offset = off
        PaintList(state.list)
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
        r.cls = r:CreateTexture(nil, "ARTWORK")
        r.cls:SetSize(18, 18)
        r.cls:SetPoint("LEFT", 7, 0)
        r.last = S.Text(r, 11, SOFT, "RIGHT")
        r.last:SetPoint("RIGHT", -6, 0)
        r.last:SetWidth(96)
        r.last:SetWordWrap(false)
        r.lvl = S.Text(r, 12, T.text, "RIGHT")
        r.lvl:SetPoint("RIGHT", r.last, "LEFT", -4, 0)
        r.lvl:SetWidth(20)
        r.name = S.Text(r, 13, T.text)
        r.name:SetPoint("LEFT", 30, 0)
        r.alts = S.Text(r, 12, SOFT)
        r.alts:SetPoint("LEFT", r.name, "RIGHT", 6, 0)
        r.name:SetWordWrap(false)
        r:SetScript("OnClick", function(s)
            if s.data then state.sel = s.data.full; Paint() end
        end)
        r:SetScript("OnEnter", function(s)
            s.hl:Show()
            local p = s.data
            if not p then return end
            GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
            GameTooltip:SetText(GH.Short(p.full), 1, 1, 1)
            if p.online then
                local who = p.onChar ~= p.full and (" on " .. GH.Short(p.onChar)) or ""
                GameTooltip:AddLine("Online" .. who .. (ZoneOf(p) and ("  -  " .. ZoneOf(p)) or ""), 0.31, 0.84, 0.42)
            else
                local t = LastText({ lastH = p.lastH })
                GameTooltip:AddLine(t ~= "" and ("Last on " .. t .. " ago") or "Offline", 0.70, 0.65, 0.55)
            end
            for _, pid in ipairs(p.pids) do GameTooltip:AddLine(GH.ProfName(pid), 0.84, 0.77, 0.62) end
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function(s) s.hl:Hide(); GameTooltip:Hide() end)
        panel.rows[i] = r
    end
    panel.empty = S.Text(box, 12, SOFT, "CENTER")
    panel.empty:SetPoint("CENTER")
    panel.count = S.Text(panel, 12, SOFT)
    panel.count:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 4, -10)

    -- the picked member
    local d = S.Panel(panel, T.card)
    d:SetPoint("TOPLEFT", search, "BOTTOMRIGHT", 10, -8)
    d:SetPoint("BOTTOMRIGHT", -8, 8)
    panel.detail = d
    S.Watermark(d)
    d.none = S.Text(d, 12, SOFT, "CENTER")
    d.none:SetPoint("CENTER")
    d.none:SetWidth(300)
    local body = CreateFrame("Frame", nil, d)
    body:SetAllPoints()
    body:EnableMouseWheel(true)
    body:SetScript("OnMouseWheel", function(_, delta)
        if (state.cardMax or 0) <= 0 then return end
        state.cardOff = math.max(0, math.min(state.cardMax, state.cardOff - delta * 2))
        PaintCard()
    end)
    d.body = body
    d.cls = body:CreateTexture(nil, "ARTWORK")
    d.cls:SetSize(36, 36)
    d.cls:SetPoint("TOPLEFT", 12, -12)
    d.name = S.Text(body, 15, T.text)
    d.name:SetPoint("TOPLEFT", d.cls, "TOPRIGHT", 10, 0)
    d.name:SetWordWrap(false)
    d.logo = CreateFrame("Frame", nil, body)
    d.logo:SetSize(16, 16)
    d.logo:SetPoint("LEFT", d.name, "RIGHT", 6, 0)
    local seal = d.logo:CreateTexture(nil, "ARTWORK")
    seal:SetAllPoints()
    seal:SetTexture(LOGO)
    d.logo:EnableMouse(true)
    d.logo:SetScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        GameTooltip:SetText("Runs Cys's Guild Hall", 1, 0.82, 0)
        if s.ver and s.ver ~= "?" then GameTooltip:AddLine("Version " .. s.ver, 0.84, 0.77, 0.62) end
        GameTooltip:Show()
    end)
    d.logo:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local line = S.Tex(body, "ARTWORK", T.line)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", 12, -56)
    line:SetPoint("TOPRIGHT", -12, -56)
    d.sub = S.Text(body, 12, SOFT)
    d.sub:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -5)
    d.where = S.Text(body, 11, SOFT, "RIGHT")
    d.where:SetPoint("TOPRIGHT", -12, -38)
    d.where:SetWidth(260)
    d.where:SetWordWrap(false)

    -- whisper the player (their online character)
    d.whisper = S.Button(body, 80, 22, "Whisper")
    d.whisper:SetPoint("TOPRIGHT", -12, -10)
    d.whisper:HookScript("OnClick", function(s)
        if s.who then ChatFrame_SendTell(GH.RosterName(s.who)) end
    end)

    -- officers: join date, note and do not invite
    d.hist = S.Button(body, 70, 22, "History")
    d.hist:HookScript("OnClick", function() if state.sel then GH.HistoryPanel.Select(state.sel) end end)

    d.rows = {}
    for i = 1, 16 do
        local r = CreateFrame("Button", nil, body)
        r:SetHeight(CARD_H)
        r:SetPoint("TOPLEFT", 12, -CARD_TOP - (i - 1) * CARD_H)
        r:SetPoint("RIGHT", body, "RIGHT", -18, 0)
        r.band = S.Tex(r, "BACKGROUND", { 1, 1, 1, 0.025 })
        r.band:SetPoint("TOPLEFT", 0, -1)
        r.band:SetPoint("BOTTOMRIGHT", 0, 1)
        r.hl = S.Tex(r, "BACKGROUND", T.cardHover, 1)
        r.hl:SetAllPoints()
        r.hl:Hide()
        r.bar = S.Tex(r, "ARTWORK", T.brand)
        r.bar:SetSize(2, 11)
        r.bar:SetPoint("LEFT")
        r.fold = S.Text(r, 14, T.brand, "CENTER")
        r.fold:SetPoint("LEFT", 3, 0)
        r.fold:SetWidth(12)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(18, 18)
        r.right = S.Text(r, 12, SOFT, "RIGHT")
        r.right:SetPoint("RIGHT", -6, 0)
        r.skill = SkillBar(r, 6)
        r.text = S.Text(r, 12, T.text)
        r.text:SetWordWrap(false)
        r.mid = S.Text(r, 12, T.text)
        r.mid:SetPoint("LEFT", 90, 0)
        r.mid:SetPoint("RIGHT", -6, 0)
        r.mid:SetWordWrap(false)
        r.prof = {}
        for k = 1, 5 do
            local t = r:CreateTexture(nil, "ARTWORK")
            t:SetSize(16, 16)
            t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            r.prof[k] = t
        end
        r:SetScript("OnClick", function(s)
            local x = s.data
            if x and x.k == "alt" and x.has then
                state.altOpen[x.full] = not x.open
                Paint()
            end
        end)
        r:SetScript("OnEnter", function(s)
            local x = s.data
            if x and x.k == "alt" and x.has then s.hl:Show() end
        end)
        r:SetScript("OnLeave", function(s) s.hl:Hide() end)
        d.rows[i] = r
    end
    d.sb = ScrollBar(body, function(off) state.cardOff = off; PaintCard() end)

    -- officer row: "Alt of [main] Set / Clear"
    local off = CreateFrame("Frame", nil, body)
    off:SetHeight(22)
    off:SetPoint("BOTTOMLEFT", 12, 10)
    off:SetPoint("BOTTOMRIGHT", -12, 10)
    d.off = off
    local lbl = S.Text(off, 11, SOFT)
    lbl:SetPoint("LEFT")
    lbl:SetText("Alt of")
    local ed = S.EditBox(off, 120, 22)
    ed:SetPoint("LEFT", lbl, "RIGHT", 6, 0)
    ed.hint:SetText("main's name")
    ed:HookScript("OnTextChanged", function(s) s.hint:SetShown(s:GetText() == "") end)
    d.offEdit = ed
    local function Apply(text)
        local ok, why = GH.SetOfficerLink(off.who, text)
        if not ok then GH.Print("Can't link: " .. (why or "?"))
        elseif ok == true then GH.Print(GH.Short(off.who) .. " is no longer linked as an alt.")
        else GH.Print(GH.Short(off.who) .. " is now an alt of " .. GH.Short(ok) .. ".") end
        ed:ClearFocus()
        Paint()
    end
    local set = S.Button(off, 44, 22, "Set")
    set:SetPoint("LEFT", ed, "RIGHT", 6, 0)
    set:HookScript("OnClick", function() Apply(ed:GetText()) end)
    ed:SetScript("OnEnterPressed", function(s) Apply(s:GetText()) end)
    local clr = S.Button(off, 50, 22, "Clear")
    clr:SetPoint("LEFT", set, "RIGHT", 6, 0)
    clr:HookScript("OnClick", function() ed:SetText(""); Apply("") end)
    d.offClear = clr
    for _, f in ipairs({ set, ed }) do
        f:HookScript("OnEnter", function(s)
            GameTooltip:SetOwner(s, "ANCHOR_TOP")
            GameTooltip:AddLine("Officer: alt link", 1, 0.82, 0)
            GameTooltip:AddLine("Group this member under a main for everyone running Cys's Guild Hall. For members who don't run the addon; a player's own main & alts always win.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        f:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end

    panel.memberParts = { search, show, sort, box, panel.count, d }

    -- officer tools
    local off = CreateFrame("Frame", nil, panel)
    off:SetPoint("TOPLEFT", 8, -4)
    off:SetPoint("BOTTOMRIGHT", -8, 8)
    off:Hide()
    panel.off = off
    off.none = S.Text(off, 11, SOFT, "CENTER")
    off.none:SetPoint("CENTER")

    local function Wheel(f, key, rows)
        f:EnableMouseWheel(true)
        f:SetScript("OnMouseWheel", function(_, delta)
            state[key] = math.max(0, state[key] - delta * 3)
            PaintOfficer()
        end)
    end

    -- left: auto-promote
    local L = S.Panel(off, T.field)
    L:SetPoint("TOPLEFT")
    L:SetPoint("BOTTOMRIGHT", off, "BOTTOM", -5, 0)
    off.L = L
    Wheel(L, "dueOff")
    local lh = S.Text(L, 13, T.accent)
    lh:SetPoint("TOPLEFT", 10, -8)
    lh:SetText("Auto-promote")
    local help = S.Text(L, 10, T.dim)
    help:SetPoint("TOPLEFT", 10, -26)
    help:SetPoint("RIGHT", L, "RIGHT", -10, 0)
    help:SetWordWrap(true)
    help:SetText("Who your rules say should move up. You see the list first, then one button (or Ctrl+Shift+K) promotes them.")
    L.noRules = S.Text(L, 11, SOFT)
    L.noRules:SetPoint("TOPLEFT", 110, -60)
    L.noRules:SetText("No rules yet.")
    local function RankItems()
        local out = {}
        for _, r in ipairs(GH.RankNames()) do out[#out + 1] = { r[1], r[2] } end
        return out
    end
    L.rules = {}
    for i = 1, MAX_RULES do
        local row = CreateFrame("Frame", nil, L)
        row:SetSize(310, 22)
        row:SetPoint("TOPLEFT", 10, -56 - (i - 1) * 26)
        local function R() return Off() and Off().rules[i] end
        row.lvl = S.Dropdown(row, 80, 22, function()
            local out = {}
            for _, l in ipairs(LEVELS) do out[#out + 1] = { l, "Level " .. l .. "+" } end
            return out
        end, function() return R() and R().lvl end, function(v) if R() then R().lvl = v; Paint() end end)
        row.lvl:SetPoint("LEFT")
        row.from = S.Dropdown(row, 92, 22, RankItems, function() return R() and R().from end, function(v) if R() then R().from, R().fromN = v, nil; Paint() end end)
        row.from.placeholder = "From rank"
        row.from:SetPoint("LEFT", row.lvl, "RIGHT", 4, 0)
        local arrow = S.Text(row, 12, T.accent, "CENTER")
        arrow:SetPoint("LEFT", row.from, "RIGHT", 0, 0)
        arrow:SetWidth(14)
        arrow:SetText(">")
        row.to = S.Dropdown(row, 92, 22, RankItems, function() return R() and R().to end, function(v) if R() then R().to, R().toN = v, nil; Paint() end end)
        row.to.placeholder = "To rank"
        row.to:SetPoint("LEFT", arrow, "RIGHT", 0, 0)
        local del = S.Close(row)
        del:SetPoint("LEFT", row.to, "RIGHT", 4, 0)
        del:SetScript("OnClick", function()
            local o = Off()
            if o and o.rules[i] then table.remove(o.rules, i); Paint() end
        end)
        L.rules[i] = row
    end
    L.add = S.Button(L, 90, 22, "Add rule")
    L.add:SetScript("OnClick", function()
        local o = Off()
        if not o or #o.rules >= MAX_RULES then return end
        -- start from the two lowest ranks: lowest -> the one above it
        local ranks = GH.RankNames()
        local lo, up = ranks[#ranks], ranks[#ranks - 1]
        o.rules[#o.rules + 1] = { lvl = 25, from = lo and lo[1], to = up and up[1] }
        Paint()
    end)
    local dueTop = -56 - MAX_RULES * 26 - 6
    L.dueHead = S.Text(L, 12, T.accent)
    L.dueHead:SetPoint("TOPLEFT", 10, dueTop)
    L.all = S.Primary(S.Button(L, 110, 20, ""))
    L.all:SetPoint("TOPRIGHT", -8, dueTop + 4)
    L.all:SetScript("OnClick", function() GH.Actions.Open("promote") end)
    L.due = {}
    for i = 1, DUE_ROWS do
        local row = CreateFrame("Frame", nil, L)
        row:SetHeight(22)
        row:SetPoint("TOPLEFT", 8, dueTop - 18 - (i - 1) * 22)
        row:SetPoint("RIGHT", L, "RIGHT", -8, 0)
        row.name = S.Text(row, 11, T.text)
        row.name:SetPoint("LEFT", 2, 0)
        row.name:SetWidth(104)
        row.name:SetWordWrap(false)
        row.lvl = S.Text(row, 11, T.text, "RIGHT")
        row.lvl:SetPoint("LEFT", 106, 0)
        row.lvl:SetWidth(20)
        row.rank = S.Text(row, 11, SOFT)
        row.rank:SetPoint("LEFT", 132, 0)
        row.rank:SetPoint("RIGHT", row, "RIGHT", -60, 0)
        row.rank:SetWordWrap(false)
        row.btn = S.Button(row, 54, 20, "Promote")
        row.btn:SetPoint("RIGHT")
        row.btn:SetScript("OnClick", function() if row.data then GH.Actions.Open("promote", row.data.full) end end)
        L.due[i] = row
    end
    L.dueNote = S.Text(L, 10, T.dim)
    L.dueNote:SetPoint("BOTTOMLEFT", 10, 8)

    -- right: inactive members
    local R = S.Panel(off, T.field)
    R:SetPoint("TOPLEFT", off, "TOP", 5, 0)
    R:SetPoint("BOTTOMRIGHT")
    off.R = R
    Wheel(R, "idleOff")
    R.head = S.Text(R, 13, T.accent)
    R.head:SetPoint("TOPLEFT", 10, -8)
    R.days = S.Dropdown(R, 134, 22, function()
        local out = {}
        for _, n in ipairs(DAYS) do out[#out + 1] = { n, "Offline " .. n .. "+ days" } end
        return out
    end, function() return Off() and Off().days end, function(v) if Off() then Off().days = v; state.idleOff = 0; Paint() end end)
    R.days:SetPoint("TOPLEFT", 10, -30)
    R.skip = S.Dropdown(R, 140, 22, function()
        local out = { { -1, "Check every rank" } }
        for _, r in ipairs(GH.RankNames()) do
            if r[1] > 0 then out[#out + 1] = { r[1], "Skip " .. r[2] .. " and up" } end
        end
        return out
    end, function() return Off() and (Off().skip or -1) end, function(v) if Off() then Off().skip, Off().skipN = v, nil; state.idleOff = 0; Paint() end end)
    R.skip:SetPoint("LEFT", R.days, "RIGHT", 6, 0)
    R.notice = S.Check(R, "Tell me at login", function() return Off() and Off().notice end, function(v) if Off() then Off().notice = v end end)
    R.notice:SetPoint("TOPLEFT", 10, -58)
    R.all = S.Primary(S.Button(R, 100, 20, ""))
    R.all:SetPoint("TOPRIGHT", -8, -56)
    R.all:SetScript("OnClick", function() GH.Actions.Open("remove") end)
    R.rows = {}
    for i = 1, IDLE_ROWS do
        local row = CreateFrame("Frame", nil, R)
        row:SetHeight(22)
        row:SetPoint("TOPLEFT", 8, -82 - (i - 1) * 22)
        row:SetPoint("RIGHT", R, "RIGHT", -8, 0)
        row:EnableMouse(true)
        row.hl = S.Tex(row, "BACKGROUND", T.cardHover)
        row.hl:SetAllPoints()
        row.hl:Hide()
        row.name = S.Text(row, 11, T.text)
        row.name:SetPoint("LEFT", 2, 0)
        row.name:SetWidth(112)
        row.name:SetWordWrap(false)
        row.lvl = S.Text(row, 11, T.text, "RIGHT")
        row.lvl:SetPoint("LEFT", 114, 0)
        row.lvl:SetWidth(20)
        row.rank = S.Text(row, 11, SOFT)
        row.rank:SetPoint("LEFT", 140, 0)
        row.rank:SetWidth(76)
        row.rank:SetWordWrap(false)
        row.last = S.Text(row, 11, T.dim, "RIGHT")
        row.last:SetPoint("RIGHT", row, "RIGHT", -60, 0)
        row.btn = S.Button(row, 54, 20, "Remove")
        row.btn:SetPoint("RIGHT")
        row.btn:SetScript("OnClick", function() if row.data then GH.Actions.Open("remove", row.data.full) end end)
        row:SetScript("OnEnter", function(s)
            s.hl:Show()
            local dd = s.data
            if not dd then return end
            GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
            GameTooltip:SetText(GH.Short(dd.full), 1, 1, 1)
            if dd.main then GameTooltip:AddLine("Alt of " .. GH.Short(dd.main), 0.84, 0.77, 0.62) end
            GameTooltip:AddLine("Player last on " .. LastText({ lastH = dd.lastH }) .. " ago (main and alts)", 0.84, 0.77, 0.62)
            if dd.e.note and dd.e.note ~= "" then GameTooltip:AddLine("Note: " .. dd.e.note, 1, 1, 1, true) end
            if dd.e.onote and dd.e.onote ~= "" then GameTooltip:AddLine("Officer note: " .. dd.e.onote, 1, 1, 1, true) end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function(s) s.hl:Hide(); GameTooltip:Hide() end)
        R.rows[i] = row
    end
    R.note = S.Text(R, 10, T.dim)
    R.note:SetPoint("BOTTOMLEFT", 10, 8)

    return panel
end
