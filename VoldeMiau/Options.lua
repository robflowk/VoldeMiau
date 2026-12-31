local _, ns = ...

-- Settings panel under Options > AddOns. Built from plain frames, so it
-- needs no library and no template beyond the long-standing ones.

local PINK = { 1, 0.62, 0.78 }
local LEFT_X, RIGHT_X = 16, 340
local ROW_H = 24
local LIST_H = 6 * ROW_H + 4

local controls = {}
local category

local function Text(parent, font, text)
    local fs = parent:CreateFontString(nil, "ARTWORK", font)
    fs:SetJustifyH("LEFT")
    fs:SetText(text or "")
    return fs
end

local function Tooltip(frame, title, tip)
    if not tip then
        return
    end
    frame:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 1, 1)
        GameTooltip:AddLine(tip, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", GameTooltip_Hide)
end

local function Heading(parent, text, x, y)
    local fs = Text(parent, "GameFontNormal", text)
    fs:SetTextColor(unpack(PINK))
    fs:SetPoint("TOPLEFT", x, y)
    return y - 22
end

-- A checkbox bound to db[key].
local function Check(parent, key, label, tip, x, y, onChange)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    check:SetPoint("TOPLEFT", x, y)
    if check.Text then
        check.Text:SetText("")
    end
    local fs = Text(parent, "GameFontHighlight", label)
    fs:SetPoint("LEFT", check, "RIGHT", 2, 0)
    -- The label belongs to the checkbox: clicking and hovering it count too.
    check:SetHitRectInsets(0, -(fs:GetStringWidth() + 4), 0, 0)
    check:SetScript("OnClick", function(self)
        ns.db[key] = self:GetChecked() and true or false
        if onChange then
            onChange()
        end
    end)
    Tooltip(check, label, tip)
    function check:Refresh()
        self:SetChecked(ns.db[key])
    end
    controls[#controls + 1] = check
    return y - ROW_H - 4
end

-- A slider bound to db[key]; format shows the value.
local function Slider(parent, key, label, tip, low, high, step, format, x, y, onChange)
    local slider = CreateFrame("Slider", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    slider:SetOrientation("HORIZONTAL")
    slider:SetSize(220, 17)
    slider:SetPoint("TOPLEFT", x + 4, y - 18)
    slider:SetHitRectInsets(0, 0, -10, -10)
    if slider.SetBackdrop then
        slider:SetBackdrop({
            bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
            edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
            tile = true, tileSize = 8, edgeSize = 8,
            insets = { left = 3, right = 3, top = 6, bottom = 6 },
        })
    end
    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    slider:SetMinMaxValues(low, high)
    slider:SetValueStep(step)
    if slider.SetObeyStepOnDrag then
        slider:SetObeyStepOnDrag(true)
    end

    local title = Text(slider, "GameFontHighlight", label)
    title:SetPoint("BOTTOMLEFT", slider, "TOPLEFT", -4, 3)
    local value = Text(slider, "GameFontNormal")
    value:SetPoint("BOTTOMRIGHT", slider, "TOPRIGHT", 0, 3)

    local refreshing = false
    slider:SetScript("OnValueChanged", function(_, v)
        v = math.floor(v / step + 0.5) * step
        value:SetText(format:format(v))
        if not refreshing then
            ns.db[key] = v
            if onChange then
                onChange()
            end
        end
    end)
    Tooltip(slider, label, tip)
    function slider:Refresh()
        refreshing = true
        self:SetValue(ns.db[key])
        value:SetText(format:format(ns.db[key]))
        refreshing = false
    end
    controls[#controls + 1] = slider
    return y - 50
end

local function Button(parent, label, width, onClick)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 22)
    button:SetText(label)
    button:SetScript("OnClick", onClick)
    return button
end

-- Soundkanal: a button that steps through the game's sound channels.
local function ChannelButton(parent, x, y)
    local label = Text(parent, "GameFontHighlight", "Soundkanal")
    label:SetPoint("TOPLEFT", x, y - 4)
    local button = Button(parent, "", 120, nil)
    button:SetPoint("LEFT", label, "RIGHT", 10, 0)
    button:SetScript("OnClick", function(self)
        local list, nextIndex = ns.CHANNELS, 1
        for i, channel in ipairs(list) do
            if channel == ns.db.channel then
                nextIndex = i % #list + 1
            end
        end
        ns.db.channel = list[nextIndex]
        self:Refresh()
    end)
    Tooltip(button, "Soundkanal",
        "Über welchen Lautstärkeregler des Spiels das Miau läuft. Ist der Kanal im Spiel stumm, bleibt auch das Miau stumm.")
    function button:Refresh()
        self:SetText(ns.CHANNEL_LABEL[ns.db.channel])
    end
    controls[#controls + 1] = button
    return y - 34
end

-- One row per meow: switch it on or off, or hear it right away.
local function SoundList(parent, x, y)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", x, y)
    scroll:SetSize(250, LIST_H)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(250, math.max(1, #ns.SOUNDS * ROW_H))
    scroll:SetScrollChild(content)

    if #ns.SOUNDS == 0 then
        local empty = Text(content, "GameFontDisable",
            "Keine Miaus gefunden. Bitte installiere VoldeMiau erneut.")
        empty:SetWidth(240)
        empty:SetPoint("TOPLEFT", 4, -4)
        return
    end

    for i, sound in ipairs(ns.SOUNDS) do
        local row = CreateFrame("Frame", nil, content)
        row:SetSize(240, ROW_H)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)

        local check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
        check:SetSize(22, 22)
        check:SetPoint("LEFT", 0, 0)
        if check.Text then
            check.Text:SetText("")
        end
        local name = Text(row, "GameFontHighlight", sound.name)
        name:SetPoint("LEFT", check, "RIGHT", 2, 0)
        name:SetWidth(140)
        check:SetScript("OnClick", function(self)
            ns.db.muted[sound.file] = not self:GetChecked() or nil
            ns.ResetBag()
        end)
        function check:Refresh()
            self:SetChecked(not ns.db.muted[sound.file])
        end
        controls[#controls + 1] = check

        -- The game font has no play symbol.
        local play = Button(row, "Hören", 60, function()
            ns.PlayMeow(sound)
        end)
        play:SetPoint("RIGHT", 0, 0)
    end
end

local function Refresh()
    for _, control in ipairs(controls) do
        control:Refresh()
    end
    if ns.OnCountChanged then
        ns.OnCountChanged()
    end
end
ns.RefreshOptions = Refresh

function ns.BuildOptions()
    local panel = CreateFrame("Frame")
    panel.name = "VoldeMiau"

    local title = Text(panel, "GameFontNormalLarge", "Volde|cffff9ec8Miau|r")
    title:SetPoint("TOPLEFT", LEFT_X, -16)
    local sub = Text(panel, "GameFontHighlightSmall", "Ein Miau für jeden kritischen Treffer.")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)

    -- Left column: when and how loud.
    local y = -64
    y = Heading(panel, "Allgemein", LEFT_X, y)
    y = Check(panel, "enabled", "Aktiv", "Miaut bei kritischen Treffern. Auch mit /miau an und /miau aus.", LEFT_X, y, ns.ResetDetection)
    y = Slider(panel, "volume", "Lautstärke", "Über 100 % spielt das Miau doppelt übereinander und wird dadurch lauter. Ganz oben kann es etwas kratzen.",
        25, ns.MAX_VOLUME, 25, "%d %%", LEFT_X, y)
    y = ChannelButton(panel, LEFT_X, y)
    y = Slider(panel, "chance", "Chance pro Crit", "Wie oft ein Crit wirklich miaut. Unter 100 % wird es seltener und überraschender.",
        10, 100, 10, "%d %%", LEFT_X, y)
    y = Slider(panel, "cooldown", "Mindestabstand", "So viele Sekunden liegen mindestens zwischen dem Start zweier Miaus. Ein laufendes Miau wird nie von einem Crit unterbrochen.",
        0, 5, 0.5, "%.1f s", LEFT_X, y)

    y = Heading(panel, "Erkennung", LEFT_X, y - 4)
    y = Check(panel, "onlyMine", "Nur eigene Crits",
        "Das Spiel verrät Add-ons nicht, wer getroffen hat. Ein Crit zählt deshalb nur, wenn du kurz vorher gezaubert oder zugeschlagen hast. Aus: jeder Crit auf dein Ziel miaut, auch die deiner Gruppe.",
        LEFT_X, y, ns.ResetDetection)
    y = Check(panel, "nameplates", "Crits auf Nebenzielen",
        "Crits auf Gegner, die nicht dein Ziel sind (Flächenschaden). Geht nur, solange gegnerische Namensplaketten an sind.",
        LEFT_X, y, ns.ResetDetection)
    y = Check(panel, "killGuess", "Todesstoß-Crits schätzen",
        "Ein Treffer, der tötet, kommt ohne Crit-Kennung. Ist er deutlich größer als deine letzten normalen Treffer, zählt er als Crit.",
        LEFT_X, y, ns.ResetDetection)
    y = Check(panel, "critHeals", "Kritische Heilungen", "Auch bei kritischen Heilungen miauen.", LEFT_X, y, ns.ResetDetection)

    -- Right column: the meows themselves.
    local ry = -64
    ry = Heading(panel, "Miaus", RIGHT_X, ry)
    SoundList(panel, RIGHT_X, ry)
    ry = ry - LIST_H - 8

    local test = Button(panel, "Miau testen", 120, ns.Test)
    test:SetPoint("TOPLEFT", RIGHT_X, ry)
    local count = Text(panel, "GameFontHighlightSmall")
    count:SetPoint("LEFT", test, "RIGHT", 10, 0)
    function ns.OnCountChanged()
        local n = ns.db.count
        count:SetText(n == 1 and "Bisher 1 Miau" or ("Bisher %d Miaus"):format(n))
    end

    ry = Heading(panel, "Kopf", RIGHT_X, ry - 40)
    ry = Check(panel, "popup", "Kopf einblenden",
        "Zu jedem Miau ploppt ein zufälliger Voldork-Kopf auf und wackelt, solange es läuft.", RIGHT_X, ry, ns.RefreshPopup)
    ry = Slider(panel, "popupSize", "Größe", "Wie groß Kopf und Schriftzug erscheinen.",
        50, 200, 10, "%d %%", RIGHT_X, ry, ns.RefreshPopup)
    local move
    function ns.UpdateMoveLabel()
        move:SetText(ns.IsMovingPopup() and "Fertig" or "Verschieben")
    end
    move = Button(panel, "Verschieben", 120, ns.ToggleMove)
    move:SetPoint("TOPLEFT", RIGHT_X, ry)
    Tooltip(move, "Verschieben", "Zeigt den Kopf an, bis du auf Fertig klickst. Solange kannst du ihn mit der Maus ziehen. Geht auch mit /miau bewegen.")

    Check(panel, "minimap", "Minimap-Symbol anzeigen",
        "Linksklick öffnet die Einstellungen, Rechtsklick spielt ein Miau. Ziehen verschiebt das Symbol.",
        RIGHT_X, ry - 34, ns.UpdateMinimap)

    panel:SetScript("OnShow", function()
        Refresh()
        ns.UpdateMoveLabel()
    end)
    Refresh()

    if Settings and Settings.RegisterCanvasLayoutCategory then
        category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
        category = panel
    end
end

function ns.OpenOptions()
    if InCombatLockdown() then
        ns.Print("Die Einstellungen gehen erst nach dem Kampf auf.")
        return
    end
    if Settings and Settings.OpenToCategory and category and category.GetID then
        Settings.OpenToCategory(category:GetID())
    elseif InterfaceOptionsFrame_OpenToCategory and category then
        -- Old clients need two calls to land on the page.
        InterfaceOptionsFrame_OpenToCategory(category)
        InterfaceOptionsFrame_OpenToCategory(category)
    end
end
