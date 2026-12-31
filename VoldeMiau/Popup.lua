local ADDON, ns = ...

-- The head that pops up with a meow, with the caption next to it.
--
-- The frame never takes mouse input, except while it is being moved from the
-- settings. Sizes are set on the textures instead of scaling the frame, so the
-- saved position stays where it was put.

local BASE = 240        -- pixels at 100 %
local GAP = 10          -- between head and caption, at 100 %
local POP_IN = 0.22
local FADE_OUT = 0.25
local MIN_HOLD = 0.9
local WOBBLE = 0.10     -- radians
local WOBBLE_SPEED = 13

local frame, head, caption
local elapsed, hold = 0, 0
local moving = false
local lastHead

-- Overshoots a little before it settles at 1.
local function PopScale(t)
    local c = 2.2
    local p = t - 1
    return 1 + (c + 1) * p * p * p + c * p * p
end

local function Place()
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", ns.db.popupX, ns.db.popupY)
end

local function SetHeadScale(scale)
    local size = math.max(1, BASE * ns.db.popupSize / 100 * scale)
    head:SetSize(size, size)
    caption.holder:SetScale(math.max(0.01, ns.db.popupSize / 100 * scale))
end

local function Pose(scale, alpha, angle)
    SetHeadScale(scale)
    frame:SetAlpha(alpha)
    head:SetRotation(angle)
end

local function OnUpdate(_, dt)
    elapsed = elapsed + dt
    if elapsed < POP_IN then
        Pose(PopScale(elapsed / POP_IN), 1, 0)
    elseif elapsed < hold then
        Pose(1, 1, math.sin((elapsed - POP_IN) * WOBBLE_SPEED) * WOBBLE)
    elseif elapsed < hold + FADE_OUT then
        local left = 1 - (elapsed - hold) / FADE_OUT
        Pose(0.7 + 0.3 * left, left, 0)
    else
        ns.HidePopup()
    end
end

function ns.HidePopup()
    if frame and not moving then
        frame:SetScript("OnUpdate", nil)
        frame:Hide()
    end
end

local function RandomHead()
    local n = #ns.HEADS
    local i = math.random(n)
    if n > 1 and i == lastHead then
        i = i % n + 1
    end
    lastHead = i
    return ns.HEADS[i]
end

-- Head and caption sit side by side; the frame spans both, so its middle (the
-- saved position) is the middle of the pair and not of the head.
local function SetLook(entry, text)
    local factor = ns.db.popupSize / 100
    head:SetTexture(("Interface\\AddOns\\%s\\heads\\%s.tga"):format(ADDON, entry.file))
    caption:SetText(text)
    local headHalf = entry.half * BASE
    local beside = GAP + caption:GetStringWidth()
    frame:SetSize((2 * headHalf + beside) * factor, BASE * factor)
    head:ClearAllPoints()
    head:SetPoint("CENTER", frame, "CENTER", -beside / 2 * factor, 0)
    caption.holder:ClearAllPoints()
    caption.holder:SetPoint("CENTER", head, "CENTER")
    caption:ClearAllPoints()
    caption:SetPoint("LEFT", caption.holder, "CENTER", headHalf + GAP, BASE * 0.08)
end

local function Create()
    frame = CreateFrame("Frame", "VoldeMiauPopup", UIParent)
    -- Above the settings window, so testing from there shows the head.
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(false)
    frame:RegisterForDrag("LeftButton")
    frame:Hide()

    head = frame:CreateTexture(nil, "ARTWORK")

    local holder = CreateFrame("Frame", nil, frame)
    holder:SetSize(1, 1)
    caption = holder:CreateFontString(nil, "OVERLAY")
    caption:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 46, "THICKOUTLINE")
    caption:SetTextColor(1, 0.62, 0.78)
    caption.holder = holder

    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local x, y = self:GetCenter()
        local cx, cy = UIParent:GetCenter()
        ns.db.popupX = math.floor(x - cx + 0.5)
        ns.db.popupY = math.floor(y - cy + 0.5)
        Place()
    end)
end

-- sound: an entry of ns.SOUNDS; the head stays as long as it plays.
function ns.ShowPopup(sound)
    if not ns.db.popup or moving or #ns.HEADS == 0 then
        return
    end
    if not frame then
        Create()
    end
    elapsed, hold = 0, math.max(MIN_HOLD, sound.length or 0)
    Place()
    SetLook(RandomHead(), sound.caption or "MIAU!")
    Pose(0.01, 1, 0)
    frame:SetScript("OnUpdate", OnUpdate)
    frame:Show()
end

function ns.IsMovingPopup()
    return moving
end

-- Shows the head until called again; while shown it can be dragged.
function ns.ToggleMove()
    if #ns.HEADS == 0 then
        return
    end
    if not frame then
        Create()
    end
    moving = not moving
    ns.UpdateMoveLabel()
    if not moving then
        frame:StopMovingOrSizing()
        frame:EnableMouse(false)
        frame:Hide()
        return
    end
    frame:SetScript("OnUpdate", nil)
    ns.RefreshPopup()
    frame:EnableMouse(true)
    frame:Show()
end

-- After a size change, while the head is up for moving.
function ns.RefreshPopup()
    if moving then
        Place()
        SetLook(ns.HEADS[lastHead or 1], "Zieh mich!")
        Pose(1, 1, 0)
    elseif not ns.db.popup then
        ns.HidePopup()
    end
end
