local ADDON, ns = ...

local button

-- Offset the button a few pixels beyond the edge. Leave it alone if a minimap
-- collector has taken it into its own frame.
local function Place()
    if button:GetParent() ~= Minimap then return end
    local angle = math.rad(ns.db.minimapAngle)
    local x, y = math.cos(angle), math.sin(angle)
    if GetMinimapShape and GetMinimapShape() == "SQUARE" then
        local edge = math.max(math.abs(x), math.abs(y))
        x, y = x / edge, y / edge
    end
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER",
        x * (Minimap:GetWidth() / 2 + 5), y * (Minimap:GetHeight() / 2 + 5))
end

local function Drag()
    local cx, cy = Minimap:GetCenter()
    if not cx or not cy then return end
    local x, y = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    local dx = (x / scale - cx) / (Minimap:GetWidth() / 2 + 5)
    local dy = (y / scale - cy) / (Minimap:GetHeight() / 2 + 5)
    if dx == 0 and dy == 0 then return end
    ns.db.minimapAngle = math.deg(math.atan2(dy, dx)) % 360
    Place()
end

local function HideTip(self)
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end

local function StopDrag(self)
    if self:GetScript("OnUpdate") == Drag then self:SetScript("OnUpdate", nil) end
    HideTip(self)
end

local function Create()
    button = CreateFrame("Button", "VoldeMiauMinimapButton", Minimap)
    button:SetSize(32, 32)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Icon.tga")
    icon:SetSize(24, 24)
    icon:SetPoint("CENTER")
    local mask = button:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(icon)
    icon:AddMaskTexture(mask)
    local ring = button:CreateTexture(nil, "OVERLAY")
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    ring:SetSize(53, 53)
    ring:SetPoint("TOPLEFT")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    button:SetScript("OnClick", function(self, key)
        HideTip(self)
        if key == "LeftButton" then
            ns.OpenOptions()
        elseif key == "RightButton" then
            ns.Test()
        end
    end)
    button:SetScript("OnEnter", function(self)
        if self:GetScript("OnUpdate") == Drag then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("VoldeMiau", 1, 0.62, 0.78)
        GameTooltip:AddLine("Linksklick für Einstellungen", 1, 1, 1)
        GameTooltip:AddLine("Rechtsklick für ein Test-Miau", 1, 1, 1)
        GameTooltip:AddLine("Zum Verschieben ziehen", 1, 1, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", HideTip)
    button:SetScript("OnDragStart", function(self)
        if self:GetParent() ~= Minimap then return end
        HideTip(self)
        self:SetScript("OnUpdate", Drag)
    end)
    button:SetScript("OnDragStop", StopDrag)
    button:SetScript("OnHide", StopDrag)
    button:SetScript("OnShow", Place)
    Minimap:HookScript("OnSizeChanged", Place)
end

function ns.OnEnteringWorld()
    if button then
        Place()
    else
        ns.UpdateMinimap() -- Some UI setups create the minimap late.
    end
end

function ns.UpdateMinimap()
    if not Minimap then return end
    if not ns.db.minimap then
        if button then button:Hide() end
        return
    end
    if not button then Create() end
    Place()
    button:Show()
end
