-- QuestBang: yellow "!" to the left of the health bar on quest mobs' nameplates.
-- Sources, in order (every one works by NPC id or by the client's own data,
-- so the addon behaves the same with an English or a Spanish client):
--   1. Manual list: /qb add with the mob targeted.
--   2. Questie (if loaded): knows which mobs count for kill objectives and which drop quest items.
--   3. Polestar (if loaded): its quest database knows the same, by NPC id, including
--      every form of a mob (a "Deep Strider" and the "Zapped Deep Strider" it turns into).
--   4. Quest log: unfinished kill objectives whose text contains the mob's name.
--   5. The game's own unit tooltip: quest objective lines the client adds to it.
--
-- Errors: every entry point (events, timers, slash commands, callbacks from other
-- addons) runs protected. An error is reported once in chat as "QuestBang: error ...",
-- kept in QuestBangDB.errors (/qb errors) and never breaks the game or other addons.

local ADDON_NAME = ...

local VERSION = "1.2.0"
local ICON_TEXTURE = "Interface\\GossipFrame\\AvailableQuestIcon"
local PREFIX = "|cffffd100QuestBang|r: "
local ISSUES_URL = "https://github.com/DiegoLSdev/QuestBang/issues"
local MAX_SAVED_ERRORS = 10
local MAX_ERRORS_BEFORE_PAUSE = 25

local DEFAULTS = {
    enabled = true,
    useQuestie = true,
    usePolestar = true,
    useQuestLog = true,
    useTooltip = true,
    show = "nameplate", -- where the ! goes: "nameplate", "target" or "both"
    size = 18,
    x = -2,
    y = 0,
    targetX = -2, -- position on the target frame
    targetY = 0,
    manual = {}, -- [npcId] = name
    errors = {}, -- most recent first: { time =, version =, message =, stack = }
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
    HELP_POLESTAR = "  /qb polestar on | off  - use Polestar's quest database (now: %s, active: %s)",
    HELP_SHOW = "  /qb show nameplate | target | both  - where the ! goes (now: %s)",
    HELP_TXY = "  /qb tx N | ty N  - move the ! on the target frame (now x=%s y=%s)",
    HELP_TEST = "  /qb test  - show the ! on every mob to position it",
    HELP_WHY = "  /qb why  - why the targeted mob has (or hasn't) the !",
    HELP_ERRORS = "  /qb errors [clear]  - errors QuestBang has caught (now: %d)",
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
    POLESTAR_STATE = "use Polestar: %s (active: %s)",
    TEST_ON = "test mode ON: the ! shows on every mob. Type /qb test again to leave.",
    TEST_OFF = "test mode off.",
    SHOW_STATE = "the ! goes on: %s",
    SHOW_NAMEPLATE = "nameplates",
    SHOW_TARGET = "target frame",
    SHOW_BOTH = "nameplates and target frame",
    REASON_MANUAL = "manual list",
    REASON_QUESTIE = "Questie",
    REASON_POLESTAR = "Polestar",
    REASON_LOG = "quest log",
    REASON_TOOLTIP = "game tooltip",
    WHY_MARKED = "|cff00ff00has the !|r because of: %s",
    WHY_NOT = "|cffff4040has no !|r",
    WHY_DETAIL = "  Questie: %s | Polestar: %s | quest log: %s | tooltip: %s | manual list: %s",
    WHY_Q_YES = "objective",
    WHY_Q_NO = "not an objective",
    WHY_Q_OFF = "not loaded",
    WHY_P_OFF = "not active",
    WHY_LOG_YES = "match",
    WHY_LOG_NO = "no match",
    WHY_HINT = "  If it's for an item quest and no quest addon knows it, use /qb add.",
    RESET_DONE = "default position and size restored.",
    ERROR_CHAT = "|cffff4040error|r (the game keeps working; /qb errors for details): %s",
    ERROR_PAUSED = "|cffff4040too many errors: the ! is paused until you reload (/reload).|r Please report it with /qb errors: " .. ISSUES_URL,
    ERRORS_NONE = "no errors caught. Version %s.",
    ERRORS_TITLE = "last errors (version %s). Please report them at " .. ISSUES_URL .. ":",
    ERRORS_CLEARED = "error list cleared.",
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
    L.HELP_POLESTAR = "  /qb polestar on | off  - usar la base de datos de misiones de Polestar (ahora: %s, activa: %s)"
    L.HELP_SHOW = "  /qb show placa | objetivo | ambos  - dónde sale la ! (ahora: %s)"
    L.HELP_TXY = "  /qb tx N | ty N  - mover la ! del marco de objetivo (ahora x=%s y=%s)"
    L.HELP_TEST = "  /qb test  - poner la ! en todos los mobs para colocarla"
    L.HELP_WHY = "  /qb why  - por qué el mob seleccionado lleva (o no) la !"
    L.HELP_ERRORS = "  /qb errors [clear]  - errores que QuestBang ha capturado (ahora: %d)"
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
    L.POLESTAR_STATE = "usar Polestar: %s (activo: %s)"
    L.TEST_ON = "modo prueba ACTIVADO: la ! sale en todos los mobs. Repite /qb test para salir."
    L.TEST_OFF = "modo prueba desactivado."
    L.SHOW_STATE = "la ! sale en: %s"
    L.SHOW_NAMEPLATE = "las placas de vida"
    L.SHOW_TARGET = "el marco de objetivo"
    L.SHOW_BOTH = "las placas y el marco de objetivo"
    L.REASON_MANUAL = "lista manual"
    L.REASON_QUESTIE = "Questie"
    L.REASON_POLESTAR = "Polestar"
    L.REASON_LOG = "registro de misiones"
    L.REASON_TOOLTIP = "descripción del juego"
    L.WHY_MARKED = "|cff00ff00lleva la !|r por: %s"
    L.WHY_NOT = "|cffff4040no lleva la !|r"
    L.WHY_DETAIL = "  Questie: %s | Polestar: %s | registro: %s | descripción: %s | lista manual: %s"
    L.WHY_Q_YES = "es objetivo"
    L.WHY_Q_NO = "no es objetivo"
    L.WHY_Q_OFF = "no cargado"
    L.WHY_P_OFF = "no activo"
    L.WHY_LOG_YES = "coincide"
    L.WHY_LOG_NO = "no coincide"
    L.WHY_HINT = "  Si es de una misión de objetos y ningún addon de misiones lo sabe, usa /qb add."
    L.RESET_DONE = "posición y tamaño por defecto."
    L.ERROR_CHAT = "|cffff4040error|r (el juego sigue funcionando; /qb errors para ver detalles): %s"
    L.ERROR_PAUSED = "|cffff4040demasiados errores: la ! queda en pausa hasta que recargues (/reload).|r Por favor, avísalo con /qb errors: " .. ISSUES_URL
    L.ERRORS_NONE = "ningún error capturado. Versión %s."
    L.ERRORS_TITLE = "últimos errores (versión %s). Por favor, avísalos en " .. ISSUES_URL .. ":"
    L.ERRORS_CLEARED = "lista de errores vaciada."
end

local db
local activeUnits = {}   -- [unitToken] = true while its nameplate exists
local icons = {}         -- [unitToken] = icon frame
local pool = {}
local questTexts = {}    -- lowercase texts of unfinished "monster" objectives
local targetIcon         -- icon frame on the target frame
local testMode = false

local function Msg(text)
    print(PREFIX .. text)
end

local function IsSecret(value)
    return issecretvalue and issecretvalue(value) and true or false
end

---------------------------------------------------------------------------
-- Error handling
---------------------------------------------------------------------------

local paused = false        -- true after too many errors in one session
local errorsThisSession = 0
local reportedThisSession = {} -- [message] = true: each error is told in chat once

local function FirstLine(text)
    return (tostring(text):match("^[^\n]*"))
end

local function ErrorHandler(err)
    local stack = debugstack and debugstack(2, 12, 0) or (debug and debug.traceback and debug.traceback("", 2)) or ""
    return { message = tostring(err), stack = stack }
end

local function ReportError(info)
    errorsThisSession = errorsThisSession + 1
    local message = info and info.message or "?"

    -- Keep it for /qb errors (and in SavedVariables, so it can be read after a crash).
    if db and type(db.errors) == "table" then
        table.insert(db.errors, 1, {
            time = date and date("%Y-%m-%d %H:%M:%S") or nil,
            version = VERSION,
            message = message,
            stack = info and info.stack or nil,
        })
        while #db.errors > MAX_SAVED_ERRORS do table.remove(db.errors) end
    end

    -- Tell it in chat once per session, with the addon's name in front.
    if not reportedThisSession[message] then
        reportedThisSession[message] = true
        pcall(Msg, L.ERROR_CHAT:format(FirstLine(message)))
    end

    -- An error on every nameplate would flood the chat and cost frames: stop until /reload.
    if not paused and errorsThisSession >= MAX_ERRORS_BEFORE_PAUSE then
        paused = true
        pcall(Msg, L.ERROR_PAUSED)
        for _, f in pairs(icons) do pcall(f.Hide, f) end
        if targetIcon then pcall(targetIcon.Hide, targetIcon) end
    end
end

--- Runs fn(...) protected. Returns true and fn's results, or false after reporting the error.
local function SafeCall(fn, ...)
    local n = select("#", ...)
    local args = { ... }
    local results = { xpcall(function() return fn(unpack(args, 1, n)) end, ErrorHandler) }
    if not results[1] then
        pcall(ReportError, results[2])
        return false
    end
    return unpack(results)
end

--- Wraps fn so it never lets an error escape to the game.
local function Safe(fn)
    return function(...) return SafeCall(fn, ...) end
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
    if not guid or IsSecret(guid) or type(guid) ~= "string" then return end

    local kind, _, _, _, _, npcId = strsplit("-", guid)
    if (kind ~= "Creature" and kind ~= "Vehicle") or not npcId then return end

    local name = UnitName(unit)
    if IsSecret(name) or type(name) ~= "string" then name = nil end

    return guid, npcId, name
end

---------------------------------------------------------------------------
-- Sources
---------------------------------------------------------------------------

-- Questie ----------------------------------------------------------------

local function QuestieReady()
    local Q = _G.Questie
    return type(Q) == "table" and type(Q.API) == "table" and Q.API.isReady
        and type(Q.API.GetQuestObjectiveIconForUnit) == "function" and true or false
end

local function FromQuestie(guid)
    if not db.useQuestie or not QuestieReady() then return false end
    local ok, icon = pcall(_G.Questie.API.GetQuestObjectiveIconForUnit, guid)
    return ok and icon ~= nil
end

-- Polestar ---------------------------------------------------------------
-- Polestar.QuestDB keeps, for the quests in the log, which NPC ids each
-- unfinished objective needs: kill targets and every mob that drops a quest
-- item. Ids, not names: it works the same in any language.

local function PolestarDB()
    local P = _G.Polestar
    local Q = type(P) == "table" and P.QuestDB
    if type(Q) == "table" and type(Q.ObjectivesForNpc) == "function" and type(Q.IsRunning) == "function" then
        return Q
    end
end

local function PolestarReady()
    local Q = PolestarDB()
    if not Q then return false end
    local ok, running = pcall(Q.IsRunning)
    return ok and running and true or false
end

local function FromPolestar(npcId)
    if not db.usePolestar or not PolestarReady() then return false end
    local id = tonumber(npcId)
    if not id then return false end
    local ok, list = pcall(PolestarDB().ObjectivesForNpc, id)
    if not ok or type(list) ~= "table" then return false end
    for _, o in ipairs(list) do
        if type(o) == "table" and not o.done then
            local entry = o.entry
            if not (type(entry) == "table" and entry.ready) then return true end
        end
    end
    return false
end

-- Quest log --------------------------------------------------------------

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
        if type(questID) == "number" and questID > 0 and not isHeader then
            local ok, objectives = pcall(C_QuestLog.GetQuestObjectives, questID)
            if ok and type(objectives) == "table" then
                for _, o in ipairs(objectives) do
                    if type(o) == "table" and o.type == "monster" and not o.finished
                        and type(o.text) == "string" and not IsSecret(o.text) then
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

-- Game tooltip -----------------------------------------------------------
-- Clients with C_TooltipInfo list quest objective lines in a unit's tooltip
-- data. Read by line type (not by text), so it does not depend on the language.

local function TooltipLineTypes()
    local types = Enum and Enum.TooltipDataLineType
    if type(types) ~= "table" or not types.QuestObjective then return end
    return types.QuestObjective, types.QuestPlayer, types.QuestTitle
end

--- Whether a tooltip objective line is done. Some clients leave `completed`
--- empty, so "3/10" or "45%" in the line says it (numbers: any language).
local function TooltipObjectiveDone(line)
    local completed = line.completed
    if IsSecret(completed) then return true end -- can't tell: don't mark
    if completed ~= nil then return completed and true or false end
    local text = line.leftText
    if type(text) ~= "string" or IsSecret(text) then return false end
    local current, goal = text:match("(%d+)%s*/%s*(%d+)")
    if current then return tonumber(current) >= tonumber(goal) end
    local percent = text:match("(%d+)%s*%%")
    return percent ~= nil and tonumber(percent) >= 100
end

local function FromTooltip(unit)
    if not db.useTooltip then return false end
    if not (C_TooltipInfo and C_TooltipInfo.GetUnit) then return false end
    local objectiveType, playerType, titleType = TooltipLineTypes()
    if not objectiveType then return false end

    local ok, data = pcall(C_TooltipInfo.GetUnit, unit)
    if not ok or type(data) ~= "table" or IsSecret(data) or type(data.lines) ~= "table" then return false end

    local me = UnitName and UnitName("player")
    local myGUID = UnitGUID and UnitGUID("player")
    local mine = true -- objectives under another player's name (a party member's quest) don't count
    for _, line in ipairs(data.lines) do
        if type(line) == "table" and not IsSecret(line.type) then
            if titleType and line.type == titleType then
                mine = true
            elseif playerType and line.type == playerType then
                local who, guid = line.leftText, line.guid
                if IsSecret(who) or IsSecret(guid) then
                    mine = false
                else
                    mine = (guid ~= nil and guid == myGUID) or who == me
                end
            elseif line.type == objectiveType and mine then
                if not TooltipObjectiveDone(line) then return true end
            end
        end
    end
    return false
end

-- Manual list ------------------------------------------------------------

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
    if FromPolestar(npcId) then return true, L.REASON_POLESTAR end
    if FromQuestLog(name) then return true, L.REASON_LOG end
    if FromTooltip(unit) then return true, L.REASON_TOOLTIP end
    return false
end

---------------------------------------------------------------------------
-- Icons
---------------------------------------------------------------------------

local function FindAnchor(plate)
    local uf = plate.UnitFrame
    local bar = uf and (uf.healthBar or (uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar))
    if bar and bar.IsVisible and bar:IsVisible() then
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
    icons[unit] = nil
    f:Hide()
    f:ClearAllPoints()
    f:SetParent(nil)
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

local function ShowOnPlates() return db.show ~= "target" end
local function ShowOnTarget() return db.show == "target" or db.show == "both" end

local function TestMark(unit)
    return testMode and GetNpcInfo(unit) ~= nil and not UnitIsPlayer(unit)
end

local function UpdateUnit(unit)
    if not db.enabled or paused or not ShowOnPlates() then
        HideIcon(unit)
        return
    end

    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    if not plate or (plate.IsForbidden and plate:IsForbidden()) then
        HideIcon(unit)
        return
    end

    local mark = TestMark(unit) or ShouldMark(unit)

    if mark then
        local f = icons[unit] or AcquireIcon()
        icons[unit] = f
        PlaceIcon(f, plate)
        f:Show()
    else
        HideIcon(unit)
    end
end

-- Target frame ------------------------------------------------------------
-- One icon on the player's target frame, to the left of its health bar.


--- The target frame and what to anchor to: its health bar when it is shown
--- (the names differ between client versions), else the frame itself.
local function TargetAnchor()
    local tf = _G.TargetFrame
    if type(tf) ~= "table" then return end
    local content = tf.TargetFrameContent
    local main = content and content.TargetFrameContentMain
    local container = main and main.HealthBarsContainer
    local bar = (container and (container.HealthBar or container)) or tf.HealthBar or tf.healthbar or _G.TargetFrameHealthBar
    if type(bar) == "table" and bar.IsVisible and bar:IsVisible() then
        return tf, bar
    end
    return tf, tf
end

local function HideTargetIcon()
    if targetIcon then targetIcon:Hide() end
end

local function UpdateTarget()
    if not db.enabled or paused or not ShowOnTarget() then
        HideTargetIcon()
        return
    end
    if UnitExists and not UnitExists("target") then
        HideTargetIcon()
        return
    end
    local frame, anchor = TargetAnchor()
    if not frame or (frame.IsForbidden and frame:IsForbidden()) then
        HideTargetIcon()
        return
    end

    if not (TestMark("target") or ShouldMark("target")) then
        HideTargetIcon()
        return
    end

    if not targetIcon then targetIcon = AcquireIcon() end
    targetIcon:SetParent(frame)
    targetIcon:SetFrameStrata(frame:GetFrameStrata())
    targetIcon:SetFrameLevel(frame:GetFrameLevel() + 20)
    targetIcon:SetSize(db.size, db.size)
    targetIcon:ClearAllPoints()
    targetIcon:SetPoint("RIGHT", anchor, "LEFT", db.targetX, db.targetY)
    targetIcon:Show()
end

-- One unit failing must not stop the others: each one runs protected.
local SafeUpdateUnit = Safe(UpdateUnit)
local SafeUpdateTarget = Safe(UpdateTarget)

local function RefreshAll()
    for unit in pairs(activeUnits) do
        SafeUpdateUnit(unit)
    end
    SafeUpdateTarget()
end

local pending, needScan = false, false
local function RequestRefresh(rescan)
    if rescan then needScan = true end
    if pending then return end
    pending = true
    C_Timer.After(0.25, Safe(function()
        pending = false
        if needScan then
            needScan = false
            ScanQuestLog()
        end
        RefreshAll()
    end))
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

local SHOW_ALIASES = {
    nameplate = "nameplate", nameplates = "nameplate", plate = "nameplate", placa = "nameplate", placas = "nameplate",
    target = "target", objetivo = "target",
    both = "both", ambos = "both", ambas = "both",
}

local function ShowText()
    if db.show == "target" then return L.SHOW_TARGET end
    if db.show == "both" then return L.SHOW_BOTH end
    return L.SHOW_NAMEPLATE
end

local function PrintHelp()
    Msg(L.HELP_TITLE)
    print(L.HELP_ONOFF:format(OnOff(db.enabled)))
    print(L.HELP_ADD)
    print(L.HELP_REMOVE)
    print(L.HELP_LIST)
    print(L.HELP_SIZE:format(db.size))
    print(L.HELP_XY:format(db.x, db.y))
    print(L.HELP_SHOW:format(ShowText()))
    print(L.HELP_TXY:format(db.targetX, db.targetY))
    print(L.HELP_QUESTIE:format(OnOff(db.useQuestie), OnOff(QuestieReady())))
    print(L.HELP_POLESTAR:format(OnOff(db.usePolestar), OnOff(PolestarReady())))
    print(L.HELP_TEST)
    print(L.HELP_WHY)
    print(L.HELP_ERRORS:format(#db.errors))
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
        print("  " .. tostring(name) .. " (" .. tostring(npcId) .. ")")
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
handlers.tx = NumberSetter("targetX", -200, 200)
handlers.ty = NumberSetter("targetY", -200, 200)

handlers.show = function(arg)
    local mode = arg and SHOW_ALIASES[arg]
    if mode then db.show = mode end
    Msg(L.SHOW_STATE:format(ShowText()))
    RefreshAll()
end

handlers.questie = function(arg)
    if arg == "on" then db.useQuestie = true
    elseif arg == "off" then db.useQuestie = false
    end
    Msg(L.QUESTIE_STATE:format(OnOff(db.useQuestie), OnOff(QuestieReady())))
    RefreshAll()
end

handlers.polestar = function(arg)
    if arg == "on" then db.usePolestar = true
    elseif arg == "off" then db.usePolestar = false
    end
    Msg(L.POLESTAR_STATE:format(OnOff(db.usePolestar), OnOff(PolestarReady())))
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
    local polestar = PolestarReady() and (FromPolestar(npcId) and L.WHY_Q_YES or L.WHY_Q_NO) or L.WHY_P_OFF
    local log = FromQuestLog(name) and L.WHY_LOG_YES or L.WHY_LOG_NO
    local tooltip = FromTooltip("target") and L.WHY_Q_YES or L.WHY_Q_NO
    print(L.WHY_DETAIL:format(questie, polestar, log, tooltip, FromManual(npcId) and L.YES or L.NO))
    if not mark then
        print(L.WHY_HINT)
    end
end

handlers.errors = function(arg)
    if arg == "clear" then
        wipe(db.errors)
        Msg(L.ERRORS_CLEARED)
        return
    end
    if #db.errors == 0 then
        Msg(L.ERRORS_NONE:format(VERSION))
        return
    end
    Msg(L.ERRORS_TITLE:format(VERSION))
    for i, e in ipairs(db.errors) do
        print(("  %d. [%s] v%s: %s"):format(i, tostring(e.time or "?"), tostring(e.version or "?"), FirstLine(e.message)))
    end
    -- The stack of the most recent one says where in the code it happened.
    local stack = db.errors[1].stack
    if type(stack) == "string" and stack ~= "" then
        for line in stack:gmatch("[^\n]+") do print("     " .. line) end
    end
end

handlers.reset = function()
    db.size, db.x, db.y = DEFAULTS.size, DEFAULTS.x, DEFAULTS.y
    db.targetX, db.targetY = DEFAULTS.targetX, DEFAULTS.targetY
    Msg(L.RESET_DONE)
    RefreshAll()
end

SLASH_QUESTBANG1 = "/qb"
SLASH_QUESTBANG2 = "/questbang"
SlashCmdList.QUESTBANG = Safe(function(input)
    if not db then return end
    local cmd, arg = strtrim(input or ""):match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    local h = handlers[cmd]
    if h then
        h(arg ~= "" and arg:lower() or nil)
    else
        PrintHelp()
    end
end)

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
events:RegisterEvent("UNIT_NAME_UPDATE") -- a mob that turns into another (Deep Strider -> Zapped Deep Strider)
events:RegisterEvent("PLAYER_TARGET_CHANGED")
if events.RegisterUnitEvent then
    events:RegisterUnitEvent("UNIT_HEALTH", "target") -- the target dies: its ! goes away
else
    events:RegisterEvent("UNIT_HEALTH")
end

local questieHooked, polestarHooked = false, false

local function HookQuestie()
    if questieHooked then return end
    local Q = _G.Questie
    if not (type(Q) == "table" and type(Q.API) == "table") then return end
    questieHooked = true
    if Q.API.RegisterOnReady then
        pcall(Q.API.RegisterOnReady, Safe(function() RequestRefresh(false) end))
    end
    if Q.API.RegisterForQuestUpdates then
        pcall(Q.API.RegisterForQuestUpdates, Safe(function() RequestRefresh(true) end))
    end
end

-- Polestar updates its objective index a moment after the quest log changes:
-- refresh again when it says so, so a finished objective loses the "!" at once.
local function HookPolestar()
    if polestarHooked then return end
    local P = _G.Polestar
    if not (type(P) == "table" and type(P.On) == "function") then return end
    polestarHooked = true
    local refresh = Safe(function() RequestRefresh(false) end)
    pcall(P.On, "QUESTDB_UPDATED", refresh)
    pcall(P.On, "QUESTDB_STARTED", refresh)
end

local function InitDB()
    if type(QuestBangDB) ~= "table" then QuestBangDB = {} end
    db = QuestBangDB
    for k, v in pairs(DEFAULTS) do
        if db[k] == nil or (type(v) == "table" and type(db[k]) ~= "table") then
            db[k] = type(v) == "table" and {} or v
        end
    end
end

local function OnEvent(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON_NAME then
            InitDB()
            if _G.Questie then HookQuestie() end
            if _G.Polestar then HookPolestar() end
        elseif arg1 == "Questie" and db then
            HookQuestie()
        elseif arg1 == "Polestar" and db then
            HookPolestar()
        end
        return
    end

    if not db or paused then return end

    if event == "PLAYER_ENTERING_WORLD" then
        if _G.Polestar then HookPolestar() end
        CollectExistingPlates()
        RequestRefresh(true)
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        activeUnits[arg1] = true
        UpdateUnit(arg1)
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        activeUnits[arg1] = nil
        HideIcon(arg1)
    elseif event == "UNIT_NAME_UPDATE" then
        if arg1 and activeUnits[arg1] then UpdateUnit(arg1) end
        if arg1 == "target" then UpdateTarget() end
    elseif event == "PLAYER_TARGET_CHANGED" then
        UpdateTarget()
    elseif event == "UNIT_HEALTH" then
        -- Fires many times a second in combat: only look for the target dying.
        if arg1 == "target" and targetIcon and targetIcon:IsShown() and UnitIsDead("target") then
            HideTargetIcon()
        end
    elseif event == "QUEST_LOG_UPDATE" then
        RequestRefresh(true)
    elseif event == "UNIT_QUEST_LOG_CHANGED" then
        if arg1 == "player" then RequestRefresh(true) end
    end
end

local SafeOnEvent = Safe(OnEvent)
events:SetScript("OnEvent", function(self, event, arg1, ...)
    -- UNIT_HEALTH can fire for every unit very often: drop the others before any work.
    if event == "UNIT_HEALTH" and arg1 ~= "target" then return end
    return SafeOnEvent(self, event, arg1, ...)
end)
