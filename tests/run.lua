-- Runs the add-on against a small fake of the WoW API.
-- Usage, from the repo: lua5.1 tests/run.lua
local dir = (arg[0]:match("^(.*)/tests/") or ".") .. "/VoldeMiau"

local now, timers, played, stopped, printed = 100, {}, {}, 0, {}
local realPrint = print
function print(...) printed[#printed + 1] = table.concat({ ... }, " ") end
function GetTime() return now end
C_Timer = { After = function(d, f) timers[#timers + 1] = { at = now + d, f = f } end }
local function advance(dt)
    now = now + dt
    local due, rest = {}, {}
    for _, t in ipairs(timers) do table.insert(t.at <= now and due or rest, t) end
    timers = rest
    for _, t in ipairs(due) do t.f() end
end

local function exists(path)
    local f = io.open(dir .. "/" .. path:gsub("^Interface\\AddOns\\VoldeMiau\\", ""):gsub("\\", "/"))
    assert(f, "missing file: " .. path):close()
end
local soundOn = true
function PlaySoundFile(path)
    exists(path)
    if not soundOn then return false end
    played[#played + 1] = path
    return true, #played
end
function StopSound() stopped = stopped + 1 end

-- Frames: known methods record their first value in .v, the rest does nothing.
local methods, mt, frames = {}, {}, {}
local function newFrame() return setmetatable({ v = {}, scripts = {} }, mt) end
mt.__index = function(_, k) return methods[k] end
for name in ([[ClearAllPoints SetFrameStrata SetMovable SetClampedToScreen RegisterForDrag
    SetFont SetTextColor StartMoving StopMovingOrSizing SetJustifyH SetWidth SetHitRectInsets
    SetOrientation SetBackdrop SetThumbTexture SetMinMaxValues SetValueStep SetObeyStepOnDrag
    SetScrollChild RegisterUnitEvent AddLine SetFrameLevel RegisterForClicks
    SetHighlightTexture SetAllPoints AddMaskTexture]]):gmatch("%S+") do
    methods[name] = function() end
end
for name in ("SetAlpha SetText SetTexture SetRotation EnableMouse SetChecked"):gmatch("%S+") do
    methods[name] = function(self, a) self.v[name] = a end
end
for name in ("SetSize SetScale"):gmatch("%S+") do
    methods[name] = function(self, a) assert(a > 0, name .. " <= 0"); self.v[name] = a end
end
function methods:SetPoint(...) self.point = { ... } end
function methods:RegisterEvent(event)
    assert(event ~= "COMBAT_LOG_EVENT_UNFILTERED", "forbidden")
    self.v[event] = true
    return true
end
function methods:UnregisterEvent(event) self.v[event] = nil end
function methods:HookScript(n, f) assert(not self.scripts[n], "duplicate hook"); self.scripts[n] = f end
function methods:GetScript(n) return self.scripts[n] end
function methods:GetParent() return self.parent end
function methods:GetFrameLevel() return 1 end
function methods:SetOwner(owner) self.owner = owner end
function methods:IsOwned(owner) return self.owner == owner end
function methods:SetScript(n, f) self.scripts[n] = f end
function methods:SetValue(v) self.scripts.OnValueChanged(self, v) end
function methods:GetChecked() return self.v.SetChecked end
function methods:Show()
    if self.v.shown then return end
    self.v.shown = true
    if self.scripts.OnShow then self.scripts.OnShow(self) end
end
function methods:Hide()
    if not self.v.shown then return end
    self.v.shown = false
    if self.scripts.OnHide then self.scripts.OnHide(self) end
end
function methods:GetStringWidth() return 50 end
function methods:GetWidth() return 1920 end
function methods:GetCenter() return self.cx or 960, 540 end
function methods:CreateTexture(_, layer)
    local tex = newFrame()
    if layer == "ARTWORK" then self.tex = tex end
    return tex
end
function methods:CreateMaskTexture() return newFrame() end
function methods:CreateFontString() return newFrame() end

function CreateFrame(kind, name, parent)
    local f = newFrame()
    f.parent, f.kind = parent, kind
    frames[#frames + 1] = f
    if name then _G[name] = f end
    return f
end
UIParent, GameTooltip, GameTooltip_Hide, SlashCmdList = newFrame(), newFrame(), function() end, {}
local cursorX, cursorY, shape, combat
Minimap = newFrame()
function Minimap:GetWidth() return self.width or 160 end
function Minimap:GetHeight() return 160 end
function Minimap:GetEffectiveScale() return 0.75 end
function GetCursorPosition() return cursorX, cursorY end
function GetMinimapShape() return shape or "ROUND" end
local opened, panel
Settings = {
    RegisterCanvasLayoutCategory = function(f) panel = f; return { GetID = function() return 7 end } end,
    RegisterAddOnCategory = function() end,
    OpenToCategory = function(id) opened = id end,
}
strlower, strtrim = string.lower, function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
local target = { exists = true, dead = false }
function InCombatLockdown() return combat or false end
function UnitCanAttack() return true end
function UnitIsTapDenied() return false end
function UnitIsUnit() return false end
function UnitIsDead() return target.dead end
function UnitExists() return target.exists end
function IsCurrentSpell() return false end
function issecretvalue(v) return v == "SECRET" end

local ns, events = {}, nil
for line in io.lines(dir .. "/VoldeMiau.toc") do
    local file = line:match("^(%S+%.lua)%s*$")
    if file then
        assert(loadfile(dir .. "/" .. file))("VoldeMiau", ns)
        if file == "Core.lua" then events = frames[1] end
    end
end
local function fire(e, ...) events.scripts.OnEvent(events, e, ...) end
local function crit(amount) fire("UNIT_COMBAT", "target", "WOUND", "CRITICAL", amount or 300, 1) end
local function cast() fire("UNIT_SPELLCAST_SUCCEEDED", "player") end
local function slash(msg) SlashCmdList.VOLDEMIAU(msg) end
local function expect(name, n)
    assert(#played == n, ("%s: expected %d meows, got %d"):format(name, n, #played))
    realPrint("ok  " .. name)
end

if arg[1] == "--stress" then
    fire("ADDON_LOADED", "VoldeMiau")
    local stress = dofile((arg[0]:match("^(.*)/") or ".") .. "/stress.lua")
    stress(ns, fire, advance, function() return #timers end, function() return #frames end, realPrint, arg[2] == "--baseline")
    return
end

local actualMap = Minimap
Minimap = nil -- UI replacement loading after the add-on
VoldeMiauDB = { popupX = 260, popupY = 120, volume = 100 } -- as saved by 1.0.0
fire("ADDON_LOADED", "VoldeMiau")
assert(ns.db.popupX == 0 and ns.db.popupY == 140, "old default position kept")
assert(ns.db.volume == 150, "old default volume kept")
ns.db.volume = 100
assert(not VoldeMiauMinimapButton)
Minimap = actualMap
fire("PLAYER_ENTERING_WORLD")
assert(VoldeMiauMinimapButton)
realPrint("ok  minimap can load after the addon")
local initialFrames = #frames
fire("ADDON_LOADED", "VoldeMiau")
assert(#frames == initialFrames and not events.v.ADDON_LOADED)
assert(ns.NormalizeSettings(ns.db).volume == 100, "chosen volume lost")
realPrint("ok  one initialization and migrated volume preserved")

cast(); advance(0.5); crit()
fire("UNIT_COMBAT", "nameplate1", "WOUND", "CRITICAL", 300, 1); advance(0.01)
expect("own crit, seen twice, meows once", 1)
advance(5); crit(); advance(0.01); advance(0.2)
expect("foreign crit stays quiet", 1)
fire("PLAYER_SWING", 2.4, 0); advance(0.5); crit("SECRET"); advance(0.01)
expect("swing crit with secret amount", 2)
cast(); crit(); advance(0.01)
expect("gap between meows", 2)
advance(5)
for _ = 1, 3 do fire("PLAYER_SWING", 2.4, 0); fire("UNIT_COMBAT", "target", "WOUND", "", 100, 1); advance(0.5) end
fire("PLAYER_SWING", 2.4, 0); fire("UNIT_COMBAT", "target", "WOUND", "", 250, 1); target.dead = true; advance(0.31)
target.dead = false
expect("killing blow guessed as crit", 3)
advance(5); cast()
fire("UNIT_COMBAT", "target", "WOUND", "SECRET", 1, 1)
fire("UNIT_COMBAT", "player", "HEAL", "CRITICAL", 1, 1); advance(0.01); advance(0.2)
expect("secret flags and heals ignored", 3)
slash("aus"); cast(); crit(); advance(0.01); slash("an")
expect("switched off", 3)

-- Popup
local pop = assert(VoldeMiauPopup, "no popup frame")
local function tick(dt) now = now + dt; pop.scripts.OnUpdate(pop, dt) end
local heads, last, count = {}, nil, 0
for _ = 1, 60 do
    advance(5); ns.Test()
    assert(pop.v.shown, "popup not shown")
    local texture = pop.tex.v.SetTexture
    exists(texture)
    assert(texture ~= last, "same head twice in a row")
    assert(pop.point[4] == 0 and pop.point[5] == 140, "not in the middle, slightly up")
    for _, h in ipairs(ns.HEADS) do
        if texture:find(h.file, 1, true) then
            -- left edge of the head and right edge of the caption (50 wide in this fake)
            local x, half = pop.tex.point[4], h.half * 240
            assert(math.abs((x - half) + (x + half + 10 + 50)) < 0.001, "head and caption not centered")
        end
    end
    last = texture
    if not heads[texture] then heads[texture] = true; count = count + 1 end
    local wobbled, time = false, 0
    while pop.v.shown do
        tick(0.03); time = time + 0.03
        wobbled = wobbled or pop.tex.v.SetRotation ~= 0
        assert(time < 3.5, "popup does not go away")
    end
    assert(wobbled, "no wobble")
end
assert(count == #ns.HEADS)
expect("popup pops, wobbles and goes away, all heads seen", 63)

advance(5); ns.Test(); advance(0.1)
ns.db.cooldown = 0; cast(); crit(); advance(0.01)
expect("a crit never cuts off a running meow", 64)
local before = stopped
ns.Test(); assert(stopped == before + 1)
expect("a test does", 65)
advance(5); pop:Hide(); ns.db.popup = false; ns.Test(); assert(not pop.v.shown); ns.db.popup = true
expect("popup switched off, sound only", 66)
advance(5); soundOn = false; ns.Test(); assert(not pop.v.shown); soundOn = true
expect("no sound, no popup", 66)

slash("bewegen"); assert(pop.v.shown and pop.v.EnableMouse)
assert(not pop.scripts.OnUpdate and pop.v.shown)
pop.cx = 1700; pop.scripts.OnDragStop(pop); assert(ns.db.popupX == 740)
slash("bewegen"); assert(not pop.v.shown and not pop.v.EnableMouse)
expect("moving saves the position", 66)

for _, volume in ipairs(ns.VOLUMES) do
    ns.db.volume = volume
    for _, sound in ipairs(ns.SOUNDS) do assert(ns.PlayMeow(sound)) end
end
expect("every sound exists in every volume", 66 + #ns.VOLUMES * #ns.SOUNDS)
local n = #played
advance(5)
for volume, second in pairs({ [125] = 25, [150] = 50, [200] = 100 }) do
    advance(5); ns.db.volume = volume; ns.PlayMeow(ns.SOUNDS[1])
    assert(#played == n + 2 and played[n + 1]:find("_100.ogg", 1, true) and played[n + 2]:find("_" .. second .. ".ogg", 1, true))
    n = n + 2
end
before = stopped; ns.PlayMeow(ns.SOUNDS[2]); assert(stopped == before + 2, "second copy keeps running")
expect("above 100 % a second copy plays and stops along", n + 2)
slash(""); assert(opened == 7); ns.RefreshOptions()
expect("settings open", n + 2)

local recovered = ns.NormalizeSettings({ volume = "loud", muted = false, popupSize = -10, cooldown = 999,
    chance = 0/0, count = -42, channel = "unknown", popup = false, minimapAngle = math.huge })
assert(recovered.volume == 150 and type(recovered.muted) == "table")
assert(recovered.popupSize == 50 and recovered.cooldown == 5 and recovered.chance == 100)
assert(recovered.count == 0 and recovered.channel == "Master" and recovered.popup == false)
assert(recovered.minimapAngle == 220)
local fresh = ns.NormalizeSettings("broken")
assert(fresh.enabled and fresh.popup and fresh.minimap)
realPrint("ok  corrupt settings recovered, valid choices preserved")
advance(10)
local queued = #timers
fire("UNIT_COMBAT", "target", "WOUND", "", 200, "SECRET")
assert(#timers == queued, "secret school should not enter kill tracking")
realPrint("ok  hidden damage school ignored")

ns.db.volume, ns.db.cooldown = 100, 1
local countBefore = #played
local icon = assert(VoldeMiauMinimapButton)
assert(icon.v.shown and icon.parent == Minimap)
exists(icon.tex.v.SetTexture)
icon.scripts.OnEnter(icon)
assert(GameTooltip:IsOwned(icon) and GameTooltip.v.shown)
icon.scripts.OnLeave(icon)
assert(not GameTooltip.v.shown)
opened, combat = nil, true
icon.scripts.OnClick(icon, "LeftButton")
assert(not opened)
combat = false
icon.scripts.OnClick(icon, "LeftButton")
assert(opened == 7)
local counter = ns.db.count
icon.scripts.OnClick(icon, "RightButton")
assert(ns.db.count == counter)
expect("minimap tooltip, settings, combat lock and preview", countBefore + 1)

local function close(a, b) return math.abs(a - b) < 0.0001 end
cursorX, cursorY = 960 * 0.75, (540 + 80) * 0.75
icon.scripts.OnDragStart(icon)
icon.scripts.OnUpdate(icon)
assert(close(VoldeMiauDB.minimapAngle, 90))
assert(close(icon.point[4], 0) and close(icon.point[5], 85))
icon.scripts.OnDragStop(icon)
assert(not icon.scripts.OnUpdate)
assert(ns.NormalizeSettings(VoldeMiauDB).minimapAngle == 90)
shape = "SQUARE"
cursorX = (960 + 80) * 0.75
icon.scripts.OnDragStart(icon)
icon.scripts.OnUpdate(icon)
assert(close(icon.point[4], 85) and close(icon.point[5], 85))
Minimap.width = 200
Minimap.scripts.OnSizeChanged(Minimap)
assert(close(icon.point[4], 105))
local angle = ns.db.minimapAngle
slash("minimap")
assert(not icon.v.shown and not icon.scripts.OnUpdate and not VoldeMiauDB.minimap)
slash("minimap")
assert(icon.v.shown and VoldeMiauDB.minimap and close(ns.db.minimapAngle, angle))
icon.parent = UIParent
local anchored = icon.point
Minimap.scripts.OnSizeChanged(Minimap)
icon.scripts.OnDragStart(icon)
assert(anchored == icon.point and not icon.scripts.OnUpdate, "must respect button collectors")
icon.parent = Minimap
realPrint("ok  minimap drag, visibility, square map, UI scale and button collectors")

local move
for _, f in ipairs(frames) do
    if f.v.SetText == "Verschieben" then move = f end
end
panel:Show()
slash("bewegen")
assert(move.v.SetText == "Fertig" and not pop.scripts.OnUpdate)
move.scripts.OnClick(move)
assert(move.v.SetText == "Verschieben" and not pop.v.shown)
local created = #frames
for _ = 1, 1000 do
    icon.scripts.OnDragStart(icon)
    icon.scripts.OnUpdate(icon)
    icon.scripts.OnDragStop(icon)
    panel:Hide()
    panel:Show()
end
assert(#frames == created and not icon.scripts.OnUpdate and not pop.scripts.OnUpdate)
realPrint("ok  1000 drags and settings opens reuse frames, move label in sync")

soundOn = false
ns.Test()
assert(not pop.v.shown and not pop.scripts.OnUpdate)
soundOn = true
before = stopped
advance(0.5); cast(); crit(); advance(0.01)
assert(stopped == before, "stale sound handles")
expect("failed preview releases sound handles and playback lock", countBefore + 2)

advance(5)
fire("PLAYER_SWING", 2, 0) -- a 2-second melee swing is not a ranged shot
advance(1.2); crit(); advance(0.01); advance(0.2)
expect("melee duration is not a ranged swing type", countBefore + 2)
advance(5)
fire("PLAYER_SWING", 2.6, 2)
advance(1.2); crit(); advance(0.01)
expect("ranged swing uses second event argument and flight window", countBefore + 3)
advance(5)
fire("PLAYER_SWING", 2.6, "SECRET")
crit(); advance(0.01); advance(0.2)
expect("hidden swing type ignored", countBefore + 3)

cast(); crit(); slash("aus"); slash("an"); advance(0.01)
advance(5)
crit(); advance(0.01); slash("aus"); slash("an"); cast(); advance(0.2)
expect("disable cancels both queued crit and delayed attribution", countBefore + 3)
local function wound(amount)
    fire("UNIT_COMBAT", "target", "WOUND", "", amount, 1)
end
cast(); wound(300); target.exists = false; advance(0.31)
target.exists = true
cast(); wound(300); fire("PLAYER_TARGET_CHANGED"); target.dead = true; advance(0.31)
target.dead = false
expect("lost target and switching to a dead target are not kills", countBefore + 3)

cast(); wound(300); ns.db.killGuess = false; ns.ResetDetection(); ns.db.killGuess = true
target.dead = true; advance(0.31); target.dead = false
expect("disabled killing-blow option drops pending guesses", countBefore + 3)
cast(); wound(100); advance(0.2); wound(300); advance(0.11)
assert(#timers == 1, "wait for newest wound")
target.dead = true; advance(0.2); target.dead = false
expect("coalesced timer respects latest hit and deadline", countBefore + 4)
advance(5)
ns.db.critHeals = true
cast(); fire("UNIT_COMBAT", "player", "HEAL", "CRITICAL", "SECRET", 1); advance(0.01)
expect("optional critical heal", countBefore + 5)
advance(5)
ns.db.muted = {}
for _, sound in ipairs(ns.SOUNDS) do ns.db.muted[sound.file] = true end
ns.ResetBag(); cast(); crit(); advance(0.01)
expect("all muted is silent", countBefore + 5)
ns.db.muted = {}
ns.ResetBag()
local previous
for _ = 1, 20 do
    local seen = {}
    for _ = 1, #ns.SOUNDS do
        advance(5); ns.Test()
        local path = played[#played]
        assert(path ~= previous and not seen[path], "sound shuffle repeated")
        seen[path], previous = true, path
    end
end
realPrint("ok  shuffle visits every sound before repeating")

advance(5)
local playedBeforeBurst = #played
local maxTimers = 0
for _ = 1, 200 do
    for _ = 1, 50 do
        fire("UNIT_COMBAT", "nameplate1", "WOUND", "CRITICAL", 300, 1)
    end
    advance(0.01)
    maxTimers = math.max(maxTimers, #timers)
end
advance(0.3)
assert(maxTimers <= 16 and #timers == 0, "delayed crit queue did not drain")
expect("10000 foreign crits grouped by frame, timers drained", playedBeforeBurst)

fire("UNIT_SPELLCAST_CHANNEL_START", "player")
fire("PLAYER_ENTERING_WORLD")
crit(); advance(0.01); advance(0.2)
expect("no stale channel state on world entry", playedBeforeBurst)
