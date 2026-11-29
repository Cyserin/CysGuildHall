--------------------------------------------------------------------------------
-- Cys's Guild Hall - "update available" pop-up
-- When a guildmate runs a newer version (their V message, or the newest version saved
-- from earlier sessions at login), a small box says "1.2.0 > 1.3.0" and how to update.
-- Once per session per version, never in combat (waits until it ends).
--------------------------------------------------------------------------------
local GH = CysGuildHall
local S = GH.Style
local U = {}
GH.Update = U

local SOFT = { 0.84, 0.77, 0.62, 1 }
local frame
local shownFor     -- newest version we already showed this session
local waiting      -- newest version waiting for combat to end

local function Build()
    local T = S.T()
    frame = CreateFrame("Frame", "CysGuildHallUpdate", UIParent)
    frame:SetSize(360, 196)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetPoint("TOP", 0, -140)
    S.Chrome(frame)
    tinsert(UISpecialFrames, "CysGuildHallUpdate")

    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(30)
    S.HeaderBg(header)
    local icon = header:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(S.LOGO)
    icon:SetSize(22, 22)
    icon:SetPoint("LEFT", 9, 0)
    local title = S.Text(header, 14, T.brand)
    title:SetPoint("LEFT", icon, "RIGHT", 7, 0)
    title:SetText("Guild Hall update available")
    local x = S.Close(header)
    x:SetPoint("RIGHT", -4, 0)
    x:SetScript("OnClick", function() frame:Hide() end)

    frame.vers = S.Text(frame, 20, T.text, "CENTER")
    frame.vers:SetPoint("TOP", 0, -46)

    frame.text = S.Text(frame, 12, T.text, "CENTER")
    frame.text:SetPoint("TOP", frame.vers, "BOTTOM", 0, -12)
    frame.text:SetWidth(320)
    frame.text:SetWordWrap(true)
    if frame.text.SetSpacing then frame.text:SetSpacing(2) end
    frame.text:SetText("A newer Cys's Guild Hall is out. Update it in the CurseForge app (search \"Cys's Guild Hall\"), then exit and restart World of Warcraft.")

    local note = S.Text(frame, 11, SOFT, "LEFT")
    note:SetPoint("BOTTOMLEFT", 16, 20)
    note:SetWidth(220)
    note:SetText("Until you update, you may miss guild data.")

    local ok = S.Button(frame, 90, 26, "OK")
    ok:SetPoint("BOTTOMRIGHT", -14, 14)
    ok:SetScript("OnClick", function() frame:Hide() end)
end

function U.Show(ver)
    if not ver or not GH.VersionNewer(ver, GH.version) then return end
    if shownFor and not GH.VersionNewer(ver, shownFor) then return end
    if InCombatLockdown() then
        if not waiting or GH.VersionNewer(ver, waiting) then waiting = ver end
        return
    end
    shownFor = ver
    if not frame then Build() end
    frame.vers:SetText(("|cffff6060%s|r  |cffd6c49e>|r  |cff4fd66b%s|r"):format(tostring(GH.version), ver))
    frame:Show()
end

GH.Listen("NEWER", function(ver) U.Show(ver) end)

GH.On("PLAYER_REGEN_ENABLED", function()
    if waiting then
        local v = waiting
        waiting = nil
        C_Timer.After(2, function() U.Show(v) end)
    end
end)

-- Login: the newest version guildmates ran in earlier sessions (after What's new / welcome)
GH.On("PLAYER_LOGIN", function()
    C_Timer.After(14, function()
        local g = GH.Guild and GH.Guild()
        local best
        for _, e in pairs(g and g.vers or {}) do
            if e.v and GH.VersionNewer(e.v, GH.version) and (not best or GH.VersionNewer(e.v, best)) then best = e.v end
        end
        if best then U.Show(best) end
    end)
end)
