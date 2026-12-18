-- QuestBang: yellow "!" to the left of the health bar on quest mobs' nameplates
-- and/or the target frame. It works on its own (no quest addon needed) and the same
-- with an English or a Spanish client. Sources, in order:
--   1. Manual list: /qb add with the mob targeted.
--   2. Questie (optional, if loaded): kill-objective mobs and mobs that drop quest items.
--   2b. Built-in quest database (Data.lua, from pfQuest, MIT): for every classic quest, the
--      NPC ids to kill and the NPC ids that drop its items, including items that are not
--      objectives themselves (A Sample of Slime...: Felwood Slime Samples from oozes).
--   3. Learned: a mob whose kill or loot made an objective go up is remembered by NPC id
--      (any language, any objective wording, item drops too).
--   4. Quest log: unfinished kill objectives whose name matches the mob's name, allowing
--      English and Spanish plurals ("Winterfall Pathfinders" for "Winterfall Pathfinder",
--      "Rastreadores ..." for "Rastreador ...") and accents.
--   5. The game's own unit tooltip: quest objective lines the client adds to it.
--
-- Errors: every entry point (events, timers, slash commands, callbacks from other
-- addons) runs protected. An error is reported once in chat as "QuestBang: error ...",
-- kept in QuestBangDB.errors (/qb errors) and never breaks the game or other addons.

local ADDON_NAME, ns = ...
ns = type(ns) == "table" and ns or {}

local VERSION = "1.4.0"
local ICON_TEXTURE = "Interface\\GossipFrame\\AvailableQuestIcon"
local PREFIX = "|cffffd100QuestBang|r: "
local ISSUES_URL = "https://github.com/DiegoLSdev/QuestBang/issues"
local MAX_SAVED_ERRORS = 10
local MAX_ERRORS_BEFORE_PAUSE = 25

local DEFAULTS = {
    enabled = true,
    useQuestie = true,
    useQuestLog = true,
    useDatabase = true,
    useLearning = true,
    useTooltip = true,
    show = "both", -- where the ! goes: "nameplate", "target" or "both"
    size = 18,
    x = -2,
    y = 0,
    targetX = -2, -- position on the target frame
    targetY = 0,
    manual = {}, -- [npcId] = name
    learned = {}, -- [npcId] = { name =, objectives = { ["questID:index"] = true } }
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
    HELP_QUESTS = "  /qb quests  - list the objectives QuestBang reads from your quest log",
    HELP_LEARNED = "  /qb learned [clear]  - mobs learned from your kills and loot (now: %d)",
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
    QUESTS_TITLE = "unfinished objectives in your quest log:",
    QUESTS_NONE = "no unfinished objectives in your quest log.",
    QUESTS_QUEST = "  %s",
    QUESTS_LINE = "     [%s] %s",
    QUESTS_UNNAMED = "(no name yet: the game hasn't loaded it)",
    TYPE_MONSTER = "kill",
    TYPE_ITEM = "item",
    LEARNED_TITLE = "mobs learned from your kills and loot:",
    LEARNED_EMPTY = "no mobs learned yet: kill or loot a quest mob and it will be remembered.",
    LEARNED_CLEARED = "learned mobs forgotten.",
    TEST_ON = "test mode ON: the ! shows on every mob. Type /qb test again to leave.",
    TEST_OFF = "test mode off.",
    SHOW_STATE = "the ! goes on: %s",
    SHOW_NAMEPLATE = "nameplates",
    SHOW_TARGET = "target frame",
    SHOW_BOTH = "nameplates and target frame",
    REASON_MANUAL = "manual list",
    REASON_QUESTIE = "Questie",
    REASON_LEARNED = "learned from your kills/loot",
    REASON_DATABASE = "quest database",
    REASON_LOG = "quest log",
    REASON_TOOLTIP = "game tooltip",
    WHY_MARKED = "|cff00ff00has the !|r because of: %s",
    WHY_NOT = "|cffff4040has no !|r",
    WHY_DETAIL = "  database: %s | Questie: %s | learned: %s | quest log: %s | tooltip: %s | manual list: %s",
    WHY_Q_YES = "objective",
    WHY_Q_NO = "not an objective",
    WHY_Q_OFF = "not loaded",
    WHY_LOG_YES = "match",
    WHY_LOG_NO = "no match",
    WHY_HINT = "  Item quest? Loot one and it is learned from then on, or use /qb add. /qb quests shows what the quest log says.",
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
    L.HELP_QUESTS = "  /qb quests  - ver los objetivos que QuestBang lee de tu registro de misiones"
    L.HELP_LEARNED = "  /qb learned [clear]  - mobs aprendidos al matar y despojar (ahora: %d)"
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
    L.QUESTS_TITLE = "objetivos sin terminar en tu registro de misiones:"
    L.QUESTS_NONE = "no hay objetivos sin terminar en tu registro de misiones."
    L.QUESTS_UNNAMED = "(aún sin nombre: el juego no lo ha cargado)"
    L.TYPE_MONSTER = "matar"
    L.TYPE_ITEM = "objeto"
    L.LEARNED_TITLE = "mobs aprendidos al matar y despojar:"
    L.LEARNED_EMPTY = "aún no hay mobs aprendidos: mata o despoja un mob de misión y se recordará."
    L.LEARNED_CLEARED = "mobs aprendidos olvidados."
    L.TEST_ON = "modo prueba ACTIVADO: la ! sale en todos los mobs. Repite /qb test para salir."
    L.TEST_OFF = "modo prueba desactivado."
    L.SHOW_STATE = "la ! sale en: %s"
    L.SHOW_NAMEPLATE = "las placas de vida"
    L.SHOW_TARGET = "el marco de objetivo"
    L.SHOW_BOTH = "las placas y el marco de objetivo"
    L.REASON_MANUAL = "lista manual"
    L.REASON_QUESTIE = "Questie"
    L.REASON_LEARNED = "aprendido al matar/despojar"
    L.REASON_DATABASE = "base de datos de misiones"
    L.REASON_LOG = "registro de misiones"
    L.REASON_TOOLTIP = "descripción del juego"
    L.WHY_MARKED = "|cff00ff00lleva la !|r por: %s"
    L.WHY_NOT = "|cffff4040no lleva la !|r"
    L.WHY_DETAIL = "  base de datos: %s | Questie: %s | aprendido: %s | registro: %s | descripción: %s | lista manual: %s"
    L.WHY_Q_YES = "es objetivo"
    L.WHY_Q_NO = "no es objetivo"
    L.WHY_Q_OFF = "no cargado"
    L.WHY_LOG_YES = "coincide"
    L.WHY_LOG_NO = "no coincide"
    L.WHY_HINT = "  ¿Misión de objetos? Despoja uno y se aprende para las siguientes, o usa /qb add. /qb quests muestra lo que dice el registro."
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
local objectives = {}    -- objectives in the quest log: see ScanQuestLog
local objectiveByKey = {} -- ["questID:index"] = objective
local questsInLog = {}   -- [questID] = { objectives = { ... }, complete = bool }
local dbIndex = {}       -- [npcId string] = { { questID =, kind = "k"|"i"|"u", item = itemID }, ... } for quests in the log
local lastCounts         -- ["questID:index"] = count at the previous scan (nil before the first)
local hasUnnamed = false -- a kill line without a name yet (the game fills it in later)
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

-- Names ------------------------------------------------------------------
-- Objective lines and unit names are compared as words, after lowercasing and
-- removing accents, so "Rastreador" and "rastreadores", "Dragón" and "dragones"
-- or "Pathfinder" and "Pathfinders" match. English and Spanish plurals.

local ACCENTS = {
    ["á"] = "a", ["à"] = "a", ["â"] = "a", ["ä"] = "a", ["Á"] = "a", ["À"] = "a", ["Â"] = "a", ["Ä"] = "a",
    ["é"] = "e", ["è"] = "e", ["ê"] = "e", ["ë"] = "e", ["É"] = "e", ["È"] = "e", ["Ê"] = "e", ["Ë"] = "e",
    ["í"] = "i", ["ì"] = "i", ["î"] = "i", ["ï"] = "i", ["Í"] = "i", ["Ì"] = "i", ["Î"] = "i", ["Ï"] = "i",
    ["ó"] = "o", ["ò"] = "o", ["ô"] = "o", ["ö"] = "o", ["Ó"] = "o", ["Ò"] = "o", ["Ô"] = "o", ["Ö"] = "o",
    ["ú"] = "u", ["ù"] = "u", ["û"] = "u", ["ü"] = "u", ["Ú"] = "u", ["Ù"] = "u", ["Û"] = "u", ["Ü"] = "u",
    ["ñ"] = "n", ["Ñ"] = "n", ["ç"] = "c", ["Ç"] = "c",
}

--- Lowercase words of a text, without accents or punctuation.
local function Words(text)
    local s = text:gsub("[\195][\128-\191]", ACCENTS):lower()
    s = s:gsub("'", "")
    local out = {}
    for w in s:gmatch("[%w]+") do out[#out + 1] = w end
    return out
end

--- Whether objective word b is name word a or one of its plurals (English or Spanish).
local function WordMatches(a, b)
    if a == b or b == a .. "s" or b == a .. "es" then return true end
    local stem = a:sub(1, -2)
    local last = a:sub(-1)
    if last == "y" and b == stem .. "ies" then return true end     -- Harpy -> Harpies
    if last == "f" and b == stem .. "ves" then return true end     -- Wolf -> Wolves
    if last == "z" and b == stem .. "ces" then return true end     -- Lombriz -> Lombrices
    if a:sub(-2) == "fe" and b == a:sub(1, -3) .. "ves" then return true end
    if a:sub(-3) == "man" and b == a:sub(1, -4) .. "men" then return true end -- Watchman -> Watchmen
    return false
end

--- Whether the mob name's words appear, in order and together, in the objective's words.
local function NameInWords(nameWords, lineWords)
    local n = #nameWords
    if n == 0 then return false end
    for start = 1, #lineWords - n + 1 do
        local all = true
        for i = 1, n do
            if not WordMatches(nameWords[i], lineWords[start + i - 1]) then
                all = false
                break
            end
        end
        if all then return true end
    end
    return false
end

--- An objective line's name: its text without the counts ("Kobold Vermin slain: 3/10",
--- on some clients "3/10 Kobold Vermin slain"). A line of counts alone has no name yet.
local function ObjectiveLabel(text)
    local s = text:gsub("|4[^|;]*;", ""):gsub("\194\160", " ")
    s = s:gsub("^%s*%d+%s*/%s*%d+%s*", ""):gsub("[%s:]*%d+%s*/%s*%d+%s*$", "")
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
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
        if info then return info.questID, info.isHeader, info.title end
    elseif GetQuestLogTitle then
        local title, _, _, isHeader, _, _, _, questID = GetQuestLogTitle(index)
        return questID, isHeader, title
    end
end

-- Learning from kills and loot ---------------------------------------------
-- When a kill objective goes up right after a mob died, or an item objective
-- right after looting a corpse, that mob is remembered (by NPC id) for that
-- objective. Only when one kind of mob can have done it, so it never guesses.

local DEATH_WINDOW = 4  -- seconds between a death and the objective going up
local LOOT_WINDOW = 4   -- seconds after the loot window closes
local recentDeaths = {} -- { npcId =, name =, t = }
local deathSeen = {}    -- [guid] = true: each death counted once
local deathSeenCount = 0
local lootSources = {}  -- [npcId] = name, corpses in the open loot window
local lootOpen, lootClosedAt = false, nil

local function Now() return GetTime and GetTime() or 0 end

local function RecordDeath(unit)
    if not (UnitIsDead and UnitIsDead(unit)) then return end
    local guid, npcId, name = GetNpcInfo(unit)
    if not guid or deathSeen[guid] then return end
    if deathSeenCount > 500 then wipe(deathSeen); deathSeenCount = 0 end
    deathSeen[guid] = true
    deathSeenCount = deathSeenCount + 1
    local now = Now()
    for i = #recentDeaths, 1, -1 do
        if now - recentDeaths[i].t > DEATH_WINDOW * 3 then table.remove(recentDeaths, i) end
    end
    recentDeaths[#recentDeaths + 1] = { npcId = npcId, name = name, t = now }
end

local function NpcIdFromGUID(guid)
    if type(guid) ~= "string" or IsSecret(guid) then return end
    local kind, _, _, _, _, npcId = strsplit("-", guid)
    if (kind == "Creature" or kind == "Vehicle") and npcId then return npcId end
end

local function RecordLootSources()
    wipe(lootSources)
    lootOpen, lootClosedAt = true, nil
    if not (GetNumLootItems and GetLootSourceInfo) then
        -- Client without loot sources: the dead target is the corpse being looted.
        local guid, npcId, name = GetNpcInfo("target")
        if guid and UnitIsDead and UnitIsDead("target") then lootSources[npcId] = name end
        return
    end
    for slot = 1, GetNumLootItems() or 0 do
        local info = { GetLootSourceInfo(slot) }
        for i = 1, #info, 2 do
            local npcId = NpcIdFromGUID(info[i])
            if npcId then lootSources[npcId] = lootSources[npcId] or false end
        end
    end
    -- Names, when the corpse is the target or the mouseover.
    for _, unit in ipairs({ "target", "mouseover" }) do
        local guid, npcId, name = GetNpcInfo(unit)
        if guid and lootSources[npcId] == false then lootSources[npcId] = name end
    end
end

--- The one kind of mob that can explain an objective going up, or nil.
local function PickCandidate(candidates, objective)
    local only, count = nil, 0
    for npcId in pairs(candidates) do
        only, count = npcId, count + 1
    end
    if count == 1 then return only end
    if count == 0 then return end
    -- Several kinds died: keep the ones whose name is the objective's.
    local match, matches = nil, 0
    for npcId, name in pairs(candidates) do
        if type(name) == "string" and NameInWords(Words(name), objective.words) then
            match, matches = npcId, matches + 1
        end
    end
    if matches == 1 then return match end
end

local function Learn(npcId, name, objective)
    local entry = db.learned[npcId]
    if type(entry) ~= "table" or type(entry.objectives) ~= "table" then
        entry = { objectives = {} }
        db.learned[npcId] = entry
    end
    if type(name) == "string" then entry.name = name end
    entry.objectives[objective.key] = true
end

--- Compares the objective counts with the previous scan and learns who made them go up.
local function LearnFromProgress(counts)
    if not db.useLearning or not lastCounts then return end
    local now = Now()
    for key, count in pairs(counts) do
        local before = lastCounts[key]
        local o = objectiveByKey[key]
        if o and before and count > before then
            local candidates = {}
            if o.type == "monster" then
                for _, d in ipairs(recentDeaths) do
                    if now - d.t <= DEATH_WINDOW then
                        candidates[d.npcId] = d.name or candidates[d.npcId] or false
                    end
                end
            elseif o.type == "item" then
                if lootOpen or (lootClosedAt and now - lootClosedAt <= LOOT_WINDOW) then
                    for npcId, name in pairs(lootSources) do candidates[npcId] = name end
                end
                if not next(candidates) and UnitIsDead and UnitIsDead("target") then
                    -- An item made by using a quest item on a corpse (an ooze jar): the targeted corpse.
                    local guid, npcId, name = GetNpcInfo("target")
                    if guid then candidates[npcId] = name end
                end
            end
            local npcId = PickCandidate(candidates, o)
            if npcId then Learn(npcId, candidates[npcId], o) end
        end
    end
end

local BuildDatabaseIndex -- below

local function ScanQuestLog()
    wipe(objectives)
    wipe(objectiveByKey)
    wipe(questsInLog)
    hasUnnamed = false
    if not (C_QuestLog and C_QuestLog.GetQuestObjectives) then return end

    local counts = {}
    for i = 1, GetNumEntries() do
        local questID, isHeader, title = GetEntry(i)
        if type(questID) == "number" and questID > 0 and not isHeader then
            local quest = { objectives = {} }
            questsInLog[questID] = quest
            local ok, list = pcall(C_QuestLog.GetQuestObjectives, questID)
            if ok and type(list) == "table" then
                for index, o in ipairs(list) do
                    if type(o) == "table" and not IsSecret(o.text) then
                        local text = type(o.text) == "string" and o.text or ""
                        local have, need = tonumber(o.numFulfilled), tonumber(o.numRequired)
                        local finished = o.finished and true or false
                        if not finished and have and need and need > 0 and have >= need then finished = true end
                        local label = ObjectiveLabel(text)
                        local entry = {
                            key = questID .. ":" .. index,
                            questID = questID,
                            title = type(title) == "string" and title or tostring(questID),
                            type = type(o.type) == "string" and o.type or "",
                            finished = finished,
                            text = text,
                            label = label,
                            words = Words(label),
                        }
                        objectives[#objectives + 1] = entry
                        objectiveByKey[entry.key] = entry
                        quest.objectives[#quest.objectives + 1] = entry
                        if have then counts[entry.key] = have end
                        if entry.type == "monster" and not finished and #entry.words <= 1 then
                            -- " slain: 0/8": the game hasn't loaded the name yet.
                            hasUnnamed = true
                        end
                    end
                end
            end
        end
    end

    for questID, quest in pairs(questsInLog) do
        local done = #quest.objectives > 0
        for _, o in ipairs(quest.objectives) do
            if not o.finished then done = false break end
        end
        if not done and C_QuestLog.IsComplete then
            local ok, complete = pcall(C_QuestLog.IsComplete, questID)
            if ok and complete == true then done = true end
        end
        quest.complete = done
    end

    BuildDatabaseIndex()
    LearnFromProgress(counts)
    lastCounts = counts
end

-- Quest database ---------------------------------------------------------
-- Data.lua: for each quest id, the NPC ids to kill (k), the NPC ids that drop each
-- of its items (i) and the NPC ids to use a quest item on (u). Only the quests in
-- the log are indexed. By ids: the same with any client language.

BuildDatabaseIndex = function()
    wipe(dbIndex)
    local data = ns.Data
    if type(data) ~= "table" then return end
    for questID, quest in pairs(questsInLog) do
        local entry = not quest.complete and data[questID]
        if type(entry) == "table" then
            local function add(npc, kind, item)
                local key = tostring(npc)
                local list = dbIndex[key]
                if not list then list = {} dbIndex[key] = list end
                list[#list + 1] = { questID = questID, kind = kind, item = item }
            end
            for _, npc in ipairs(entry.k or {}) do add(npc, "k") end
            for _, npc in ipairs(entry.u or {}) do add(npc, "u") end
            for item, npcs in pairs(entry.i or {}) do
                for _, npc in ipairs(npcs) do add(npc, "i", item) end
            end
        end
    end
end

local function ItemName(itemID)
    local name
    if C_Item and C_Item.GetItemNameByID then
        local ok, n = pcall(C_Item.GetItemNameByID, itemID)
        if ok then name = n end
    end
    if not name and GetItemInfo then
        local ok, n = pcall(GetItemInfo, itemID)
        if ok then name = n end
    end
    if type(name) == "string" and not IsSecret(name) and name ~= "" then return name end
end

--- Whether a quest still needs this mob, for one database link.
local function LinkNeeded(link, name)
    local quest = questsInLog[link.questID]
    if not quest or quest.complete then return false end
    local wanted = link.kind == "k" and "monster" or link.kind == "i" and "item" or nil
    if wanted then
        -- The objective line this link is about, when its name says so: its own state counts.
        local words
        if link.kind == "k" then
            words = type(name) == "string" and Words(name)
        else
            local itemName = ItemName(link.item)
            words = itemName and Words(itemName)
        end
        local matched, open = false, false
        if words and #words > 0 then
            for _, o in ipairs(quest.objectives) do
                if o.type == wanted and NameInWords(words, o.words) then
                    matched = true
                    if not o.finished then open = true end
                end
            end
        end
        if matched then return open end
    end
    -- No line names it (an item that isn't an objective itself, a name not loaded yet):
    -- the mob is needed while the quest isn't complete.
    return true
end

local function FromDatabase(npcId, name)
    if not db.useDatabase then return false end
    local links = dbIndex[npcId]
    if not links then return false end
    for _, link in ipairs(links) do
        if LinkNeeded(link, name) then return true end
    end
    return false
end

local function FromQuestLog(name)
    if not db.useQuestLog or type(name) ~= "string" then return false end
    local nameWords = Words(name)
    for _, o in ipairs(objectives) do
        if o.type == "monster" and not o.finished and NameInWords(nameWords, o.words) then
            return true
        end
    end
    return false
end

local function FromLearned(npcId)
    if not db.useLearning then return false end
    local entry = db.learned[npcId]
    if type(entry) ~= "table" or type(entry.objectives) ~= "table" then return false end
    for key in pairs(entry.objectives) do
        local o = objectiveByKey[key]
        if o and not o.finished then return true end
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
    if FromDatabase(npcId, name) then return true, L.REASON_DATABASE end
    if FromLearned(npcId) then return true, L.REASON_LEARNED end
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

local function CountLearned()
    local n = 0
    for _ in pairs(db.learned) do n = n + 1 end
    return n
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
    print(L.HELP_QUESTS)
    print(L.HELP_LEARNED:format(CountLearned()))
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
    if mode then
        db.show = mode
        db.showChosen = true
    end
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

handlers.quests = function()
    ScanQuestLog()
    local lastQuest, any = nil, false
    for _, o in ipairs(objectives) do
        if not o.finished and (o.type == "monster" or o.type == "item") then
            if not any then Msg(L.QUESTS_TITLE) end
            any = true
            if o.questID ~= lastQuest then
                print(L.QUESTS_QUEST:format(o.title))
                lastQuest = o.questID
            end
            local kind = o.type == "monster" and L.TYPE_MONSTER or L.TYPE_ITEM
            local text = o.text ~= "" and o.text or L.QUESTS_UNNAMED
            if o.type == "monster" and #o.words <= 1 then text = text .. " " .. L.QUESTS_UNNAMED end
            print(L.QUESTS_LINE:format(kind, text))
        end
    end
    if not any then Msg(L.QUESTS_NONE) end
end

handlers.learned = function(arg)
    if arg == "clear" then
        wipe(db.learned)
        Msg(L.LEARNED_CLEARED)
        RefreshAll()
        return
    end
    ScanQuestLog()
    local any = false
    for npcId, entry in pairs(db.learned) do
        if type(entry) == "table" and type(entry.objectives) == "table" then
            if not any then Msg(L.LEARNED_TITLE) end
            any = true
            local quests = {}
            for key in pairs(entry.objectives) do
                local o = objectiveByKey[key]
                quests[#quests + 1] = o and o.title or key
            end
            table.sort(quests)
            print("  " .. tostring(entry.name or ("NPC " .. npcId)) .. " (" .. tostring(npcId) .. "): " .. table.concat(quests, ", "))
        end
    end
    if not any then Msg(L.LEARNED_EMPTY) end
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
    local learned = FromLearned(npcId) and L.YES or L.NO
    local database = FromDatabase(npcId, name) and L.YES or L.NO
    local log = FromQuestLog(name) and L.WHY_LOG_YES or L.WHY_LOG_NO
    local tooltip = FromTooltip("target") and L.WHY_Q_YES or L.WHY_Q_NO
    print(L.WHY_DETAIL:format(database, questie, learned, log, tooltip, FromManual(npcId) and L.YES or L.NO))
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
events:RegisterEvent("UNIT_HEALTH")   -- a mob dies: the target's ! goes away, and kills are learned
events:RegisterEvent("LOOT_OPENED")   -- which corpses are being looted, to learn item drops
events:RegisterEvent("LOOT_CLOSED")

local questieHooked = false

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

local function InitDB()
    if type(QuestBangDB) ~= "table" then QuestBangDB = {} end
    db = QuestBangDB
    for k, v in pairs(DEFAULTS) do
        if db[k] == nil or (type(v) == "table" and type(db[k]) ~= "table") then
            db[k] = type(v) == "table" and {} or v
        end
    end
    -- 1.3.0: the ! goes on the target frame too unless the player chose otherwise
    -- (before, "nameplate" was the default, so with nameplates off nothing showed).
    if not db.showChosen then db.show = "both" end
    db.usePolestar = nil
end

local function OnEvent(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON_NAME then
            InitDB()
            if _G.Questie then HookQuestie() end
        elseif arg1 == "Questie" and db then
            HookQuestie()
        end
        return
    end

    if not db or paused then return end

    if event == "PLAYER_ENTERING_WORLD" then
        CollectExistingPlates()
        RequestRefresh(true)
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        activeUnits[arg1] = true
        -- A kill line without its name gets it once the game has seen the mob: read again.
        if hasUnnamed then RequestRefresh(true) end
        UpdateUnit(arg1)
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        RecordDeath(arg1) -- a mob's nameplate goes away when it dies
        activeUnits[arg1] = nil
        HideIcon(arg1)
    elseif event == "UNIT_NAME_UPDATE" then
        if arg1 and activeUnits[arg1] then UpdateUnit(arg1) end
        if arg1 == "target" then UpdateTarget() end
    elseif event == "PLAYER_TARGET_CHANGED" then
        UpdateTarget()
    elseif event == "UNIT_HEALTH" then
        RecordDeath(arg1)
        if arg1 == "target" and targetIcon and targetIcon:IsShown() and UnitIsDead("target") then
            HideTargetIcon()
        end
    elseif event == "LOOT_OPENED" then
        RecordLootSources()
    elseif event == "LOOT_CLOSED" then
        lootOpen, lootClosedAt = false, Now()
    elseif event == "QUEST_LOG_UPDATE" then
        RequestRefresh(true)
    elseif event == "UNIT_QUEST_LOG_CHANGED" then
        if arg1 == "player" then RequestRefresh(true) end
    end
end

local SafeOnEvent = Safe(OnEvent)
events:SetScript("OnEvent", function(self, event, arg1, ...)
    -- UNIT_HEALTH fires for every unit very often: only the target and mobs with a nameplate.
    if event == "UNIT_HEALTH" and arg1 ~= "target" and not activeUnits[arg1] then return end
    return SafeOnEvent(self, event, arg1, ...)
end)
