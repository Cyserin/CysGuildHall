--------------------------------------------------------------------------------
-- Cys's Guild Hall - guild chat
-- 1. New events: when an event lands on the guild calendar (added here or in the game's
--    own calendar) one line goes to guild chat, with the Options switch (off by default).
--    The creator's Guild Hall says it; if theirs can't, one officer's does after a short
--    wait. Everyone else who runs Guild Hall gets a pop-up (Guild news pop-ups).
--    "P~event" tells the other copies that it was announced.
--    The same way, with its own switch: craft requests you claim or finish.
-- 2. The main's name next to an alt's name in guild and officer chat.
--------------------------------------------------------------------------------
local GH = CysGuildHall
local N = {}
GH.GuildChat = N

local WARM = 60        -- seconds after the first look at the calendar: what turns up then was there already
local FAR = 45         -- days: a month that scrolls into view brings old events with it
local MANY = 2         -- more than this at once is the calendar loading, not somebody adding them

local told, first = {}, nil

local function Secret(v) return issecretvalue and issecretvalue(v) or false end

-- [event key] = when this account first saw it (saved, so a relog never makes an event new again)
local function Seen()
    local g = GH.Guild()
    if not g then return nil end
    if not g.calSeen then g.calSeen = {} end
    return g.calSeen
end

function N.Line(e)
    local C = GH.CalPanel
    if e.ct == "GUILD_ANNOUNCEMENT" then
        return ("New on the guild calendar: %s, %s."):format(e.title, C.WhenText(e.t))
    end
    return ("New %s on the guild calendar: %s, %s (realm time). Sign up in the calendar%s."):format(
        C.Type(e) == "Other" and "event" or C.Type(e) == "PvP" and "PvP event" or C.Type(e):lower(), e.title, C.WhenText(e.t), " or in Guild Hall, Raids tab")
end

--------------------------------------------------------------------------------
-- Saying it. The game may refuse chat lines that don't come from a click: when our line
-- doesn't come back within a few seconds, a pop-up offers to send it with one.
--------------------------------------------------------------------------------
local waiting
local function Send(text)
    local fn = C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
    return pcall(fn, text, "GUILD")
end

local function Say(text, tries)
    if not IsInGuild() then return end
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
        if (tries or 0) < 20 then C_Timer.After(30, function() Say(text, (tries or 0) + 1) end) end
        return
    end
    local w = { text = text }
    waiting = w
    Send(text)
    C_Timer.After(5, function()
        if waiting ~= w then return end
        waiting = nil
        if not GH.db.settings.toasts then
            GH.Print("the game didn't take the guild chat line. To send it yourself: /g " .. text)
            return
        end
        GH.Print("the game didn't take the guild chat line. Click the pop-up to send it.")
        GH.Toast.Add("Click to tell the guild: " .. text, 133473, nil, function() Send(text) end)
    end)
end

GH.On("CHAT_MSG_GUILD", function(text)
    if waiting and (Secret(text) or text == waiting.text) then waiting = nil end
end)

N.Say = Say   -- also craft requests (Requests.lua)

local function Announce(e)
    if told[e.key] then return end
    told[e.key] = true
    if GH.Comm and GH.Comm.Push then GH.Comm.Push("P~" .. e.key) end
    Say(N.Line(e))
end

local function Handle(e)
    local mine = e.mod == "CREATOR"
    if not mine and GH.Toast and GH.Toast.Add then
        local key = e.key
        GH.Toast.Add(("|cffffd100New on the guild calendar:|r %s, %s"):format(e.title, GH.CalPanel.WhenText(e.t)),
            e.icon or GH.CalPanel.ICONS[e.type] or 134400, nil, function() GH.CalPanel.Select(key) end)
    end
    if not GH.db.settings.calTell or told[e.key] then return end
    if mine then
        Announce(e)
    elseif GH.IsOfficer() then
        -- the creator goes first, then the officers one by one
        C_Timer.After(90 + math.random() * 60, function()
            if GH.db.settings.calTell and IsInGuild() then Announce(e) end
        end)
    end
end

-- an event added with our own New event form
function N.Made(e)
    local seen = Seen()
    if seen then seen[e.key] = time() end
    if GH.db.settings.calTell then Announce(e) end
end

-- "P~event": announced by somebody else. Have a look at the calendar for it.
function N.Receive(text)
    local key = text:match("^P~([^~]+)$")
    if not key then return end
    told[key] = true
    local seen = Seen()
    if seen and not seen[key] and GH.CalPanel.PollSoon then GH.CalPanel.PollSoon(true) end
end

GH.Listen("CALSCAN", function(list)
    local seen = Seen()
    if not seen or #list == 0 then return end
    local now = GetTime()
    first = first or now
    local warm = now - first >= WARM
    local fresh = {}
    for _, e in ipairs(list) do
        if not seen[e.key] then
            seen[e.key] = time()
            if warm and not e.past and GH.CalPanel.DaysTo(e) <= FAR then fresh[#fresh + 1] = e end
        end
    end
    if #fresh > MANY then return end
    for _, e in ipairs(fresh) do Handle(e) end
end)

GH.On("PLAYER_LOGIN", function()
    C_Timer.After(20, function()
        local seen = Seen()
        if not seen then return end
        local old = time() - 120 * 86400
        for k, t in pairs(seen) do if t < old then seen[k] = nil end end
    end)
end)

--------------------------------------------------------------------------------
-- [Bob Stone (Cys)]: hi
--------------------------------------------------------------------------------
local CHAT = { CHAT_MSG_GUILD = true, CHAT_MSG_OFFICER = true }

-- the main's first name, or nil when the speaker is not an alt
function N.MainFor(guid, name)
    local e = type(guid) == "string" and GH.rosterGuid[guid]
    local full = e and e.full
    if not full and type(name) == "string" then
        local c = GH.Canon((name:gsub("^(%S+) (%S+)$", "%1-%2")))
        full = GH.roster[c] and c
    end
    local main = full and GH.altMainAll[full]
    if not main then return nil end
    return GH.Short(main):match("^%S+")
end

local function NameFilter(event, shown, _, sender, ...)
    if not CHAT[event] or not GH.db or not GH.db.settings.chatMain then return end
    local guid = select(10, ...)   -- arg12
    if Secret(sender) or Secret(guid) then return end
    local main = N.MainFor(guid, sender)
    if main then return ("%s |cffd6c49e(%s)|r"):format(shown, main) end
end
if ChatFrameUtil and ChatFrameUtil.AddSenderNameFilter then
    ChatFrameUtil.AddSenderNameFilter(function(...)
        local ok, name = pcall(NameFilter, ...)
        return ok and name or nil
    end)
end
