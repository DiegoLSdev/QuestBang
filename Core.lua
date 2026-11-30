-- QuestBang: yellow "!" to the left of the health bar on quest mobs' nameplates.
-- Sources, in order:
--   1. Manual list: /qb add with the mob targeted.
--   2. Questie (if loaded): knows which mobs count for kill objectives and which drop quest items.
--   3. Quest log: unfinished kill objectives whose text contains the mob's name.

local ADDON_NAME = ...

local ICON_TEXTURE = "Interface\\GossipFrame\\AvailableQuestIcon"
local PREFIX = "|cffffd100QuestBang|r: "

local DEFAULTS = {
    enabled = true,
    useQuestie = true,
    useQuestLog = true,
    size = 18,
    x = -2,
    y = 0,
    manual = {}, -- [npcId] = name
}

---------------------------------------------------------------------------
-- Localization (English by default, Spanish for esES / esMX clients)
---------------------------------------------------------------------------

local L = {
    YES = "yes",
    NO = "no",
    HELP_TITLE = "commands:",
    HELP_ONOFF = "  /qb on | off  - enable or disable (now: %s)",
    HELP_ADD = "  /qb add  - always mark the targeted mob",
    HELP_REMOVE = "  /qb remove  - remove the targeted mob from the list",
    HELP_LIST = "  /qb list | clear  - show or empty the manual list",
    HELP_SIZE = "  /qb size N  - icon size (now %s)",
    HELP_XY = "  /qb x N | y N  - move the icon (now x=%s y=%s)",
    HELP_QUESTIE = "  /qb questie on | off  - use Questie (now: %s, loaded: %s)",
    HELP_TEST = "  /qb test  - show the ! on every mob to position it",
    HELP_WHY = "  /qb why  - why the targeted mob has (or hasn't) the !",
    HELP_RESET = "  /qb reset  - restore the default position and size",
    NEED_TARGET = "target a mob first (not a player).",
    NEED_TARGET_WHY = "target a mob first (not a player). Inside dungeons the game may not let addons read it.",
    ENABLED = "enabled.",
    DISABLED = "disabled.",
    ADDED = "%s added to the list.",
    REMOVED = "%s removed from the list.",
    NOT_IN_LIST = "%s was not in the list.",
    LIST_TITLE = "manual list:",
    LIST_EMPTY = "the manual list is empty.",
    LIST_CLEARED = "manual list cleared.",
    QUESTIE_STATE = "use Questie: %s (loaded: %s)",
    TEST_ON = "test mode ON: the ! shows on every mob. Type /qb test again to leave.",
    TEST_OFF = "test mode off.",
    REASON_MANUAL = "manual list",
    REASON_QUESTIE = "Questie",
    REASON_LOG = "quest log",
    WHY_MARKED = "|cff00ff00has the !|r because of: %s",
    WHY_NOT = "|cffff4040has no !|r",
    WHY_DETAIL = "  Questie: %s | quest log: %s | manual list: %s",
    WHY_Q_YES = "objective",
    WHY_Q_NO = "not an objective",
    WHY_Q_OFF = "not loaded",
    WHY_LOG_YES = "match",
    WHY_LOG_NO = "no match",
    WHY_HINT = "  If it's for an item quest and Questie doesn't know it, use /qb add.",
    RESET_DONE = "default position and size restored.",
}

local locale = GetLocale and GetLocale()
if locale == "esES" or locale == "esMX" then
    L.YES = "sí"
    L.NO = "no"
    L.HELP_TITLE = "comandos:"
    L.HELP_ONOFF = "  /qb on | off  - activar o desactivar (ahora: %s)"
    L.HELP_ADD = "  /qb add  - marcar el mob seleccionado siempre"
    L.HELP_REMOVE = "  /qb remove  - quitar el mob seleccionado de la lista"
    L.HELP_LIST = "  /qb list | clear  - ver o vaciar la lista manual"
    L.HELP_SIZE = "  /qb size N  - tamaño del icono (ahora %s)"
    L.HELP_XY = "  /qb x N | y N  - mover el icono (ahora x=%s y=%s)"
    L.HELP_QUESTIE = "  /qb questie on | off  - usar Questie (ahora: %s, cargado: %s)"
    L.HELP_TEST = "  /qb test  - poner la ! en todos los mobs para colocarla"
    L.HELP_WHY = "  /qb why  - por qué el mob seleccionado lleva (o no) la !"
    L.HELP_RESET = "  /qb reset  - volver a la posición y tamaño por defecto"
    L.NEED_TARGET = "selecciona primero un mob (no un jugador)."
    L.NEED_TARGET_WHY = "selecciona primero un mob (no un jugador). Dentro de mazmorras puede que el juego no deje leerlo."
    L.ENABLED = "activado."
    L.DISABLED = "desactivado."
    L.ADDED = "%s añadido a la lista."
    L.REMOVED = "%s quitado de la lista."
    L.NOT_IN_LIST = "%s no estaba en la lista."
    L.LIST_TITLE = "lista manual:"
    L.LIST_EMPTY = "la lista manual está vacía."
    L.LIST_CLEARED = "lista manual vaciada."
    L.QUESTIE_STATE = "usar Questie: %s (cargado: %s)"
    L.TEST_ON = "modo prueba ACTIVADO: la ! sale en todos los mobs. Repite /qb test para salir."
    L.TEST_OFF = "modo prueba desactivado."
    L.REASON_MANUAL = "lista manual"
    L.REASON_QUESTIE = "Questie"
    L.REASON_LOG = "registro de misiones"
    L.WHY_MARKED = "|cff00ff00lleva la !|r por: %s"
    L.WHY_NOT = "|cffff4040no lleva la !|r"
    L.WHY_DETAIL = "  Questie: %s | registro: %s | lista manual: %s"
    L.WHY_Q_YES = "es objetivo"
    L.WHY_Q_NO = "no es objetivo"
    L.WHY_Q_OFF = "no cargado"
    L.WHY_LOG_YES = "coincide"
    L.WHY_LOG_NO = "no coincide"
    L.WHY_HINT = "  Si es de una misión de objetos y Questie no lo sabe, usa /qb add."
    L.RESET_DONE = "posición y tamaño por defecto."
end

local db
local activeUnits = {}   -- [unitToken] = true while its nameplate exists
local icons = {}         -- [unitToken] = icon frame
local pool = {}
local questTexts = {}    -- lowercase texts of unfinished "monster" objectives
local testMode = false

local function Msg(text)
    print(PREFIX .. text)
end

local function IsSecret(value)
    return issecretvalue and issecretvalue(value)
end

---------------------------------------------------------------------------
-- Unit identification
---------------------------------------------------------------------------

--- Returns guid, npcId, name for a creature, or nil if it can't be read.
local function GetNpcInfo(unit)
    if C_Secrets and C_Secrets.ShouldUnitIdentityBeSecret then
        local ok, secret = pcall(C_Secrets.ShouldUnitIdentityBeSecret, unit)
        if ok and secret then return end
    end

    local guid = UnitGUID(unit)
    if not guid or IsSecret(guid) then return end

    local kind, _, _, _, _, npcId = strsplit("-", guid)
    if (kind ~= "Creature" and kind ~= "Vehicle") or not npcId then return end

    local name = UnitName(unit)
    if IsSecret(name) then name = nil end

    return guid, npcId, name
end

---------------------------------------------------------------------------
-- Sources
---------------------------------------------------------------------------

local function QuestieReady()
    local Q = _G.Questie
    return Q and Q.API and Q.API.isReady and Q.API.GetQuestObjectiveIconForUnit and true or false
end

local function FromQuestie(guid)
    if not db.useQuestie or not QuestieReady() then return false end
    local ok, icon = pcall(_G.Questie.API.GetQuestObjectiveIconForUnit, guid)
    return ok and icon ~= nil
end

local function GetNumEntries()
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries then
        return C_QuestLog.GetNumQuestLogEntries() or 0
    elseif GetNumQuestLogEntries then
        return GetNumQuestLogEntries() or 0
    end
    return 0
end

local function GetEntry(index)
    if C_QuestLog and C_QuestLog.GetInfo then
        local info = C_QuestLog.GetInfo(index)
        if info then return info.questID, info.isHeader end
    elseif GetQuestLogTitle then
        local _, _, _, isHeader, _, _, _, questID = GetQuestLogTitle(index)
        return questID, isHeader
    end
end

local function ScanQuestLog()
    wipe(questTexts)
    if not (C_QuestLog and C_QuestLog.GetQuestObjectives) then return end

    for i = 1, GetNumEntries() do
        local questID, isHeader = GetEntry(i)
        if questID and questID > 0 and not isHeader then
            local objectives = C_QuestLog.GetQuestObjectives(questID)
            if objectives then
                for _, o in ipairs(objectives) do
                    if o.type == "monster" and not o.finished and type(o.text) == "string" then
                        questTexts[#questTexts + 1] = o.text:lower()
                    end
                end
            end
        end
    end
end

local function FromQuestLog(name)
    if not db.useQuestLog or not name then return false end
    local lname = name:lower()
    for _, text in ipairs(questTexts) do
        if text:find(lname, 1, true) then return true end
    end
    return false
end

local function FromManual(npcId)
    return db.manual[npcId] ~= nil
end

--- Returns true and the reason if the mob should get the "!".
local function ShouldMark(unit)
    if UnitIsDead(unit) or UnitIsPlayer(unit) then return false end
    local guid, npcId, name = GetNpcInfo(unit)
    if not guid then return false end

    if FromManual(npcId) then return true, L.REASON_MANUAL end
    if FromQuestie(guid) then return true, L.REASON_QUESTIE end
    if FromQuestLog(name) then return true, L.REASON_LOG end
    return false
end

---------------------------------------------------------------------------
-- Icons
---------------------------------------------------------------------------

local function FindAnchor(plate)
    local uf = plate.UnitFrame
    local bar = uf and (uf.healthBar or (uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar))
    if bar and bar:IsVisible() then
        return bar
    end
    -- Another addon (Platynator, etc.) hides Blizzard's bar: anchor to the plate instead.
    return plate
end

local function AcquireIcon()
    local f = tremove(pool)
    if not f then
        f = CreateFrame("Frame")
        f:EnableMouse(false)
        f.tex = f:CreateTexture(nil, "OVERLAY")
        f.tex:SetAllPoints()
        f.tex:SetTexture(ICON_TEXTURE)
    end
    return f
end

local function HideIcon(unit)
    local f = icons[unit]
    if not f then return end
    f:Hide()
    f:ClearAllPoints()
    f:SetParent(nil)
    icons[unit] = nil
    pool[#pool + 1] = f
end

local function PlaceIcon(f, plate)
    local anchor = FindAnchor(plate)
    f:SetParent(plate)
    f:SetFrameStrata(plate:GetFrameStrata())
    f:SetFrameLevel(plate:GetFrameLevel() + 20)
    f:SetSize(db.size, db.size)
    f:ClearAllPoints()
    f:SetPoint("RIGHT", anchor, "LEFT", db.x, db.y)
end

local function UpdateUnit(unit)
    if not db.enabled then
        HideIcon(unit)
        return
    end

    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    if not plate or (plate.IsForbidden and plate:IsForbidden()) then
        HideIcon(unit)
        return
    end

    local mark = testMode and GetNpcInfo(unit) ~= nil and not UnitIsPlayer(unit)
    if not mark then
        mark = ShouldMark(unit)
    end

    if mark then
        local f = icons[unit] or AcquireIcon()
        icons[unit] = f
        PlaceIcon(f, plate)
        f:Show()
    else
        HideIcon(unit)
    end
end

local function RefreshAll()
    for unit in pairs(activeUnits) do
        UpdateUnit(unit)
    end
end

local pending, needScan = false, false
local function RequestRefresh(rescan)
    if rescan then needScan = true end
    if pending then return end
    pending = true
    C_Timer.After(0.25, function()
        pending = false
        if needScan then
            needScan = false
            ScanQuestLog()
        end
        RefreshAll()
    end)
end

local function CollectExistingPlates()
    wipe(activeUnits)
    for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
        local unit = plate.namePlateUnitToken
        if unit then activeUnits[unit] = true end
    end
end

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------

local function OnOff(v) return v and ("|cff00ff00" .. L.YES .. "|r") or ("|cffff4040" .. L.NO .. "|r") end

local function PrintHelp()
    Msg(L.HELP_TITLE)
    print(L.HELP_ONOFF:format(OnOff(db.enabled)))
    print(L.HELP_ADD)
    print(L.HELP_REMOVE)
    print(L.HELP_LIST)
    print(L.HELP_SIZE:format(db.size))
    print(L.HELP_XY:format(db.x, db.y))
    print(L.HELP_QUESTIE:format(OnOff(db.useQuestie), OnOff(QuestieReady())))
    print(L.HELP_TEST)
    print(L.HELP_WHY)
    print(L.HELP_RESET)
end

local function TargetNpc()
    local guid, npcId, name = GetNpcInfo("target")
    if not guid then
        Msg(L.NEED_TARGET)
        return
    end
    return npcId, name or ("NPC " .. npcId)
end

local handlers = {}

handlers.on = function() db.enabled = true; Msg(L.ENABLED); RefreshAll() end
handlers.off = function() db.enabled = false; Msg(L.DISABLED); RefreshAll() end

handlers.add = function()
    local npcId, name = TargetNpc()
    if not npcId then return end
    db.manual[npcId] = name
    Msg(L.ADDED:format(name))
    RefreshAll()
end

handlers.remove = function()
    local npcId, name = TargetNpc()
    if not npcId then return end
    if db.manual[npcId] then
        db.manual[npcId] = nil
        Msg(L.REMOVED:format(name))
    else
        Msg(L.NOT_IN_LIST:format(name))
    end
    RefreshAll()
end

handlers.list = function()
    local any = false
    for npcId, name in pairs(db.manual) do
        if not any then Msg(L.LIST_TITLE) end
        any = true
        print("  " .. name .. " (" .. npcId .. ")")
    end
    if not any then Msg(L.LIST_EMPTY) end
end

handlers.clear = function()
    wipe(db.manual)
    Msg(L.LIST_CLEARED)
    RefreshAll()
end

local function NumberSetter(key, min, max)
    return function(arg)
        local n = tonumber(arg)
        if not n then
            Msg(key .. " = " .. db[key])
            return
        end
        db[key] = math.max(min, math.min(max, n))
        Msg(key .. " = " .. db[key])
        RefreshAll()
    end
end

handlers.size = NumberSetter("size", 6, 64)
handlers.x = NumberSetter("x", -200, 200)
handlers.y = NumberSetter("y", -200, 200)

handlers.questie = function(arg)
    if arg == "on" then db.useQuestie = true
    elseif arg == "off" then db.useQuestie = false
    end
    Msg(L.QUESTIE_STATE:format(OnOff(db.useQuestie), OnOff(QuestieReady())))
    RefreshAll()
end

handlers.test = function()
    testMode = not testMode
    Msg(testMode and L.TEST_ON or L.TEST_OFF)
    RefreshAll()
end

handlers.why = function()
    local guid, npcId, name = GetNpcInfo("target")
    if not guid then
        Msg(L.NEED_TARGET_WHY)
        return
    end
    ScanQuestLog()
    local mark, reason = ShouldMark("target")
    Msg((name or "?") .. " (NPC " .. npcId .. "): " .. (mark and L.WHY_MARKED:format(reason) or L.WHY_NOT))
    local questie = QuestieReady() and (FromQuestie(guid) and L.WHY_Q_YES or L.WHY_Q_NO) or L.WHY_Q_OFF
    local log = FromQuestLog(name) and L.WHY_LOG_YES or L.WHY_LOG_NO
    print(L.WHY_DETAIL:format(questie, log, FromManual(npcId) and L.YES or L.NO))
    if not mark then
        print(L.WHY_HINT)
    end
end

handlers.reset = function()
    db.size, db.x, db.y = DEFAULTS.size, DEFAULTS.x, DEFAULTS.y
    Msg(L.RESET_DONE)
    RefreshAll()
end

SLASH_QUESTBANG1 = "/qb"
SLASH_QUESTBANG2 = "/questbang"
SlashCmdList.QUESTBANG = function(input)
    local cmd, arg = strtrim(input or ""):match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    local h = handlers[cmd]
    if h then
        h(arg ~= "" and arg:lower() or nil)
    else
        PrintHelp()
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("NAME_PLATE_UNIT_ADDED")
events:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
events:RegisterEvent("QUEST_LOG_UPDATE")
events:RegisterEvent("UNIT_QUEST_LOG_CHANGED")

local function HookQuestie()
    local Q = _G.Questie
    if not (Q and Q.API) then return end
    if Q.API.RegisterOnReady then
        pcall(Q.API.RegisterOnReady, function() RequestRefresh(false) end)
    end
    if Q.API.RegisterForQuestUpdates then
        pcall(Q.API.RegisterForQuestUpdates, function() RequestRefresh(true) end)
    end
end

events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON_NAME then
            QuestBangDB = QuestBangDB or {}
            db = QuestBangDB
            for k, v in pairs(DEFAULTS) do
                if db[k] == nil then
                    db[k] = type(v) == "table" and {} or v
                end
            end
            if _G.Questie then HookQuestie() end
        elseif arg1 == "Questie" and db then
            HookQuestie()
        end
        return
    end

    if not db then return end

    if event == "PLAYER_ENTERING_WORLD" then
        CollectExistingPlates()
        RequestRefresh(true)
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        activeUnits[arg1] = true
        UpdateUnit(arg1)
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        activeUnits[arg1] = nil
        HideIcon(arg1)
    elseif event == "QUEST_LOG_UPDATE" then
        RequestRefresh(true)
    elseif event == "UNIT_QUEST_LOG_CHANGED" then
        if arg1 == "player" then RequestRefresh(true) end
    end
end)
