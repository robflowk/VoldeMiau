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
    SetScrollChild RegisterUnitEvent SetOwner AddLine HookScript]]):gmatch("%S+") do
    methods[name] = function() end
end
for name in ("SetAlpha SetText SetTexture SetRotation EnableMouse SetChecked"):gmatch("%S+") do
    methods[name] = function(self, a) self.v[name] = a end
end
for name in ("SetSize SetScale"):gmatch("%S+") do
    methods[name] = function(self, a) assert(a > 0, name .. " <= 0"); self.v[name] = a end
end
function methods:SetPoint(...) self.point = { ... } end
function methods:RegisterEvent(event) assert(event ~= "COMBAT_LOG_EVENT_UNFILTERED", "forbidden") end
function methods:SetScript(n, f) self.scripts[n] = f end
function methods:SetValue(v) self.scripts.OnValueChanged(self, v) end
function methods:GetChecked() return self.v.SetChecked end
function methods:Show() self.v.shown = true end
function methods:Hide() self.v.shown = false end
function methods:GetStringWidth() return 50 end
function methods:GetWidth() return 1920 end
function methods:GetCenter() return self.cx or 960, 540 end
function methods:CreateTexture() self.tex = newFrame(); return self.tex end
function methods:CreateFontString() return newFrame() end

function CreateFrame(_, name)
    local f = newFrame()
    frames[#frames + 1] = f
    if name then _G[name] = f end
    return f
end
UIParent, GameTooltip, GameTooltip_Hide, SlashCmdList = newFrame(), newFrame(), function() end, {}
local opened
Settings = {
    RegisterCanvasLayoutCategory = function() return { GetID = function() return 7 end } end,
    RegisterAddOnCategory = function() end,
    OpenToCategory = function(id) opened = id end,
}
strlower, strtrim = string.lower, function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
local target = { exists = true, dead = false }
function InCombatLockdown() return false end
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

VoldeMiauDB = { popupX = 260, popupY = 120, volume = 100 } -- as saved by 1.0.0
fire("ADDON_LOADED", "VoldeMiau")
assert(ns.db.popupX == 0 and ns.db.popupY == 140, "old default position kept")
assert(ns.db.volume == 150, "old default volume kept")
ns.db.volume = 100
fire("ADDON_LOADED", "VoldeMiau"); assert(ns.db.volume == 100, "chosen volume lost")

cast(); advance(0.5); crit()
fire("UNIT_COMBAT", "nameplate1", "WOUND", "CRITICAL", 300, 1); advance(0.01)
expect("own crit, seen twice, meows once", 1)
advance(5); crit(); advance(0.01); advance(0.2)
expect("foreign crit stays quiet", 1)
fire("PLAYER_SWING", 1); advance(0.5); crit("SECRET"); advance(0.01)
expect("swing crit with secret amount", 2)
cast(); crit(); advance(0.01)
expect("gap between meows", 2)
advance(5)
for _ = 1, 3 do fire("PLAYER_SWING", 1); fire("UNIT_COMBAT", "target", "WOUND", "", 100, 1); advance(0.5) end
fire("PLAYER_SWING", 1); fire("UNIT_COMBAT", "target", "WOUND", "", 250, 1); target.dead = true; advance(0.31)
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
tick(5); assert(pop.v.shown)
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

VoldeMiauDB = { volume = "loud", muted = false, popupSize = -10, cooldown = 999,
    chance = 0/0, count = -42, channel = "unknown", popup = false }
fire("ADDON_LOADED", "VoldeMiau")
assert(ns.db.volume == 150 and type(ns.db.muted) == "table")
assert(ns.db.popupSize == 50 and ns.db.cooldown == 5 and ns.db.chance == 100)
assert(ns.db.count == 0 and ns.db.channel == "Master" and ns.db.popup == false)
VoldeMiauDB = "broken"
fire("ADDON_LOADED", "VoldeMiau")
assert(ns.db.enabled and ns.db.popup)
realPrint("ok  corrupt settings recovered, valid choices preserved")
advance(10)
local queued = #timers
fire("UNIT_COMBAT", "target", "WOUND", "", 200, "SECRET")
assert(#timers == queued, "secret school should not enter kill tracking")
realPrint("ok  hidden damage school ignored")
