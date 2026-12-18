-- Automated tests for QuestBang, run outside the game (Lua 5.1).
-- Usage: lua5.1 tests/run.lua   (from the repository root)

----------------------------------------------------------------------
-- Minimal WoW environment
----------------------------------------------------------------------
local frames = {}
local eventHandler

local function NewRegion()
    local r = { shown = true, points = {} }
    function r:Show() self.shown = true end
    function r:Hide() self.shown = false end
    function r:IsShown() return self.shown end
    function r:SetParent(p) self.parent = p end
    function r:SetFrameStrata(s) self.strata = s end
    function r:SetFrameLevel(l) self.level = l end
    function r:SetSize(w, h) self.width, self.height = w, h end
    function r:ClearAllPoints() self.points = {} end
    function r:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function r:SetAllPoints() end
    function r:SetTexture(t) self.texture = t end
    function r:EnableMouse() end
    function r:RegisterEvent() end
    function r:SetScript(name, fn)
        if name == "OnEvent" then eventHandler = fn end
    end
    function r:CreateTexture() return NewRegion() end
    return r
end

CreateFrame = function()
    local f = NewRegion()
    frames[#frames + 1] = f
    return f
end

local timers = {}
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
local function FlushTimers()
    while #timers > 0 do
        local q = timers; timers = {}
        for _, fn in ipairs(q) do fn() end
    end
end

wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
tremove = table.remove
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
strsplit = function(sep, s)
    local out = {}
    for part in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do out[#out + 1] = part end
    return unpack(out)
end
SlashCmdList = {}
local clientLocale = "enUS"
GetLocale = function() return clientLocale end

local printed = {}
print = function(msg) printed[#printed + 1] = tostring(msg) end

-- Units -------------------------------------------------------------
local secretGUID = {}
issecretvalue = function(v) return v == secretGUID end

local units = {}
local function Creature(npcId, name)
    return { guid = "Creature-0-1-0-1-" .. npcId .. "-0000ABCD", name = name }
end
UnitGUID = function(u) return units[u] and units[u].guid end
UnitName = function(u) return units[u] and units[u].name end
UnitIsDead = function(u) return units[u] and units[u].dead or false end
UnitIsPlayer = function(u) return units[u] and units[u].player or false end

-- Nameplates ---------------------------------------------------------
local plates = {}
local function NewPlate(unit)
    local p = NewRegion()
    p.namePlateUnitToken = unit
    p.UnitFrame = { healthBar = NewRegion() }
    p.UnitFrame.healthBar.IsVisible = function(self) return self.shown end
    function p:GetFrameStrata() return "BACKGROUND" end
    function p:GetFrameLevel() return 5 end
    function p:IsForbidden() return false end
    return p
end
C_NamePlate = {
    GetNamePlateForUnit = function(u) return plates[u] end,
    GetNamePlates = function()
        local list = {}
        for _, p in pairs(plates) do list[#list + 1] = p end
        return list
    end,
}

-- Quest log ----------------------------------------------------------
local questLog = {}  -- { {questID=, isHeader=, objectives={...}} }
C_QuestLog = {
    GetNumQuestLogEntries = function() return #questLog end,
    GetInfo = function(i) return questLog[i] end,
    GetQuestObjectives = function(id)
        for _, q in ipairs(questLog) do
            if q.questID == id then return q.objectives end
        end
    end,
}

-- Questie ------------------------------------------------------------
local questieMobs = {}  -- [npcId] = true
local questieUpdateCallbacks = {}
Questie = {
    API = {
        isReady = true,
        GetQuestObjectiveIconForUnit = function(guid)
            local npcId = select(6, strsplit("-", guid))
            return questieMobs[npcId] and "Interface\\Icons\\sword" or nil
        end,
        RegisterOnReady = function(fn) fn() end,
        RegisterForQuestUpdates = function(fn) questieUpdateCallbacks[#questieUpdateCallbacks + 1] = fn end,
    },
}

-- Clock and loot window -------------------------------------------
local clock = 1000
GetTime = function() return clock end
local lootSlots = {}  -- { {guid1, qty1, ...}, ... }
GetNumLootItems = function() return #lootSlots end
GetLootSourceInfo = function(slot) return unpack(lootSlots[slot] or {}) end

-- Unit tooltip data (C_TooltipInfo) -----------------------------------
Enum = { TooltipDataLineType = { QuestObjective = 8, QuestPlayer = 18 } }
local tooltipData = {}  -- [unit] = { lines = { ... } }
C_TooltipInfo = { GetUnit = function(u) return tooltipData[u] end }

----------------------------------------------------------------------
-- Load the addon
----------------------------------------------------------------------
-- The real Data.lua must load; the tests use a small database of their own.
local realNs = {}
assert(loadfile("Data.lua"))("QuestBang", realNs)
assert(type(realNs.Data) == "table" and realNs.Data[4293] and realNs.Data[5082], "Data.lua did not load")
local itemNames = {}  -- [itemID] = name, as GetItemInfo returns it once cached
GetItemInfo = function(id) return itemNames[id] end
local testNs = { Data = {
    [4293] = { i = { [12230] = { 7086, 7092, 14345 } } },          -- A Sample of Slime...
    [601] = { k = { 9001 }, i = { [5001] = { 9002 } }, u = { 9003 } },
} }
assert(loadfile("Core.lua"))("QuestBang", testNs)
assert(eventHandler, "Core.lua did not register an OnEvent handler")
local function Fire(event, ...) eventHandler(nil, event, ...) end
Fire("ADDON_LOADED", "QuestBang")
assert(QuestBangDB, "QuestBangDB was not created")

local function Slash(text) SlashCmdList.QUESTBANG(text) end

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------
local failures, total = 0, 0
local function Check(name, got, expected)
    total = total + 1
    if got ~= expected then
        failures = failures + 1
        io.write("::error::" .. name .. "\n  expected: " .. tostring(expected) .. "\n  got:      " .. tostring(got) .. "\n")
    else
        io.write("ok  " .. name .. "\n")
    end
end

--- Returns the visible icon on the unit's plate, if any.
local function IconOn(unit)
    local plate = plates[unit]
    for _, f in ipairs(frames) do
        if f.parent == plate and plate ~= nil and f.shown and f.texture == nil and f.width then
            return f
        end
    end
end
local function Marked(unit) return IconOn(unit) ~= nil end

local function AddPlate(unit, data)
    units[unit] = data
    plates[unit] = NewPlate(unit)
    Fire("NAME_PLATE_UNIT_ADDED", unit)
end
local function RemovePlate(unit)
    Fire("NAME_PLATE_UNIT_REMOVED", unit)
    plates[unit] = nil
    units[unit] = nil
end
local function QuestLogChanged()
    Fire("QUEST_LOG_UPDATE")
    FlushTimers()
end

----------------------------------------------------------------------
-- Tests
----------------------------------------------------------------------
Fire("PLAYER_ENTERING_WORLD")
FlushTimers()

-- Quest log: kill objective (Spanish client text)
questLog = {
    { questID = 0, isHeader = true, title = "Vega de Tuercespina" },
    { questID = 101, isHeader = false, objectives = {
        { text = "Gorila del Valle Velo de Espinas asesinado: 3/10", type = "monster", finished = false },
        { text = "Colmillo de gorila: 0/5", type = "item", finished = false },
    } },
}
QuestLogChanged()

AddPlate("nameplate1", Creature("1108", "Gorila del Valle Velo de Espinas"))
Check("kill objective in quest log marks the mob", Marked("nameplate1"), true)

AddPlate("nameplate2", Creature("2000", "Pantera"))
Check("mob not in any quest has no mark", Marked("nameplate2"), false)

local icon = IconOn("nameplate1")
Check("icon is anchored RIGHT of the icon to LEFT of the health bar", icon.points[1][1], "RIGHT")
Check("icon anchor target is the health bar", icon.points[1][2], plates.nameplate1.UnitFrame.healthBar)
Check("icon uses the default size", icon.width, 18)

-- Name matching is case-insensitive
AddPlate("nameplate3", Creature("1109", "gorila del valle velo de espinas"))
Check("name match ignores case", Marked("nameplate3"), true)
RemovePlate("nameplate3")

-- Objective finished -> mark disappears after the quest log updates
questLog[2].objectives[1].finished = true
QuestLogChanged()
Check("finished objective removes the mark", Marked("nameplate1"), false)

-- Questie knows a drop mob
questieMobs["2000"] = true
for _, fn in ipairs(questieUpdateCallbacks) do fn(101, 2, 1) end
FlushTimers()
Check("Questie objective (item drop) marks the mob", Marked("nameplate2"), true)

Slash("questie off")
Check("/qb questie off stops using Questie", Marked("nameplate2"), false)
Slash("questie on")
Check("/qb questie on uses Questie again", Marked("nameplate2"), true)
questieMobs["2000"] = nil
QuestLogChanged()
Check("Questie no longer listing the mob removes the mark", Marked("nameplate2"), false)

-- Questie not ready yet -> no errors, no mark
Questie.API.isReady = false
questieMobs["2000"] = true
QuestLogChanged()
Check("Questie not ready is ignored", Marked("nameplate2"), false)
Questie.API.isReady = true
questieMobs["2000"] = nil

-- Manual list with the target
units.target = units.nameplate2
Slash("add")
Check("/qb add marks the target", Marked("nameplate2"), true)
Check("/qb add stores the mob by npcId", QuestBangDB.manual["2000"], "Pantera")
Slash("remove")
Check("/qb remove unmarks the target", Marked("nameplate2"), false)
Slash("add")
Slash("clear")
Check("/qb clear empties the manual list", next(QuestBangDB.manual), nil)
units.target = nil

-- /qb add without a target doesn't crash and stores nothing
printed = {}
Slash("add")
Check("/qb add without target stores nothing", next(QuestBangDB.manual), nil)
Check("/qb add without target explains why", (printed[1] or ""):find("target a mob", 1, true) ~= nil, true)

-- Dead mobs and players are never marked
units.target = units.nameplate2
Slash("add")
units.target = nil
units.nameplate2.dead = true
QuestLogChanged()
Check("dead mob has no mark", Marked("nameplate2"), false)
units.nameplate2.dead = false
QuestLogChanged()
Check("mark comes back when the mob is alive", Marked("nameplate2"), true)

AddPlate("nameplate4", { guid = "Player-1-0000AAAA", name = "Kirtas", player = true })
Check("players are never marked", Marked("nameplate4"), false)
RemovePlate("nameplate4")

-- Secret GUIDs (instances) are skipped without errors
AddPlate("nameplate5", { guid = secretGUID, name = "Secreto" })
Check("secret GUID is skipped", Marked("nameplate5"), false)
RemovePlate("nameplate5")

-- Plate removed -> icon hidden and reused
local used = IconOn("nameplate2")
RemovePlate("nameplate2")
Check("removing the plate hides the icon", used.shown, false)
AddPlate("nameplate6", Creature("2000", "Pantera"))
Check("icon frames are reused", IconOn("nameplate6"), used)

-- Health bar hidden by another addon -> anchor to the plate
plates.nameplate6.UnitFrame.healthBar.shown = false
QuestLogChanged()
Check("hidden health bar anchors to the plate", IconOn("nameplate6").points[1][2], plates.nameplate6)

-- Size and position, with limits
Slash("size 30")
Check("/qb size changes the icon", IconOn("nameplate6").width, 30)
Slash("size 999")
Check("/qb size is clamped", QuestBangDB.size, 64)
Slash("x -10")
Check("/qb x moves the icon", IconOn("nameplate6").points[1][4], -10)
Slash("reset")
Check("/qb reset restores the size", QuestBangDB.size, 18)
Check("/qb reset restores x", QuestBangDB.x, -2)

-- On / off
Slash("off")
Check("/qb off hides every mark", Marked("nameplate6"), false)
Slash("on")
Check("/qb on shows them again", Marked("nameplate6"), true)

-- Test mode marks every creature
AddPlate("nameplate7", Creature("3000", "Lobo"))
Check("normal mob unmarked before test mode", Marked("nameplate7"), false)
Slash("test")
Check("/qb test marks every creature", Marked("nameplate7"), true)
Slash("test")
Check("/qb test again goes back to normal", Marked("nameplate7"), false)

-- /qb why explains the reason
units.target = units.nameplate6
printed = {}
Slash("why")
Check("/qb why names the reason", (printed[1] or ""):find("manual list", 1, true) ~= nil, true)
units.target = nil

AddPlate("nameplate8", Creature("5462", "Sea Spray"))
AddPlate("nameplate9", Creature("14639", "Zapped Deep Strider"))
Check("mob unknown to every source has no mark", Marked("nameplate8"), false)

-- A mob that turns into another one (its GUID changes) is checked again
units.target = Creature("5360", "Deep Strider")
Slash("add")
units.target = nil
units.nameplate8 = Creature("5360", "Deep Strider")
Fire("UNIT_NAME_UPDATE", "nameplate8")
Check("transformed mob is checked again on UNIT_NAME_UPDATE", Marked("nameplate8"), true)
units.nameplate8 = Creature("5462", "Sea Spray")
Fire("UNIT_NAME_UPDATE", "nameplate8")
Check("and loses the mark when it turns back", Marked("nameplate8"), false)
QuestBangDB.manual["5360"] = nil

-- Game tooltip quest lines (by line type, not text)
tooltipData.nameplate8 = { lines = {
    { type = 0, leftText = "Rocío marino" },
    { type = 8, leftText = " - Núcleo de elemental de agua: 3/10", completed = false },
} }
QuestLogChanged()
Check("unfinished quest line in the unit tooltip marks the mob", Marked("nameplate8"), true)
tooltipData.nameplate8.lines[2].completed = true
QuestLogChanged()
Check("finished quest line in the unit tooltip does not mark", Marked("nameplate8"), false)
UnitName = function(u)
    if u == "player" then return "Yo" end
    return units[u] and units[u].name
end
tooltipData.nameplate8.lines = {
    { type = 18, leftText = "Compañero" },
    { type = 8, leftText = " - Núcleo de elemental de agua: 3/10", completed = false },
}
QuestLogChanged()
Check("a party member's quest line does not mark", Marked("nameplate8"), false)
tooltipData.nameplate8 = nil
QuestLogChanged()

-- Tooltip lines without `completed`: the "3/10" in the text says it
tooltipData.nameplate8 = { lines = {
    { type = 8, leftText = " - Núcleo de elemental de agua: 3/10" },
} }
QuestLogChanged()
Check("tooltip line without completed and 3/10 marks the mob", Marked("nameplate8"), true)
tooltipData.nameplate8.lines[1].leftText = " - Núcleo de elemental de agua: 10/10"
QuestLogChanged()
Check("tooltip line without completed and 10/10 does not mark", Marked("nameplate8"), false)
tooltipData.nameplate8 = nil
QuestLogChanged()

-- Where the ! goes: nameplate (default), target frame, or both
UnitExists = function(u) return units[u] ~= nil end
TargetFrame = NewRegion()
function TargetFrame:GetFrameStrata() return "LOW" end
function TargetFrame:GetFrameLevel() return 3 end
TargetFrame.HealthBar = NewRegion()
TargetFrame.HealthBar.IsVisible = function(self) return self.shown end
local function TargetMarked()
    for _, f in ipairs(frames) do
        if f.parent == TargetFrame and f.shown and f.width then return f end
    end
end

units.target = units.nameplate6 -- Pantera: in the manual list
Fire("PLAYER_TARGET_CHANGED")
Check("default: ! on the target frame too", TargetMarked() ~= nil, true)
Check("default: ! on the nameplate", Marked("nameplate6"), true)
Check("default setting is both", QuestBangDB.show, "both")

-- Nameplates turned off: the target frame still shows the !
local savedPlate = plates.nameplate6
RemovePlate("nameplate6")
units.target = Creature("2000", "Pantera")
Fire("PLAYER_TARGET_CHANGED")
Check("with no nameplate the target frame still has the !", TargetMarked() ~= nil, true)
AddPlate("nameplate6", Creature("2000", "Pantera"))
units.target = units.nameplate6
Fire("PLAYER_TARGET_CHANGED")

Slash("show target")
Check("/qb show target: ! on the target frame", TargetMarked() ~= nil, true)
Check("/qb show target: no ! on the nameplates", Marked("nameplate6"), false)
Check("target ! is left of the target health bar", TargetMarked().points[1][2], TargetFrame.HealthBar)
Check("/qb show target is saved", QuestBangDB.show, "target")

Slash("show ambos")
Check("/qb show ambos (Spanish word): target frame", TargetMarked() ~= nil, true)
Check("/qb show ambos (Spanish word): nameplate", Marked("nameplate6"), true)

Slash("tx 12")
Check("/qb tx moves the target ! only", TargetMarked().points[1][4], 12)
Check("/qb tx leaves the nameplate ! where it was", IconOn("nameplate6").points[1][4], QuestBangDB.x)

units.target = Creature("3000", "Lobo") -- not a quest mob
Fire("PLAYER_TARGET_CHANGED")
Check("non-quest target has no ! on the target frame", TargetMarked() ~= nil, false)

units.target = units.nameplate6
Fire("PLAYER_TARGET_CHANGED")
units.nameplate6.dead = true
Fire("UNIT_HEALTH", "target")
Check("target dies: its ! goes away", TargetMarked() ~= nil, false)
units.nameplate6.dead = false
Fire("UNIT_HEALTH", "target")
Check("UNIT_HEALTH of another unit is ignored without errors", pcall(Fire, "UNIT_HEALTH", "nameplate6"), true)

units.target = nil
Fire("PLAYER_TARGET_CHANGED")
Check("no target: no ! on the target frame", TargetMarked() ~= nil, false)

Slash("show nameplate")
units.target = units.nameplate6
Fire("PLAYER_TARGET_CHANGED")
Check("/qb show nameplate: back to nameplates only", TargetMarked() ~= nil, false)
Check("/qb show nameplate: nameplate ! is back", Marked("nameplate6"), true)
Slash("show loquesea")
Check("unknown /qb show value keeps the setting", QuestBangDB.show, "nameplate")
Slash("reset")
Check("/qb reset restores the target position", QuestBangDB.targetX, -2)
units.target = nil
Slash("show both")

----------------------------------------------------------------------
-- 1.3.0: names with plurals (English and Spanish), learning, /qb quests
----------------------------------------------------------------------

-- Threat of the Winterfall: the objective says "Pathfinders", the mob is "Pathfinder"
questLog = {
    { questID = 5082, isHeader = false, title = "Threat of the Winterfall", objectives = {
        { text = "Winterfall Pathfinders slain: 0/8", type = "monster", finished = false, numFulfilled = 0, numRequired = 8 },
        { text = "Winterfall Den Watchers slain: 2/8", type = "monster", finished = false, numFulfilled = 2, numRequired = 8 },
        { text = "Winterfall Totemics slain: 8/8", type = "monster", finished = true, numFulfilled = 8, numRequired = 8 },
    } },
}
QuestLogChanged()
AddPlate("nameplate20", Creature("7442", "Winterfall Pathfinder"))
AddPlate("nameplate21", Creature("7440", "Winterfall Den Watcher"))
AddPlate("nameplate22", Creature("7441", "Winterfall Totemic"))
AddPlate("nameplate23", Creature("7439", "Winterfall Shaman"))
Check("English plural objective marks the mob (Pathfinders)", Marked("nameplate20"), true)
Check("English plural objective marks the mob (Den Watchers)", Marked("nameplate21"), true)
Check("finished objective does not mark (Totemics 8/8)", Marked("nameplate22"), false)
Check("another mob of the same family is not marked", Marked("nameplate23"), false)

-- The same quest on a Spanish client: plurals in the middle of the name and accents
questLog = {
    { questID = 5082, isHeader = false, title = "La amenaza de los Fauces de Invierno", objectives = {
        { text = "Rastreadores Fauces de Invierno asesinados: 0/8", type = "monster", finished = false, numFulfilled = 0, numRequired = 8 },
        { text = "Vigías de cubil Fauces de Invierno asesinados: 0/8", type = "monster", finished = false, numFulfilled = 0, numRequired = 8 },
        { text = "Dragones Negros muertos: 1/4", type = "monster", finished = false, numFulfilled = 1, numRequired = 4 },
        { text = "Lobos grises asesinados: 0/5", type = "monster", finished = false, numFulfilled = 0, numRequired = 5 },
    } },
}
units.nameplate20.name = "Rastreador Fauces de Invierno"
units.nameplate21.name = "Vigía de cubil Fauces de Invierno"
units.nameplate22.name = "Dragón Negro"
units.nameplate23.name = "Chamán Fauces de Invierno"
QuestLogChanged()
Check("Spanish plural objective marks the mob (Rastreadores)", Marked("nameplate20"), true)
Check("Spanish plural with accents marks the mob (Vigías de cubil)", Marked("nameplate21"), true)
Check("accent dropped in the plural still matches (Dragón -> Dragones)", Marked("nameplate22"), true)
Check("Spanish: another mob of the family is not marked", Marked("nameplate23"), false)
units.nameplate23.name = "Lobo gris"
Fire("UNIT_NAME_UPDATE", "nameplate23")
Check("Spanish plural of every word matches (Lobo gris -> Lobos grises)", Marked("nameplate23"), true)

-- English irregular plurals
questLog = {
    { questID = 300, isHeader = false, title = "Wolves", objectives = {
        { text = "Gray Wolves slain: 0/5", type = "monster", finished = false, numFulfilled = 0, numRequired = 5 },
        { text = "Vile Harpies slain: 0/5", type = "monster", finished = false, numFulfilled = 0, numRequired = 5 },
    } },
}
units.nameplate20.name = "Gray Wolf"
units.nameplate21.name = "Vile Harpy"
QuestLogChanged()
Check("English plural Wolf -> Wolves", Marked("nameplate20"), true)
Check("English plural Harpy -> Harpies", Marked("nameplate21"), true)
for _, u in ipairs({ "nameplate20", "nameplate21", "nameplate22", "nameplate23" }) do RemovePlate(u) end

-- A kill line the game hasn't named yet is read again when a nameplate appears
questLog = {
    { questID = 400, isHeader = false, title = "Unnamed", objectives = {
        { text = " slain: 0/8", type = "monster", finished = false, numFulfilled = 0, numRequired = 8 },
    } },
}
QuestLogChanged()
questLog[1].objectives[1].text = "Ice Thistle Yetis slain: 0/8"
AddPlate("nameplate24", Creature("7457", "Ice Thistle Yeti"))
FlushTimers()
Check("unnamed kill line is read again when a nameplate appears", Marked("nameplate24"), true)
RemovePlate("nameplate24")

-- Learning from kills: an objective whose text doesn't name the mob
questLog = {
    { questID = 500, isHeader = false, title = "Furbolg Menace", objectives = {
        { text = "Furbolgs of any kind slain: 0/15", type = "monster", finished = false, numFulfilled = 0, numRequired = 15 },
        { text = "Winterfall Spirit Beads: 0/6", type = "item", finished = false, numFulfilled = 0, numRequired = 6 },
    } },
}
QuestLogChanged()
AddPlate("nameplate25", Creature("7438", "Winterfall Ursa"))
Check("objective that doesn't name the mob: no mark yet", Marked("nameplate25"), false)
clock = clock + 10
units.nameplate25.dead = true
Fire("UNIT_HEALTH", "nameplate25")
RemovePlate("nameplate25")
clock = clock + 1
questLog[1].objectives[1].numFulfilled = 1
questLog[1].objectives[1].text = "Furbolgs of any kind slain: 1/15"
QuestLogChanged()
Check("the kill that made the objective go up is learned", QuestBangDB.learned["7438"] ~= nil, true)
Check("the learned mob keeps its name", QuestBangDB.learned["7438"].name, "Winterfall Ursa")
AddPlate("nameplate26", Creature("7438", "Winterfall Ursa"))
Check("another mob of the learned kind is marked", Marked("nameplate26"), true)
units.nameplate26.name = "Úrsido Fauces de Invierno"
Fire("UNIT_NAME_UPDATE", "nameplate26")
Check("learned mobs are kept by NPC id (any language)", Marked("nameplate26"), true)

-- Two kinds die at once: nothing is learned (no guessing)
clock = clock + 10
units.a1 = Creature("7001", "Mob A"); units.a1.dead = true
units.a2 = Creature("7002", "Mob B"); units.a2.dead = true
AddPlate("nameplate27", units.a1); units.nameplate27.dead = true; RemovePlate("nameplate27")
AddPlate("nameplate28", units.a2); units.nameplate28.dead = true; RemovePlate("nameplate28")
clock = clock + 1
questLog[1].objectives[1].numFulfilled = 2
QuestLogChanged()
Check("two kinds of mob died: nothing is learned", QuestBangDB.learned["7001"] == nil and QuestBangDB.learned["7002"] == nil, true)

-- Old deaths don't count
clock = clock + 30
questLog[1].objectives[1].numFulfilled = 3
QuestLogChanged()
Check("an objective going up long after a death learns nothing", QuestBangDB.learned["7001"] == nil, true)

-- Learning from loot: item objective goes up after looting a corpse
AddPlate("nameplate29", Creature("7439", "Winterfall Shaman"))
Check("item-drop mob unknown: no mark", Marked("nameplate29"), false)
lootSlots = { { "Creature-0-1-0-1-7439-0000BEEF", 1 } }
Fire("LOOT_OPENED")
questLog[1].objectives[2].numFulfilled = 1
QuestLogChanged()
Fire("LOOT_CLOSED")
lootSlots = {}
Check("the looted mob is learned for the item objective", Marked("nameplate29"), true)
clock = clock + 30
questLog[1].objectives[2].numFulfilled = 2
QuestLogChanged()
Check("items from elsewhere long after looting learn nothing new", QuestBangDB.learned["7439"] ~= nil, true)

-- Objective done: the learned mob loses the !
questLog[1].objectives[2].finished = true
questLog[1].objectives[2].numFulfilled = 6
QuestLogChanged()
Check("finished item objective removes the learned mark", Marked("nameplate29"), false)
questLog[1].objectives[1].numFulfilled = 15
QuestLogChanged()
Check("finished kill objective removes the learned mark (6/6, 15/15)", Marked("nameplate26"), false)

-- /qb quests and /qb learned
questLog[1].objectives[1].numFulfilled = 3
questLog[1].objectives[1].finished = false
QuestLogChanged()
printed = {}
Slash("quests")
local out = table.concat(printed, "\n")
Check("/qb quests lists the quest", out:find("Furbolg Menace", 1, true) ~= nil, true)
Check("/qb quests lists its kill line", out:find("[kill] Furbolgs of any kind slain", 1, true) ~= nil, true)
printed = {}
Slash("learned")
out = table.concat(printed, "\n")
Check("/qb learned lists the learned mobs", out:find("Winterfall Ursa", 1, true) ~= nil, true)
Slash("learned clear")
Check("/qb learned clear forgets them", next(QuestBangDB.learned), nil)
Check("forgotten mobs lose the !", Marked("nameplate26"), false)

-- /qb why mentions the learned source
units.target = units.nameplate26
Slash("add")
printed = {}
Slash("why")
Check("/qb why shows the learned column", (printed[2] or ""):find("learned", 1, true) ~= nil, true)
Slash("remove")
units.target = nil
RemovePlate("nameplate26"); RemovePlate("nameplate29")
questLog = {}
QuestLogChanged()

----------------------------------------------------------------------
-- 1.4.0: built-in quest database (by ids, any language)
----------------------------------------------------------------------
Check("the real database knows A Sample of Slime's oozes", realNs.Data[4293].i[12230][2], 7092)

-- A Sample of Slime...: the oozes drop Felwood Slime Samples, which are not an objective
questLog = {
    { questID = 4293, isHeader = false, title = "A Sample of Slime...", objectives = {
        { text = "Corrupted Felwood Sample: 0/5", type = "item", finished = false, numFulfilled = 0, numRequired = 5 },
    } },
}
QuestLogChanged()
AddPlate("nameplate30", Creature("7092", "Tainted Ooze"))
AddPlate("nameplate31", Creature("7093", "Vile Ooze"))
Check("database: Tainted Ooze is marked for A Sample of Slime", Marked("nameplate30"), true)
Check("database: an ooze not in the quest is not marked", Marked("nameplate31"), false)
units.nameplate30.name = "Moco corrupto"
Fire("UNIT_NAME_UPDATE", "nameplate30")
Check("database: same with a Spanish client (by NPC id)", Marked("nameplate30"), true)
units.target = units.nameplate30
printed = {}
Slash("why")
Check("/qb why says it comes from the quest database", (printed[1] or ""):find("quest database", 1, true) ~= nil, true)
units.target = nil
questLog[1].objectives[1].numFulfilled = 5
questLog[1].objectives[1].finished = true
QuestLogChanged()
Check("database: quest complete, no more !", Marked("nameplate30"), false)
questLog = {}
QuestLogChanged()
Check("database: quest not in the log, no !", Marked("nameplate30"), false)

-- Per objective: kill line, item line, use-on mob
questLog = {
    { questID = 601, isHeader = false, title = "Brutes", objectives = {
        { text = "Gnoll Brutes slain: 0/5", type = "monster", finished = false, numFulfilled = 0, numRequired = 5 },
        { text = "Brute Ear: 0/3", type = "item", finished = false, numFulfilled = 0, numRequired = 3 },
    } },
}
itemNames[5001] = "Brute Ear"
QuestLogChanged()
AddPlate("nameplate32", Creature("9001", "Gnoll Brute"))
AddPlate("nameplate33", Creature("9002", "Gnoll Earbiter"))
AddPlate("nameplate34", Creature("9003", "Wounded Gnoll"))
Check("database: kill mob marked", Marked("nameplate32"), true)
Check("database: item dropper marked", Marked("nameplate33"), true)
Check("database: mob to use an item on marked", Marked("nameplate34"), true)
questLog[1].objectives[1].numFulfilled = 5
questLog[1].objectives[1].finished = true
QuestLogChanged()
Check("database: kill line done -> that mob loses the !", Marked("nameplate32"), false)
Check("database: the item dropper keeps it", Marked("nameplate33"), true)
itemNames[5001] = nil
QuestLogChanged()
Check("database: item name not loaded yet -> marked while the quest is open", Marked("nameplate33"), true)
itemNames[5001] = "Brute Ear"
questLog[1].objectives[2].numFulfilled = 3
questLog[1].objectives[2].finished = true
QuestLogChanged()
Check("database: everything done -> no !", Marked("nameplate33") or Marked("nameplate34"), false)
Slash("questie off")
questLog[1].objectives[2].finished = false
questLog[1].objectives[2].numFulfilled = 1
QuestLogChanged()
Check("database works without Questie", Marked("nameplate33"), true)
Slash("questie on")
for _, u in ipairs({ "nameplate30", "nameplate31", "nameplate32", "nameplate33", "nameplate34" }) do RemovePlate(u) end

-- Learning: an item made by using a quest item on a corpse (no loot window)
questLog = {
    { questID = 4512, isHeader = false, title = "A Little Slime Goes a Long Way", objectives = {
        { text = "Filled Tainted Ooze Jar: 0/6", type = "item", finished = false, numFulfilled = 0, numRequired = 6 },
    } },
}
QuestLogChanged()
clock = clock + 30
units.target = Creature("7092", "Tainted Ooze")
units.target.dead = true
questLog[1].objectives[1].numFulfilled = 1
QuestLogChanged()
Check("learning: item from using a jar on the targeted corpse", QuestBangDB.learned["7092"] ~= nil, true)
units.target = nil
Slash("learned clear")
questLog = {}
QuestLogChanged()

-- Errors are caught, told once with the addon's name, and kept for /qb errors
local brokenUnit = "nameplate10"
local realGetPlate = C_NamePlate.GetNamePlateForUnit
C_NamePlate.GetNamePlateForUnit = function(u)
    if u == brokenUnit then error("boom from a test") end
    return realGetPlate(u)
end
printed = {}
units[brokenUnit] = Creature("4000", "Roto")
local ok = pcall(Fire, "NAME_PLATE_UNIT_ADDED", brokenUnit)
Check("an error inside an event does not escape to the game", ok, true)
Check("the error is told in chat with the addon's name",
    (printed[1] or ""):find("QuestBang", 1, true) ~= nil and (printed[1] or ""):find("boom from a test", 1, true) ~= nil, true)
Check("the error is saved for /qb errors", (QuestBangDB.errors[1] or {}).message ~= nil
    and QuestBangDB.errors[1].message:find("boom from a test", 1, true) ~= nil, true)
Check("the saved error carries the version", QuestBangDB.errors[1].version ~= nil, true)
printed = {}
Fire("NAME_PLATE_UNIT_ADDED", brokenUnit)
Check("the same error is not told twice", #printed, 0)
Check("other units keep working after an error", Marked("nameplate6"), true)
QuestLogChanged()
Check("a refresh with a broken unit still updates the others", Marked("nameplate6"), true)

printed = {}
Slash("errors")
Check("/qb errors lists the caught errors", (printed[2] or ""):find("boom from a test", 1, true) ~= nil, true)
Slash("errors clear")
Check("/qb errors clear empties the list", #QuestBangDB.errors, 0)
printed = {}
Slash("errors")
Check("/qb errors with none says so", (printed[1] or ""):find("no errors", 1, true) ~= nil, true)

-- A broken slash command does not escape either
local okSlash = pcall(Slash, "size abc")
Check("slash commands run protected", okSlash, true)

-- Too many errors: the addon pauses itself instead of flooding the chat
for _ = 1, 30 do Fire("NAME_PLATE_UNIT_ADDED", brokenUnit) end
QuestLogChanged()
Check("after too many errors the ! is paused", Marked("nameplate6"), false)
C_NamePlate.GetNamePlateForUnit = realGetPlate
units[brokenUnit] = nil

-- Unknown command prints help
printed = {}
Slash("loquesea")
Check("unknown command prints the help", (printed[1] or ""):find("commands", 1, true) ~= nil, true)

-- Upgrade from 1.2.0: "nameplate" was the default, now both (unless chosen)
QuestBangDB.show, QuestBangDB.showChosen = "nameplate", nil
QuestBangDB.usePolestar = true
assert(loadfile("Core.lua"))("QuestBang", {})
Fire("ADDON_LOADED", "QuestBang")
Check("upgrade: the default nameplate setting becomes both", QuestBangDB.show, "both")
Check("upgrade: the old Polestar setting is removed", QuestBangDB.usePolestar, nil)
QuestBangDB.show, QuestBangDB.showChosen = "nameplate", true
assert(loadfile("Core.lua"))("QuestBang", {})
Fire("ADDON_LOADED", "QuestBang")
Check("upgrade: a chosen setting is kept", QuestBangDB.show, "nameplate")

-- Spanish client gets Spanish messages
clientLocale = "esES"
assert(loadfile("Core.lua"))("QuestBang", {})
Fire("ADDON_LOADED", "QuestBang")
printed = {}
Slash("loquesea")
Check("esES client prints the help in Spanish", (printed[1] or ""):find("comandos", 1, true) ~= nil, true)

-- With the real Data.lua: Tainted Ooze for A Sample of Slime..., Winterfall for Threat of the Winterfall
assert(loadfile("Core.lua"))("QuestBang", realNs)
Fire("ADDON_LOADED", "QuestBang")
questLog = {
    { questID = 4293, isHeader = false, title = "A Sample of Slime...", objectives = {
        { text = "Muestra corrupta de Frondavil: 0/5", type = "item", finished = false, numFulfilled = 0, numRequired = 5 },
    } },
    { questID = 5082, isHeader = false, title = "Threat of the Winterfall", objectives = {
        { text = " slain: 0/8", type = "monster", finished = false, numFulfilled = 0, numRequired = 8 },
    } },
}
Fire("PLAYER_ENTERING_WORLD")
FlushTimers()
AddPlate("nameplate40", Creature("7092", "Moco corrupto"))
AddPlate("nameplate41", Creature("7442", "Rastreador Fauces de Invierno"))
AddPlate("nameplate42", Creature("7439", "Chamán Fauces de Invierno"))
FlushTimers()
Check("real database: Tainted Ooze (Spanish client) for A Sample of Slime", Marked("nameplate40"), true)
Check("real database: Winterfall Pathfinder even with an unnamed kill line", Marked("nameplate41"), true)
Check("real database: Winterfall Shaman isn't part of Threat of the Winterfall", Marked("nameplate42"), false)

----------------------------------------------------------------------
io.write(string.format("\n%d/%d tests passed\n", total - failures, total))
if failures > 0 then os.exit(1) end
