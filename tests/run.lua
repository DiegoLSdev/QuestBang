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

-- Polestar ----------------------------------------------------------
-- Polestar.QuestDB.ObjectivesForNpc(npcId) -> { { done =, entry = { ready = } }, ... }
local polestarIndex = {}  -- [numeric npcId] = list of objectives
local polestarRunning = true
local polestarListeners = {}
Polestar = {
    QuestDB = {
        IsRunning = function() return polestarRunning end,
        ObjectivesForNpc = function(id) return polestarIndex[id] end,
    },
    On = function(msg, fn)
        polestarListeners[msg] = polestarListeners[msg] or {}
        table.insert(polestarListeners[msg], fn)
    end,
}
local function PolestarFire(msg)
    for _, fn in ipairs(polestarListeners[msg] or {}) do fn() end
end

-- Unit tooltip data (C_TooltipInfo) -----------------------------------
Enum = { TooltipDataLineType = { QuestObjective = 8, QuestPlayer = 18 } }
local tooltipData = {}  -- [unit] = { lines = { ... } }
C_TooltipInfo = { GetUnit = function(u) return tooltipData[u] end }

----------------------------------------------------------------------
-- Load the addon
----------------------------------------------------------------------
assert(loadfile("Core.lua"))("QuestBang", {})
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

-- Polestar: item-drop mobs, by NPC id (Fuel for the Zapping / Zapped Giants)
AddPlate("nameplate8", Creature("5462", "Sea Spray"))
AddPlate("nameplate9", Creature("14639", "Zapped Deep Strider"))
Check("drop mob unknown to every source has no mark", Marked("nameplate8"), false)
local coreObjective = { done = false, entry = { ready = false } }
local residueObjective = { done = false, entry = { ready = false } }
polestarIndex[5462] = { coreObjective }
polestarIndex[5360] = { residueObjective }
polestarIndex[14639] = { residueObjective }
PolestarFire("QUESTDB_UPDATED")
FlushTimers()
Check("Polestar item-drop objective marks the mob", Marked("nameplate8"), true)
Check("Polestar marks the transformed form of a mob too", Marked("nameplate9"), true)

-- A mob that turns into another one (its GUID changes) is checked again
units.nameplate8 = Creature("5360", "Deep Strider")
Fire("UNIT_NAME_UPDATE", "nameplate8")
Check("transformed mob is checked again on UNIT_NAME_UPDATE", Marked("nameplate8"), true)
units.nameplate8 = Creature("5462", "Sea Spray")
Fire("UNIT_NAME_UPDATE", "nameplate8")

-- Works the same with a Spanish name: Polestar goes by NPC id
units.nameplate9.name = "Zancudo de las profundidades electrocutado"
Fire("UNIT_NAME_UPDATE", "nameplate9")
Check("Polestar match does not depend on the mob's name", Marked("nameplate9"), true)

coreObjective.done = true
PolestarFire("QUESTDB_UPDATED")
FlushTimers()
Check("Polestar objective done removes the mark", Marked("nameplate8"), false)

residueObjective.entry.ready = true
PolestarFire("QUESTDB_UPDATED")
FlushTimers()
Check("Polestar quest ready to turn in removes the mark", Marked("nameplate9"), false)
residueObjective.entry.ready = false

Slash("polestar off")
Check("/qb polestar off stops using Polestar", Marked("nameplate9"), false)
Slash("polestar on")
Check("/qb polestar on uses Polestar again", Marked("nameplate9"), true)

polestarRunning = false
QuestLogChanged()
Check("Polestar not running is ignored", Marked("nameplate9"), false)
polestarRunning = true
polestarIndex = {}
QuestLogChanged()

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
Check("default: no ! on the target frame", TargetMarked() ~= nil, false)
Check("default: ! on the nameplate", Marked("nameplate6"), true)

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

-- Spanish client gets Spanish messages
clientLocale = "esES"
assert(loadfile("Core.lua"))("QuestBang", {})
Fire("ADDON_LOADED", "QuestBang")
printed = {}
Slash("loquesea")
Check("esES client prints the help in Spanish", (printed[1] or ""):find("comandos", 1, true) ~= nil, true)

----------------------------------------------------------------------
io.write(string.format("\n%d/%d tests passed\n", total - failures, total))
if failures > 0 then os.exit(1) end
