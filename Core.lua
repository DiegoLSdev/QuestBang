-- QuestBang: "!" amarilla a la izquierda de la barra de vida de los mobs de misión.
-- Fuentes (en este orden):
--   1. Questie (si está cargado): sabe qué mobs cuentan para matar y cuáles sueltan objetos de misión.
--   2. Registro de misiones: objetivos de "matar" sin terminar cuyo texto contiene el nombre del mob.
--   3. Lista manual: /qb add con el mob seleccionado.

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
    manual = {}, -- [npcId] = nombre
}

local db
local activeUnits = {}   -- [unitToken] = true mientras su placa existe
local icons = {}         -- [unitToken] = frame del icono
local pool = {}
local questTexts = {}    -- textos en minúsculas de objetivos "monster" sin terminar
local testMode = false

local function Msg(text)
    print(PREFIX .. text)
end

local function IsSecret(value)
    return issecretvalue and issecretvalue(value)
end

---------------------------------------------------------------------------
-- Identificar la unidad
---------------------------------------------------------------------------

--- Devuelve guid, npcId, nombre de una criatura, o nil si no se puede leer.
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
-- Fuentes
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

--- Devuelve true y el motivo si el mob debe llevar "!".
local function ShouldMark(unit)
    if UnitIsDead(unit) or UnitIsPlayer(unit) then return false end
    local guid, npcId, name = GetNpcInfo(unit)
    if not guid then return false end

    if FromManual(npcId) then return true, "lista manual" end
    if FromQuestie(guid) then return true, "Questie" end
    if FromQuestLog(name) then return true, "registro de misiones" end
    return false
end

---------------------------------------------------------------------------
-- Iconos
---------------------------------------------------------------------------

local function FindAnchor(plate)
    local uf = plate.UnitFrame
    local bar = uf and (uf.healthBar or (uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar))
    if bar and bar:IsVisible() then
        return bar
    end
    -- Si otro addon (Platynator, etc.) oculta la barra de Blizzard, usamos la placa.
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
-- Comandos
---------------------------------------------------------------------------

local function OnOff(v) return v and "|cff00ff00sí|r" or "|cffff4040no|r" end

local function PrintHelp()
    Msg("comandos:")
    print("  /qb on | off  - activar o desactivar (ahora: " .. OnOff(db.enabled) .. ")")
    print("  /qb add  - marcar el mob seleccionado siempre")
    print("  /qb remove  - quitar el mob seleccionado de la lista")
    print("  /qb list | clear  - ver o vaciar la lista manual")
    print("  /qb size N  - tamaño del icono (ahora " .. db.size .. ")")
    print("  /qb x N | y N  - mover el icono (ahora x=" .. db.x .. " y=" .. db.y .. ")")
    print("  /qb questie on | off  - usar Questie (ahora: " .. OnOff(db.useQuestie) ..
        ", cargado: " .. OnOff(QuestieReady()) .. ")")
    print("  /qb test  - poner la ! en todos los mobs para colocarla")
    print("  /qb why  - por qué el mob seleccionado lleva (o no) la !")
    print("  /qb reset  - volver a la posición y tamaño por defecto")
end

local function TargetNpc()
    local guid, npcId, name = GetNpcInfo("target")
    if not guid then
        Msg("selecciona primero un mob (no un jugador).")
        return
    end
    return npcId, name or ("NPC " .. npcId)
end

local handlers = {}

handlers.on = function() db.enabled = true; Msg("activado."); RefreshAll() end
handlers.off = function() db.enabled = false; Msg("desactivado."); RefreshAll() end

handlers.add = function()
    local npcId, name = TargetNpc()
    if not npcId then return end
    db.manual[npcId] = name
    Msg(name .. " añadido a la lista.")
    RefreshAll()
end

handlers.remove = function()
    local npcId, name = TargetNpc()
    if not npcId then return end
    if db.manual[npcId] then
        db.manual[npcId] = nil
        Msg(name .. " quitado de la lista.")
    else
        Msg(name .. " no estaba en la lista.")
    end
    RefreshAll()
end

handlers.list = function()
    local any = false
    for npcId, name in pairs(db.manual) do
        if not any then Msg("lista manual:") end
        any = true
        print("  " .. name .. " (" .. npcId .. ")")
    end
    if not any then Msg("la lista manual está vacía.") end
end

handlers.clear = function()
    wipe(db.manual)
    Msg("lista manual vaciada.")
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
    Msg("usar Questie: " .. OnOff(db.useQuestie) .. " (cargado: " .. OnOff(QuestieReady()) .. ")")
    RefreshAll()
end

handlers.test = function()
    testMode = not testMode
    Msg(testMode and "modo prueba ACTIVADO: la ! sale en todos los mobs. Repite /qb test para salir."
        or "modo prueba desactivado.")
    RefreshAll()
end

handlers.why = function()
    local guid, npcId, name = GetNpcInfo("target")
    if not guid then
        Msg("selecciona primero un mob (no un jugador). Dentro de mazmorras puede que el juego no deje leerlo.")
        return
    end
    ScanQuestLog()
    local mark, reason = ShouldMark("target")
    Msg((name or "?") .. " (NPC " .. npcId .. "): " ..
        (mark and ("|cff00ff00lleva la !|r por " .. reason) or "|cffff4040no lleva la !|r"))
    print("  Questie: " .. (QuestieReady() and (FromQuestie(guid) and "es objetivo" or "no es objetivo") or "no cargado")
        .. " | registro: " .. (FromQuestLog(name) and "coincide" or "no coincide")
        .. " | lista manual: " .. (FromManual(npcId) and "sí" or "no"))
    if not mark then
        print("  Si es de una misión de objetos y Questie no lo sabe, usa /qb add.")
    end
end

handlers.reset = function()
    db.size, db.x, db.y = DEFAULTS.size, DEFAULTS.x, DEFAULTS.y
    Msg("posición y tamaño por defecto.")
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
-- Eventos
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
