--------------------------------------------------------------------------------
-- Cys's Guild Hall - guild bank stock
-- Whoever opens the guild bank reads every tab they can see (item counts) and the
-- gold, and shares it with the guild, so everyone running Guild Hall sees what is in
-- the bank without visiting it. Each tab has its own revision (server time of the
-- read), so a member who can only see tab 1 never wipes an officer's read of tab 3.
-- Saved per guild:
--   g.gb.tabs[tab] = { rev, by, n = tab name, i = icon, s = slots used, items = { [itemID] = count } }
--   g.gb.money     = { rev, by, c = copper }
--   g.gb.log       = { { r = rev, tab, by, d = { [itemID] = +/-count } }, ... } newest first (local only)
--   g.gb.blog[tab] = { r = read time, by, e = { { k = kind, who, id, c, a, b, t = time } } } the game's
--                    own bank log (tab 0 = money log); shared like the stock (1.3.3+), newest read wins
-- Message: "K~tab~rev~i~n~body" (tab 0 = gold, body = copper; else "name^icon^by^id:count.id:count^slots")
-- (1.3.3 added "^slots" at the end; older versions read it as part of the item list and skip it)
-- Hello: "*=1" (we understand K) and "*<tab>=<rev>" per tab we hold.
-- Bank log: "J~tab~rev~i~n~by^entry;entry" (entry "k,who,id,count,a,b,time", numbers base 36);
-- hello "*L=1" and "*L<tab>=<rev>".
--------------------------------------------------------------------------------
local GH = CysGuildHall
local B = {}
GH.Bank = B

local SLOTS = MAX_GUILDBANK_SLOTS_PER_TAB or 98
local CHUNK = 200
local MAX_TABS = 8
local LOG_MAX = 12

local function Store()
    local g = GH.Guild()
    if not g then return nil end
    g.gb = g.gb or {}
    g.gb.tabs = g.gb.tabs or {}
    return g.gb
end

function B.Data()
    local g = GH.Guild()
    return g and g.gb
end

-- Tabs we hold, in order: { tab, t } (tabs removed from the bank are left out)
function B.Tabs()
    local out = {}
    local gb = B.Data()
    for tab = 1, MAX_TABS do
        local t = gb and gb.tabs and gb.tabs[tab]
        if t and not t.gone then out[#out + 1] = { tab = tab, t = t } end
    end
    return out
end

-- Count of an item in the guild bank (all tabs), and the newest read time
function B.Count(itemID)
    local gb = B.Data()
    if not gb or not gb.tabs or not itemID then return 0 end
    local n = 0
    for _, t in pairs(gb.tabs) do
        if not t.gone and t.items then n = n + (t.items[itemID] or 0) end
    end
    return n
end

function B.HasData()
    return #B.Tabs() > 0
end

function B.Slots() return SLOTS end

-- Recent changes, newest first: { r, tab, by, d = { [itemID] = delta } }
function B.Log()
    local gb = B.Data()
    return gb and gb.log or {}
end

-- note what changed in a tab between two reads (skips the first read of a tab)
local function Note(gb, tab, old, items, rev, by)
    if not old or old.gone or not old.items then return end
    local d, any = {}, false
    for id, c in pairs(items) do
        local diff = c - (old.items[id] or 0)
        if diff ~= 0 then d[id] = diff; any = true end
    end
    for id, c in pairs(old.items) do
        if not items[id] then d[id] = -c; any = true end
    end
    if not any then return end
    gb.log = gb.log or {}
    table.insert(gb.log, 1, { r = rev, tab = tab, by = by, d = d })
    for i = #gb.log, LOG_MAX + 1, -1 do gb.log[i] = nil end
end

--------------------------------------------------------------------------------
-- Encoding
--------------------------------------------------------------------------------
local function Clean(s) return (tostring(s or ""):gsub("[~%^%.:]", " ")) end

local function IconOut(i)
    if type(i) == "number" then return tostring(i) end
    i = tostring(i or "")
    return (i:gsub("^[Ii]nterface\\[Ii]cons\\", ""):gsub("[~%^]", ""))
end
local function IconIn(s)
    if not s or s == "" then return nil end
    if s:match("^%d+$") then return tonumber(s) end
    if s:find("\\", 1, true) then return s end
    return "Interface\\Icons\\" .. s
end

local function ItemsOut(items)
    local ids = {}
    for id in pairs(items or {}) do ids[#ids + 1] = id end
    table.sort(ids)
    local parts = {}
    for i, id in ipairs(ids) do parts[i] = GH.To36(id) .. ":" .. GH.To36(items[id]) end
    return table.concat(parts, ".")
end

local function Body(tab)
    local gb = B.Data()
    if tab == 0 then
        local m = gb and gb.money
        return m and (GH.To36(m.c or 0) .. "^" .. Clean(m.by)) or nil
    end
    local t = gb and gb.tabs and gb.tabs[tab]
    if not t then return nil end
    if t.gone then return "^^^" end
    return Clean(t.n) .. "^" .. IconOut(t.i) .. "^" .. Clean(t.by) .. "^" .. ItemsOut(t.items) .. "^" .. GH.To36(t.s or 0)
end

local function Rev(tab)
    local gb = B.Data()
    if not gb then return nil end
    if tab == 0 then return gb.money and gb.money.rev end
    local t = gb.tabs and gb.tabs[tab]
    return t and t.rev
end

--------------------------------------------------------------------------------
-- Sending (whoever starts first wins; others holding the same revision stand down)
--------------------------------------------------------------------------------
local pending = {}    -- [kind .. tab] = { rev, started }
local incoming = {}   -- [kind .. tab#rev] = { n, got, parts, t }

-- send one tab's stock (K) or log (J) in chunks; revFn/bodyFn read it fresh when it goes out
local function SendKind(kind, tab, delay, revFn, bodyFn)
    local rev = revFn(tab)
    if not rev or not GH.Comm then return end
    local key = kind .. tab
    local p = pending[key]
    if p and p.rev >= rev then return end
    local pend = { rev = rev }
    pending[key] = pend
    C_Timer.After(delay or 0, function()
        if pending[key] ~= pend then return end
        if revFn(tab) ~= rev then pending[key] = nil; return end
        local body = bodyFn(tab) or ""
        local n = math.max(1, math.ceil(#body / CHUNK))
        if n > 60 then pending[key] = nil; return end
        local head = kind .. "~" .. tab .. "~" .. GH.To36(rev) .. "~"
        local function Live() return pending[key] == pend end
        for i = 1, n do
            GH.Comm.Push(head .. i .. "~" .. n .. "~" .. body:sub((i - 1) * CHUNK + 1, i * CHUNK), Live,
                i == n and function() pending[key] = nil end or nil,
                i == 1 and function() pend.started = true end or nil)
        end
    end)
end

function B.Send(tab, delay) SendKind("K", tab, delay, Rev, Body) end

-- collect chunks; returns tab, rev, body once a message is complete
local function Collect(kind, text, have)
    local tab, rev36, i, n, piece = text:match("^" .. kind .. "~(%d+)~(%w+)~(%d+)~(%d+)~(.*)$")
    tab = tonumber(tab)
    local rev = rev36 and GH.From36(rev36)
    i, n = tonumber(i), tonumber(n)
    if not tab or not rev or tab < 0 or tab > MAX_TABS or not n or n < 1 or n > 60 or i < 1 or i > n then return end
    local p = pending[kind .. tab]
    if p and not p.started and p.rev <= rev then pending[kind .. tab] = nil end
    if (have(tab) or 0) >= rev then return end
    local key = kind .. tab .. "#" .. rev
    local a = incoming[key]
    if not a then
        a = { n = n, got = 0, parts = {}, t = GetTime() }
        incoming[key] = a
    end
    if a.n ~= n then return end
    if not a.parts[i] then a.parts[i] = piece; a.got = a.got + 1 end
    if a.got < a.n then return end
    incoming[key] = nil
    return tab, rev, table.concat(a.parts)
end

local function Apply(tab, rev, body)
    local gb = Store()
    if not gb then return end
    if tab == 0 then
        local c, by = body:match("^(%w*)%^?(.*)$")
        gb.money = { rev = rev, c = GH.From36(c) or 0, by = by ~= "" and by or nil }
    else
        local name, icon, by, list = body:match("^([^%^]*)%^([^%^]*)%^([^%^]*)%^(.*)$")
        if not name then return end
        if name == "" and icon == "" and by == "" and list == "" then
            gb.tabs[tab] = { rev = rev, gone = true }
        else
            local slots
            local l, s36 = list:match("^(.-)%^(%w*)$")
            if l then list, slots = l, GH.From36(s36) end
            local items = {}
            for id36, c36 in list:gmatch("(%w+):(%w+)") do
                local id, c = GH.From36(id36), GH.From36(c36)
                if id and c and c > 0 then items[id] = c end
            end
            by = by ~= "" and by or nil
            Note(gb, tab, gb.tabs[tab], items, rev, by)
            gb.tabs[tab] = { rev = rev, n = name, i = IconIn(icon), by = by, s = (slots and slots > 0) and slots or nil, items = items }
        end
    end
    GH.Fire("GBANK")
end

function B.Receive(text)
    local tab, rev, body = Collect("K", text, Rev)
    if tab then Apply(tab, rev, body) end
end

local LogRev   -- below

-- Hello items: "*=1" and one per tab (0 = gold); "*L=1" and one per bank log
function B.HelloItems(items)
    items[#items + 1] = "*=1"
    for tab = 0, MAX_TABS do
        local rev = Rev(tab)
        if rev then items[#items + 1] = "*" .. tab .. "=" .. GH.To36(rev) end
    end
    items[#items + 1] = "*L=1"
    for tab = 0, MAX_TABS do
        local rev = LogRev(tab)
        if rev then items[#items + 1] = "*L" .. tab .. "=" .. GH.To36(rev) end
    end
end

-- After someone's hello: send the tabs they are missing (random wait so one member answers)
function B.Answer(theirs)
    if not theirs["*"] then return end
    for tab = 0, MAX_TABS do
        local rev = Rev(tab)
        if rev and (theirs["*" .. tab] or 0) < rev then B.Send(tab, 5 + math.random() * 12) end
    end
    if not theirs["*L"] then return end
    for tab = 0, MAX_TABS do
        local rev = LogRev(tab)
        if rev and (theirs["*L" .. tab] or 0) < rev then B.SendLog(tab, 8 + math.random() * 14) end
    end
end

-- drop half-received tabs after two minutes
C_Timer.NewTicker(30, function()
    local now = GetTime()
    for k, a in pairs(incoming) do
        if now - a.t > 120 then incoming[k] = nil end
    end
end)

--------------------------------------------------------------------------------
-- The game's guild bank log (who put in / took out what). Read while at the bank,
-- kept locally so it can be looked at later.
--------------------------------------------------------------------------------
local LOG_API = GetGuildBankTransaction and GetNumGuildBankTransactions and QueryGuildBankLog and true or false
local MONEY_LOG = (MAX_GUILDBANK_TABS or MAX_TABS) + 1

function B.HasLogAPI() return LOG_API end

-- { tab, e } per entry, newest first; tab = 0 for gold (only tabs in "only", when given)
function B.BankLog(only)
    local gb = B.Data()
    local out = {}
    for tab, L in pairs(gb and gb.blog or {}) do
        if not only or only == tab then
            for i, e in ipairs(L.e or {}) do out[#out + 1] = { tab = tab, e = e, i = i } end
        end
    end
    table.sort(out, function(a, b)
        if a.e.t ~= b.e.t then return a.e.t > b.e.t end
        if a.tab ~= b.tab then return a.tab < b.tab end
        return a.i > b.i
    end)
    return out
end

-- newest log read: time and who
function B.LogRead()
    local gb = B.Data()
    local r, by
    for _, L in pairs(gb and gb.blog or {}) do
        if L.r and (not r or L.r > r) then r, by = L.r, L.by end
    end
    return r, by
end

local function When(now, y, mo, d, h)
    return now - ((((y or 0) * 12 + (mo or 0)) * 30 + (d or 0)) * 24 + (h or 0)) * 3600
end

--------------------------------------------------------------------------------
-- Sharing the bank log (newest read of each tab wins, like the stock)
--------------------------------------------------------------------------------
local LOG_KEEP = 25
local KIND_OUT = { deposit = "d", withdraw = "w", move = "m", repair = "r", depositSummary = "s", buyTab = "b", withdrawForTab = "f" }
local KIND_IN = {}
for k, v in pairs(KIND_OUT) do KIND_IN[v] = k end

function LogRev(tab)
    local gb = B.Data()
    local L = gb and gb.blog and gb.blog[tab]
    return L and L.r
end

local function LClean(s) return (tostring(s or ""):gsub("[~%^;,]", " ")) end
local function N36(v) return v and GH.To36(math.max(0, math.floor(v))) or "" end

local function LogBody(tab)
    local gb = B.Data()
    local L = gb and gb.blog and gb.blog[tab]
    if not L then return nil end
    local parts = {}
    for _, e in ipairs(L.e or {}) do
        local k = KIND_OUT[e.k]
        if k and #parts < LOG_KEEP then
            parts[#parts + 1] = table.concat({ k, LClean(e.who), N36(e.id), N36(e.c),
                tonumber(e.a) and tostring(e.a) or "", tonumber(e.b) and tostring(e.b) or "", N36(e.t) }, ",")
        end
    end
    return LClean(L.by) .. "^" .. table.concat(parts, ";")
end

function B.SendLog(tab, delay) SendKind("J", tab, delay, LogRev, LogBody) end

function B.ReceiveLog(text)
    local tab, rev, body = Collect("J", text, LogRev)
    if not tab then return end
    local gb = Store()
    if not gb then return end
    local by, list = body:match("^([^%^]*)%^(.*)$")
    if not by then return end
    local e = {}
    for entry in list:gmatch("[^;]+") do
        local k, who, id, c, a, b, t = entry:match("^(%a),([^,]*),(%w*),(%w*),(%d*),(%d*),(%w*)$")
        if k and KIND_IN[k] then
            e[#e + 1] = { k = KIND_IN[k], who = who ~= "" and GH.Canon(who) or nil, id = GH.From36(id), c = GH.From36(c),
                a = tonumber(a), b = tonumber(b), t = GH.From36(t) or rev }
        end
    end
    gb.blog = gb.blog or {}
    gb.blog[tab] = { r = rev, by = by ~= "" and GH.Canon(by) or nil, e = e }
    GH.Fire("GBANK")
end

-- same entries (who / what / how many), ignoring the times, which shift with every read
local function SameLog(old, new)
    if not old or not old.e or #old.e ~= #new then return false end
    for i, a in ipairs(new) do
        local b = old.e[i]
        if a.k ~= b.k or a.who ~= b.who or a.id ~= b.id or a.c ~= b.c or a.a ~= b.a or a.b ~= b.b then return false end
    end
    return true
end

local function ReadLogs()
    if not LOG_API then return end
    local gb = Store()
    if not gb then return end
    gb.blog = gb.blog or {}
    local now, me = GetServerTime(), GH.Me()
    local tabs = math.min(GetNumGuildBankTabs() or 0, MAX_TABS)
    local changed = {}
    for tab = 1, tabs do
        local _, _, viewable = GetGuildBankTabInfo(tab)
        local n = viewable and GetNumGuildBankTransactions(tab) or 0
        if n > 0 then
            local e = {}
            for i = 1, n do
                local kind, who, link, count, a, b, y, mo, d, h = GetGuildBankTransaction(tab, i)
                local id = link and tonumber(link:match("|Hitem:(%d+)"))
                if kind then
                    e[#e + 1] = { k = kind, who = who, id = id, c = count, a = a, b = b, t = When(now, y, mo, d, h) }
                end
            end
            if not SameLog(gb.blog[tab], e) then
                gb.blog[tab] = { r = math.max(now, (LogRev(tab) or 0) + 1), by = me, e = e }
                changed[#changed + 1] = tab
            end
        end
    end
    if GetNumGuildBankMoneyTransactions and GetGuildBankMoneyTransaction then
        local n = GetNumGuildBankMoneyTransactions() or 0
        if n > 0 then
            local e = {}
            for i = 1, n do
                local kind, who, amount, y, mo, d, h = GetGuildBankMoneyTransaction(i)
                if kind then e[#e + 1] = { k = kind, who = who, c = amount, t = When(now, y, mo, d, h) } end
            end
            if not SameLog(gb.blog[0], e) then
                gb.blog[0] = { r = math.max(now, (LogRev(0) or 0) + 1), by = me, e = e }
                changed[#changed + 1] = 0
            end
        end
    end
    -- tabs the bank no longer has
    if tabs > 0 then
        for tab in pairs(gb.blog) do
            if tab > tabs then gb.blog[tab] = nil end
        end
    end
    if #changed == 0 then return end
    for i, tab in ipairs(changed) do B.SendLog(tab, 2 + i * 0.3) end
    GH.Fire("GBANK")
end

--------------------------------------------------------------------------------
-- Reading the bank
--------------------------------------------------------------------------------
local bankOpen, scanTimer

local function NewRev(old)
    local now = GetServerTime()
    return math.max(now, (old or 0) + 1)
end

local function Same(a, b)
    for k, v in pairs(a or {}) do if (b or {})[k] ~= v then return false end end
    for k, v in pairs(b or {}) do if (a or {})[k] ~= v then return false end end
    return true
end

local function Scan()
    if not GetNumGuildBankTabs or not IsInGuild() then return end
    local gb = Store()
    if not gb then return end
    local me = GH.Me()
    local tabs = GetNumGuildBankTabs() or 0
    local cur = GetCurrentGuildBankTab and GetCurrentGuildBankTab()
    local changed = {}
    for tab = 1, math.min(tabs, MAX_TABS) do
        local name, icon, viewable = GetGuildBankTabInfo(tab)
        if viewable then
            local items, any, used = {}, false, 0
            for slot = 1, SLOTS do
                local link = GetGuildBankItemLink(tab, slot)
                local id = link and tonumber(link:match("|Hitem:(%d+)"))
                if id then
                    any = true
                    used = used + 1
                    local _, count = GetGuildBankItemInfo(tab, slot)
                    items[id] = (items[id] or 0) + math.max(1, count or 1)
                end
            end
            local old = gb.tabs[tab]
            -- an empty read only counts for the tab on screen (others may not have loaded yet)
            local trust = any or tab == cur or not old or not old.items or not next(old.items)
            if trust then
                if not old or old.gone or not Same(old.items, items) or old.n ~= name then
                    local rev = NewRev(old and old.rev)
                    Note(gb, tab, old, items, rev, me)
                    gb.tabs[tab] = { rev = rev, n = name, i = icon, by = me, s = used, items = items }
                    changed[#changed + 1] = tab
                else
                    if old.i ~= icon then old.i = icon end
                    if old.s ~= used then old.s = used end
                end
            end
        end
    end
    -- tabs the bank no longer has
    if tabs > 0 then
        for tab = tabs + 1, MAX_TABS do
            local old = gb.tabs[tab]
            if old and not old.gone then
                gb.tabs[tab] = { rev = NewRev(old.rev), gone = true }
                changed[#changed + 1] = tab
            end
        end
    end
    if GetGuildBankMoney then
        local c = GetGuildBankMoney() or 0
        local m = gb.money
        if not m or m.c ~= c then
            gb.money = { rev = NewRev(m and m.rev), c = c, by = me }
            changed[#changed + 1] = 0
        end
    end
    if #changed == 0 then return end
    for i, tab in ipairs(changed) do B.Send(tab, 0.5 + i * 0.2) end
    GH.Fire("GBANK")
end

local function ScanSoon()
    if not bankOpen then return end
    if scanTimer then scanTimer:Cancel() end
    scanTimer = C_Timer.NewTimer(2, function() scanTimer = nil; Scan() end)
end

-- The client only holds the items of tabs it has asked the server for (normally just the
-- one on screen), so ask for every tab we can see; each answer fires
-- GUILDBANKBAGSLOTS_CHANGED, which rescans.
local function QueryTabs()
    if not QueryGuildBankTab or not GetNumGuildBankTabs then return end
    local tabs = math.min(GetNumGuildBankTabs() or 0, MAX_TABS)
    for tab = 1, tabs do
        C_Timer.After(0.3 * tab, function()
            if not bankOpen then return end
            local _, _, viewable = GetGuildBankTabInfo(tab)
            if viewable then
                QueryGuildBankTab(tab)
                if LOG_API then QueryGuildBankLog(tab) end
            end
        end)
    end
    if LOG_API then
        C_Timer.After(0.3 * (tabs + 1), function()
            if bankOpen then QueryGuildBankLog(MONEY_LOG) end
        end)
    end
end

local function Opened()
    if bankOpen then return end
    bankOpen = true
    QueryTabs()
    ScanSoon()
    GH.Fire("GBANK")
end

local function Closed()
    if not bankOpen then return end
    bankOpen = false
    if scanTimer then scanTimer:Cancel(); scanTimer = nil end
    GH.Fire("GBANK")
end

function B.IsOpen() return bankOpen end
function B.Refresh()
    if not bankOpen then return end
    QueryTabs()
    ScanSoon()
end

-- Opening / closing. Forever runs on the modern client, where the guild bank is a
-- "player interaction" (GUILDBANKFRAME_OPENED/CLOSED no longer exist); the old events are
-- kept for clients that still have them.
local GUILD_BANKER = (Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.GuildBanker) or 10
GH.On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(kind) if kind == GUILD_BANKER then Opened() end end)
GH.On("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(kind) if kind == GUILD_BANKER then Closed() end end)
GH.On("GUILDBANKFRAME_OPENED", Opened)
GH.On("GUILDBANKFRAME_CLOSED", Closed)

-- Fallback for when neither open event fired (e.g. /reload at the bank): slot updates
-- count as "open" only if the game confirms we are at the guild bank, so a stray event
-- elsewhere can never read empty tabs and wipe the shared stock.
local function AtBank()
    local pim = C_PlayerInteractionManager
    if pim and pim.IsInteractingWithNpcOfType then
        return pim.IsInteractingWithNpcOfType(GUILD_BANKER) and true or false
    end
    local f = _G.GuildBankFrame
    return f and f:IsShown() and true or false
end
GH.On("GUILDBANKBAGSLOTS_CHANGED", function()
    if bankOpen then ScanSoon() elseif AtBank() then Opened() end
end)
GH.On("GUILDBANK_UPDATE_MONEY", ScanSoon)
GH.On("GUILDBANK_UPDATE_TABS", ScanSoon)

local logTimer
GH.On("GUILDBANKLOG_UPDATE", function()
    if not bankOpen and not AtBank() then return end
    if logTimer then logTimer:Cancel() end
    logTimer = C_Timer.NewTimer(1, function() logTimer = nil; ReadLogs() end)
end)
