local ADDON, ns = ...

-- Crit detection and playback.
--
-- The Forever client forbids addons to register COMBAT_LOG_EVENT_UNFILTERED,
-- so crits come from UNIT_COMBAT: the event behind the hit numbers on unit
-- frames. It carries a CRITICAL flag but no source, so a crit counts as the
-- player's own only when it lines up with something the player just did (a
-- cast, a channel or a melee swing). See WasMine.

local DEFAULTS = {
    enabled = true,
    volume = 150,       -- percent, above 100 by playing a second copy on top
    channel = "Master",
    chance = 100,       -- percent of crits that meow
    cooldown = 1,       -- seconds between two meows
    onlyMine = true,    -- drop crits that don't line up with an own action
    nameplates = true,  -- crits on mobs other than the target (needs enemy nameplates)
    killGuess = true,   -- killing blows lose the CRITICAL flag; guess them by size
    critHeals = false,
    popup = true,       -- show a head with every meow
    popupSize = 100,    -- percent
    popupX = 0,         -- from the middle of the screen
    popupY = 140,
    minimap = true,
    minimapAngle = 220, -- degrees around the minimap, measured from the right
    muted = {},         -- [file] = true for meows switched off
    count = 0,
}

ns.CHANNELS = { "Master", "SFX", "Dialog", "Ambience" }
ns.CHANNEL_LABEL = {
    Master = "Gesamt", SFX = "Effekte", Dialog = "Dialog", Ambience = "Umgebung",
}

local db
local debugMode = false

local function Print(...)
    print("|cffff9ec8VoldeMiau|r", ...)
end
ns.Print = Print

local function Debug(...)
    if debugMode then
        Print("|cff888888[debug]|r", ...)
    end
end

-- In combat some values are secret on this client; comparing one is a Lua
-- error. Clients without secrets have no issecretvalue.
local IsSecret = rawget(_G, "issecretvalue")

local function Known(value)
    return not (IsSecret and IsSecret(value))
end

-- Playback --------------------------------------------------------------

local MAX_VOLUME = 200
ns.MAX_VOLUME = MAX_VOLUME

-- The file to use for a volume up to 100.
local function NearestVolume(volume)
    local best = ns.VOLUMES[#ns.VOLUMES]
    for _, v in ipairs(ns.VOLUMES) do
        if math.abs(v - volume) < math.abs(best - volume) then
            best = v
        end
    end
    return best
end

local function PlayFile(file, volume)
    return PlaySoundFile(("Interface\\AddOns\\%s\\sounds\\%s_%d.ogg"):format(
        ADDON, file, NearestVolume(volume)), db.channel)
end

-- Shuffle bag: every active meow plays once before one repeats, and the
-- last one of a round never opens the next.
local bag, bagPos, lastSound

function ns.ResetBag()
    bag = nil
end

local function NextSound()
    if not bag or bagPos > #bag then
        bag = {}
        for _, sound in ipairs(ns.SOUNDS) do
            if not db.muted[sound.file] then
                bag[#bag + 1] = sound
            end
        end
        for i = #bag, 2, -1 do
            local j = math.random(i)
            bag[i], bag[j] = bag[j], bag[i]
        end
        if #bag > 1 and bag[1] == lastSound then
            bag[1], bag[#bag] = bag[#bag], bag[1]
        end
        bagPos = 1
    end
    local sound = bag[bagPos]
    bagPos = bagPos + 1
    lastSound = sound or lastSound
    return sound
end

-- Some meows run for almost three seconds; two at once are just noise.
local playing, playingUntil = {}, 0

-- Plays one meow (an entry of ns.SOUNDS) with its head. Cuts off a meow that
-- is still running. Returns whether it played.
function ns.PlayMeow(sound)
    if GetTime() < playingUntil and StopSound then
        for _, handle in ipairs(playing) do
            StopSound(handle)
        end
    end
    playing[1], playing[2], playingUntil = nil, nil, 0
    local willPlay, handle = PlayFile(sound.file, math.min(db.volume, 100))
    if not willPlay then
        ns.HidePopup()
        Debug("nicht abgespielt:", sound.file, "- Kanal stumm oder Datei fehlt")
        return false
    end
    playing[1], playingUntil = handle, GetTime() + (sound.length or 0)
    -- The files are as loud as they can be. The same file started in the same
    -- frame adds up, so a second copy gives up to +6 dB.
    if db.volume > 100 then
        local ok, second = PlayFile(sound.file, db.volume - 100)
        if ok then playing[#playing + 1] = second end
    end
    ns.ShowPopup(sound)
    return true
end

-- One random meow. Returns whether one played.
function ns.Meow()
    local sound = NextSound()
    if not sound then
        return false
    end
    Debug("Miau:", sound.name)
    return ns.PlayMeow(sound)
end

local lastMeow = -math.huge

local function OnOwnCrit(why)
    if not db.enabled then
        return
    end
    local now = GetTime()
    if now - lastMeow < db.cooldown or now < playingUntil then
        Debug(why, "- noch im Mindestabstand oder das letzte Miau läuft noch")
        return
    end
    if db.chance < 100 and math.random(100) > db.chance then
        Debug(why, "- Zufall sagt nein")
        return
    end
    if ns.Meow() then
        lastMeow = now
        db.count = db.count + 1
        if ns.OnCountChanged then
            ns.OnCountChanged()
        end
    end
end

-- Whose crit was it -----------------------------------------------------

-- PLAYER_SWING fires when a swing starts; its hit shows up about half a
-- second later. Spells can fly for a while, so casts get a longer window.
-- A crit of someone else that lands inside a window still slips through;
-- DoT ticks and pet hits come without an own action and are missed.
local SLACK = 0.15
local SWING_WINDOW = 1
local CAST_WINDOW = 1.5
local RANGED_SWING = Enum and Enum.PlayerSwingType and Enum.PlayerSwingType.Ranged or 2
local AUTO_ATTACK = 6603

local lastSwing, lastCast = -100, -100
local channeling = false
local hasSwingEvent = false

local function Within(delta, window)
    return delta >= -SLACK and delta <= window
end

local function Swinging(time)
    if hasSwingEvent then
        return Within(time - lastSwing, SWING_WINDOW)
    end
    -- Without PLAYER_SWING: auto attack switched on is the best hint.
    if not IsCurrentSpell then return false end
    local active = IsCurrentSpell(AUTO_ATTACK)
    return Known(active) and active
end

local function WasMine(time, onTarget)
    if not db.onlyMine or channeling then
        return true
    end
    return Within(time - lastCast, CAST_WINDOW) or (onTarget and Swinging(time))
end

-- Changing detection options must invalidate delayed callbacks, even after re-enabling.
local generation = 0

local function IfMine(time, onTarget, why)
    if WasMine(time, onTarget) then
        OnOwnCrit(why)
        return
    end
    -- The cast event may arrive a moment after the hit it belongs to.
    local token = generation
    C_Timer.After(SLACK, function()
        if token ~= generation then return end
        if WasMine(time, onTarget) then
            OnOwnCrit(why)
        elseif debugMode then
            Debug(why, ("- nicht von dir (Schlag %+.2f s, Zauber %+.2f s)"):format(
                lastSwing - time, lastCast - time))
        end
    end)
end

-- The target also has a nameplate, so one hit can come twice in the same
-- frame. Everything of one frame is collected and judged once; a copy from
-- the target unit marks it as a hit on the target (for swings).
local pending

local function QueueCrit(onTarget, why)
    if pending then
        pending.onTarget = pending.onTarget or onTarget
        return
    end
    local crit = { time = GetTime(), onTarget = onTarget, why = why }
    pending = crit
    C_Timer.After(0, function()
        if pending ~= crit then return end
        pending = nil
        IfMine(crit.time, crit.onTarget, crit.why)
    end)
end

-- Killing blows ---------------------------------------------------------

-- A hit that kills comes without the CRITICAL flag even when it crit, and
-- while leveling most crits kill. A killing hit clearly above the biggest
-- recent plain hit of its school counts as a crit (crits do 1.5x to 2x).
local HISTORY = 15
local MIN_HISTORY = 3
local CRIT_FACTOR = 1.3
local KILL_WINDOW = 0.3
local history = {}
local hit = {} -- Reuse one slot. Only the most recent hit can still be a killing blow.
local checkingKill = false

function ns.ResetDetection()
    generation = generation + 1
    pending, hit.time = nil, nil
end

local function Remember()
    local list = history[hit.school]
    if not list then
        list = {}
        history[hit.school] = list
    end
    list[#list + 1] = hit.amount
    if #list > HISTORY then
        table.remove(list, 1)
    end
end

local function LooksLikeCrit()
    local list = history[hit.school]
    if not list or #list < MIN_HISTORY then
        return false
    end
    local biggest = math.max(unpack(list))
    return biggest > 0 and hit.amount >= biggest * CRIT_FACTOR
end

local function IsDead(unit)
    local dead = UnitIsDead(unit)
    return Known(dead) and dead and true or false
end

local function OnKill()
    local time = hit.time
    hit.time = nil
    if db.enabled and db.killGuess and LooksLikeCrit() then
        Debug("Todesstoß", hit.amount, "- sieht nach Crit aus")
        IfMine(time, true, "Todesstoß")
    end
end

-- Keep at most one timer in flight. If a newer hit replaced the old one,
-- wait only for the remainder of the newest hit's window.
local function CheckKill()
    checkingKill = false
    if not hit.time then return end
    local remaining = KILL_WINDOW - (GetTime() - hit.time)
    if remaining > 0.001 then
        checkingKill = true
        C_Timer.After(remaining, CheckKill)
        return
    end
    local exists = UnitExists("target")
    if Known(exists) and exists then
        if IsDead("target") then
            OnKill()
            return
        end
        Remember()
    end
    hit.time = nil
end

local function TrackHit(amount, school)
    hit.amount, hit.school, hit.time = amount, school or 0, GetTime()
    if IsDead("target") then
        OnKill()
    elseif not checkingKill then
        checkingKill = true
        C_Timer.After(KILL_WINDOW, CheckKill)
    end
end

-- Events ----------------------------------------------------------------

local function Hostile(unit)
    local canAttack = UnitCanAttack("player", unit)
    if not Known(canAttack) or not canAttack then
        return false
    end
    -- A mob tagged by players outside the group is their fight.
    if UnitIsTapDenied then
        local denied = UnitIsTapDenied(unit)
        if not Known(denied) or denied then
            return false
        end
    end
    return true
end

local function TargetIsPlayer()
    local same = UnitIsUnit("target", "player")
    return Known(same) and same and true or false
end

local function OnUnitCombat(unit, event, flags, amount, school)
    if not db.enabled or not Known(unit) or not Known(event) or not Known(flags) then
        return
    end
    if not Known(amount) then
        amount = nil
    end
    local isTarget = unit == "target"
    local isPlayer = unit == "player"
    local critical = flags == "CRITICAL"

    if event == "HEAL" then
        -- Heals on oneself come as "player"; the "target" copy would count twice.
        if db.critHeals and critical and (isPlayer or (isTarget and not TargetIsPlayer())) then
            QueueCrit(false, "Heil-Crit")
        end
        return
    end
    if event ~= "WOUND" then return end
    if not isTarget and not (critical and db.nameplates and unit:find("^nameplate")) then return end
    if not critical and not db.killGuess then return end
    if not Hostile(unit) then return end

    -- Any later wound rules out the previous hit, even if the new amount is hidden.
    if isTarget and hit.time then
        Remember()
        hit.time = nil
    end
    if critical then
        Debug(unit, "Crit", amount or "(geheim)")
        QueueCrit(isTarget, "Crit")
    elseif Known(school) and amount and amount > 0 then
        TrackHit(amount, school)
    end
end

local frame = CreateFrame("Frame")

local function TryRegister(event, unit)
    local ok, registered
    if unit then
        ok, registered = pcall(frame.RegisterUnitEvent, frame, event, unit)
    else
        ok, registered = pcall(frame.RegisterEvent, frame, event)
    end
    return ok and registered ~= false
end

local function CopyDefaults(target, defaults)
    for key, value in pairs(defaults) do
        if type(target[key]) ~= type(value) or (type(value) == "number" and
            (target[key] ~= target[key] or math.abs(target[key]) == math.huge)) then
            target[key] = type(value) == "table" and CopyDefaults({}, value) or value
        end
    end
    return target
end

local handlers = {}

function ns.NormalizeSettings(saved)
    local db = type(saved) == "table" and saved or {}
    -- Up to 1.1.0 the head sat at the side and 100 was the loudest. Both were
    -- saved without being chosen, so drop them once for the new defaults.
    if not db.version then
        if db.popupX == 260 and db.popupY == 120 then
            db.popupX, db.popupY = nil, nil
        end
        if db.volume == 100 then
            db.volume = nil
        end
        db.version = 2
    end
    CopyDefaults(db, DEFAULTS)
    if not ns.CHANNEL_LABEL[db.channel] then
        db.channel = DEFAULTS.channel
    end
    db.volume = math.max(25, math.min(MAX_VOLUME, db.volume))

    db.chance = math.max(10, math.min(100, db.chance))
    db.cooldown = math.max(0, math.min(5, db.cooldown))
    db.popupSize = math.max(50, math.min(200, db.popupSize))
    db.count = math.max(0, math.floor(db.count))

    db.minimapAngle = db.minimapAngle % 360
    return db
end

function handlers.ADDON_LOADED(name)
    if name ~= ADDON or db then return end
    frame:UnregisterEvent("ADDON_LOADED")
    db = ns.NormalizeSettings(VoldeMiauDB)
    VoldeMiauDB, ns.db = db, db
    if not TryRegister("UNIT_COMBAT") then
        Print("Kampfereignisse sind nicht verfügbar. Automatische Miaus sind inaktiv.")
    end
    TryRegister("PLAYER_TARGET_CHANGED")
    TryRegister("PLAYER_ENTERING_WORLD")
    hasSwingEvent = TryRegister("PLAYER_SWING")
    TryRegister("UNIT_SPELLCAST_SUCCEEDED", "player")
    TryRegister("UNIT_SPELLCAST_CHANNEL_START", "player")
    TryRegister("UNIT_SPELLCAST_CHANNEL_STOP", "player")

    ns.BuildOptions()
    ns.UpdateMinimap()
end

handlers.UNIT_COMBAT = OnUnitCombat

function handlers.PLAYER_ENTERING_WORLD()
    ns.ResetDetection()
    lastSwing, lastCast, channeling = -100, -100, false
    ns.OnEnteringWorld()
end

function handlers.PLAYER_TARGET_CHANGED()
    -- Losing or switching targets does not prove that the old target died.
    hit.time = nil
end

function handlers.PLAYER_SWING(_, swingType)
    if not Known(swingType) or swingType == nil then return end
    if swingType == RANGED_SWING then
        -- The shot still has to fly.
        lastCast = GetTime()
    else
        lastSwing = GetTime()
    end
end

function handlers.UNIT_SPELLCAST_SUCCEEDED()
    lastCast = GetTime()
end

function handlers.UNIT_SPELLCAST_CHANNEL_START()
    channeling = true
end

function handlers.UNIT_SPELLCAST_CHANNEL_STOP()
    channeling = false
    -- The last tick may land after the channel ended.
    lastCast = GetTime()
end

frame:SetScript("OnEvent", function(_, event, ...)
    handlers[event](...)
end)
frame:RegisterEvent("ADDON_LOADED")

-- Slash command ----------------------------------------------------------

function ns.Test()
    if #ns.SOUNDS == 0 then
        Print("Noch keine Miaus im Add-on: sounds/ ist leer.")
    elseif not ns.Meow() then
        Print("Kein Miau gespielt: alle Miaus abgeschaltet, Soundkanal stumm oder Datei fehlt.")
    end
end

local function SetEnabled(on)
    if db.enabled ~= on then ns.ResetDetection() end
    db.enabled = on
    Print(on and "an" or "aus")
    if ns.RefreshOptions then
        ns.RefreshOptions()
    end
end

SLASH_VOLDEMIAU1 = "/miau"
SLASH_VOLDEMIAU2 = "/voldemiau"
SlashCmdList.VOLDEMIAU = function(msg)
    local cmd = strlower(strtrim(msg or ""))
    if cmd == "" or cmd == "optionen" or cmd == "config" then
        ns.OpenOptions()
    elseif cmd == "test" then
        ns.Test()
    elseif cmd == "bewegen" or cmd == "move" then
        ns.ToggleMove()
    elseif cmd == "an" or cmd == "on" then
        SetEnabled(true)
    elseif cmd == "aus" or cmd == "off" then
        SetEnabled(false)
    elseif cmd == "minimap" then
        db.minimap = not db.minimap
        ns.UpdateMinimap()
        ns.RefreshOptions()
        Print("Minimap-Symbol", db.minimap and "an" or "aus")
    elseif cmd == "debug" then
        debugMode = not debugMode
        Print("Debug", debugMode and "an" or "aus")
    else
        Print("/miau – Einstellungen, /miau test, /miau bewegen, /miau an|aus, /miau minimap, /miau debug")
    end
end
