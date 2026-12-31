--------------------------------------------------------------------------------
-- Cys's Guild Hall - search index + main window
--------------------------------------------------------------------------------
local GH = CysGuildHall
local S = GH.Style

--------------------------------------------------------------------------------
-- Index: recipe -> crafters, item -> recipes, profession summaries
--------------------------------------------------------------------------------
local I = {}
GH.Index = I

local dirty = true
local builtKey      -- guild key the index was built for
local byRecipe, byItem, profs = {}, {}, {}
local mineKnown = {}   -- [recipeID] = profID: recipes this character knows
local unresolved, tried = {}, {}
local working = false

GH.Listen("DATA", function() dirty = true end)
GH.Listen("GUILD", function() dirty = true end)

--------------------------------------------------------------------------------
-- Bind on Pickup products are hidden everywhere: a guildmate can't hand them over.
-- Bind type comes with the item data; it is saved once known (db.bind).
--------------------------------------------------------------------------------
local bindAsked, bindTimer = {}, nil
local ItemInfo = C_Item.GetItemInfo or GetItemInfo

function I.IsBoP(recipeID)
    local c = GH.db.recipes[recipeID]
    local o = c and c.o
    if not o then return false end
    local b = GH.db.bind[o]
    if b == nil then
        local bt = select(14, ItemInfo(o))
        if bt then
            GH.db.bind[o] = bt
            b = bt
        elseif not bindAsked[o] then
            bindAsked[o] = true
            C_Item.RequestLoadItemDataByID(o)
        end
    end
    return b == 1
end

GH.On("ITEM_DATA_LOAD_RESULT", function(id, ok)
    if not bindAsked[id] then return end
    bindAsked[id] = nil
    if not ok then return end
    local bt = select(14, ItemInfo(id))
    if bt == nil then return end
    GH.db.bind[id] = bt
    if bt == 1 then
        dirty = true
        if not bindTimer then
            bindTimer = C_Timer.NewTimer(0.5, function()
                bindTimer = nil
                GH.Fire("INDEX")
            end)
        end
    end
end)

--------------------------------------------------------------------------------
-- Level needed to use / equip a product (0 = none). Comes with the item data; saved once known (db.lvl).
--------------------------------------------------------------------------------
local lvlAsked, lvlTimer = {}, nil
function I.ReqLevel(itemID)
    if not itemID or not GH.db then return 0 end
    local v = GH.db.lvl[itemID]
    if v then return v end
    local lv = select(5, ItemInfo(itemID))
    if lv then
        GH.db.lvl[itemID] = lv
        return lv
    end
    if not lvlAsked[itemID] then
        lvlAsked[itemID] = true
        C_Item.RequestLoadItemDataByID(itemID)
    end
    return 0
end

GH.On("ITEM_DATA_LOAD_RESULT", function(id, ok)
    if not lvlAsked[id] then return end
    lvlAsked[id] = nil
    if not ok then return end
    local lv = select(5, ItemInfo(id))
    if lv == nil then return end
    GH.db.lvl[id] = lv
    if lv > 1 and not lvlTimer then
        lvlTimer = C_Timer.NewTimer(0.5, function()
            lvlTimer = nil
            GH.Fire("INDEX")
        end)
    end
end)

local Work
function Work()
    if #unresolved == 0 then working = false; return end
    working = true
    local stop = debugprofilestop() + 3
    local got = false
    while #unresolved > 0 do
        local id = table.remove(unresolved)
        local c = GH.Prof.Resolve(id)
        if c and (c.o or c.n) then got = true end
        if debugprofilestop() > stop then break end
    end
    if got then dirty = true end
    if #unresolved > 0 then
        C_Timer.After(0, Work)
    else
        working = false
        GH.Fire("INDEX")
    end
end

function I.Build()
    -- the guild name can arrive after login (new characters especially): rebuild once it does
    local key = GH.GuildKey()
    if key ~= builtKey then dirty = true end
    if not dirty then return end
    wipe(byRecipe); wipe(byItem); wipe(profs); wipe(mineKnown)
    local g = GH.Guild()
    if not g or not GH.db then return end -- stays dirty: try again next time
    dirty = false
    builtKey = key
    local me = GH.Me()
    for name, m in pairs(g.members) do
        for pid, p in pairs(m.profs or {}) do
            local pr = profs[pid]
            if not pr then
                pr = { pid = pid, best = 0, max = 0, recipes = {}, people = {} }
                profs[pid] = pr
            end
            pr.people[#pr.people + 1] = { name = name }
            if (p.s or 0) > pr.best then pr.best, pr.max = p.s or 0, p.m or 0 end
            for _, id in ipairs(p.r or {}) do
                if name == me then mineKnown[id] = pid end
                if not I.IsBoP(id) then
                    pr.recipes[id] = true
                    local list = byRecipe[id]
                    if not list then list = {}; byRecipe[id] = list end
                    list[#list + 1] = { name = name, s = p.s or 0, m = p.m or 0, pid = pid, x = p.x }
                end
            end
        end
    end
    for id in pairs(byRecipe) do
        local c = GH.db.recipes[id]
        if c and c.o then
            local l = byItem[c.o]
            if not l then l = {}; byItem[c.o] = l end
            l[#l + 1] = id
        elseif not c and not tried[id] then
            tried[id] = true
            unresolved[#unresolved + 1] = id
        end
    end
    if #unresolved > 0 and not working then C_Timer.After(0, Work) end
end

-- Profession ID when this character knows the recipe
function I.IKnow(recipeID)
    I.Build()
    return mineKnown[recipeID]
end

local function SortCrafters(list)
    table.sort(list, function(a, b)
        if a.online ~= b.online then return a.online end
        if a.s ~= b.s then return a.s > b.s end
        return a.name < b.name
    end)
    return list
end

-- Alts under their main: one line per player. The line is the main when the main can make
-- it (main's own skill, alt names only in the hover tooltip), else that player's best alt.
-- c.chars = every character of that player in the list (main first), c.altOf = the main's
-- name when the line is an alt whose main can't make it.
local function GroupAlts(list)
    if not GH.db.settings.altGroup or not next(GH.altMain) then return list end
    local groups, order = {}, {}
    for _, c in ipairs(list) do
        local own = GH.RosterName(c.name)
        local key = GH.MainOf(c.name) or own
        c.isMain = (key == own)
        local grp = groups[key]
        if not grp then grp = {}; groups[key] = grp; order[#order + 1] = key end
        grp[#grp + 1] = c
    end
    if #order == #list then
        -- nobody shares a line: only mark alts whose main is not in the list
        for _, c in ipairs(list) do
            if not c.isMain then c.altOf = GH.MainOf(c.name) end
        end
        return list
    end
    local out = {}
    for _, key in ipairs(order) do
        local grp = groups[key]
        table.sort(grp, function(a, b)
            if a.isMain ~= b.isMain then return a.isMain end
            if a.online ~= b.online then return a.online end
            if a.s ~= b.s then return a.s > b.s end
            return a.name < b.name
        end)
        local head = grp[1]
        local e = { name = head.name, s = head.s, m = head.m, pid = head.pid, online = head.online, x = head.x }
        for i = 2, #grp do
            local o = grp[i]
            if o.online then e.online = true end
            if not head.isMain and o.s > e.s then e.s, e.m = o.s, o.m end
        end
        if #grp > 1 then e.chars = grp end
        if not head.isMain then e.altOf = key end
        out[#out + 1] = e
    end
    return out
end
I.GroupAlts = GroupAlts

-- How many people a crafter list stands for (alts count as their main), and how many of them
-- are online. cache = a table shared by the calls of one pass.
local function People(list, cache)
    local group = GH.db.settings.altGroup and next(GH.altMain)
    local n, on, seen, seenOn = 0, 0, {}, {}
    for _, c in ipairs(list) do
        local e = cache[c.name]
        if not e then
            e = { group and GH.MainOf(c.name) or GH.RosterName(c.name), GH.IsOnline(c.name) and true or false }
            cache[c.name] = e
        end
        if not seen[e[1]] then seen[e[1]] = true; n = n + 1 end
        if e[2] and not seenOn[e[1]] then seenOn[e[1]] = true; on = on + 1 end
    end
    return n, on
end

-- Specialization a recipe needs (spell ID), nil = anyone with the profession. When a guildmate
-- with another specialization knows it, the game clearly doesn't ask for one.
function I.SpecOf(recipeID)
    local need = GH.Prof.SpecNeeded(recipeID)
    if not need then return nil end
    for _, c in ipairs(byRecipe[recipeID] or {}) do
        if c.x and c.x > 0 and not GH.Prof.SpecCovers(c.x, need) then return nil end
    end
    return need
end

-- item type filter: "Armor>Plate Wrist" = one type, "Armor>" = the whole group
local function InCat(catKey, group, cat)
    return not catKey or catKey == group .. ">" .. cat or catKey == group .. ">"
end

-- crafters of a recipe, online first
function I.Crafters(recipeID)
    I.Build()
    local out = {}
    for _, c in ipairs(byRecipe[recipeID] or {}) do
        out[#out + 1] = { name = c.name, s = c.s, m = c.m, pid = c.pid, x = c.x, online = GH.IsOnline(c.name) or false }
    end
    return SortCrafters(GroupAlts(out))
end

-- crafters of an item (any recipe that makes it), one line per person
function I.CraftersOfItem(itemID)
    I.Build()
    local recipes = byItem[itemID]
    if not recipes then return nil end
    local seen, out = {}, {}
    for _, rid in ipairs(recipes) do
        for _, c in ipairs(byRecipe[rid] or {}) do
            if not seen[c.name] then
                seen[c.name] = true
                out[#out + 1] = { name = c.name, s = c.s, m = c.m, pid = c.pid, online = GH.IsOnline(c.name) or false }
            end
        end
    end
    return SortCrafters(GroupAlts(out))
end

-- recipes known in the guild that make this item
function I.RecipesOfItem(itemID)
    I.Build()
    return byItem[itemID] or {}
end

function I.RecipeName(id)
    local c = GH.db.recipes[id]
    if c and c.o then
        local n = GH.Prof.ItemName(c.o)
        if n then return n end
    end
    return (c and c.n) or ("Recipe " .. id)
end

-- Summary of one profession across the guild (nil when nobody has it)
function I.ProfInfo(pid)
    I.Build()
    return profs[pid]
end

-- Recipes nobody in the guild knows, from the full recipe lists the guild shares.
-- pid = one profession (nil = all lists); q = name filter
-- Short kind of a recipe source text: "Drop", "Vendor", "Quest"... (nil when unknown)
function I.SourceKind(src)
    if type(src) ~= "string" or src == "" then return nil end
    local plain = src:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return plain:match("^%s*([^:|\n]-)%s*:")
end

-- Gaps source filter: where a recipe is learned (Other = anything else, or not known yet)
I.SRC_FILTERS = { "Trainer", "Vendor", "Drop", "Quest", "Other" }
function I.SourceBucket(kind)
    if type(kind) ~= "string" then return "Other" end
    local k = kind:lower()
    if k:find("trainer", 1, true) then return "Trainer" end
    if k:find("vendor", 1, true) or k:find("quartermaster", 1, true) then return "Vendor" end
    if k:find("quest", 1, true) then return "Quest" end
    if k:find("drop", 1, true) then return "Drop" end
    return "Other"
end

function I.Gaps(pid, q, catKey, srcF, spec)
    I.Build()
    q = q and q:lower() or ""
    local pids = {}
    if pid then pids[1] = pid else for p in pairs(GH.db.allRecipes) do pids[#pids + 1] = p end end
    local out = {}
    for _, p in ipairs(pids) do
        for _, id in ipairs(GH.db.allRecipes[p] or {}) do
            if not byRecipe[id] and not I.IsBoP(id) then
                local c = GH.Prof.Resolve(id)
                if c and not c.p then c.p = p end
                local name = I.RecipeName(id)
                local gr, ca = I.Category(id)
                local inCat = InCat(catKey, gr, ca) and (not spec or I.SpecOf(id) == spec)
                if inCat and (q == "" or name:lower():find(q, 1, true) or (c and c.n and c.n:lower():find(q, 1, true))) then
                    local src = GH.Prof.SourceKind(c) or I.SourceKind(c and c.src)
                    if not srcF or I.SourceBucket(src) == srcF then
                        out[#out + 1] = { kind = "recipe", id = id, name = name, crafters = 0, online = 0, group = gr, cat = ca, gap = true,
                            src = src }
                    end
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end)
    return out
end

function I.GapCount(pid)
    I.Build()
    local n = 0
    for _, id in ipairs(GH.db.allRecipes[pid] or {}) do if not byRecipe[id] and not I.IsBoP(id) then n = n + 1 end end
    return n
end

--------------------------------------------------------------------------------
-- Recipe items ("Pattern: Red Linen Robe"): has anyone in the guild learned what it teaches?
-- Matched by name against the shared recipe lists (recipe name or product name).
--------------------------------------------------------------------------------
local byRecipeItem, recipeItemDirty = {}, true
GH.Listen("DATA", function() recipeItemDirty = true end)
GH.Listen("NAMES", function() recipeItemDirty = true end)
GH.Listen("INDEX", function() recipeItemDirty = true end)

local function RecipeItemIndex()
    if not recipeItemDirty then return byRecipeItem end
    recipeItemDirty = false
    wipe(byRecipeItem)
    local Key = GH.Prof.Key
    local function Add(name, id)
        local k = Key(name)
        if not k then return end
        local l = byRecipeItem[k]
        if not l then l = {}; byRecipeItem[k] = l end
        l[#l + 1] = id
    end
    local function AddRecipe(id)
        local c = GH.db.recipes[id]
        if not c then return end
        Add(c.n, id)
        local out = c.o and GH.db.names[c.o]
        if out and out ~= c.n then Add(out, id) end
    end
    for _, list in pairs(GH.db.allRecipes) do
        for _, id in ipairs(list) do AddRecipe(id) end
    end
    for id in pairs(byRecipe) do AddRecipe(id) end
    return byRecipeItem
end

-- true (+ recipe ID) = a recipe item nobody in the guild has learned; false = someone has;
-- nil = not a recipe item, or one we have no data for
function I.RecipeItemGap(itemID, name)
    if not GH.db or not GH.Prof or not GH.Prof.RecipeItemKey then return nil end
    if (not name or name == "") and itemID then name = C_Item.GetItemNameByID(itemID) end
    local isRecipe = false
    if itemID and C_Item.GetItemInfoInstant then
        local ok, _, _, _, _, _, classID = pcall(C_Item.GetItemInfoInstant, itemID)
        isRecipe = ok and classID == 9   -- Enum.ItemClass.Recipe
    end
    local k = GH.Prof.RecipeItemKey(name, isRecipe)
    if not k then return nil end
    I.Build()
    local ids = RecipeItemIndex()[k]
    if not ids then return nil end
    local gap
    for _, id in ipairs(ids) do
        if byRecipe[id] then return false end
        if not gap and not I.IsBoP(id) then gap = id end
    end
    if gap then return true, gap end
    return nil
end

-- Every recipe a recipe item teaches (matched by name, BoP included); nil = not a recipe item
function I.RecipesTaught(itemID, name)
    if not GH.db or not GH.Prof or not GH.Prof.RecipeItemKey then return nil end
    if (not name or name == "") and itemID then name = C_Item.GetItemNameByID(itemID) end
    local isRecipe = false
    if itemID and C_Item.GetItemInfoInstant then
        local ok, _, _, _, _, _, classID = pcall(C_Item.GetItemInfoInstant, itemID)
        isRecipe = ok and classID == 9
    end
    local k = GH.Prof.RecipeItemKey(name, isRecipe)
    if not k then return nil end
    I.Build()
    return RecipeItemIndex()[k]
end

-- Profession of a recipe: cached on it, else found in the shared full lists
function I.ProfOf(recipeID)
    local c = GH.db.recipes[recipeID]
    if c and c.p then return c.p end
    for pid, list in pairs(GH.db.allRecipes) do
        for _, id in ipairs(list) do
            if id == recipeID then
                if c then c.p = pid end
                return pid
            end
        end
    end
end

-- Guild members with the recipe's profession: who knows it and who could learn it.
-- Returns knows, learners (each { name, s, m, online }, online first then skill), pid.
function I.Learners(recipeID)
    local g = GH.Guild()
    local pid = I.ProfOf(recipeID)
    if not g or not pid then return {}, {}, pid end
    local knows, learn = {}, {}
    for name, m in pairs(g.members) do
        local p = m.profs and m.profs[pid]
        if p then
            local has = false
            for _, id in ipairs(p.r or {}) do
                if id == recipeID then has = true; break end
            end
            local e = { name = name, s = p.s or 0, m = p.m or 0, online = GH.IsOnline(name) or false }
            if has then knows[#knows + 1] = e else learn[#learn + 1] = e end
        end
    end
    return SortCrafters(knows), SortCrafters(learn), pid
end

-- Reagent -> recipes that use it: known in the guild, and from the shared full lists that
-- nobody has learned yet (BoP left out, like everywhere else). Only recipes whose reagents are
-- cached count; a few uncached ones are read from the game per rebuild.
local byReagent, reagentDirty = {}, true
local RESOLVE_PER_BUILD = 150
GH.Listen("DATA", function() reagentDirty = true end)
GH.Listen("INDEX", function() reagentDirty = true end)
GH.Listen("GUILD", function() reagentDirty = true end)
GH.Listen("NAMES", function() reagentDirty = true end)

-- returns known, notLearned (lists of recipe IDs; either may be nil)
function I.RecipesUsing(itemID)
    I.Build()
    if reagentDirty then
        reagentDirty = false
        wipe(byReagent)
        local budget, more = RESOLVE_PER_BUILD, false
        local function Add(rid, known)
            local c = GH.db.recipes[rid]
            if (not c or not c.r) and GH.Prof.Resolve then
                if budget > 0 then
                    budget = budget - 1
                    local ok, r = pcall(GH.Prof.Resolve, rid, c ~= nil)
                    c = ok and r or c
                else
                    more = true
                end
            end
            for _, rg in ipairs(c and c.r or {}) do
                local e = byReagent[rg[1]]
                if not e then e = { known = {}, gap = {} }; byReagent[rg[1]] = e end
                local l = known and e.known or e.gap
                l[#l + 1] = rid
            end
        end
        for rid in pairs(byRecipe) do Add(rid, true) end
        local seen = {}
        for _, list in pairs(GH.db.allRecipes) do
            for _, rid in ipairs(list) do
                if not seen[rid] and not byRecipe[rid] and not I.IsBoP(rid) then
                    seen[rid] = true
                    Add(rid, false)
                end
            end
        end
        if more then C_Timer.After(2, function() reagentDirty = true; GH.Fire("INDEX") end) end
    end
    local e = byReagent[itemID]
    if not e then return nil end
    return (#e.known > 0 and e.known or nil), (#e.gap > 0 and e.gap or nil)
end

--------------------------------------------------------------------------------
-- Item type of a recipe's product: group (e.g. "Weapon") + category ("One-Handed Swords")
--------------------------------------------------------------------------------
local catCache = {}
GH.Listen("NAMES", function() wipe(catCache) end)

function I.Category(recipeID)
    local hit = catCache[recipeID]
    if hit then return hit[1], hit[2] end
    local c = GH.db.recipes[recipeID]
    local group, cat
    if c and not c.o and c.n then
        group, cat = "Other", "Enchants and other"
    elseif c and c.o then
        local _, itemType, subType, equipLoc, _, classID, subID = C_Item.GetItemInfoInstant(c.o)
        if classID then
            group = itemType or "Other"
            cat = subType or itemType or "Other"
            if classID == 4 then -- armor: type + slot ("Plate Wrist"); misc armor by slot ("Neck")
                local slot = equipLoc and equipLoc ~= "" and _G[equipLoc]
                if subID == 6 then
                    cat = subType
                elseif subID == 0 or not subType then
                    cat = slot or subType or "Misc"
                elseif slot then
                    cat = subType .. " " .. slot
                end
            end
        end
    end
    if not group then return "Other", "Other" end
    catCache[recipeID] = { group, cat }
    return group, cat
end

-- Search results: { kind = "recipe", id, name, crafters, online } sorted by name
-- filter: pid (profession) and/or catKey ("group>category")
function I.Search(query, pid, catKey, spec)
    I.Build()
    local q = query and query:lower() or ""
    local out, cache = {}, {}
    for id, list in pairs(byRecipe) do
        local inProf = not pid
        if pid then
            for _, c in ipairs(list) do if c.pid == pid then inProf = true; break end end
        end
        if inProf and catKey then
            inProf = InCat(catKey, I.Category(id))
        end
        if inProf and spec then inProf = I.SpecOf(id) == spec end
        if inProf then
            local name = I.RecipeName(id)
            local c = GH.db.recipes[id]
            local alt = c and c.n
            if q == "" or name:lower():find(q, 1, true) or (alt and alt:lower():find(q, 1, true)) then
                local gr, ca = I.Category(id)
                local n, on = People(list, cache)
                out[#out + 1] = { kind = "recipe", id = id, name = name, pid = list[1].pid, crafters = n, online = on, group = gr, cat = ca }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end)
    return out
end

function I.Professions()
    I.Build()
    local out, cache = {}, {}
    for pid, p in pairs(profs) do
        local n = 0
        for _ in pairs(p.recipes) do n = n + 1 end
        out[#out + 1] = { kind = "prof", pid = pid, name = GH.ProfName(pid), crafters = (People(p.people, cache)), best = p.best, max = p.max, recipes = n }
    end
    table.sort(out, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.pid < b.pid
    end)
    return out
end

-- Crafters tab: every profession with its characters, best skill first.
-- { kind = "crprof", pid, name, count } then { kind = "crafter", name, s, m, pid, online, chars?, altOf? }
-- pidF = one profession only; q = matches the player or the profession name
-- spec = only crafters with that specialization
function I.CrafterList(pidF, q, fold, spec)
    local g = GH.Guild()
    if not g then return {} end
    q = q and q:lower() or ""
    local per = {}
    for name, m in pairs(g.members) do
        for pid, p in pairs(m.profs or {}) do
            if (not pidF or pid == pidF) and (not spec or GH.Prof.SpecCovers(p.x, spec)) then
                local pname = GH.ProfName(pid)
                if q == "" or GH.Short(name):lower():find(q, 1, true) or pname:lower():find(q, 1, true) then
                    local l = per[pid]
                    if not l then l = {}; per[pid] = l end
                    l[#l + 1] = { name = name, s = p.s or 0, m = p.m or 0, pid = pid, x = p.x, online = GH.IsOnline(name) or false }
                end
            end
        end
    end
    local pids = {}
    for pid in pairs(per) do pids[#pids + 1] = pid end
    table.sort(pids, function(a, b) return GH.ProfName(a) < GH.ProfName(b) end)
    local out = {}
    for _, pid in ipairs(pids) do
        local l = GroupAlts(per[pid])
        table.sort(l, function(a, b)
            if a.s ~= b.s then return a.s > b.s end
            if a.online ~= b.online then return a.online end
            return a.name < b.name
        end)
        local folded = fold and fold[pid] and true or false
        out[#out + 1] = { kind = "crprof", pid = pid, name = GH.ProfName(pid), count = #l, folded = folded }
        if not folded then
            for _, c in ipairs(l) do c.kind = "crafter"; out[#out + 1] = c end
        end
    end
    return out
end

-- professions anyone in the guild has (for the Crafters dropdown)
function I.CrafterProfs()
    local g = GH.Guild()
    local seen, out = {}, {}
    for _, m in pairs(g and g.members or {}) do
        for pid in pairs(m.profs or {}) do
            if not seen[pid] then seen[pid] = true; out[#out + 1] = pid end
        end
    end
    table.sort(out, function(a, b) return GH.ProfName(a) < GH.ProfName(b) end)
    return out, seen
end

-- Item types of a recipe list (from I.Search or I.Gaps), for the Type dropdown:
-- { { group, name, key, count, cats = { { name, key, count }, ... } }, ... } by name
function I.Types(list)
    local by, out = {}, {}
    for _, r in ipairs(list) do
        local g = by[r.group]
        if not g then
            g = { name = r.group, key = r.group .. ">", count = 0, cats = {}, by = {} }
            by[r.group] = g
            out[#out + 1] = g
        end
        g.count = g.count + 1
        local c = g.by[r.cat]
        if not c then
            c = { name = r.cat, key = r.group .. ">" .. r.cat, count = 0 }
            g.by[r.cat] = c
            g.cats[#g.cats + 1] = c
        end
        c.count = c.count + 1
    end
    local function ByName(a, b) return a.name < b.name end
    table.sort(out, ByName)
    for _, g in ipairs(out) do table.sort(g.cats, ByName) end
    return out
end

--------------------------------------------------------------------------------
-- Window
--------------------------------------------------------------------------------
local W = {}
GH.Window = W

local WIDTH, HEIGHT = 800, 514
local HEAD_H, BAR_H = 40, 34   -- title + tabs, then the page bar (page name + Show dropdown)
local LIST_W = 300
local ROW_H = 28
local ROWS = 13
local CRAFTER_ROWS, LINE_H = 6, 22   -- most crafter lines on an item; line height on the right side

-- "Can make it" line extras: only "alt of Main Name" when just an alt can make it
local function ColorName(full)
    local r, g, b = 0.70, 0.65, 0.55
    if GH.IsOnline(full) then r, g, b = GH.ClassColor(full) end
    return ("|cff%02x%02x%02x%s|r"):format(math.floor(r * 255), math.floor(g * 255), math.floor(b * 255), GH.Short(full))
end
local function AltSuffix(c)
    if c.altOf then
        return "  |cffd6c49ealt of " .. GH.Short(c.altOf) .. "|r"
    end
    return ""
end
-- the character of this line to whisper: an online one (main first), nil when all are offline
local function WhisperTarget(c)
    for _, o in ipairs(c.chars or { c }) do
        if o.online then return o.name end
    end
end
local function Whisper(full)
    local name = GH.RosterName(full)
    if ChatFrame_SendTell then ChatFrame_SendTell(name)
    elseif ChatFrame_OpenChat then ChatFrame_OpenChat("/w " .. name .. " ") end
end
-- "online in Zone" / "last on 3 d ago" for one character
local function SeenText(full)
    local e = GH.RosterEntry and GH.RosterEntry(full)
    if GH.IsOnline(full) then
        return "|cff4fd66bOnline|r" .. (e and e.zone and e.zone ~= "" and ("  |cffd6c49e" .. e.zone .. "|r") or "")
    end
    local h = e and e.lastH
    if not h then return "|cffb3a78cOffline|r" end
    local t = h < 1 and "<1 h" or h < 24 and (h .. " h") or (math.floor(h / 24) .. " d")
    return "|cffb3a78cOffline, last on " .. t .. " ago|r"
end
-- "  Armorsmith" in blue after a crafter's name (nothing when they have none, or we don't know)
local function SpecTag(x)
    local n = GH.Prof.SpecName(x)
    return n and ("  |cff9cc4ff" .. n .. "|r") or ""
end
-- "3 d ago" for an offline character ("offline" when the game doesn't say)
local function LastOn(full)
    local e = GH.RosterEntry(full)
    local h = e and e.lastH
    if not h then return "offline" end
    return (h < 1 and "<1 h" or h < 24 and (h .. " h") or (math.floor(h / 24) .. " d")) .. " ago"
end
local function CrafterTip(row)
    local c = row.data
    if not c then return end
    if row.hl then row.hl:Show() end
    local wt = WhisperTarget(c)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    local main = c.altOf or (c.chars and GH.RosterName(c.chars[1].name)) or c.name
    GameTooltip:SetText(GH.Short(main) .. (c.altOf and " (alt can make it)" or ""), 0.85, 0.64, 0.13)
    for _, o in ipairs(c.chars or { c }) do
        local tag = (GH.RosterName(o.name) == main) and "main" or "alt"
        local skill = o.m > 0 and ("%d / %d"):format(o.s, o.m) or tostring(o.s)
        GameTooltip:AddDoubleLine(ColorName(o.name) .. "  |cffd6c49e" .. tag .. "|r",
            (GH.Prof.SpecName(o.x) and ("|cff9cc4ff" .. GH.Prof.SpecName(o.x) .. "|r  ") or "") .. skill .. (o.online and "  |cff4fd66bonline|r" or "  |cffb3a78coffline|r"), 1, 1, 1, 0.84, 0.77, 0.62)
    end
    if c.chars or c.altOf then
        GameTooltip:AddLine("Alts come from each player's own main + alts pick (in Options), else a note naming the main.", 0.84, 0.77, 0.62, true)
    end
    if row.listRow then
        GameTooltip:AddLine("Click to see all their professions.", 0.94, 0.76, 0.29)
    elseif wt then
        GameTooltip:AddLine((#(c.chars or {}) > 1 and "Click to whisper " .. GH.Short(wt) or "Click to whisper") .. ".", 0.94, 0.76, 0.29)
    end
    GameTooltip:Show()
end
local function CrafterLeave(row)
    if row.hl then row.hl:Hide() end
    GameTooltip:Hide()
end
local function DotTip(hit)
    local c = hit:GetParent().data
    if not c then return end
    GameTooltip:SetOwner(hit, "ANCHOR_RIGHT")
    local any = false
    for _, o in ipairs(c.chars or { c }) do
        if o.online then any = true end
    end
    GameTooltip:SetText(any and "Online now" or "Offline", 1, 1, 1)
    for _, o in ipairs(c.chars or { c }) do
        GameTooltip:AddDoubleLine(GH.Short(o.name), SeenText(o.name), 0.84, 0.77, 0.62, 1, 1, 1)
    end
    GameTooltip:Show()
end
local REAGENT_ROWS = 7

local frame
-- f = what the dropdowns next to the search box show, per view: { prof, cat = { key, name }, spec }
local state = { tab = "home", query = "", f = { craft = {}, gaps = {}, crafters = {} }, open = {}, results = {}, offset = 0,
    selected = nil, req = nil, make = 1, prevTab = "home", lastList = "craft" }

local function ItemTip(owner, itemID)
    if not itemID then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(itemID)
    GameTooltip:Show()
end

-- The game forgets item data now and then; the last known quality is kept so names never flash white
local function QualityColor(itemID)
    local q = itemID and C_Item.GetItemQualityByID(itemID)
    if itemID then
        if q then
            if GH.db.quality[itemID] ~= q then GH.db.quality[itemID] = q end
        else
            q = GH.db.quality[itemID]
        end
    end
    if q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q] then
        local c = ITEM_QUALITY_COLORS[q]
        return c.r, c.g, c.b
    end
    return 0.96, 0.95, 0.92
end

local function Icon(itemID, recipeID)
    if itemID then
        local tex = C_Item.GetItemIconByID(itemID)
        if tex then return tex end
    end
    if recipeID and C_Spell and C_Spell.GetSpellTexture then
        local tex = C_Spell.GetSpellTexture(recipeID)
        if tex then return tex end
    end
    return 134400 -- question mark
end

local function Ago(t)
    local d = GetServerTime() - (t or 0)
    if d < 3600 then return math.max(1, math.floor(d / 60)) .. " min ago" end
    if d < 86400 then return math.floor(d / 3600) .. " h ago" end
    local days = math.floor(d / 86400)
    return days .. (days == 1 and " day ago" or " days ago")
end

-- warm parchment for secondary text (easier to read than grey on the dark panel)
local SOFT = { 0.84, 0.77, 0.62, 1 }

local STATE_SHORT = { open = "open", claimed = "claimed", ready = "mats ready", done = "done", cancelled = "cancelled" }

--------------------------------------------------------------------------------
-- List (left)
--------------------------------------------------------------------------------
local Paint, PaintDetail, SetTab, PaintOptions, BuildOptions, PaintVersions, PaintCrafter, SetFilter, SetSearch

local function HintText()
    if state.tab == "requests" then return "Search requests..." end
    if state.tab == "gaps" then return "Search recipes nobody knows..." end
    if state.tab == "crafters" then return "Search crafters or professions..." end
    if state.tab ~= "craft" then return "" end
    return "Search all guild crafts..."
end

--------------------------------------------------------------------------------
-- Pages: five tabs; Crafting and Raids hold several views, picked with the Show dropdown.
-- state.tab is the view, GROUP says which tab it lives on.
--------------------------------------------------------------------------------
local GROUP = { home = "home", mine = "mine", craft = "craft", crafters = "craft", requests = "craft", gaps = "craft",
    cal = "raids", invite = "raids", prep = "raids", bank = "bank", roster = "members", officer = "members", history = "members", birthdays = "members", rides = "members", options = "options" }
local PAGES = { craft = "Crafting", mine = "My Crafts", raids = "Raids", bank = "Guild bank", members = "Members", options = "Options" }
local VIEWS = {
    craft = { { "craft", "Items we can make" }, { "crafters", "Crafters" }, { "requests", "Requests" }, { "gaps", "Recipes nobody has" } },
    raids = { { "cal", "Calendar" }, { "invite", "Invite + groups" }, { "prep", "Raid prep" } },   -- invite: officers and raid leaders
    members = { { "roster", "Members" }, { "rides", "Summons, portals, food" }, { "birthdays", "Birthdays" }, { "officer", "Officer tools" }, { "history", "History" } },   -- the last two: officers only
}
local ABOUT = {
    craft = "Pick an item to see who can make it, then ask for it.",
    crafters = "Pick a crafter to see all their professions.",
    requests = "Crafts people asked for. Claim one, or follow your own.",
    gaps = "What the guild is missing, and where to learn it.",
    mine = "Your cooldowns, what you can make yourself, and what your characters hold.",
    cal = "Click an event to sign up and see who is coming.",
    invite = "Tick who comes, invite them, then sort the groups.",
    prep = "What the raid needs. Claim a part, then hand it in.",
    bank = "What the guild bank held the last time someone looked.",
    roster = "Pick a name for their professions and alts.",
    officer = "Who is due for a promotion, and who has been away.",
    history = "Who joined, left and was promoted, and who not to invite.",
    rides = "Ask the guild's Warlocks and Mages, or say you help.",
    birthdays = "Whose birthday is next. Set yours on the right.",
    options = "How Guild Hall works for you.",
}

-- Crafting tab: level filter / sort (settings.craftSort: "name", "lvl" low first, "mine" up to my level, high first)
local SORTS = { { "name", "A-Z" }, { "lvl", "By level" }, { "mine", "Up to my level" } }
local function LevelOrder(list)
    local mode = GH.db.settings.craftSort or "name"
    if mode == "name" then return list end
    local my = UnitLevel("player") or 60
    local out = {}
    for _, r in ipairs(list) do
        local c = GH.db.recipes[r.id]
        r.lvl = c and c.o and I.ReqLevel(c.o) or 0
        if mode ~= "mine" or r.lvl <= my then out[#out + 1] = r end
    end
    local high = mode == "mine"
    table.sort(out, function(a, b)
        if a.lvl ~= b.lvl then
            if high then return a.lvl > b.lvl end
            return a.lvl < b.lvl
        end
        return a.name < b.name
    end)
    return out
end

-- The right side always shows something: when the picked line is gone, the first one is picked.
-- state.picked = you clicked it: it stays while the list still has it (an automatic pick follows the top).
-- state.pin = a recipe opened from elsewhere, kept even when the list doesn't hold it.
local function IsCrafter(d, full)
    if d.name == full then return true end
    for _, o in ipairs(d.chars or {}) do if o.name == full then return true end end
    return false
end
local function PickFirst(list)
    if state.tab == "craft" or state.tab == "gaps" then
        local first
        for _, d in ipairs(list) do
            if d.kind == "recipe" then
                if d.id == state.selected and state.picked then return end
                first = first or d
            end
        end
        if state.selected and state.pin == state.selected then return end
        state.picked = nil
        if first and first.id == state.selected then return end
        state.selected, state.req, state.make = first and first.id or nil, nil, 1
    elseif state.tab == "requests" then
        local first
        for _, d in ipairs(list) do
            if d.id == state.req then return end
            first = first or d
        end
        -- one just made or opened can be outside the picked filter
        local cur = state.req and state.query == "" and GH.Requests.Get(state.req)
        if cur and cur.st ~= "cancelled" then return end
        if first then state.selected, state.req, state.make = first.rc, first.id, first.r.n
        else state.req = nil end
    elseif state.tab == "crafters" then
        local first
        for _, d in ipairs(list) do
            if d.kind == "crafter" then
                if state.crafter and IsCrafter(d, state.crafter) then return end
                first = first or d
            end
        end
        if first then state.crafter = first.name end   -- every profession folded: keep the pick
    end
end

-- A profession's items under their item types: one folding header per type ("Plate Chest  4").
-- Short lists start open; long ones start with just the first type open. state.open remembers clicks.
local function Grouped(list, key)
    local types = I.Types(list)
    local by = {}
    for _, r in ipairs(list) do
        local k = r.group .. ">" .. r.cat
        by[k] = by[k] or {}
        table.insert(by[k], r)   -- keeps the list's own order (A-Z or by level)
    end
    local heads = 0
    for _, g in ipairs(types) do heads = heads + #g.cats end
    local short = heads < 2 or heads + #list <= ROWS
    local out = {}
    for _, g in ipairs(types) do
        for _, c in ipairs(g.cats) do
            local id = key .. c.key
            local open = state.open[id]
            if open == nil then open = short or #out == 0 end
            out[#out + 1] = { kind = "cat", id = id, name = c.name, count = c.count, folded = not open }
            if open then for _, r in ipairs(by[c.key]) do out[#out + 1] = r end end
        end
    end
    return out
end
-- All professions: one line each, a click goes into it
local function ByProfession(list)
    local by, out = {}, {}
    for _, r in ipairs(list) do
        local p = by[r.pid]
        if not p then
            p = { kind = "prof", pid = r.pid, name = GH.ProfName(r.pid), count = 0 }
            by[r.pid] = p
            out[#out + 1] = p
        end
        p.count = p.count + 1
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

local function Rebuild()
    if not frame then return end
    local list = {}
    if state.tab == "options" then
        -- the options panel covers the list
        PaintOptions()
    elseif state.tab == "home" then
        if GH.HomePanel then GH.HomePanel.Paint() end
    elseif state.tab == "prep" then
        -- so does the raid prep panel
        if GH.PrepPanel then GH.PrepPanel.Paint() end
    elseif state.tab == "cal" then
        -- and the calendar panel
        if GH.CalPanel then GH.CalPanel.Paint() end
    elseif state.tab == "invite" then
        if GH.RaidInvite then GH.RaidInvite.Paint() end
    elseif state.tab == "roster" or state.tab == "officer" then
        if GH.RosterPanel then GH.RosterPanel.Paint() end
    elseif state.tab == "history" then
        if GH.HistoryPanel then GH.HistoryPanel.Paint() end
    elseif state.tab == "birthdays" then
        if GH.BirthdayPanel then GH.BirthdayPanel.Paint() end
    elseif state.tab == "rides" then
        if GH.RidePanel then GH.RidePanel.Paint() end
    elseif state.tab == "mine" then
        if GH.CraftsPanel then GH.CraftsPanel.Paint() end
    elseif state.tab == "bank" then
        if GH.BankPanel then GH.BankPanel.Paint() end
    elseif state.tab == "gaps" then
        local f = state.f.gaps
        -- every profession at once only while searching
        if f.prof or state.query ~= "" then
            list = I.Gaps(f.prof, state.query, f.cat and f.cat.key, state.gapSrc, f.spec)
            if state.query == "" and not f.cat then list = Grouped(list, "gaps" .. f.prof .. ":") end
        end
    elseif state.tab == "requests" then
        local q = state.query:lower()
        local now = GetServerTime()
        local f = GH.db.settings.reqFilter or "all"
        local me, mine = GH.Me(), GH.db.mine or {}
        for _, r in ipairs(GH.Requests.All()) do
            local name = I.RecipeName(r.rc)
            local visible = r.st ~= "cancelled" and not (r.st == "done" and now - (r.rev or 0) > (GH.db.settings.doneHours or 24) * 3600)
            if f == "open" then visible = visible and r.st == "open"
            elseif f == "claimed" then visible = visible and (r.st == "claimed" or r.st == "ready")
            elseif f == "mine" then
                visible = visible and (r.by == me or r.cr == me or mine[r.by] or (r.cr and mine[r.cr])) and true or false
            end
            if visible and (q == "" or name:lower():find(q, 1, true) or GH.Short(r.by):lower():find(q, 1, true)) then
                list[#list + 1] = { kind = "req", id = r.id, rc = r.rc, name = name, r = r }
            end
        end
    elseif state.tab == "crafters" then
        local pf = GH.db.settings.crProf
        if pf then
            local _, has = I.CrafterProfs()
            if not has[pf] then pf = nil; GH.db.settings.crProf = nil; state.f.crafters.spec = nil end
        end
        -- folded professions stay folded, except while searching
        local spec = state.f.crafters.spec
        list = I.CrafterList(pf, state.query, state.query == "" and not pf and GH.db.settings.crFold or nil, pf and spec)
    else
        local f = state.f.craft
        list = LevelOrder(I.Search(state.query, f.prof, f.cat and f.cat.key, f.spec))
        if state.query == "" and not f.cat then
            if f.prof then list = Grouped(list, f.prof .. ":") else list = ByProfession(list) end
        end
        -- one step back: from a type to its profession, from a profession to all of them
        if state.query == "" and (f.prof or f.cat) then
            table.insert(list, 1, { kind = "back", name = f.cat and f.prof and GH.ProfName(f.prof) or "All professions" })
        end
    end
    state.results = list
    local maxOff = math.max(0, #list - ROWS)
    if state.offset > maxOff then state.offset = maxOff end
    PickFirst(list)
    Paint()
end

-- Typing searches the whole guild: the dropdowns go to All, and come back when the box is cleared
-- (unless one was picked meanwhile).
local function Unsearch(f)
    if f and f.saved then
        if not (f.prof or f.cat or f.spec) then f.prof, f.cat, f.spec = f.saved[1], f.saved[2], f.saved[3] end
        f.saved = nil
    end
end
local function SetQuery(text)
    local was = state.query
    local now = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if was == now then return end
    state.query = now
    state.offset = 0
    local f = (state.tab == "craft" or state.tab == "gaps") and state.f[state.tab]
    if f and was == "" then
        f.saved = { f.prof, f.cat, f.spec }
        f.prof, f.cat, f.spec = nil, nil, nil
    elseif f and now == "" then
        Unsearch(f)
    end
    Rebuild()
end
-- set the box from code (its own change event can come a frame later)
function SetSearch(text)
    if frame.search:GetText() ~= text then frame.search:SetText(text) end
    SetQuery(text)
end

-- dropdowns of the Crafting and Recipes nobody has views
function SetFilter(prof, cat, spec)
    local f = state.f[state.tab]
    if f.prof ~= prof then cat, spec = nil, nil end   -- types and specializations belong to the profession
    f.prof, f.cat, f.spec = prof, cat, spec
    state.offset, state.pin = 0, nil
    Rebuild()
end

local function ClickRow(row)
    local d = row.data
    if not d then return end
    if d.kind == "cat" then
        -- folding never changes what the right side shows
        state.open[d.id] = d.folded and true or false
        state.pin = state.selected
        Rebuild()
        return
    end
    state.pin = nil
    if d.kind == "back" then
        local f = state.f.craft
        SetFilter(f.cat and f.prof or nil)
    elseif d.kind == "prof" then
        SetFilter(d.pid)
    elseif d.kind == "recipe" then
        state.selected, state.req, state.make, state.picked = d.id, nil, 1, true
        Paint()
    elseif d.kind == "req" then
        state.selected, state.req, state.make = d.rc, d.id, d.r.n
        Paint()
    elseif d.kind == "crafter" then
        state.crafter = d.name
        Paint()
    elseif d.kind == "crprof" then
        if state.query ~= "" or GH.db.settings.crProf then return end
        GH.db.settings.crFold = GH.db.settings.crFold or {}
        local fold = GH.db.settings.crFold
        if IsShiftKeyDown() then
            -- shift-click: fold or unfold every profession
            local to = not d.folded
            for _, pid in ipairs(I.CrafterProfs()) do fold[pid] = to or nil end
        else
            fold[d.pid] = (not d.folded) or nil
        end
        Rebuild()
    end
end

--------------------------------------------------------------------------------
-- The dropdown row. items(true) = the list is opening (counts are worked out only then);
-- without it just enough to name the current pick.
--------------------------------------------------------------------------------
local typeNames = {}
local function ProfGet()
    if state.tab == "crafters" then return GH.db.settings.crProf or "all" end
    local f = state.f[state.tab]
    return f and f.prof or "all"
end
local function ProfItems(open)
    local cur = ProfGet()
    if not open then return { { cur, cur == "all" and "All professions" or GH.ProfName(cur) } } end
    local out = {}
    if state.tab == "gaps" then
        local seen = {}
        local function Add(pid)
            if seen[pid] then return end
            seen[pid] = true
            local list = GH.db.allRecipes[pid]
            local n = list and I.GapCount(pid)
            out[#out + 1] = { pid, GH.ProfName(pid), n and (n == 0 and "all known" or n .. " missing") or (I.ProfInfo(pid) and "not checked yet" or "no crafter") }
        end
        for _, pid in ipairs(GH.Prof.CRAFTS) do Add(pid) end
        for pid in pairs(GH.db.allRecipes) do Add(pid) end
        table.sort(out, function(a, b) return a[2] < b[2] end)
    else
        -- gathering professions have crafters but nothing to make
        local pages = state.tab == "crafters"
        for _, p in ipairs(I.Professions()) do
            if pages or p.recipes > 0 then out[#out + 1] = { p.pid, p.name, ("%d %s"):format(p.crafters, p.crafters == 1 and "crafter" or "crafters") } end
        end
        table.insert(out, 1, { "all", "All professions" })
    end
    return out
end
local function TypeGet()
    local f = state.f[state.tab]
    return f and f.cat and f.cat.key or "all"
end
local function TypeItems(open)
    local f = state.f[state.tab] or {}
    if not open then return { { TypeGet(), f.cat and f.cat.name or "All types" } } end
    local list = {}
    if state.tab == "craft" then list = I.Search(state.query, f.prof, nil, f.spec)
    elseif f.prof or state.query ~= "" then list = I.Gaps(f.prof, state.query, nil, state.gapSrc, f.spec) end
    local out = { { "all", "All types", tostring(#list) } }
    wipe(typeNames)
    for _, g in ipairs(I.Types(list)) do
        -- a group with a single type is one line
        if #g.cats == 1 then
            typeNames[g.key] = g.name
            out[#out + 1] = { g.key, g.name, tostring(g.count) }
        else
            typeNames[g.key] = g.name
            out[#out + 1] = { g.key, g.name, tostring(g.count) }
            for _, c in ipairs(g.cats) do
                typeNames[c.key] = c.name
                out[#out + 1] = { c.key, "    " .. c.name, tostring(c.count) }
            end
        end
    end
    return out
end
local function SpecGet()
    local f = state.f[state.tab]
    return f and f.spec or "all"
end
local function SpecProf()
    local pid = ProfGet()
    return GH.Prof.SPECS[pid] and pid or nil
end
local function SpecItems(open)
    local cur = SpecGet()
    if not open then return { { cur, GH.Prof.SpecName(cur) or "Any specialization" } } end
    local out = { { "all", "Any specialization" } }
    local pid = SpecProf()
    local f = state.f[state.tab]
    for _, sp in ipairs(GH.Prof.SPECS[pid] or {}) do
        local n, what
        if state.tab == "crafters" then
            n, what = #I.CrafterList(pid, state.query, nil, sp) - 1, "crafter"   -- the first line is the header
        elseif state.tab == "gaps" then n, what = #I.Gaps(pid, state.query, f.cat and f.cat.key, state.gapSrc, sp), "item"
        else n, what = #I.Search(state.query, pid, f.cat and f.cat.key, sp), "item" end
        n = math.max(0, n)
        out[#out + 1] = { sp, GH.Prof.SpecName(sp), n == 0 and "none yet" or ("%d %s%s"):format(n, what, n == 1 and "" or "s") }
    end
    return out
end
local function PaintFilters()
    local tab = state.tab
    local types = tab == "craft" or tab == "gaps"
    local on = types or tab == "crafters"
    frame.profDd:SetShown(on)
    frame.typeDd:SetShown(types)
    local spec = on and SpecProf() and true or false
    frame.specDd:SetShown(spec)
    if not on then return end
    frame.profDd:Refresh()
    if types then frame.typeDd:Refresh() end
    if spec then
        frame.specDd:ClearAllPoints()
        frame.specDd:SetPoint("LEFT", types and frame.typeDd or frame.profDd, "RIGHT", 6, 0)
        frame.specDd:Refresh()
    end
end

local function PaintTabs()
    local page = GROUP[state.tab]
    PaintFilters()
    -- folding only means something with several professions listed
    local fold = state.tab == "crafters" and not GH.db.settings.crProf and state.query == ""
    frame.crCollapse:SetShown(fold)
    frame.crExpand:SetShown(fold)
    frame.guild:SetWidth(fold and (LIST_W - 8 - 170) or (LIST_W - 8))
    for key, b in pairs(frame.tabs) do b:SetSelected(key == page) end
    local n = GH.Requests.ForMe()
    frame.tabs.craft:SetLabel(n > 0 and ("Crafting |cffe8b54a" .. n .. "|r") or "Crafting")
    -- page bar: page name, what to look at, one line on how it works
    frame.page:SetText(PAGES[page] or "")
    frame.about:SetText(ABOUT[state.tab] or "")
    frame.about:ClearAllPoints()
    if VIEWS[page] then
        frame.show:Show()
        frame.show:Refresh()
        frame.about:SetPoint("LEFT", frame.show, "RIGHT", 14, 0)
    else
        frame.show:Hide()
        frame.about:SetPoint("LEFT", frame.page, "RIGHT", 16, 0)
    end
end

function Paint()
    if not frame or not frame:IsShown() then return end
    local T = S.T()
    local list = state.results
    for i = 1, ROWS do
        local row = frame.rows[i]
        local d = list[state.offset + i]
        row.data = d
        if d then
            row:Show()
            row.icon:Hide(); row.dot:Hide(); row.band:Hide(); row.fold:Hide()
            S.SetFont(row.text, 13)
            S.SetFont(row.right, 11)
            row.text:ClearAllPoints()
            row.text:SetPoint("LEFT", 10, 0)
            row.text:SetPoint("RIGHT", row.right, "LEFT", -18, 0)
            row.sel:SetShown((d.kind == "recipe" and d.id == state.selected and not state.req) or (d.kind == "req" and d.id == state.req)
                or (d.kind == "crafter" and state.crafter ~= nil and IsCrafter(d, state.crafter)))
            if d.kind == "crprof" then
                row.band:Show()
                local fixed = GH.db.settings.crProf or state.query ~= ""
                row.fold:SetShown(not fixed)
                row.fold:SetText(d.folded and "+" or "-")
                row.text:SetPoint("LEFT", fixed and 10 or 24, 0)
                row.text:SetText(d.name)
                row.text:SetTextColor(T.brand[1], T.brand[2], T.brand[3])
                row.right:SetText(("%d %s"):format(d.count, d.count == 1 and "crafter" or "crafters"))
            elseif d.kind == "back" then
                row.text:SetText("<  " .. d.name)
                row.text:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
                row.right:SetText("")
            elseif d.kind == "cat" then
                row.band:Show(); row.fold:Show()
                row.fold:SetText(d.folded and "+" or "-")
                row.text:SetPoint("LEFT", 24, 0)
                row.text:SetText(d.name)
                row.text:SetTextColor(T.brand[1], T.brand[2], T.brand[3])
                row.right:SetText(tostring(d.count))
            elseif d.kind == "prof" then
                row.icon:Show()
                row.icon:SetTexture(GH.RosterPanel and GH.RosterPanel.ProfIcon(d.pid) or 134400)
                row.text:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
                row.text:SetText(d.name)
                row.text:SetTextColor(T.text[1], T.text[2], T.text[3])
                row.right:SetText(("%d %s"):format(d.count, d.count == 1 and "item" or "items"))
            elseif d.kind == "crafter" then
                local r, g, b = 0.70, 0.65, 0.55
                if d.online then r, g, b = GH.ClassColor(d.name) end
                row.text:SetText(GH.Short(d.name) .. SpecTag(d.x) .. AltSuffix(d))
                row.text:SetTextColor(r, g, b)
                row.dot:SetShown(d.online)
                row.right:SetText(d.m > 0 and ("%d / %d"):format(d.s, d.m) or tostring(d.s))
            else
                local rid = d.kind == "req" and d.rc or d.id
                local c = GH.db.recipes[rid]
                row.icon:Show()
                row.icon:SetTexture(Icon(c and c.o, rid))
                row.text:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
                row.text:SetTextColor(QualityColor(c and c.o))
                if d.kind == "req" then
                    local r = d.r
                    local active = GH.Requests.IsActive(r)
                    row.text:SetText(r.n > 1 and ("%dx %s"):format(r.n, d.name) or d.name)
                    local col = active and "f0a04b" or "b3a78c"
                    if r.st == "done" then col = "58d873" end
                    row.right:SetText(("|cff%s%s|r"):format(col, STATE_SHORT[r.st] or r.st))
                    if not active then row.text:SetTextColor(0.70, 0.65, 0.55) end
                elseif d.gap then
                    row.text:SetText(d.name)
                    row.right:SetText(d.src or "")
                else
                    row.text:SetText(d.name)
                    row.dot:SetShown(d.online > 0)
                    if (GH.db.settings.craftSort or "name") ~= "name" then
                        row.right:SetText((d.lvl or 0) > 1 and ("Level " .. d.lvl) or "")
                    else
                        row.right:SetText(("%d %s"):format(d.crafters, d.crafters == 1 and "crafter" or "crafters"))
                    end
                end
            end
        else
            row:Hide()
        end
    end
    -- scroll thumb
    local n = #list
    if n > ROWS then
        local track = frame.track
        local h = track:GetHeight()
        local th = math.max(20, h * ROWS / n)
        frame.thumb:SetHeight(th)
        frame.thumb:ClearAllPoints()
        frame.thumb:SetPoint("TOP", track, "TOP", 0, -((h - th) * state.offset / (n - ROWS)))
        frame.thumb:Show()
    else
        frame.thumb:Hide()
    end
    -- empty states
    local g = GH.Guild()
    if not g then
        frame.empty:SetText("You are not in a guild.")
    elseif state.tab == "options" then
        frame.empty:SetText("")
    elseif n > 1 or (n == 1 and list[1].kind ~= "back") then
        frame.empty:SetText("")
    elseif state.tab == "gaps" then
        local f = state.f.gaps
        local name = f.prof and GH.ProfName(f.prof)
        if state.query ~= "" then
            frame.empty:SetText("No unknown recipes match.")
        elseif not name then
            frame.empty:SetText("No recipe lists yet.\n\nOpen a profession window once and its missing recipes show up here.")
        elseif not GH.db.allRecipes[f.prof] then
            frame.empty:SetText(I.ProfInfo(f.prof) and (name .. " is not checked yet.\n\nAnyone with " .. name .. " fills this in by opening their profession window once.")
                or ("Nobody in the guild has " .. name .. " yet."))
        elseif f.cat or f.spec or state.gapSrc then
            frame.empty:SetText("Nothing missing here.\n\nThe dropdowns at the top show the rest.")
        else
            frame.empty:SetText("Someone in the guild knows every " .. name .. " recipe.")
        end
    elseif state.tab == "crafters" and (state.query ~= "" or GH.db.settings.crProf) then
        frame.empty:SetText(state.f.crafters.spec and ("No " .. GH.Prof.SpecName(state.f.crafters.spec) .. " seen yet.\n\nSpecializations come from guildmates on Guild Hall 1.7.0 or newer.") or "No crafters match.")
    elseif state.tab == "requests" then
        frame.empty:SetText((state.query ~= "" and "No requests match.") or ((GH.db.settings.reqFilter or "all") ~= "all" and "No requests here.\n\nThe dropdown in the search box shows the rest.")
            or "No craft requests yet.\n\nPick something under Items we can make and press Request this craft.")
    elseif state.tab == "craft" and not next(byRecipe) or state.tab == "crafters" then
        frame.empty:SetText("No crafters yet.\n\nOpen each of your profession windows once so the addon can read your recipes. Guildmates who run Cys's Guild Hall show up here as they log in.")
    elseif state.tab == "craft" and GH.db.settings.craftSort == "mine" then
        frame.empty:SetText("Nothing here for your level.\n\nThe dropdown in the search box shows all levels.")
    elseif state.query ~= "" then
        frame.empty:SetText("Nobody in the guild can make that yet.")
    else
        frame.empty:SetText("Nothing here.\n\nThe dropdowns at the top show the rest.")
    end
    PaintTabs()
    PaintDetail()
end

--------------------------------------------------------------------------------
-- Detail (right)
--------------------------------------------------------------------------------
local function SetButton(b, act)
    if act then
        b:Show()
        -- calling something off is never the gold button
        if b.gold then
            if act[1] == "Cancel" then S.Plain(b) else S.Primary(b) end
        end
        b:SetLabel(act[1])
        b:SetWidth(math.max(70, b.label:GetStringWidth() + 20))
        b.act = act[2]
    else
        b:Hide()
        b.act = nil
    end
end

-- Craft from the window: the profession window has to be open (the game crafts through it)
local function CraftNow(id, n)
    if InCombatLockdown() then GH.Print("you can't craft in combat."); return end
    local T = C_TradeSkillUI
    if not (T and T.CraftRecipe) then GH.Print("crafting from here isn't available: craft it in your profession window."); return end
    local ok = pcall(T.CraftRecipe, id, n)
    if not ok then GH.Print("couldn't start the craft: craft it in your profession window.") end
end
local function OpenProf(pid)
    local T = C_TradeSkillUI
    local ok, res = false, nil
    if T and T.OpenTradeSkill then ok, res = pcall(T.OpenTradeSkill, pid) end
    if not ok or res == false then
        GH.Print(("open your %s window, then press Craft."):format(GH.ProfName(pid)))
    end
end
-- your profession window, on this recipe. The game answers with an event, so its window has to
-- be loaded first; when nothing opens, the profession alone is tried.
local function OpenRecipe(id, pid)
    if InCombatLockdown() then GH.Print("you can't do that in combat."); return end
    local T = C_TradeSkillUI
    if not (T and T.OpenRecipe) then OpenProf(pid); return end
    if C_AddOns and C_AddOns.LoadAddOn then pcall(C_AddOns.LoadAddOn, "Blizzard_Professions") end
    if not pcall(T.OpenRecipe, id) then OpenProf(pid); return end
    C_Timer.After(0.7, function()
        if not InCombatLockdown() and not GH.Prof.IsOpen(pid) then OpenProf(pid) end
    end)
end

function PaintDetail()
    local T = S.T()
    local d = frame.detail
    local id = state.selected
    local req = state.req and GH.Requests.Get(state.req)
    if req and req.st == "cancelled" then req, state.req = nil, nil end
    if state.tab == "requests" and not req then id = nil end
    if frame.crDetail then frame.crDetail:Hide() end
    if state.tab == "crafters" then
        d.box:Hide()
        if state.crafter and PaintCrafter() then
            d.hint:Hide()
            d.watermark:SetAlpha(0.02)
            return
        end
        d.hint:SetText("Pick a crafter to see all their professions.")
        d.hint:Show()
        d.watermark:SetAlpha(0.065)
        return
    end
    if not id then
        d.box:Hide()
        local hint = state.f.craft.prof and "Pick an item to see who can make it." or "Pick a profession to see what the guild can make,\nor search for an item."
        if state.tab == "requests" then
            hint = "Requests show their materials here,\nand what you can do with them."
        elseif state.tab == "gaps" then
            hint = "Pick a recipe to see where it is learned."
        end
        d.hint:SetText(hint)
        d.hint:Show()
        d.watermark:SetAlpha(0.065)
        return
    end
    d.hint:Hide()
    d.watermark:SetAlpha(0.02)
    d.box:Show()
    local c = GH.Prof.Resolve(id) or {}
    d.icon:SetTexture(Icon(c.o, id))
    d.icon.itemID = c.o
    d.name:SetText(I.RecipeName(id))
    d.name:SetTextColor(QualityColor(c.o))
    local crafters = I.Crafters(id)
    local pid = c.p or (crafters[1] and crafters[1].pid)
    local sub = pid and GH.ProfName(pid) or ""
    if (c.q or 1) > 1 then sub = sub .. (", makes %d"):format(c.q) end
    local spec = GH.Prof.SpecName(I.SpecOf(id))
    if spec then sub = sub .. "  |cff9cc4ff" .. spec .. " only|r" end
    local canSwitch = req and req.by == GH.Me() and GH.Requests.IsActive(req) and true or false
    if req then
        sub = ("Requested by %s, %s"):format(GH.Short(req.by), Ago(req.at))
        local dl = GH.Requests.DeliveryText(req)
        if dl and not canSwitch then sub = sub .. " - " .. dl end
    end
    d.sub:SetText(sub)
    d.dlDrop:SetShown(canSwitch)
    -- officers: make this item a raid prep target
    local canPrep = not req and state.tab == "craft" and c.o and GH.Prep and GH.PrepPanel and GH.Guild() and GH.Prep.IAmOfficer() and true or false
    d.prepBtn:SetShown(canPrep)
    d.sub:ClearAllPoints()
    d.sub:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -4)
    if canSwitch then
        d.dlDrop:Refresh()
        d.sub:SetPoint("RIGHT", d.dlDrop, "LEFT", -8, 0)
    elseif canPrep then
        d.sub:SetPoint("RIGHT", d.prepBtn, "LEFT", -8, 0)
    else
        d.sub:SetPoint("RIGHT", d.box, "RIGHT", -12, 0)
    end

    -- the materials box is as tall as its lines; the crafter list gets the room that is left
    local reagents = c.r or {}
    local fieldH = #reagents > 0 and math.min(#reagents, REAGENT_ROWS) * LINE_H + 8 or 1
    local room = (d.panel:GetHeight() or 0) - 182 - fieldH
    local lines = math.max(2, math.min(CRAFTER_ROWS, math.floor(room / LINE_H)))

    -- crafters: a scroll list (wheel or the thin bar), back to the top for a new recipe
    if d.crFor ~= id then d.crFor, d.crOff = id, 0 end
    local crMax = math.max(0, #crafters - lines)
    d.crOff = math.max(0, math.min(d.crOff or 0, crMax))
    d.crMax = crMax
    for i = 1, CRAFTER_ROWS do
        local r = d.crafters[i]
        local cr = i <= lines and crafters[d.crOff + i]
        if cr then
            r:Show()
            r:SetPoint("RIGHT", d.box, "RIGHT", crMax > 0 and -24 or -12, 0)
            r.dot:SetColorTexture(cr.online and T.green[1] or 0.35, cr.online and T.green[2] or 0.35, cr.online and T.green[3] or 0.35)
            local cr_r, cr_g, cr_b = GH.ClassColor(cr.name)
            if not cr.online then cr_r, cr_g, cr_b = 0.70, 0.65, 0.55 end
            local cdNote = GH.Alts and GH.Alts.CrafterNote(id, cr)   -- shared craft cooldown
            r.text:SetText(GH.Short(cr.name) .. SpecTag(cr.x) .. AltSuffix(cr) .. (cdNote and ("  " .. cdNote) or ""))
            r.text:SetTextColor(cr_r, cr_g, cr_b)
            local wt = WhisperTarget(cr)
            r.wh:SetShown(wt and true or false)
            r.right:SetShown(not wt)
            r.right:SetText(LastOn(cr.name))
            r.data = cr
        else
            r.data = nil
            r:Hide()
        end
    end
    d.src:SetShown(#crafters == 0)
    if #crafters == 0 then
        -- nobody can make it: show where the recipe is learned instead
        d.cLabel:SetText("Where to learn it")
        d.crSb:Hide()
        local srcLines = GH.Prof.SourceLines(c)
        if srcLines then
            -- trainers / vendors you visited, Dungeon Journal drops, then the game's own source text
            if type(c.src) == "string" and c.src ~= "" then srcLines[#srcLines + 1] = c.src end
            d.src:SetText(table.concat(srcLines, "\n"))
            d.src:SetTextColor(T.text[1], T.text[2], T.text[3])
        elseif c.src == nil then
            -- ask guildmates who read it; nobody answering means nobody has read it yet
            local at = GH.Comm and GH.Comm.AskSource(id)
            if at and GetTime() - at < 15 then
                d.src:SetText("Asking the guild where to learn it...")
                C_Timer.After(15.5 - (GetTime() - at), function() GH.Fire("DATA") end)
            else
                d.src:SetText("Not read yet: anyone with " .. (pid and GH.ProfName(pid) or "this profession")
                    .. " fills this in by opening their profession window once.")
            end
            d.src:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
        elseif c.src == "" then
            d.src:SetText("The game gives no source for this recipe (most likely a trainer: visit one and it gets marked).")
            d.src:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
        else
            d.src:SetText(c.src)
            d.src:SetTextColor(T.text[1], T.text[2], T.text[3])
        end
        local g = GH.Guild()
        local seen = g and g.bank and g.bank[id]
        if seen then
            d.src:SetText(("|cff4fd66bIn the guild bank|r (seen %s)\n"):format(Ago(seen)) .. (d.src:GetText() or ""))
        end
    else
        d.cLabel:SetText(#crafters > lines and ("Who can make it (%d)"):format(#crafters) or "Who can make it")
    end
    -- Reagents sit right under the last crafter line (or the source text): no empty gap
    local used
    if #crafters == 0 then
        used = math.max(18, math.min(lines * LINE_H, math.ceil(d.src:GetStringHeight() or 0)))
        d.src:SetHeight(used)
    else
        used = math.min(#crafters, lines) * LINE_H
    end
    d.crBox:SetHeight(used)
    if #crafters > 0 then d.crSb:Update(d.crOff, crMax, lines, #crafters) end
    d.field:SetHeight(fieldH)
    d.field:SetShown(#reagents > 0)
    d.rLabel:ClearAllPoints()
    d.rLabel:SetPoint("TOPLEFT", d.cLabel, "BOTTOMLEFT", 0, -18 - used)
    -- requests: who brings the reagents
    local mFrom = req and GH.Requests.MatsFrom and select(2, GH.Requests.MatsFrom(req))
    d.rLabel:SetText(mFrom and ("Materials  |cffd6c49efrom " .. mFrom .. "|r") or "Materials")

    -- reagents: have (bags + bank) / need
    local make = state.make
    d.makeValue:SetText(tostring(make))
    d.minus:SetShown(not req)
    d.plus:SetShown(not req)
    d.makeLabel:SetText(req and "Quantity" or "Make")
    d.mats:SetShown(req and req.by == GH.Me() and req.cr and req.cr ~= GH.Me() and GH.Requests.IsActive(req) and req.st ~= "open" and true or false)
    -- a request whose requester has (or sent) them: shown as full, unless your own bags say more
    local covered = req and req.by ~= GH.Me() and GH.Requests.Covered(req) or (req and req.st == "done") or false
    local theirs = req and not covered and req.by ~= GH.Me() and req.mr and req.mr.c or nil
    local short = {}   -- what the crafter would have to fill
    local missing, bankCovers = 0, 0
    for i = 1, REAGENT_ROWS do
        local r = d.reagents[i]
        local rg = reagents[i]
        if rg then
            r:Show()
            local rid, per = rg[1], rg[2]
            local need = per * make
            local have = C_Item.GetItemCount(rid, true) or 0
            r.icon:SetTexture(Icon(rid))
            r.itemID = rid
            r.text:SetText(GH.Prof.ItemName(rid) or ("Item " .. rid))
            r.text:SetTextColor(QualityColor(rid))
            -- what the guild bank holds (shared by whoever opened it last)
            local gb = GH.Bank and GH.Bank.Count(rid) or 0
            local gbText = gb > 0 and ("|cff6fb7ffBank %d|r    "):format(gb) or ""
            if covered and have < need then
                r.right:SetText(("|cff58d873%d|r / %d"):format(need, need))
                missing = missing + 1
            elseif have >= need then
                r.right:SetText(gbText .. ("|cff58d873%d|r / %d"):format(have, need))
            elseif theirs then
                -- the requester's count, with yours beside it
                local t = theirs[rid] or 0
                missing = missing + 1
                r.right:SetText((have > 0 and ("|cffd6c49eyou have %d|r    "):format(have) or "")
                    .. ("|cff%s%d|r / %d"):format(t >= need and "58d873" or "f0a04b", t, need))
                if t < need then short[#short + 1] = ("%dx %s"):format(need - t, GH.Prof.ItemName(rid) or ("Item " .. rid)) end
            else
                r.right:SetText(gbText .. ("|cfff0a04b%d|r / %d"):format(have, need))
                missing = missing + 1
                if have + gb >= need then bankCovers = bankCovers + 1 end
            end
        else
            r:Hide()
        end
    end
    -- you know it: how many your bags make (the bank doesn't count for crafting)
    local known = I.IKnow(id)
    local knowPid = not req and known
    local canCraft = 0
    if known and #reagents > 0 then
        canCraft = math.huge
        for _, rg in ipairs(reagents) do
            canCraft = math.min(canCraft, math.floor((C_Item.GetItemCount(rg[1], false) or 0) / rg[2]))
        end
    end
    d.shop:SetShown(not req and missing > 0 and GH.Mats and GH.Mats.ShopAdd and true or false)
    if #reagents == 0 then
        d.status:SetText((c.o or c.n) and "No materials known for this recipe." or "Recipe details not available yet.")
        d.status:SetTextColor(T.dim[1], T.dim[2], T.dim[3])
    elseif covered and missing > 0 then
        d.status:SetText(req.st == "done" and "" or req.st == "ready" and (GH.Short(req.by) .. " has sent the materials.")
            or (GH.Short(req.by) .. " has all the materials."))
        d.status:SetTextColor(T.green[1], T.green[2], T.green[3])
    elseif theirs and missing > 0 then
        if #short == 0 then
            d.status:SetText(GH.Short(req.by) .. " has all the materials.")
            d.status:SetTextColor(T.green[1], T.green[2], T.green[3])
        else
            local more = #short - 3
            d.status:SetText(("%s still needs %s%s."):format(GH.Short(req.by), table.concat(short, ", ", 1, math.min(3, #short)), more > 0 and (" and %d more"):format(more) or ""))
            d.status:SetTextColor(T.warn[1], T.warn[2], T.warn[3])
        end
    elseif missing == 0 then
        d.status:SetText("You have everything for this (bags + bank).")
        d.status:SetTextColor(T.green[1], T.green[2], T.green[3])
    else
        local gbNote = bankCovers > 0 and (" The guild bank has enough of %d."):format(bankCovers) or ""
        d.status:SetText(("You are missing %d of %d materials."):format(missing, #reagents) .. gbNote)
        d.status:SetTextColor(T.warn[1], T.warn[2], T.warn[3])
    end

    -- top right, when you know the recipe: open it in your profession window; with that open and
    -- the materials in your bags, craft it from here (a request you claimed)
    local p = d.profBtn
    local own = req and GH.Requests.IsActive(req) and req.cr == GH.Me()
    local show = known and (own or (req and req.st == "open") or (not req and canCraft == 0)) and true or false
    p:SetShown(show)
    d.name:SetPoint("RIGHT", show and p or d.box, show and "LEFT" or "RIGHT", show and -8 or -12, 0)
    if show then
        local n = c.o and math.min(make, canCraft) or 1   -- an enchant goes on one item at a time
        p.craft = own and canCraft > 0 and GH.Prof.IsOpen(known) and n or nil
        p.id, p.pid = id, known
        if p.craft then S.Primary(p) else S.Plain(p) end
        p:SetLabel(p.craft and (c.o and ("Craft %dx"):format(n) or "Craft") or "Open recipe")
    end

    -- action strip
    d.btnB.tip = nil
    d.newDl:Hide()
    if req then
        local text, col = GH.Requests.StateText(req)
        -- open and one of yours can make it: say which character
        if req.st == "open" and req.by ~= GH.Me() then
            local note = GH.Requests.MakerNote(req.rc)
            if note then text, col = "Open - " .. note, "accent" end
        end
        local cc = T[col] or T.text
        d.actText:SetText(text)
        d.actText:SetTextColor(cc[1], cc[2], cc[3])
        local acts = GH.Requests.Actions(req)
        SetButton(d.btnA, acts[1])
        SetButton(d.btnB, acts[2])
        if req.st == "claimed" and req.cr == GH.Me() and canCraft >= make then
            d.actText:SetText("Claimed by you - your bags have the materials")
            d.actText:SetTextColor(T.green[1], T.green[2], T.green[3])
        end
    elseif knowPid and canCraft > 0 then
        local n = math.min(make, canCraft)
        d.actText:SetText(("You know this: your bags make %d."):format(canCraft))
        d.actText:SetTextColor(T.green[1], T.green[2], T.green[3])
        if GH.Prof.IsOpen and GH.Prof.IsOpen(knowPid) then
            SetButton(d.btnA, { ("Craft %dx"):format(n), function() CraftNow(id, n) end })
        else
            SetButton(d.btnA, { "Open " .. GH.ProfName(knowPid), function() OpenRecipe(id, knowPid) end })
        end
        SetButton(d.btnB, nil)
    elseif knowPid and missing == 0 and #reagents > 0 then
        d.actText:SetText("You know this: take the materials out of your bank to craft it.")
        d.actText:SetTextColor(T.accent[1], T.accent[2], T.accent[3])
        SetButton(d.btnA, nil)
        SetButton(d.btnB, nil)
    elseif #crafters == 0 then
        d.actText:SetText("Nobody in the guild can make this yet.")
        d.actText:SetTextColor(T.dim[1], T.dim[2], T.dim[3])
        SetButton(d.btnA, nil)
        SetButton(d.btnB, nil)
    else
        local set = GH.db.settings
        d.actText:SetText("")
        d.actText:SetTextColor(T.dim[1], T.dim[2], T.dim[3])
        SetButton(d.btnA, GH.Guild() and { make > 1 and ("Request %d of these"):format(make) or "Request this craft", function()
            local r = GH.Requests.New(id, state.make, set.delivery)
            if r then
                state.req = r.id
                SetTab("requests")
            end
        end } or nil)
        -- delivery choice: dropdown (remembered)
        SetButton(d.btnB, nil)
        if GH.Guild() then
            if not GH.Requests.DELIVERY[set.delivery] then set.delivery = "m" end
            d.newDl:Show()
            d.newDl:Refresh()
        end
    end
    d.actText:ClearAllPoints()
    d.actText:SetPoint("LEFT")
    d.actText:SetPoint("RIGHT", d.newDl:IsShown() and d.newDl or d.btnB, "LEFT", -8, 0)
end

--------------------------------------------------------------------------------
-- Build
--------------------------------------------------------------------------------
local function Label(parent, text) return S.Heading(parent, text) end

function SetTab(tab)
    if tab == "home" and not frame.home then tab = "craft" end   -- updated without a restart
    -- Crafting and Gaps each keep their own pick: switching between them clears it
    if (tab == "craft" or tab == "gaps") and tab ~= state.lastList then
        state.selected = nil
        state.lastList = tab
    end
    -- a search belongs to the view it was typed in: its dropdowns come back
    Unsearch(state.f[state.tab])
    state.query = ""
    state.tab = tab
    state.offset, state.pin = 0, nil
    if tab == "gaps" and not state.f.gaps.prof then
        -- starts on the profession last looked at, else the first one with a list
        local want = state.f.craft.prof
        if not (want and GH.db.allRecipes[want]) then
            want = nil
            for _, pid in ipairs(GH.Prof.CRAFTS) do if GH.db.allRecipes[pid] then want = pid; break end end
        end
        state.f.gaps.prof = want
    end
    if tab == "craft" or tab == "gaps" then state.req = nil end
    frame.options:SetShown(tab == "options")
    if frame.home then frame.home:SetShown(tab == "home") end
    if frame.altsPanel then frame.altsPanel:Hide() end
    if frame.prep then frame.prep:SetShown(tab == "prep") end
    if frame.cal then frame.cal:SetShown(tab == "cal") end
    if frame.invite then frame.invite:SetShown(tab == "invite") end
    if frame.roster then
        if GROUP[tab] == "members" then GH.RosterPanel.SetView(tab == "officer" and "off" or "members") end
        frame.roster:SetShown(tab == "roster" or tab == "officer")
    end
    if frame.history then frame.history:SetShown(tab == "history") end
    if frame.birthdays then frame.birthdays:SetShown(tab == "birthdays") end
    if frame.rides then frame.rides:SetShown(tab == "rides") end
    if frame.gbank then frame.gbank:SetShown(tab == "bank") end
    if frame.mine then frame.mine:SetShown(tab == "mine") end
    frame.srcBtn:SetShown(tab == "gaps")
    frame.lvlBtn:SetShown(tab == "craft")
    frame.reqBtn:SetShown(tab == "requests")
    frame.guild:SetShown(tab == "craft" or tab == "crafters" or tab == "requests" or tab == "gaps")
    if tab ~= "crafters" and frame.crDetail then frame.crDetail:Hide() end
    local inset = 6
    if tab == "gaps" then inset = frame.srcBtn:GetWidth() + 10 elseif tab == "craft" then inset = frame.lvlBtn:GetWidth() + 10
    elseif tab == "requests" then inset = frame.reqBtn:GetWidth() + 10 end
    -- requests have no dropdown row: the right side starts at the top
    frame.detail.panel:SetPoint("TOPLEFT", frame.search, tab == "requests" and "TOPRIGHT" or "BOTTOMRIGHT", 10, tab == "requests" and 0 or -8)
    frame.search:SetTextInsets(22, inset, 0, 0)
    if not (tab == "craft" or tab == "crafters" or tab == "requests" or tab == "gaps") then frame.search:ClearFocus() end
    if frame.search:GetText() ~= "" then frame.search:SetText("") end
    Rebuild()
    frame.search.hint:SetText(HintText())
end

--------------------------------------------------------------------------------
-- Options panel (covers the list + detail while the Options tab is on)
--------------------------------------------------------------------------------
local OPT_ROWS = 7
local function DoneFmt(v)
    if v >= 24 then return v == 24 and "1 day" or (v / 24 .. " days") end
    return v == 1 and "1 hour" or (v .. " hours")
end

function BuildOptions()
    local T = S.T()
    local set = GH.db.settings
    local opt = CreateFrame("Frame", nil, frame)
    opt:SetPoint("TOPLEFT", frame.body, "TOPLEFT", 2, 0)
    opt:SetPoint("BOTTOMRIGHT", frame.body, "BOTTOMRIGHT", -2, 2)
    opt:SetFrameLevel(frame:GetFrameLevel() + 30)
    opt:EnableMouse(true)
    S.Tex(opt, "BACKGROUND", { T.bg[1], T.bg[2], T.bg[3], 1 }):SetAllPoints()
    opt:Hide()
    frame.options = opt

    local gen = Label(opt, "General")
    gen:SetPoint("TOPLEFT", 16, -16)
    opt.checks = {}
    local function AddCheck(text, get, setter)
        local c = S.Check(opt, text, get, setter)
        c:SetPoint("TOPLEFT", gen, "BOTTOMLEFT", 0, -10 - #opt.checks * 24)
        opt.checks[#opt.checks + 1] = c
        return c
    end
    AddCheck("Show crafter names on item tooltips", function() return set.tooltip end, function(v) set.tooltip = v end)
    AddCheck("Craft request notes in your chat window", function() return set.notify end, function(v) set.notify = v end)
    AddCheck("Materials pop-up when your request is claimed", function() return set.matsPopup end, function(v) set.matsPopup = v end)
    AddCheck("Put finished requests in the trade window", function() return set.tradeFill end, function(v) set.tradeFill = v end)
    AddCheck("Guild news pop-ups (recipes, requests, rare loot)", function() return set.toasts end, function(v) set.toasts = v end)
    AddCheck("Tell the guild when you loot a recipe nobody knows", function() return set.lootShare end, function(v) set.lootShare = v end)
    local altCheck = AddCheck("Group alts under their main", function() return set.altGroup end, function(v)
        set.altGroup = v
        GH.BuildAlts()
        GH.Fire("ALTS")
    end)
    -- which rank marks alts: any rank named Alt / Alts, or one picked rank
    opt.altRank = S.Dropdown(opt, 150, 18, function()
        local items = { { "", "Any rank named Alt" } }
        for _, rk in ipairs(GH.RankNames()) do items[#items + 1] = { rk[2], rk[2] } end
        if set.altRank ~= "" then
            local have
            for _, it in ipairs(items) do if it[1] == set.altRank then have = true end end
            if not have then items[#items + 1] = { set.altRank, set.altRank } end
        end
        return items
    end, function() return set.altRank or "" end, function(v)
        set.altRank = v
        opt.altRank:Refresh()
        GH.BuildAlts()
        GH.Fire("ALTS")
    end)
    opt.altRank:SetPoint("LEFT", altCheck, "RIGHT", 10, 0)
    opt.altRank:HookScript("OnEnter", function(b)
        GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
        GameTooltip:SetText("Guild rank for alts", 0.85, 0.64, 0.13)
        GameTooltip:AddLine("Members of this rank whose public or officer note names another member (e.g. Alt of First Last) are shown under that member.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    opt.altRank:HookScript("OnLeave", function() GameTooltip:Hide() end)
    AddCheck("Show the minimap button", function() return not set.minimapHide end, function(v)
        set.minimapHide = not v
        if GH.UpdateMinimapButton then GH.UpdateMinimapButton() end
    end)
    AddCheck("Pop-up 15 min before events you signed up for", function() return set.calRemind end, function(v) set.calRemind = v end)
    opt.done = S.Stepper(opt, "Done requests stay listed", { 1, 3, 6, 12, 24, 48 },
        function() return set.doneHours or 24 end, function(v) set.doneHours = v end, DoneFmt)
    opt.done:SetWidth(280)
    opt.done:SetPoint("TOPLEFT", gen, "BOTTOMLEFT", 0, -12 - #opt.checks * 24)
    local sync = S.Button(opt, 180, 22, "Sync with the guild now")
    sync:SetPoint("TOPLEFT", opt.done, "BOTTOMLEFT", 0, -18)
    sync:SetScript("OnClick", function()
        if GH.Comm then GH.Comm.Hello(true) end
        GH.Print("asked the guild for newer crafting data.")
    end)
    local news = S.Button(opt, 110, 22, "What's new")
    news:SetPoint("LEFT", sync, "RIGHT", 8, 0)
    news:SetScript("OnClick", function() if GH.WhatsNew then GH.WhatsNew.Show() end end)
    local help = S.Text(opt, 11, SOFT)
    help:SetPoint("TOPLEFT", sync, "BOTTOMLEFT", 0, -14)
    help:SetWidth(300)
    help:SetText("Type /guildhall help for the chat commands.")

    local vl = Label(opt, "Guild Hall versions")
    vl:SetPoint("TOPLEFT", help, "BOTTOMLEFT", 0, -12)
    -- a small scroll list that ends above the window's bottom edge
    local vb = S.Panel(opt, T.field)
    vb:SetPoint("TOPLEFT", vl, "BOTTOMLEFT", 0, -6)
    vb:SetPoint("BOTTOM", opt, "BOTTOM", 0, 12)
    vb:SetWidth(320)
    vb:EnableMouseWheel(true)
    vb:SetScript("OnMouseWheel", function(_, delta)
        opt.versOff = math.max(0, math.min(opt.versMax or 0, (opt.versOff or 0) - delta))
        PaintVersions(opt)
    end)
    opt.versSb = S.ScrollBar(vb, function(off)
        opt.versOff = off
        PaintVersions(opt)
    end)
    opt.versSb:SetPoint("TOPRIGHT", -3, -3)
    opt.versSb:SetPoint("BOTTOMRIGHT", -3, 3)
    opt.versBox = vb
    -- its height is known only after layout: repaint once it has one
    vb:SetScript("OnSizeChanged", function() if opt:IsShown() then PaintVersions(opt) end end)
    opt.versOff = 0
    opt.versRows = {}

    local mine = Label(opt, "Your characters' professions")
    mine:SetPoint("TOPLEFT", 356, -16)
    local note = S.Text(opt, 11, SOFT)
    note:SetPoint("TOPLEFT", mine, "BOTTOMLEFT", 0, -8)
    note:SetWidth(316)
    note:SetText("A dropped profession goes away by itself on that character's next login. Remove one here for a character you no longer play.")
    local field = S.Panel(opt, T.field)
    field:SetPoint("TOPLEFT", note, "BOTTOMLEFT", 0, -10)
    field:SetSize(320, OPT_ROWS * 22 + 8)
    field:EnableMouseWheel(true)
    opt.profOff = 0
    field:SetScript("OnMouseWheel", function(_, delta)
        opt.profOff = math.max(0, math.min(opt.profMax or 0, opt.profOff - delta))
        PaintOptions()
    end)
    opt.profSb = S.ScrollBar(field, function(off)
        opt.profOff = off
        PaintOptions()
    end)
    opt.profSb:SetPoint("TOPRIGHT", -3, -3)
    opt.profSb:SetPoint("BOTTOMRIGHT", -3, 3)
    opt.rows = {}
    for i = 1, OPT_ROWS do
        local r = CreateFrame("Frame", nil, field)
        r:SetHeight(22)
        r:SetPoint("TOPLEFT", 6, -4 - (i - 1) * 22)
        r:SetPoint("RIGHT", field, "RIGHT", -16, 0)
        r.btn = S.Button(r, 64, 18, "Remove")
        r.btn:SetPoint("RIGHT")
        r.right = S.Text(r, 11, SOFT, "RIGHT")
        r.right:SetPoint("RIGHT", r.btn, "LEFT", -8, 0)
        r.text = S.Text(r, 12, T.text)
        r.text:SetPoint("LEFT")
        r.text:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
        r.text:SetWordWrap(false)
        -- two clicks: "Remove" then "Sure?" (resets after 3 seconds)
        r.btn:SetScript("OnClick", function(b)
            if not r.data then return end
            if b.armed then
                b.armed = nil
                GH.Prof.Forget(r.data.name, r.data.pid)
                PaintOptions()
            else
                b.armed = true
                b:SetLabel("|cffff4040Sure?|r")
                C_Timer.After(3, function()
                    if b.armed then b.armed = nil; b:SetLabel("Remove") end
                end)
            end
        end)
        opt.rows[i] = r
    end
    opt.empty = S.Text(field, 11, T.dim, "CENTER")
    opt.empty:SetPoint("CENTER")
    opt.empty:SetWidth(280)

    -- Your main & alts: its own page (button), with a one-line summary here
    local ab = S.Button(opt, 160, 22, "Your main & alts")
    ab:SetPoint("TOPLEFT", field, "BOTTOMLEFT", 0, -14)
    ab:SetScript("OnClick", function() W.OpenAlts() end)
    opt.altsText = S.Text(opt, 11, SOFT)
    opt.altsText:SetPoint("LEFT", ab, "RIGHT", 10, 0)
    opt.altsText:SetWidth(150)
    opt.altsText:SetWordWrap(false)

    for i, it in ipairs({
        { "Shopping list opens with the auction house", function() return set.shopAuto end, function(v) set.shopAuto = v end },
        { "Post guild bank recipes nobody knows in guild chat", function() return set.bankShare end, function(v) set.bankShare = v end },
        { "Tell guild chat about new events (officers: also others')", function() return set.calTell end, function(v) set.calTell = v end },
        { "Tell guild chat when I claim or finish a craft request", function() return set.reqTell end, function(v) set.reqTell = v end },
        { "Show the main's name next to alts in guild chat", function() return set.chatMain end, function(v) set.chatMain = v end },
    }) do
        local c = S.Check(opt, it[1], it[2], it[3])
        c:SetPoint("TOPLEFT", ab, "BOTTOMLEFT", 0, -14 - (i - 1) * 24)
        opt.checks[#opt.checks + 1] = c
    end

    -- Text font: Clean (sharp, default) or Classic (the game's Friz Quadrata); applies after a reload
    local fl = S.Text(opt, 11, T.text)
    fl:SetPoint("TOPLEFT", ab, "BOTTOMLEFT", 0, -14 - 5 * 24 - 3)
    fl:SetText("Text font")
    opt.font = S.Dropdown(opt, 170, 18, function()
        return { { "clean", "Clean (sharper)" }, { "classic", "Classic (Friz Quadrata)" } }
    end, function() return set.font or "clean" end, function(v)
        if set.font == v then return end
        set.font = v
        GH.Print("text font changed: type /reload to apply it everywhere.")
    end)
    opt.font:SetPoint("LEFT", fl, "LEFT", 70, 0)

    -- Window size (also the grip in the bottom-right corner)
    local sl = S.Text(opt, 11, T.text)
    sl:SetPoint("LEFT", opt.font, "RIGHT", 14, 0)
    sl:SetText("Window size")
    opt.size = S.Dropdown(opt, 70, 18, function()
        local t = {}
        for pct = 80, 150, 10 do t[#t + 1] = { pct / 100, pct .. "%" } end
        local cur = set.scale or 1.1
        local listed = false
        for _, it in ipairs(t) do if math.abs(it[1] - cur) < 0.001 then listed = true end end
        if not listed then t[#t + 1] = { cur, math.floor(cur * 100 + 0.5) .. "%" } end
        table.sort(t, function(a, b) return a[1] < b[1] end)
        return t
    end, function() return set.scale or 1.1 end, function(v) W.SetScale(v) end)
    opt.size:SetPoint("LEFT", sl, "RIGHT", 6, 0)
end

-- Who runs which version: newer than yours green, older soft red, same parchment
local VERS_ROW = 16
local function Hex(c) return ("%02x%02x%02x"):format(math.floor(c[1] * 255), math.floor(c[2] * 255), math.floor(c[3] * 255)) end
function PaintVersions(opt)
    -- one line per player (alts fold into their main); yours on top
    local function VerCol(v)
        if v and GH.VersionNewer(v, GH.version) then return { 0.4, 0.9, 0.4 } end
        if v and not GH.VersionNewer(GH.version, v) then return SOFT end
        return { 1, 0.45, 0.4 }
    end
    local me = GH.Me()
    local entries = { { name = me, v = GH.version, me = true } }
    for _, e in ipairs(GH.Comm and GH.Comm.Versions() or {}) do
        if e.name ~= me then entries[#entries + 1] = e end
    end
    local groups, byMain = {}, {}
    for _, e in ipairs(entries) do
        local full = GH.RosterName(e.name)
        local main = GH.MainOf(full) or full
        local gr = byMain[main]
        if not gr then
            gr = { main = main, chars = {} }
            byMain[main] = gr
            groups[#groups + 1] = gr
        end
        gr.chars[#gr.chars + 1] = e
        if e.me then gr.mine = true end
        if e.v and (not gr.best or GH.VersionNewer(e.v, gr.best)) then gr.best = e.v end
    end
    table.sort(groups, function(a, b)
        if a.mine ~= b.mine then return a.mine and true or false end
        if (a.best or "") ~= (b.best or "") then
            if not a.best then return false elseif not b.best then return true end
            return GH.VersionNewer(a.best, b.best)
        end
        return a.main < b.main
    end)
    -- one line per player: the main's name with the newest version any of its characters runs
    local lines = {}
    for _, gr in ipairs(groups) do
        local cr, cg, cb = GH.ClassColor(gr.main)
        lines[#lines + 1] = ("|cff%s%s|r%s  |cff%s%s|r"):format(Hex({ cr, cg, cb }), GH.Short(gr.main),
            gr.mine and " (you)" or "", Hex(VerCol(gr.best)), gr.best or "0.3.11 or older")
    end
    if #entries == 1 then lines[#lines + 1] = "|cff" .. Hex(SOFT) .. "No other Guild Hall users seen yet.|r" end
    -- as many rows as fit the box (its height is only known once the window is laid out)
    local vb = opt.versBox
    local fit = math.max(1, math.floor(((vb:GetHeight() or 0) - 6) / VERS_ROW))
    for i = #opt.versRows + 1, fit do
        local t = S.Text(vb, 11, S.T().text)
        t:SetPoint("TOPLEFT", 8, -4 - (i - 1) * VERS_ROW)
        t:SetPoint("RIGHT", vb, "RIGHT", -16, 0)
        t:SetWordWrap(false)
        opt.versRows[i] = t
    end
    opt.versMax = math.max(0, #lines - fit)
    opt.versOff = math.max(0, math.min(opt.versOff or 0, opt.versMax))
    for i, t in ipairs(opt.versRows) do
        t:SetText(i <= fit and lines[opt.versOff + i] or "")
    end
    opt.versSb:Update(opt.versOff, opt.versMax, fit, #lines)
end

function PaintOptions()
    local opt = frame and frame.options
    if not opt or not opt:IsShown() then return end
    for _, c in ipairs(opt.checks) do c:Refresh() end
    opt.done:Refresh()
    opt.altRank:Refresh()
    local list = {}
    local g = GH.Guild()
    for name in pairs(GH.db.mine) do
        local m = g and g.members[name]
        for pid, p in pairs(m and m.profs or {}) do
            list[#list + 1] = { name = name, pid = pid, prof = GH.ProfName(pid), s = p.s or 0, m = p.m or 0 }
        end
    end
    table.sort(list, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        if a.prof ~= b.prof then return a.prof < b.prof end
        return a.pid < b.pid
    end)
    opt.profMax = math.max(0, #list - OPT_ROWS)
    opt.profOff = math.max(0, math.min(opt.profOff or 0, opt.profMax))
    opt.profSb:Update(opt.profOff, opt.profMax, OPT_ROWS, #list)
    for i = 1, OPT_ROWS do
        local r = opt.rows[i]
        local e = list[opt.profOff + i]
        r.data = e
        r.btn.armed = nil
        r.btn:SetLabel("Remove")
        if e then
            r:Show()
            local cr, cg, cb = GH.ClassColor(e.name)
            r.text:SetText(("|cff%02x%02x%02x%s|r  %s"):format(math.floor(cr * 255), math.floor(cg * 255), math.floor(cb * 255), GH.Short(e.name), e.prof))
            r.right:SetText(e.m > 0 and ("%d / %d"):format(e.s, e.m) or tostring(e.s))
        else
            r:Hide()
        end
    end
    opt.empty:SetText(#list == 0 and "No professions read yet.\nOpen each profession window once." or "")
    PaintVersions(opt)
    local chars = GH.MyChars()
    opt.altsText:SetText("Main: " .. GH.Short(chars[1]) .. (#chars > 1 and ("  +" .. (#chars - 1) .. " alts") or ""))
end

--------------------------------------------------------------------------------
-- Your main & alts page (covers the window; opened from Options or /guildhall alts)
--------------------------------------------------------------------------------
local ALT_ROWS = 9
local PaintAlts

local function BuildAlts()
    local T = S.T()
    local p = CreateFrame("Frame", nil, frame)
    p:SetPoint("TOPLEFT", frame.body, "TOPLEFT", 2, 0)
    p:SetPoint("BOTTOMRIGHT", frame.body, "BOTTOMRIGHT", -2, 2)
    p:SetFrameLevel(frame:GetFrameLevel() + 40)
    p:EnableMouse(true)
    S.Tex(p, "BACKGROUND", { T.bg[1], T.bg[2], T.bg[3], 1 }):SetAllPoints()
    p:Hide()
    p:SetScript("OnShow", function() PaintAlts() end)
    frame.altsPanel = p

    local title = Label(p, "Your main & alts")
    title:SetPoint("TOPLEFT", 16, -16)
    local back = S.Button(p, 70, 20, "Back")
    back:SetPoint("TOPRIGHT", -16, -12)
    back:SetScript("OnClick", function() p:Hide() end)
    local intro = S.Text(p, 11, SOFT)
    intro:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    intro:SetWidth(640)
    intro:SetText("Pick your main and list your alts. Your guildmates' Guild Hall shows your alts under your main in Can make it, on the Members tab and in the versions list, with no guild rank or note needed. Characters on this account that run Cys's Guild Hall join by themselves; add any other alt by name.")

    local mt = S.Text(p, 12, T.text)
    mt:SetPoint("TOPLEFT", intro, "BOTTOMLEFT", 0, -16)
    mt:SetText("Main")
    p.mainDd = S.Dropdown(p, 220, 20, function()
        local chars, _, guess = GH.MyChars()
        local items = { { "", "Highest level (" .. GH.Short(guess) .. ")" } }
        local all = {}
        for _, c in ipairs(chars) do all[#all + 1] = c end
        table.sort(all)
        for _, c in ipairs(all) do items[#items + 1] = { c, GH.Short(c) } end
        return items
    end, function()
        local my = GH.MyAltsCfg()
        return my and my.main or ""
    end, function(v)
        local my = GH.MyAltsCfg()
        if not my then return end
        my.main = (v ~= "") and v or nil
        GH.PublishMyAlts()
        PaintAlts()
    end)
    p.mainDd:SetPoint("LEFT", mt, "LEFT", 50, 0)

    -- characters: one row each, main first
    local field = S.Panel(p, T.field)
    field:SetPoint("TOPLEFT", mt, "BOTTOMLEFT", 0, -16)
    field:SetSize(480, ALT_ROWS * 24 + 8)
    field:EnableMouseWheel(true)
    p.off = 0
    field:SetScript("OnMouseWheel", function(_, delta)
        p.off = math.max(0, math.min(p.max or 0, p.off - delta))
        PaintAlts()
    end)
    p.sb = S.ScrollBar(field, function(off) p.off = off; PaintAlts() end)
    p.sb:SetPoint("TOPRIGHT", -3, -3)
    p.sb:SetPoint("BOTTOMRIGHT", -3, 3)
    p.rows = {}
    for i = 1, ALT_ROWS do
        local r = CreateFrame("Frame", nil, field)
        r:SetHeight(24)
        r:SetPoint("TOPLEFT", 8, -4 - (i - 1) * 24)
        r:SetPoint("RIGHT", field, "RIGHT", -16, 0)
        r.btn = S.Button(r, 70, 18, "Remove")
        r.btn:SetPoint("RIGHT")
        r.src = S.Text(r, 11, T.dim, "RIGHT")
        r.src:SetPoint("RIGHT", r.btn, "LEFT", -10, 0)
        r.src:SetWidth(100)
        r.src:SetWordWrap(false)
        r.name = S.Text(r, 12, T.text)
        r.name:SetPoint("LEFT")
        r.name:SetWidth(156)
        r.lvl = S.Text(r, 11, SOFT)
        r.lvl:SetPoint("LEFT", 164, 0)
        r.lvl:SetWidth(60)
        r.lvl:SetWordWrap(false)
        r.tag = S.Text(r, 11, T.accent)
        r.tag:SetPoint("LEFT", 232, 0)
        r.tag:SetWidth(40)
        r.tag:SetWordWrap(false)
        r.name:SetWordWrap(false)
        -- two clicks: "Remove" then "Sure?" (resets after 3 seconds)
        r.btn:SetScript("OnClick", function(b)
            if not r.full then return end
            if b.armed then
                b.armed = nil
                GH.RemoveMyAlt(r.full)
                PaintAlts()
            else
                b.armed = true
                b:SetLabel("|cffff4040Sure?|r")
                C_Timer.After(3, function()
                    if b.armed then b.armed = nil; b:SetLabel("Remove") end
                end)
            end
        end)
        p.rows[i] = r
    end

    -- add an alt by name
    local add = S.EditBox(p, 220, 22)
    add:SetPoint("TOPLEFT", field, "BOTTOMLEFT", 0, -12)
    add.hint:SetText("Add an alt: First Last")
    add:SetScript("OnTextChanged", function(e) e.hint:SetShown(e:GetText() == "") end)
    local function DoAdd()
        local text = add:GetText()
        add:SetText("")
        add:ClearFocus()
        local full, why = GH.AddMyAlt(text)
        if not full and why then GH.Print(why) end
        PaintAlts()
    end
    add:SetScript("OnEnterPressed", DoAdd)
    local addBtn = S.Button(p, 60, 22, "Add")
    addBtn:SetPoint("LEFT", add, "RIGHT", 6, 0)
    addBtn:SetScript("OnClick", DoAdd)
    local hint = S.Text(p, 10, T.dim)
    hint:SetPoint("TOPLEFT", add, "BOTTOMLEFT", 0, -8)
    hint:SetWidth(480)
    hint:SetText("Removing a character of this account keeps it out until you add it again by name. Changes reach guildmates online now and the rest when they log in.")

    -- right side: how it works, in short
    local how = Label(p, "How the guild finds alts")
    how:SetPoint("TOPLEFT", field, "TOPRIGHT", 24, 0)
    local howText = S.Text(p, 11, SOFT)
    howText:SetPoint("TOPLEFT", how, "BOTTOMLEFT", 0, -8)
    howText:SetWidth(150)
    howText:SetText("1. Each player's own pick here.\n\n2. A note that says alt and names a member (Bob's alt).\n\n3. A member of the alt rank whose note names a member (Options).\n\nSomeone picked as a main is never made an alt by a note.")
end

function PaintAlts()
    local p = frame and frame.altsPanel
    if not p or not p:IsShown() then return end
    p.mainDd:Refresh()
    local chars, picked = GH.MyChars()
    local me = GH.Me()
    p.max = math.max(0, #chars - ALT_ROWS)
    p.off = math.max(0, math.min(p.off or 0, p.max))
    p.sb:Update(p.off, p.max, ALT_ROWS, #chars)
    for i = 1, ALT_ROWS do
        local r = p.rows[i]
        local full = chars[p.off + i]
        r.full = full
        r.btn.armed = nil
        r.btn:SetLabel("Remove")
        if full then
            r:Show()
            local e = GH.RosterEntry(full)
            local cr, cg, cb = GH.ClassColor(full)
            r.name:SetText(("|cff%02x%02x%02x%s|r"):format(math.floor(cr * 255), math.floor(cg * 255), math.floor(cb * 255), GH.Short(full)))
            r.lvl:SetText(e and e.level and ("Level " .. e.level) or "")
            if p.off + i == 1 then
                r.tag:SetText("Main")
            else
                r.tag:SetText("|cffd6c49eAlt|r")
            end
            r.src:SetText(full == me and "this character" or (GH.db.mine[full] and "this account" or "added by name"))
            r.btn:SetShown(#chars > 1)
        else
            r:Hide()
        end
    end
end

function W.OpenAlts()
    if not GH.db then return end
    if not frame then Build() end
    frame:Show()
    if state.tab ~= "options" then SetTab("options") end
    frame.altsPanel:Show()
    PaintAlts()
end

-- Keep the window's top-left corner where it is while the scale changes
function W.PinTopLeft()
    if not frame or not frame:GetLeft() then return end
    local sc = frame:GetScale()
    local x, y = frame:GetLeft() * sc, frame:GetTop() * sc
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / sc, y / sc)
end

-- Window size: 80% to 150% in 5% steps; live = true while dragging the grip (not saved yet)
function W.SetScale(v, live)
    v = math.floor(math.max(0.8, math.min(1.5, v or 1.1)) * 20 + 0.5) / 20
    if not live then GH.db.settings.scale = v end
    if not frame then return end
    if math.abs(frame:GetScale() - v) > 0.001 then
        local old = frame:GetScale()
        local x, y = frame:GetLeft(), frame:GetTop()
        frame:SetScale(v)
        if x then
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x * old / v, y * old / v)
        end
    end
    if not live then
        local p, _, rel, px, py = frame:GetPoint()
        GH.db.settings.pos = { p, px, py, rel }
        if frame.options and frame.options.size then frame.options.size:Refresh() end
    end
end

--------------------------------------------------------------------------------
-- Crafters tab: detail for one player (every character of theirs, every profession)
--------------------------------------------------------------------------------
local CR_LINES = 13

local function BuildCrafter()
    local T = S.T()
    local p = CreateFrame("Frame", nil, frame.detail.panel)
    p:SetAllPoints()
    p:Hide()
    p.off = 0
    p:EnableMouseWheel(true)
    p:SetScript("OnMouseWheel", function(_, delta)
        p.off = math.max(0, math.min(p.max or 0, p.off - delta * 2))
        PaintCrafter()
    end)
    p.sb = S.ScrollBar(p, function(off) p.off = off; PaintCrafter() end)
    p.sb:SetPoint("TOPRIGHT", -5, -62)
    p.sb:SetPoint("BOTTOMRIGHT", -5, 32)
    frame.crDetail = p
    p.cls = p:CreateTexture(nil, "ARTWORK")
    p.cls:SetSize(36, 36)
    p.cls:SetPoint("TOPLEFT", 12, -12)
    local line = S.Tex(p, "ARTWORK", T.line)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", 12, -56)
    line:SetPoint("TOPRIGHT", -12, -56)
    p.name = S.Text(p, 15, T.text)
    p.name:SetPoint("TOPLEFT", p.cls, "TOPRIGHT", 10, 0)
    p.name:SetWordWrap(false)
    p.sub = S.Text(p, 11, SOFT)
    p.sub:SetPoint("TOPLEFT", p.name, "BOTTOMLEFT", 0, -4)
    p.sub:SetPoint("RIGHT", p, "RIGHT", -12, 0)
    p.sub:SetWordWrap(false)
    p.whisper = S.Button(p, 70, 18, "Whisper")
    p.whisper:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -14)
    p.whisper:SetScript("OnClick", function(b) if b.target then Whisper(b.target) end end)
    p.name:SetPoint("RIGHT", p.whisper, "LEFT", -8, 0)
    p.lines = {}
    for i = 1, CR_LINES do
        local l = CreateFrame("Button", nil, p)
        l:SetHeight(LINE_H)
        l:SetPoint("TOPLEFT", 12, -62 - (i - 1) * LINE_H)
        l:SetPoint("RIGHT", p, "RIGHT", -18, 0)
        l.hl = S.Tex(l, "BACKGROUND", T.cardHover)
        l.hl:SetAllPoints()
        l.hl:Hide()
        l.text = S.Text(l, 12, T.text)
        l.text:SetPoint("LEFT", 4, 0)
        l.right = S.Text(l, 11, SOFT, "RIGHT")
        l.right:SetPoint("RIGHT", -6, 0)
        l.icon = l:CreateTexture(nil, "ARTWORK")
        l.icon:SetSize(18, 18)
        l.band = S.Tex(l, "BACKGROUND", { 1, 1, 1, 0.025 })
        l.band:SetPoint("TOPLEFT", 0, -1)
        l.band:SetPoint("BOTTOMRIGHT", 0, 1)
        l.skill = GH.RosterPanel.SkillBar(l, 6)
        l:SetScript("OnEnter", function(b)
            if not b.pid then return end
            b.hl:Show()
            GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
            GameTooltip:SetText(GH.ProfName(b.pid), 1, 1, 1)
            GameTooltip:AddLine("Click to browse the guild's " .. GH.ProfName(b.pid) .. " crafts on the Crafting tab.", SOFT[1], SOFT[2], SOFT[3], true)
            GameTooltip:AddLine("The skill is from the last time they opened that profession.", SOFT[1], SOFT[2], SOFT[3], true)
            GameTooltip:Show()
        end)
        l:SetScript("OnLeave", function(b) b.hl:Hide(); GameTooltip:Hide() end)
        l:SetScript("OnClick", function(b)
            if not b.pid then return end
            local pid = b.pid
            SetTab("craft")
            I.Build()
            SetFilter(profs[pid] and next(profs[pid].recipes) and pid or nil)
        end)
        p.lines[i] = l
    end
    p.foot = S.Text(p, 10, T.dim)
    p.foot:SetPoint("BOTTOMLEFT", 14, 12)
    p.foot:SetPoint("RIGHT", p, "RIGHT", -12, 0)
    p.foot:SetJustifyH("LEFT")
end

-- returns false when that character is gone from the guild data
function PaintCrafter()
    local p = frame.crDetail
    local g = GH.Guild()
    local sel = state.crafter
    if not (p and g and sel and g.members[sel]) then return false end
    local T = S.T()
    -- the player's characters with professions: main first, then alts by level
    local group = GH.db.settings.altGroup and next(GH.altMain)
    local key = GH.MainOf(sel) or GH.RosterName(sel)
    local chars = {}
    for name, m in pairs(g.members) do
        if m.profs and next(m.profs) then
            local k = GH.MainOf(name) or GH.RosterName(name)
            if name == sel or (group and k == key) then chars[#chars + 1] = name end
        end
    end
    table.sort(chars, function(a, b)
        local am, bm = GH.RosterName(a) == key, GH.RosterName(b) == key
        if am ~= bm then return am end
        local x, y = (GH.RosterEntry(a) or {}).level or 0, (GH.RosterEntry(b) or {}).level or 0
        if x ~= y then return x > y end
        return a < b
    end)
    local headName = (group and #chars > 1) and key or sel
    p.name:SetText(ColorName(headName))
    local RP = GH.RosterPanel
    RP.SetClassIcon(p.cls, (GH.RosterEntry(headName) or GH.RosterEntry(sel) or {}).class)
    local wt
    for _, n in ipairs(chars) do if GH.IsOnline(n) then wt = n; break end end
    p.whisper.target = wt
    p.whisper:SetShown(wt and true or false)
    local sub = SeenText(chars[1] or sel)
    if #chars > 1 then sub = ("%d characters with professions"):format(#chars) .. (wt and ("  -  |cff4fd66b" .. GH.Short(wt) .. " online|r") or "")
    elseif GH.MainOf(sel) and GH.RosterName(sel) ~= key then sub = sub .. "  |cffd6c49ealt of " .. GH.Short(key) .. "|r" end
    p.sub:SetText(sub)
    local lines = {}
    for _, n in ipairs(chars) do
        if #chars > 1 then
            local tag = GH.RosterName(n) == key and "main" or "alt"
            local re = GH.RosterEntry(n) or {}
            lines[#lines + 1] = { text = ColorName(n) .. "  |cffd6c49e" .. tag .. "|r" .. (re.level and ("   |cffb3a78cLevel " .. re.level .. "|r") or ""),
                class = re.class or "", right = GH.IsOnline(n) and "|cff58d873Online|r" or "" }
        end
        local pr, pids = g.members[n].profs, {}
        for pid in pairs(pr) do pids[#pids + 1] = pid end
        RP.SortProfs(pids, function(pid) return pr[pid].s end)
        for _, pid in ipairs(pids) do
            local e = pr[pid]
            lines[#lines + 1] = { pid = pid, text = GH.ProfName(pid) .. SpecTag(e.x), s = e.s or 0, m = e.m, n = #(e.r or {}) }
        end
    end
    if p.of ~= sel then p.of, p.off = sel, 0 end
    p.max = math.max(0, #lines - CR_LINES)
    p.off = math.min(p.off, p.max)
    p.sb:Update(p.off, p.max, CR_LINES, math.max(1, #lines))
    for i, l in ipairs(p.lines) do
        local x = lines[p.off + i]
        l:SetShown(x and true or false)
        l.pid = x and x.pid
        if x then
            l:EnableMouse(x.pid and true or false)
            l.band:SetShown(not x.pid)
            local left = x.pid and #chars > 1 and 24 or 2
            if x.pid then
                l.icon:SetTexture(RP.ProfIcon(x.pid))
                l.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                l.icon:Show()
            else
                RP.SetClassIcon(l.icon, x.class)
            end
            l.icon:ClearAllPoints()
            l.icon:SetPoint("LEFT", left, 0)
            l.text:ClearAllPoints()
            l.text:SetPoint("LEFT", left + 24, 0)
            l.text:SetText(x.text)
            l.right:SetText(x.right or "")
            l.skill.Set(x.s, x.m, x.n)
        end
    end
    p.foot:SetText("Click a profession to browse its crafts.")
    p:Show()
    return true
end

local function Build()
    local T = S.T()
    frame = CreateFrame("Frame", "CysGuildHallFrame", UIParent)
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(f)
        f:StopMovingOrSizing()
        local p, _, rel, x, y = f:GetPoint()
        GH.db.settings.pos = { p, x, y, rel }
    end)
    frame:SetScale(GH.db.settings.scale or 1.1)
    local pos = GH.db.settings.pos
    if pos then frame:SetPoint(pos[1], UIParent, pos[4] or pos[1], pos[2], pos[3]) else frame:SetPoint("CENTER", 0, 40) end

    S.Chrome(frame)

    -- resize grip (bottom-right): drag to make the whole window bigger or smaller
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -3, 3)
    grip:SetFrameLevel(frame:GetFrameLevel() + 60)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function()
        frame:StopMovingOrSizing()
        W.PinTopLeft()
        grip:SetScript("OnUpdate", function()
            local cx = GetCursorPosition() / UIParent:GetEffectiveScale()
            local left = frame:GetLeft() * frame:GetScale()
            W.SetScale((cx - left) / WIDTH, true)
        end)
    end)
    grip:SetScript("OnMouseUp", function()
        grip:SetScript("OnUpdate", nil)
        W.SetScale(frame:GetScale())
    end)
    grip:SetScript("OnEnter", function(b)
        GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
        GameTooltip:SetText("Window size", 1, 1, 1)
        GameTooltip:AddLine("Drag to make Guild Hall bigger or smaller. Also in Options.", SOFT[1], SOFT[2], SOFT[3], true)
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- header
    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(HEAD_H)
    S.HeaderBg(header)
    local seal = S.Emblem(header, 28)
    seal:SetPoint("LEFT", 9, 0)
    local title = S.Text(header, 15, T.brand)
    title:SetPoint("LEFT", seal, "RIGHT", 8, 0)
    title:SetText("Cys's Guild Hall")
    local close = S.Close(header)
    close:SetPoint("RIGHT", -8, 0)
    close:SetScript("OnClick", function() frame:Hide() end)
    -- the tabs after the title, then the Options gear beside the close button
    frame.tabs = {}
    local prev
    for _, t in ipairs({ { "home", "Home", "home" }, { "craft", "Crafting", "craft" }, { "mine", "My Crafts", "mine" }, { "raids", "Raids", "cal" },
        { "bank", "Bank", "bank" }, { "members", "Members", "roster" } }) do
        if (t[1] ~= "home" or GH.HomePanel) and (t[1] ~= "mine" or GH.CraftsPanel) then
            local b = S.Tab(header, t[2])
            b:SetHeight(HEAD_H)
            if prev then b:SetPoint("LEFT", prev, "RIGHT", 2, 0) else b:SetPoint("LEFT", title, "RIGHT", 26, 0) end
            b:SetScript("OnClick", function() SetTab(t[3]) end)
            frame.tabs[t[1]] = b
            prev = b
        end
    end
    local gear = S.IconButton(header, 26, "Interface\\Buttons\\UI-OptionsButton")
    gear:SetPoint("RIGHT", close, "LEFT", -6, 0)
    gear:SetScript("OnClick", function()
        if state.tab == "options" then
            SetTab(state.prevTab or "home")
        else
            state.prevTab = state.tab
            SetTab("options")
        end
    end)
    gear:HookScript("OnEnter", function(b)
        GameTooltip:SetOwner(b, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Options", 1, 1, 1)
        GameTooltip:Show()
    end)
    gear:HookScript("OnLeave", function() GameTooltip:Hide() end)
    frame.tabs.options = gear

    -- page bar: page name, Show dropdown (Crafting, Raids), one line on what to do here
    local bar = CreateFrame("Frame", nil, frame)
    bar:SetPoint("TOPLEFT", 1, -1 - HEAD_H)
    bar:SetPoint("TOPRIGHT", -1, -1 - HEAD_H)
    bar:SetHeight(BAR_H)
    frame.page = S.Text(bar, 15, T.brand)
    frame.page:SetPoint("LEFT", 12, -2)
    frame.show = S.Dropdown(bar, 160, 22, function()
        local out = {}
        for _, v in ipairs(VIEWS[GROUP[state.tab]] or {}) do
            local text = v[2]
            if v[1] == "invite" and not (GH.RaidInvite and GH.RaidInvite.Allowed()) and state.tab ~= "invite" then text = nil end
            if (v[1] == "officer" or v[1] == "history") and state.tab ~= v[1] and not (GH.RosterPanel and GH.RosterPanel.CanOfficer()) then text = nil end
            if v[1] == "birthdays" and not GH.BirthdayPanel then text = nil end   -- new files need a restart
            if v[1] == "rides" and not GH.RidePanel then text = nil end
            if v[1] == "requests" then
                local n = GH.Requests.ForMe()
                if n > 0 then text = ("%s (%d for you)"):format(text, n) end
            end
            if text then out[#out + 1] = { v[1], text } end
        end
        return out
    end, function() return state.tab end, function(v) SetTab(v) end)
    frame.show:SetPoint("LEFT", frame.page, "RIGHT", 16, 0)
    frame.about = S.Text(bar, 12, SOFT)
    -- everything under the page bar; the panels cover this area
    frame.body = CreateFrame("Frame", nil, frame)
    frame.body:SetPoint("TOPLEFT", 0, -1 - HEAD_H - BAR_H)
    frame.body:SetPoint("BOTTOMRIGHT")

    -- search
    local search = S.EditBox(frame, LIST_W, 24)
    search:SetPoint("TOPLEFT", frame.body, "TOPLEFT", 10, -4)
    search:SetSearch()
    search.hint:SetText(HintText())
    search:SetScript("OnTextChanged", function(e)
        e.hint:SetShown(e:GetText() == "")
        SetQuery(e:GetText())
    end)
    search:SetScript("OnEscapePressed", function(e)
        if e:GetText() ~= "" then e:SetText("") else e:ClearFocus(); frame:Hide() end
    end)
    frame.search = search

    -- Gaps: source filter dropdown at the right end of the search box
    local srcBtn = S.Dropdown(search, 96, 18, function()
        local list = { { "all", "All sources" } }
        for _, k in ipairs(I.SRC_FILTERS) do list[#list + 1] = { k, k } end
        return list
    end, function() return state.gapSrc or "all" end, function(v)
        state.gapSrc = (v ~= "all") and v or nil
        state.offset = 0
        Rebuild()
    end)
    srcBtn:SetPoint("RIGHT", search, "RIGHT", -3, 0)
    srcBtn:HookScript("OnEnter", function(b)
        GameTooltip:SetOwner(b, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Where to learn it", 1, 1, 1)
        GameTooltip:AddLine("Show only recipes learned from this source.", SOFT[1], SOFT[2], SOFT[3], true)
        GameTooltip:Show()
    end)
    srcBtn:HookScript("OnLeave", function() GameTooltip:Hide() end)
    srcBtn:Hide()
    frame.srcBtn = srcBtn

    -- Crafting: level filter / sort dropdown in the same spot
    local lvlBtn = S.Dropdown(search, 104, 18, function() return SORTS end,
        function() return GH.db.settings.craftSort or "name" end, function(v)
        GH.db.settings.craftSort = v
        state.offset = 0
        Rebuild()
    end)
    lvlBtn:SetPoint("RIGHT", search, "RIGHT", -3, 0)
    lvlBtn:HookScript("OnEnter", function(b)
        GameTooltip:SetOwner(b, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Level", 1, 1, 1)
        GameTooltip:AddLine("A-Z: by name.", SOFT[1], SOFT[2], SOFT[3], true)
        GameTooltip:AddLine("By level: the level needed to use or equip it, lowest first.", SOFT[1], SOFT[2], SOFT[3], true)
        GameTooltip:AddLine("Up to my level: only what you can use now, highest first. Works in every category.", SOFT[1], SOFT[2], SOFT[3], true)
        GameTooltip:AddLine("Level is the one needed to use or equip the item.", SOFT[1], SOFT[2], SOFT[3], true)
        GameTooltip:Show()
    end)
    lvlBtn:HookScript("OnLeave", function() GameTooltip:Hide() end)
    frame.lvlBtn = lvlBtn

    -- Requests: which ones to list
    local REQ_FILTERS = { { "all", "All" }, { "open", "Open" }, { "claimed", "Claimed" }, { "mine", "Mine" } }
    local reqBtn = S.Dropdown(search, 84, 18, function() return REQ_FILTERS end,
        function() return GH.db.settings.reqFilter or "all" end, function(v)
        GH.db.settings.reqFilter = v
        state.offset = 0
        Rebuild()
    end)
    reqBtn:SetPoint("RIGHT", search, "RIGHT", -3, 0)
    reqBtn:HookScript("OnEnter", function(b)
        GameTooltip:SetOwner(b, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Show", 1, 1, 1)
        GameTooltip:AddLine("Open: waiting for a crafter.", SOFT[1], SOFT[2], SOFT[3], true)
        GameTooltip:AddLine("Claimed: a crafter took it (mats ready too).", SOFT[1], SOFT[2], SOFT[3], true)
        GameTooltip:AddLine("Mine: asked for or claimed by your characters.", SOFT[1], SOFT[2], SOFT[3], true)
        GameTooltip:Show()
    end)
    reqBtn:HookScript("OnLeave", function() GameTooltip:Hide() end)
    reqBtn:Hide()
    frame.reqBtn = reqBtn

    -- Profession, item type and specialization: a row of dropdowns right of the search box
    local profDd = S.Dropdown(frame, 148, 24, ProfItems, ProfGet, function(v)
        local pid = v ~= "all" and v or nil
        if state.tab == "crafters" then
            if GH.db.settings.crProf ~= pid then state.f.crafters.spec = nil end
            GH.db.settings.crProf = pid
            state.offset = 0
            Rebuild()
        else
            SetFilter(pid)
        end
    end)
    profDd:SetPoint("LEFT", search, "RIGHT", 10, 0)
    local typeDd = S.Dropdown(frame, 156, 24, TypeItems, TypeGet, function(v)
        local f = state.f[state.tab]
        SetFilter(f.prof, typeNames[v] and { key = v, name = typeNames[v] } or nil, f.spec)
    end)
    typeDd:SetPoint("LEFT", profDd, "RIGHT", 6, 0)
    local specDd = S.Dropdown(frame, 150, 24, SpecItems, SpecGet, function(v)
        local f = state.f[state.tab]
        local sp = v ~= "all" and v or nil
        if state.tab == "crafters" then
            f.spec, state.offset = sp, 0
            Rebuild()
        else
            SetFilter(f.prof, f.cat, sp)
        end
    end)
    specDd:HookScript("OnEnter", function(b)
        GameTooltip:SetOwner(b, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Specialization", 1, 1, 1)
        GameTooltip:AddLine(state.tab == "crafters" and "Show only crafters with this specialization." or "Show only what this specialization alone can make.", SOFT[1], SOFT[2], SOFT[3], true)
        GameTooltip:Show()
    end)
    specDd:HookScript("OnLeave", function() GameTooltip:Hide() end)
    frame.profDd, frame.typeDd, frame.specDd = profDd, typeDd, specDd

    -- list
    local listBox = S.Panel(frame, T.field)
    listBox:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 0, -8)
    listBox:SetSize(LIST_W, ROWS * ROW_H + 4)
    -- guild name under the list (the header has no room for it next to the tabs)
    frame.guild = S.Text(frame, 12, T.brand)
    frame.guild:SetPoint("TOPLEFT", listBox, "BOTTOMLEFT", 4, -10)
    frame.guild:SetWidth(LIST_W - 8)
    frame.guild:SetJustifyH("LEFT")
    frame.guild:SetWordWrap(false)
    -- Crafters: fold / unfold every profession (two buttons under the list, right side)
    local function FoldAll(to)
        GH.db.settings.crFold = GH.db.settings.crFold or {}
        for _, pid in ipairs(I.CrafterProfs()) do GH.db.settings.crFold[pid] = to or nil end
        state.offset = 0
        Rebuild()
    end
    frame.crCollapse = S.Button(frame, 78, 20, "Collapse all")
    frame.crCollapse:SetPoint("TOPRIGHT", listBox, "BOTTOMRIGHT", 0, -7)
    frame.crCollapse:SetScript("OnClick", function() FoldAll(true) end)
    frame.crExpand = S.Button(frame, 78, 20, "Expand all")
    frame.crExpand:SetPoint("RIGHT", frame.crCollapse, "LEFT", -6, 0)
    frame.crExpand:SetScript("OnClick", function() FoldAll(false) end)
    frame.crCollapse:Hide(); frame.crExpand:Hide()
    listBox:EnableMouseWheel(true)
    listBox:SetScript("OnMouseWheel", function(_, delta)
        local maxOff = math.max(0, #state.results - ROWS)
        state.offset = math.min(maxOff, math.max(0, state.offset - delta * 3))
        Paint()
    end)
    frame.rows = {}
    for i = 1, ROWS do
        local row = CreateFrame("Button", nil, listBox)
        row:SetHeight(ROW_H)
        row:SetPoint("TOPLEFT", 2, -2 - (i - 1) * ROW_H)
        row:SetPoint("TOPRIGHT", -8, -2 - (i - 1) * ROW_H)
        if i % 2 == 0 then S.Tex(row, "BACKGROUND", { 1, 1, 1, 0.022 }, -1):SetAllPoints() end
        row.hl = S.Tex(row, "BACKGROUND", T.cardHover)
        row.hl:SetAllPoints()
        row.hl:Hide()
        row.sel = S.Selection(row)
        row.sel:SetAllPoints()
        row.sel:Hide()
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(20, 20)
        row.icon:SetPoint("LEFT", 7, 0)
        row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        row.right = S.Text(row, 11, SOFT, "RIGHT")
        row.right:SetPoint("RIGHT", -8, 0)
        -- green = someone who can make it is online
        row.dot = S.Tex(row, "ARTWORK", T.green)
        row.dot:SetSize(6, 6)
        row.dot:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
        row.text = S.Text(row, 13, T.text)
        row.text:SetWordWrap(false)
        -- Crafters: profession header band + fold sign
        row.band = S.Tex(row, "BACKGROUND", { T.brand[1], T.brand[2], T.brand[3], 0.05 })
        row.band:SetAllPoints()
        row.fold = S.Text(row, 14, T.brand, "CENTER")
        row.fold:SetPoint("LEFT", 8, 0)
        row.fold:SetWidth(12)
        row.listRow = true
        row:SetScript("OnClick", ClickRow)
        row:SetScript("OnEnter", function(r)
            r.hl:Show()
            local dd = r.data
            if dd and dd.kind == "crafter" then CrafterTip(r); return end
            if dd and dd.kind == "crprof" then
                if GH.db.settings.crProf then return end
                GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
                GameTooltip:SetText(dd.name, 1, 1, 1)
                if state.query ~= "" then
                    GameTooltip:AddLine("Clear the search to fold professions.", SOFT[1], SOFT[2], SOFT[3], true)
                else
                    GameTooltip:AddLine(dd.folded and "Click to show its crafters." or "Click to hide its crafters.", 0.94, 0.76, 0.29)
                    GameTooltip:AddLine("Shift-click to fold or unfold every profession.", SOFT[1], SOFT[2], SOFT[3], true)
                end
                GameTooltip:Show()
                return
            end
            local rid = dd and (dd.kind == "recipe" and dd.id or dd.kind == "req" and dd.rc)
            local c = rid and GH.db.recipes[rid]
            if c and c.o then ItemTip(r, c.o) end
            if not dd then return end
            local extra
            if dd.kind == "recipe" and not dd.gap and dd.crafters then
                extra = function()
                    GameTooltip:AddLine(" ")
                    GameTooltip:AddLine(("%d %s in the guild, %d online now"):format(dd.crafters, dd.crafters == 1 and "crafter" or "crafters", dd.online or 0), 0.31, 0.84, 0.42)
                end
            elseif dd.kind == "req" and dd.r then
                extra = function()
                    GameTooltip:AddLine(" ")
                    GameTooltip:AddLine(GH.Requests.MatsText(dd.r), SOFT[1], SOFT[2], SOFT[3], true)
                end
            end
            if not extra then return end
            if not GameTooltip:IsOwned(r) then
                GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
                GameTooltip:SetText(dd.name or "", 1, 1, 1)
            end
            extra()
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function(r) r.hl:Hide(); GameTooltip:Hide() end)
        frame.rows[i] = row
    end
    frame.track = CreateFrame("Frame", nil, listBox)
    frame.track:SetPoint("TOPRIGHT", -2, -2)
    frame.track:SetPoint("BOTTOMRIGHT", -2, 2)
    frame.track:SetWidth(4)
    frame.thumb = S.Tex(frame.track, "ARTWORK", { T.brand[1], T.brand[2], T.brand[3], 0.5 })
    frame.thumb:SetWidth(4)
    frame.empty = S.Text(listBox, 11, T.dim, "CENTER")
    frame.empty:SetPoint("CENTER")
    frame.empty:SetWidth(LIST_W - 30)

    -- detail
    local d = {}
    frame.detail = d
    local box = S.Panel(frame, T.card)
    box:SetPoint("TOPLEFT", search, "BOTTOMRIGHT", 10, -8)
    box:SetPoint("BOTTOMRIGHT", -10, 10)
    d.watermark = S.Watermark(box)
    d.watermark:ClearAllPoints()
    d.watermark:SetPoint("CENTER", 0, 40)
    d.hint = S.Text(box, 12, SOFT, "CENTER")
    d.hint:SetPoint("TOP", d.watermark, "BOTTOM", 0, -6)
    d.hint:SetWidth(320)
    local inner = CreateFrame("Frame", nil, box)
    inner:SetAllPoints()
    d.box = inner
    d.panel = box

    local icon = CreateFrame("Button", nil, inner)
    icon:SetSize(36, 36)
    icon:SetPoint("TOPLEFT", 12, -12)
    d.icon = icon:CreateTexture(nil, "ARTWORK")
    d.icon:SetAllPoints()
    d.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    S.Border(icon, T.line)
    icon:SetScript("OnEnter", function(b) ItemTip(b, d.icon.itemID) end)
    icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
    d.name = S.Text(inner, 14, T.text)
    d.name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -2)
    d.name:SetPoint("RIGHT", inner, "RIGHT", -12, 0)
    d.name:SetWordWrap(false)
    d.sub = S.Text(inner, 11, SOFT)
    d.sub:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -4)
    d.sub:SetWordWrap(false)
    -- requester only: delivery dropdown (mail / trade) on an active request
    d.dlDrop = S.Dropdown(inner, 124, 18, function() return { { "m", GH.Requests.DELIVERY.m }, { "t", GH.Requests.DELIVERY.t } } end, function()
        local r = state.req and GH.Requests.Get(state.req)
        return r and r.dl
    end, function(v)
        if state.req then GH.Requests.ChangeDelivery(state.req, v) end
    end)
    d.dlDrop.placeholder = "Delivery"
    d.dlDrop:SetPoint("TOPRIGHT", inner, "TOPRIGHT", -12, -32)
    d.dlDrop:HookScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        GameTooltip:SetText("How you want it delivered. The crafter sees a change.", 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    d.dlDrop:HookScript("OnLeave", function() GameTooltip:Hide() end)
    d.dlDrop:Hide()
    d.profBtn = S.Button(inner, 84, 18, "Open recipe")
    d.profBtn:SetPoint("TOPRIGHT", inner, "TOPRIGHT", -12, -10)
    d.profBtn:SetScript("OnClick", function(b)
        if b.craft then CraftNow(b.id, b.craft) else OpenRecipe(b.id, b.pid) end
    end)
    d.profBtn:HookScript("OnEnter", function(b)
        GameTooltip:SetOwner(b, "ANCHOR_TOP")
        local prof = GH.ProfName(b.pid)
        if b.craft then
            local c = GH.Prof.Resolve(b.id) or {}
            GameTooltip:SetText("Craft it now", 1, 1, 1)
            if not c.o then GameTooltip:AddLine("For a guildmate's item: open the trade first, press this, then click the item in the trade window.", 0.84, 0.77, 0.62, true) end
        else
            GameTooltip:SetText("Open your " .. prof .. " on this recipe", 1, 1, 1)
            GameTooltip:AddLine("Once you've claimed a request and the materials are in your bags, this turns into Craft.", 0.84, 0.77, 0.62, true)
        end
        GameTooltip:Show()
    end)
    d.profBtn:HookScript("OnLeave", function() GameTooltip:Hide() end)
    d.profBtn:Hide()
    -- officers (Crafting tab): start a raid prep target for this item
    d.prepBtn = S.Button(inner, 84, 18, "Raid target")
    d.prepBtn:SetPoint("TOPRIGHT", inner, "TOPRIGHT", -12, -32)
    d.prepBtn:SetScript("OnClick", function()
        local itemID = d.icon.itemID
        if not itemID or not GH.PrepPanel then return end
        SetTab("prep")
        GH.PrepPanel.Prefill(itemID)
    end)
    d.prepBtn:HookScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        GameTooltip:SetText("Make this a raid prep target", 1, 1, 1)
        GameTooltip:AddLine("Opens Raid prep with a new target for this item: set how many, then Add target.", 0.84, 0.77, 0.62, true)
        GameTooltip:Show()
    end)
    d.prepBtn:HookScript("OnLeave", function() GameTooltip:Hide() end)
    d.prepBtn:Hide()

    local cLabel = Label(inner, "Who can make it")
    cLabel:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", 0, -12)
    -- the crafter rows sit in a box that scrolls with the mouse wheel
    local crBox = CreateFrame("Frame", nil, inner)
    crBox:SetPoint("TOPLEFT", cLabel, "BOTTOMLEFT", 0, -4)
    crBox:SetPoint("RIGHT", inner, "RIGHT", -12, 0)
    crBox:SetHeight(CRAFTER_ROWS * LINE_H)
    crBox:EnableMouseWheel(true)
    crBox:SetScript("OnMouseWheel", function(_, delta)
        if (d.crMax or 0) <= 0 then return end
        d.crOff = math.max(0, math.min(d.crMax, (d.crOff or 0) - delta))
        PaintDetail()
    end)
    d.crSb = S.ScrollBar(crBox, function(off)
        d.crOff = off
        PaintDetail()
    end)
    d.crSb:SetPoint("TOPRIGHT", crBox, "TOPRIGHT", 0, 0)
    d.crSb:SetPoint("BOTTOMRIGHT", crBox, "BOTTOMRIGHT", 0, 0)
    d.crSb:Hide()
    d.crafters = {}
    for i = 1, CRAFTER_ROWS do
        local r = CreateFrame("Button", nil, crBox)
        r:SetHeight(LINE_H)
        r.hl = S.Tex(r, "BACKGROUND", T.cardHover)
        r.hl:SetAllPoints()
        r.hl:Hide()
        r:SetPoint("TOPLEFT", cLabel, "BOTTOMLEFT", 0, -4 - (i - 1) * LINE_H)
        r:SetPoint("RIGHT", inner, "RIGHT", -22, 0)
        r:EnableMouseWheel(true)
        r:SetScript("OnMouseWheel", function(_, delta) crBox:GetScript("OnMouseWheel")(crBox, delta) end)
        r.dot = r:CreateTexture(nil, "ARTWORK")
        r.dot:SetSize(7, 7)
        r.dot:SetPoint("LEFT", 2, 0)
        r.text = S.Text(r, 12, T.text)
        r.text:SetPoint("LEFT", r.dot, "RIGHT", 8, 0)
        r.right = S.Text(r, 11, SOFT, "RIGHT")
        r.right:SetPoint("RIGHT", -4, 0)
        r.wh = S.Button(r, 62, 18, "Whisper")
        r.wh:SetPoint("RIGHT")
        r.wh:SetScript("OnClick", function()
            local wt = r.data and WhisperTarget(r.data)
            if wt then Whisper(wt) end
        end)
        r.text:SetPoint("RIGHT", -68, 0)
        r.text:SetWordWrap(false)
        r:SetScript("OnEnter", CrafterTip)
        r:SetScript("OnLeave", CrafterLeave)
        r:SetScript("OnClick", function(s)
            local wt = s.data and WhisperTarget(s.data)
            if wt then Whisper(wt) end
        end)
        local hit = CreateFrame("Frame", nil, r)
        hit:SetSize(14, LINE_H)
        hit:SetPoint("LEFT", -2, 0)
        hit:EnableMouse(true)
        hit:SetScript("OnEnter", DotTip)
        hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
        hit:EnableMouseWheel(true)
        hit:SetScript("OnMouseWheel", function(_, delta) crBox:GetScript("OnMouseWheel")(crBox, delta) end)
        d.crafters[i] = r
    end
    d.cLabel = cLabel
    d.crBox = crBox
    d.src = S.Text(inner, 12, T.text)
    d.src:SetPoint("TOPLEFT", cLabel, "BOTTOMLEFT", 0, -6)
    d.src:SetPoint("RIGHT", inner, "RIGHT", -12, 0)
    d.src:SetHeight(CRAFTER_ROWS * LINE_H)
    d.src:SetJustifyV("TOP")
    d.src:SetSpacing(2)
    d.src:Hide()

    local rLabel = Label(inner, "Materials")
    d.rLabel = rLabel
    rLabel:SetPoint("TOPLEFT", cLabel, "BOTTOMLEFT", 0, -18 - CRAFTER_ROWS * LINE_H)
    -- your claimed request: reopen the materials pop-up (crafter's counts)
    d.mats = S.Button(inner, 104, 18, "Crafter's counts")
    d.mats:SetPoint("LEFT", rLabel, "RIGHT", 10, 0)
    d.mats:SetScript("OnClick", function() if state.req and GH.Mats then GH.Mats.Show(state.req) end end)
    d.mats:Hide()
    -- missing reagents: add them to your shopping list (searches the auction house)
    d.shop = S.Button(inner, 96, 18, "Shopping list")
    d.shop:SetPoint("LEFT", rLabel, "RIGHT", 10, 0)
    d.shop:SetScript("OnClick", function()
        if state.selected and GH.Mats and GH.Mats.ShopAdd then GH.Mats.ShopAdd(state.selected, state.make) end
    end)
    d.shop:HookScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        GameTooltip:SetText("Add what you are missing to your shopping list", 1, 1, 1)
        GameTooltip:AddLine("For the Make amount. At the auction house, click a line to search for it. /guildhall shop opens the list.", SOFT[1], SOFT[2], SOFT[3], true)
        GameTooltip:Show()
    end)
    d.shop:HookScript("OnLeave", function() GameTooltip:Hide() end)
    d.shop:Hide()
    local plus = S.Button(inner, 18, 18, "+")
    plus:SetPoint("RIGHT", inner, "RIGHT", -12, 0)
    plus:SetPoint("TOP", rLabel, "TOP", 0, 3)
    d.makeValue = S.Text(inner, 11, T.accent, "CENTER")
    d.makeValue:SetWidth(28)
    d.makeValue:SetPoint("RIGHT", plus, "LEFT", -2, 0)
    local minus = S.Button(inner, 18, 18, "-")
    minus:SetPoint("RIGHT", d.makeValue, "LEFT", -2, 0)
    d.makeLabel = S.Text(inner, 11, SOFT, "RIGHT")
    d.makeLabel:SetPoint("RIGHT", minus, "LEFT", -6, 0)
    d.plus, d.minus = plus, minus
    plus:SetScript("OnClick", function() state.make = math.min(99, state.make + 1); PaintDetail() end)
    minus:SetScript("OnClick", function() state.make = math.max(1, state.make - 1); PaintDetail() end)

    local field = S.Panel(inner, T.field)
    d.field = field
    field:SetPoint("TOPLEFT", rLabel, "BOTTOMLEFT", 0, -6)
    field:SetPoint("RIGHT", inner, "RIGHT", -12, 0)
    field:SetHeight(REAGENT_ROWS * LINE_H + 8)
    d.reagents = {}
    for i = 1, REAGENT_ROWS do
        local r = CreateFrame("Button", nil, field)
        r:SetHeight(LINE_H)
        r:SetPoint("TOPLEFT", 6, -4 - (i - 1) * LINE_H)
        r:SetPoint("RIGHT", field, "RIGHT", -8, 0)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(18, 18)
        r.icon:SetPoint("LEFT")
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.right = S.Text(r, 11, T.text, "RIGHT")
        r.right:SetPoint("RIGHT")
        r.text = S.Text(r, 12, T.text)
        r.text:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
        r.text:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
        r.text:SetWordWrap(false)
        r:SetScript("OnEnter", function(b) ItemTip(b, b.itemID) end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        d.reagents[i] = r
    end
    d.status = S.Text(inner, 11, T.text)
    d.status:SetPoint("TOPLEFT", field, "BOTTOMLEFT", 0, -6)
    d.status:SetPoint("RIGHT", field, "RIGHT", 0, 0)

    -- action strip (request / claim / mats ready / done)
    local strip = CreateFrame("Frame", nil, inner)
    strip:SetPoint("BOTTOMLEFT", 12, 10)
    strip:SetPoint("BOTTOMRIGHT", -12, 10)
    strip:SetHeight(24)
    S.Tex(strip, "BACKGROUND", T.line):SetPoint("TOPLEFT", strip, "TOPLEFT", 0, 8)
    d.btnA = S.Primary(S.Button(strip, 80, 22, ""))
    d.btnA.gold = true
    d.btnA:SetPoint("RIGHT")
    d.btnB = S.Button(strip, 80, 22, "")
    d.btnB:SetPoint("RIGHT", d.btnA, "LEFT", -6, 0)
    for _, b in ipairs({ d.btnA, d.btnB }) do
        b:SetScript("OnClick", function(s) if s.act then s.act() end end)
    end
    d.btnB:HookScript("OnEnter", function(s)
        if not s.tip then return end
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        GameTooltip:SetText(s.tip, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    d.btnB:HookScript("OnLeave", function() GameTooltip:Hide() end)
    -- new request: delivery dropdown (remembered), sits where btnB would
    d.newDl = S.Dropdown(strip, 124, 22, function() return { { "m", GH.Requests.DELIVERY.m }, { "t", GH.Requests.DELIVERY.t } } end, function() return GH.db.settings.delivery end,
        function(v) GH.db.settings.delivery = v end)
    d.newDl:SetPoint("RIGHT", d.btnA, "LEFT", -6, 0)
    d.newDl:HookScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        GameTooltip:SetText("How you want it delivered (remembered for next time).", 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    d.newDl:HookScript("OnLeave", function() GameTooltip:Hide() end)
    d.newDl:Hide()
    d.actText = S.Text(strip, 11, T.dim)
    d.actText:SetPoint("LEFT")
    d.actText:SetPoint("RIGHT", d.btnB, "LEFT", -8, 0)
    d.actText:SetWordWrap(false)

    BuildOptions()
    BuildAlts()
    BuildCrafter()
    if GH.HomePanel then frame.home = GH.HomePanel.Build(frame, HEAD_H + 1) end
    if GH.PrepPanel then frame.prep = GH.PrepPanel.Build(frame) end
    if GH.CalPanel then frame.cal = GH.CalPanel.Build(frame) end
    if GH.RaidInvite then frame.invite = GH.RaidInvite.Build(frame) end
    if GH.RosterPanel then frame.roster = GH.RosterPanel.Build(frame) end
    if GH.HistoryPanel then frame.history = GH.HistoryPanel.Build(frame) end
    if GH.BirthdayPanel then frame.birthdays = GH.BirthdayPanel.Build(frame) end
    if GH.RidePanel then frame.rides = GH.RidePanel.Build(frame) end
    if GH.BankPanel then frame.gbank = GH.BankPanel.Build(frame) end
    if GH.CraftsPanel then frame.mine = GH.CraftsPanel.Build(frame) end

    frame:SetScript("OnShow", function()
        local gn = GetGuildInfo("player")
        frame.guild:SetText(gn and ("<" .. gn .. ">") or "")
        if GH.NeedsRestart() and not frame.toldRestart then
            frame.toldRestart = true
            GH.Print("|cffff6060some new parts (like the Home page) are missing until you exit and restart World of Warcraft.|r")
        end
        if IsInGuild() and C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() end
        Rebuild()
    end)
    frame:SetScript("OnHide", function(f)
        GameTooltip:Hide()
        if not InCombatLockdown() then f:SetPropagateKeyboardInput(true) end
    end)
    -- Escape closes the window; every other key passes through to the game.
    -- (Setting key pass-through is blocked in combat, so it is only ever switched off
    -- for the Escape press itself, out of combat.)
    -- Key pass-through can only be set out of combat. Until it is set, the window does not
    -- listen to keys at all (a listening window without pass-through would eat movement keys).
    local function KeysOn()
        if frame.keysOn or InCombatLockdown() then return end
        frame:SetPropagateKeyboardInput(true)
        frame:EnableKeyboard(true)
        frame.keysOn = true
    end
    if InCombatLockdown() then
        local waiter = CreateFrame("Frame")
        waiter:RegisterEvent("PLAYER_REGEN_ENABLED")
        waiter:SetScript("OnEvent", function(w)
            w:UnregisterAllEvents()
            KeysOn()
        end)
    else
        KeysOn()
    end
    frame:SetScript("OnKeyDown", function(f, key)
        if InCombatLockdown() then return end
        if key == "ESCAPE" then
            f:SetPropagateKeyboardInput(false)
            f:Hide()
        else
            f:SetPropagateKeyboardInput(true)
        end
    end)
    frame:Hide()
    SetTab(state.tab)
end

--------------------------------------------------------------------------------
-- Refresh when data changes (batched)
--------------------------------------------------------------------------------
local refreshTimer
local function RefreshSoon()
    if not frame or not frame:IsShown() or refreshTimer then return end
    refreshTimer = C_Timer.NewTimer(0.3, function()
        refreshTimer = nil
        Rebuild()
    end)
end
GH.Listen("DATA", RefreshSoon)
GH.Listen("INDEX", RefreshSoon)
GH.Listen("NAMES", RefreshSoon)
GH.Listen("ROSTER", RefreshSoon)
GH.Listen("ALTS", RefreshSoon)
GH.Listen("ALTS", function() PaintOptions(); PaintAlts() end)
GH.Listen("REQUESTS", RefreshSoon)
GH.Listen("VERSIONS", function() if PaintOptions then PaintOptions() end end)
GH.On("BAG_UPDATE_DELAYED", function()
    if frame and frame:IsShown() and state.selected then PaintDetail() end
end)
-- the Craft button needs the profession window: repaint when it opens or closes
GH.Listen("PROFWIN", function()
    if frame and frame:IsShown() and state.selected then PaintDetail() end
end)

-- Shift-click an item while the search box has focus: search for it
if ChatEdit_InsertLink then
    hooksecurefunc("ChatEdit_InsertLink", function(link)
        if not frame or not frame:IsShown() or type(link) ~= "string" then return end
        local box = frame.search:HasFocus() and frame.search or (frame.home and frame.home.search:HasFocus() and frame.home.search)
        local name = box and link:match("%[(.-)%]")
        if name then box:SetText(name) end
    end)
end

--------------------------------------------------------------------------------
-- Open / close
--------------------------------------------------------------------------------
-- Minimap clicks: open on a tab, or close when already showing that tab
function W.ToggleTab(tab)
    if not GH.db then return end
    if not frame then Build() end
    if frame:IsShown() and state.tab == tab then
        frame:Hide()
        return
    end
    frame:Show()
    if state.tab ~= tab then SetTab(tab) end
end

function W.Toggle()
    if not GH.db then return end
    if not frame then Build() end
    if frame:IsShown() then frame:Hide(); return end
    -- always starts on Home
    if state.tab ~= "home" then SetTab("home") end
    frame:Show()
end

-- from Home: one request, one crafter, or one profession's crafters
function W.OpenRequest(id)
    local r = GH.Requests.Get(id)
    if not r then return end
    GH.db.settings.reqFilter = "all"
    W.Open(nil, "requests")
    frame.reqBtn:Refresh()
    state.selected, state.req, state.make = r.rc, r.id, r.n
    Rebuild()
end
function W.OpenCrafter(full)
    GH.db.settings.crProf = nil
    W.Open(nil, "crafters")
    state.crafter, state.f.crafters.spec = full, nil
    SetSearch(GH.Short(full))
    Paint()
end
function W.OpenCrafters(pid)
    GH.db.settings.crProf = pid
    if GH.db.settings.crFold then GH.db.settings.crFold[pid] = nil end
    W.Open(nil, "crafters")
    SetSearch("")
    state.crafter, state.f.crafters.spec = nil, nil
    Rebuild()
end

-- open on one profession's item types (from the profession window button)
function W.OpenProfession(pid)
    if not GH.db then return end
    if not frame then Build() end
    frame:Show()
    if state.tab ~= "craft" then SetTab("craft") end
    SetSearch("")
    I.Build()
    SetFilter(pid and profs[pid] and pid or nil)
end

-- open the Crafting tab on one recipe (Bank tab "Request a craft")
function W.OpenRecipe(recipeID, query)
    if not GH.db or not recipeID then return end
    if not frame then Build() end
    frame:Show()
    if state.tab ~= "craft" then SetTab("craft") end
    SetSearch("")
    SetFilter(nil)
    SetSearch(query or "")
    state.selected, state.req, state.make = recipeID, nil, 1
    state.pin, state.picked = recipeID, true
    Rebuild()
end

function W.Open(query, tab)
    if not GH.db then return end
    if not frame then Build() end
    frame:Show()
    if tab and tab ~= state.tab then SetTab(tab) end
    if query then
        if state.tab ~= "craft" then SetTab("craft") end
        -- the first match is picked by itself
        SetSearch("")
        SetFilter(nil)
        SetSearch(query)
    end
end
