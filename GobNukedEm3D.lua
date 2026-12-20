-------------------------------------------------------------------------------
-- Gob Nuked 'Em 3D (WoW: Forever Compatible)
-- Author: Ken Buckler - Radio Free Hub City
-------------------------------------------------------------------------------

-------------------------------------------------------------------------------
-- 1. SAVED VARIABLES & DEFAULTS & MIDNIGHT 12.0 HELPERS
-------------------------------------------------------------------------------
-- Pre-12.0 fallback for Midnight's Secret Values API
local issecretvalue = issecretvalue or function() return false end

local DEFAULT_TRANSFORM_MH = { scale = 2.5, facing = 3.5, posX = 0.3, posY = 0.0, posZ = -0.2 }
local DEFAULT_TRANSFORM_OH = { scale = 2.5, facing = 2.8, posX = -0.3, posY = 0.0, posZ = -0.2 }

local COMBAT_ENTER_SOUNDS = { 6178894, 6178898, 6178902, 6178906 }
local COMBAT_EXIT_SOUNDS = { 6178762, 6178892, 6178924, 6178924 }

local function PlayRandomCombatSound(soundList)
    if not soundList or #soundList == 0 then return end
    local soundID = soundList[math.random(#soundList)]
    if not soundID then return end

    local success, willPlay = pcall(PlaySoundFile, soundID, "Master")
    if not success or not willPlay then
        pcall(PlaySound, soundID, "Master")
    end
end

local function GetDefaultDB()
    return {
        mh_type = "GUN",
        mh_overrides = {},
        mh_transforms = {},
        oh_type = "MELEE_1H",
        oh_overrides = {},
        oh_transforms = {},
        enableBob = false,
        bobIntensity = 1.0,
        savedZoom = 0,
        showDoomBar = true,
        lockDoomBar = false,
        doomBarScale = 1.0,
        doomBarPos = { point = "BOTTOM", relativePoint = "BOTTOM", x = 0, y = 25 },
        enableCombatEnterVoice = true,
        enableCombatExitVoice = true,
    }
end

GobNukedEm3DDB = GobNukedEm3DDB or GetDefaultDB()

-------------------------------------------------------------------------------
-- 2. FULLSCREEN FRAME & DUAL MODELS & TOP BUTTONS
-------------------------------------------------------------------------------
local fpFrame = CreateFrame("Frame", "GobNukedEm3DOverlay", UIParent)
fpFrame:SetAllPoints(UIParent) 
fpFrame:SetFrameStrata("BACKGROUND")
fpFrame:Hide()

local mhModel = CreateFrame("DressUpModel", nil, fpFrame)
mhModel:SetAllPoints(fpFrame)

local ohModel = CreateFrame("DressUpModel", nil, fpFrame)
ohModel:SetAllPoints(fpFrame)

-- Toggle FPS Mode Button
local toggleBtn = CreateFrame("Button", "GobNukedEm3DToggle", UIParent, "UIPanelButtonTemplate")
toggleBtn:SetSize(150, 26)
toggleBtn:SetPoint("TOP", UIParent, "TOP", -160, -30)
toggleBtn:SetText("Toggle FPS Mode")

-- Configure FPS Mode Button
local configBtn = CreateFrame("Button", "GobNukedEm3DConfigBtn", UIParent, "UIPanelButtonTemplate")
configBtn:SetSize(150, 26)
configBtn:SetPoint("LEFT", toggleBtn, "RIGHT", 10, 0)
configBtn:SetText("Configure FPS Mode")

-- Toggle Doom Bar (Floating Character Info UI) Button
local doomToggleBtn = CreateFrame("Button", "GobNukedEm3DDoomToggle", UIParent, "UIPanelButtonTemplate")
doomToggleBtn:SetSize(150, 26)
doomToggleBtn:SetPoint("LEFT", configBtn, "RIGHT", 10, 0)
doomToggleBtn:SetText("Toggle Doom Bar")

-------------------------------------------------------------------------------
-- 3. VISIBILITY & MOUNT CAMERA ENGINE
-------------------------------------------------------------------------------
local wasMountedState = false

local function UpdateStealthAlpha()
    if not fpFrame:IsShown() then return end
    
    local isStealthed = IsStealthed() or false
    local alphaVal = isStealthed and 0.35 or 1.0

    mhModel:SetAlpha(alphaVal)
    ohModel:SetAlpha(alphaVal)
end

local function UpdateMountVisibility()
    if not fpFrame:IsShown() then return end

    local isMounted = IsMounted() or UnitInVehicle("player") or UnitOnTaxi("player") or false

    if isMounted then
        if not wasMountedState then
            wasMountedState = true
            mhModel:Hide()
            ohModel:Hide()
            CameraZoomOut(15)
        end
    else
        if wasMountedState then
            wasMountedState = false
            mhModel:Show()
            ohModel:Show()
            CameraZoomIn(50)
        end
    end
end

-------------------------------------------------------------------------------
-- 4. SAFE MOVEMENT DETECTOR & ANIMATION ENGINE
-------------------------------------------------------------------------------
local mhAnimProgress = 0
local ohAnimProgress = 0
local bobTimer = 0
local swingPattern = 1
local activeHandToggle = true

local function IsPlayerMoving()
    local success, speed = pcall(GetUnitSpeed, "player")
    if success and speed and type(speed) == "number" then
        local safeCheck = pcall(function() return speed > 0 end)
        if safeCheck then return speed > 0 end
    end
    return IsFalling() or IsMouselooking() or false
end

local function GetActiveTransforms(isMH)
    local typeKey = isMH and "mh_type" or "oh_type"
    local transformsKey = isMH and "mh_transforms" or "oh_transforms"
    local defaultRef = isMH and DEFAULT_TRANSFORM_MH or DEFAULT_TRANSFORM_OH

    local currentType = GobNukedEm3DDB[typeKey] or (isMH and "GUN" or "MELEE_1H")
    GobNukedEm3DDB[transformsKey] = GobNukedEm3DDB[transformsKey] or {}
    
    if not GobNukedEm3DDB[transformsKey][currentType] then
        GobNukedEm3DDB[transformsKey][currentType] = {
            scale = defaultRef.scale,
            facing = defaultRef.facing,
            posX = defaultRef.posX,
            posY = defaultRef.posY,
            posZ = defaultRef.posZ,
        }
    end

    return GobNukedEm3DDB[transformsKey][currentType]
end

local function ApplyTransforms()
    GobNukedEm3DDB = GobNukedEm3DDB or GetDefaultDB()
    
    local mhType = GobNukedEm3DDB.mh_type or "GUN"
    local ohType = GobNukedEm3DDB.oh_type or "MELEE_1H"

    local mhT = GetActiveTransforms(true)
    local ohT = GetActiveTransforms(false)

    local mhScale, mhFacing, mhX, mhY, mhZ = mhT.scale, mhT.facing, mhT.posX, mhT.posY, mhT.posZ
    local ohScale, ohFacing, ohX, ohY, ohZ = ohT.scale, ohT.facing, ohT.posX, ohT.posY, ohT.posZ

    if GobNukedEm3DDB.enableBob and IsPlayerMoving() then
        local intensity = (GobNukedEm3DDB.bobIntensity or 1.0) * 0.03
        local bobX = math.sin(bobTimer * 8) * intensity
        local bobZ = math.abs(math.cos(bobTimer * 16)) * intensity

        mhX = mhX + bobX
        mhZ = mhZ + bobZ
        ohX = ohX - bobX
        ohZ = ohZ + bobZ
    end

    -- Mainhand Animations
    if mhAnimProgress > 0 and mhType ~= "NONE" then
        local p = mhAnimProgress
        if mhType == "GUN" then
            mhY = mhY - (p * 0.25)
            mhZ = mhZ + (p * 0.1)
        elseif mhType == "BOW" then
            mhY = mhY - (p * 0.15)
        elseif mhType == "MELEE_1H" then
            if swingPattern == 1 then
                mhX = mhX - (math.sin(p * math.pi) * 0.5)
                mhY = mhY + (math.sin(p * math.pi) * 0.2)
                mhZ = mhZ - (p * 0.25)
                mhFacing = mhFacing + (p * 0.6)
            elseif swingPattern == 2 then
                mhX = mhX + (math.sin(p * math.pi) * 0.45)
                mhY = mhY + (math.sin(p * math.pi) * 0.15)
                mhZ = mhZ + (p * 0.2)
                mhFacing = mhFacing - (p * 0.5)
            elseif swingPattern == 3 then
                mhY = mhY + (p * 0.4)
                mhZ = mhZ - (math.sin(p * math.pi) * 0.3)
                mhFacing = mhFacing + (p * 0.3)
            end
        elseif mhType == "MELEE_2H" then
            if swingPattern == 1 then
                mhX = mhX - (math.sin(p * math.pi) * 0.6)
                mhY = mhY + (math.cos(p * math.pi) * 0.2)
                mhZ = mhZ - (p * 0.1)
                mhFacing = mhFacing + (p * 0.8)
            elseif swingPattern == 2 then
                mhX = mhX + (math.sin(p * math.pi) * 0.5)
                mhY = mhY + (p * 0.15)
                mhZ = mhZ - (math.sin(p * math.pi) * 0.4)
                mhFacing = mhFacing - (p * 0.6)
            elseif swingPattern == 3 then
                mhY = mhY + (p * 0.3)
                mhZ = mhZ - (math.sin(p * math.pi) * 0.5)
                mhFacing = mhFacing + (p * 0.2)
            end
        elseif mhType == "MELEE_1H_CASTER" then
            if swingPattern == 1 then
                mhY = mhY + (p * 0.15)
                mhZ = mhZ + (p * 0.08)
            elseif swingPattern == 2 then
                mhZ = mhZ + (p * 0.2)
                mhFacing = mhFacing - (p * 0.3)
            elseif swingPattern == 3 then
                mhX = mhX - (p * 0.2)
                mhY = mhY + (p * 0.1)
            end
        elseif mhType == "STAFF" then
            if swingPattern == 1 then
                mhY = mhY + (p * 0.2)
            elseif swingPattern == 2 then
                mhY = mhY + (p * 0.15)
                mhZ = mhZ - (p * 0.25)
            elseif swingPattern == 3 then
                mhX = mhX - (p * 0.15)
                mhZ = mhZ + (p * 0.15)
                mhFacing = mhFacing + (p * 0.3)
            end
        elseif mhType == "SHIELD" then
            if swingPattern == 1 then
                mhY = mhY + (p * 0.2)
            elseif swingPattern == 2 then
                mhX = mhX - (p * 0.15)
                mhY = mhY + (p * 0.1)
            elseif swingPattern == 3 then
                mhZ = mhZ + (p * 0.18)
            end
        end
    end

    -- Offhand Animations
    if ohAnimProgress > 0 and ohType ~= "NONE" then
        local p = ohAnimProgress
        if ohType == "GUN" then
            ohY = ohY - (p * 0.25)
            ohZ = ohZ + (p * 0.1)
        elseif ohType == "MELEE_1H" then
            if swingPattern == 1 then
                ohX = ohX + (math.sin(p * math.pi) * 0.5)
                ohY = ohY + (math.sin(p * math.pi) * 0.2)
                ohZ = ohZ - (p * 0.25)
                ohFacing = ohFacing - (p * 0.6)
            elseif swingPattern == 2 then
                ohX = ohX - (math.sin(p * math.pi) * 0.45)
                ohY = ohY + (math.sin(p * math.pi) * 0.15)
                ohZ = ohZ + (p * 0.2)
                ohFacing = ohFacing + (p * 0.5)
            elseif swingPattern == 3 then
                ohY = ohY + (p * 0.4)
                ohZ = ohZ - (math.sin(p * math.pi) * 0.3)
                ohFacing = ohFacing - (p * 0.3)
            end
        elseif ohType == "MELEE_2H" then
            if swingPattern == 1 then
                ohX = ohX + (math.sin(p * math.pi) * 0.6)
                ohY = ohY + (math.cos(p * math.pi) * 0.2)
                ohZ = ohZ - (p * 0.1)
                ohFacing = ohFacing - (p * 0.8)
            elseif swingPattern == 2 then
                ohX = ohX - (math.sin(p * math.pi) * 0.5)
                ohY = ohY + (p * 0.15)
                ohZ = ohZ - (math.sin(p * math.pi) * 0.4)
                ohFacing = ohFacing + (p * 0.6)
            elseif swingPattern == 3 then
                ohY = ohY + (p * 0.3)
                ohZ = ohZ - (math.sin(p * math.pi) * 0.5)
                ohFacing = ohFacing - (p * 0.2)
            end
        elseif ohType == "MELEE_1H_CASTER" then
            if swingPattern == 1 then
                ohY = ohY + (p * 0.15)
                ohZ = ohZ + (p * 0.08)
            elseif swingPattern == 2 then
                ohZ = ohZ + (p * 0.2)
                ohFacing = ohFacing + (p * 0.3)
            elseif swingPattern == 3 then
                ohX = ohX + (p * 0.2)
                ohY = ohY + (p * 0.1)
            end
        elseif ohType == "STAFF" then
            if swingPattern == 1 then
                ohY = ohY + (p * 0.2)
            elseif swingPattern == 2 then
                ohY = ohY + (p * 0.15)
                ohZ = ohZ - (p * 0.25)
            elseif swingPattern == 3 then
                ohX = ohX + (p * 0.15)
                ohZ = ohZ + (p * 0.15)
                ohFacing = ohFacing - (p * 0.3)
            end
        elseif ohType == "SHIELD" then
            if swingPattern == 1 then
                ohY = ohY + (p * 0.2)
            elseif swingPattern == 2 then
                ohX = ohX + (p * 0.15)
                ohY = ohY + (p * 0.1)
            elseif swingPattern == 3 then
                ohZ = ohZ + (p * 0.18)
            end
        end
    end

    mhModel:SetModelScale(mhScale)
    mhModel:SetFacing(mhFacing)
    mhModel:SetPosition(mhY, mhX, mhZ)

    ohModel:SetModelScale(ohScale)
    ohModel:SetFacing(ohFacing)
    ohModel:SetPosition(ohY, ohX, ohZ)

    UpdateStealthAlpha()
end

mhModel:SetScript("OnModelLoaded", ApplyTransforms)
ohModel:SetScript("OnModelLoaded", ApplyTransforms)

fpFrame:SetScript("OnUpdate", function(self, elapsed)
    local updated = false

    if GobNukedEm3DDB.enableBob and IsPlayerMoving() then
        bobTimer = bobTimer + elapsed
        updated = true
    end

    if mhAnimProgress > 0 then
        mhAnimProgress = math.max(0, mhAnimProgress - (elapsed * 3.5))
        updated = true
    end

    if ohAnimProgress > 0 then
        ohAnimProgress = math.max(0, ohAnimProgress - (elapsed * 3.5))
        updated = true
    end

    if updated then
        ApplyTransforms()
    end
end)

local function TriggerAttackAnimation()
    local mhType = GobNukedEm3DDB.mh_type or "GUN"
    local ohType = GobNukedEm3DDB.oh_type or "MELEE_1H"

    local mhValid = (mhType ~= "NONE")
    local ohValid = (ohType ~= "NONE")

    if mhValid and ohValid then
        if activeHandToggle then
            mhAnimProgress = 1.0
        else
            ohAnimProgress = 1.0
        end
        activeHandToggle = not activeHandToggle
    elseif mhValid then
        mhAnimProgress = 1.0
    elseif ohValid then
        ohAnimProgress = 1.0
    end

    swingPattern = (swingPattern % 3) + 1
    ApplyTransforms()
end

-------------------------------------------------------------------------------
-- 5. CORE ITEM RENDERING LOGIC
-------------------------------------------------------------------------------
local function GetWeaponItemID(slotID)
    local isMH = (slotID == 16)
    local typeKey = isMH and "mh_type" or "oh_type"
    local overridesKey = isMH and "mh_overrides" or "oh_overrides"

    local currentType = GobNukedEm3DDB[typeKey] or (isMH and "GUN" or "MELEE_1H")
    
    if currentType == "NONE" then
        return nil
    end

    local overrides = GobNukedEm3DDB[overridesKey] or {}
    local overrideVal = overrides[currentType]

    if overrideVal and overrideVal ~= "" then
        local customID = tonumber(overrideVal) or GetItemInfoInstant(overrideVal)
        if customID then return customID end
    end
    
    local checkSlot = slotID

    if isMH and (currentType == "GUN" or currentType == "BOW") then
        local ok, item = pcall(GetInventoryItemID, "player", 18)
        if ok and item then
            checkSlot = 18
        end
    end

    if ItemSlotLocation and C_Transmog and C_Transmog.GetSlotInfo then
        local slotLoc = ItemSlotLocation:CreateFromEquipmentSlot(checkSlot)
        if slotLoc and slotLoc:IsValid() then
            local isTransmogrified, _, _, _, _, _, _, _, sourceID = C_Transmog.GetSlotInfo(slotLoc)
            if isTransmogrified and sourceID and sourceID > 0 then
                if C_TransmogCollection and C_TransmogCollection.GetSourceInfo then
                    local sourceInfo = C_TransmogCollection.GetSourceInfo(sourceID)
                    if sourceInfo and sourceInfo.itemID then
                        return sourceInfo.itemID
                    end
                end
            end
        end
    end

    local ok, itemID = pcall(GetInventoryItemID, "player", checkSlot)
    return ok and itemID or nil
end

local function RenderSlot(modelFrame, slotID)
    modelFrame:ClearModel()
    
    local isMH = (slotID == 16)
    local typeKey = isMH and "mh_type" or "oh_type"
    local overridesKey = isMH and "mh_overrides" or "oh_overrides"

    local currentType = GobNukedEm3DDB[typeKey] or (isMH and "GUN" or "MELEE_1H")
    if currentType == "NONE" then return end

    local overrides = GobNukedEm3DDB[overridesKey] or {}
    local overrideVal = overrides[currentType]

    if overrideVal and overrideVal ~= "" then
        local numVal = tonumber(overrideVal)
        if numVal then
            if numVal > 250000 then
                modelFrame:SetModel(numVal)
                return
            else
                modelFrame:SetItem(numVal)
                return
            end
        else
            local ok, itemID = pcall(GetItemInfoInstant, overrideVal)
            if ok and itemID then
                modelFrame:SetItem(itemID)
                return
            end
        end
    end

    local itemID = GetWeaponItemID(slotID)
    if itemID then
        modelFrame:SetItem(itemID)
    end
end

local function UpdateWeaponModels()
    if not fpFrame:IsShown() then return end
    RenderSlot(mhModel, 16)
    RenderSlot(ohModel, 17)
    C_Timer.After(0.05, ApplyTransforms)
end

-------------------------------------------------------------------------------
-- 6. DOOM-STYLE MOVABLE STATUS BAR (HEALTH / AMMO / ARMOR / PORTRAIT)
-------------------------------------------------------------------------------
local doomFrame = CreateFrame("Frame", "GobNukedEm3DDoomBar", UIParent)
doomFrame:SetSize(460, 58)
doomFrame:SetFrameStrata("HIGH")
doomFrame:SetMovable(true)
doomFrame:EnableMouse(true)
doomFrame:RegisterForDrag("LeftButton")
doomFrame:Hide()

local doomBg = doomFrame:CreateTexture(nil, "BACKGROUND")
doomBg:SetAllPoints(doomFrame)
doomBg:SetColorTexture(0.12, 0.12, 0.14, 0.95)

local doomBorder = doomFrame:CreateTexture(nil, "BORDER")
doomBorder:SetPoint("TOPLEFT", doomFrame, "TOPLEFT", -2, 2)
doomBorder:SetPoint("BOTTOMRIGHT", doomFrame, "BOTTOMRIGHT", 2, -2)
doomBorder:SetColorTexture(0.3, 0.3, 0.35, 1)

local function CreateDoomSection(parent, leftOffset, width, labelText)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetSize(width, 50)
    panel:SetPoint("LEFT", parent, "TOPLEFT", leftOffset, -29)

    local bg = panel:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(panel)
    bg:SetColorTexture(0.05, 0.05, 0.07, 0.9)

    local bar = CreateFrame("StatusBar", nil, panel)
    bar:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 2, 2)
    bar:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -2, 2)
    bar:SetHeight(5)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")

    local text = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    text:SetPoint("CENTER", panel, "CENTER", 0, 4)
    text:SetTextColor(0.95, 0.15, 0.15, 1)

    local lbl = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("BOTTOM", panel, "TOP", 0, 3)
    lbl:SetText(labelText)
    lbl:SetTextColor(0.7, 0.7, 0.7, 1)

    return bar, text, lbl, panel
end

-- AMMO (Panel 1)
local doomAmmoBar, doomAmmoText, doomAmmoLabel, doomAmmoPanel = CreateDoomSection(doomFrame, 10, 110, "AMMO")
doomAmmoBar:SetStatusBarColor(0.95, 0.6, 0.1)
doomAmmoPanel:Hide()

-- POWER (Panel 2)
local doomPowerBar, doomPowerText, doomPowerLabel, doomPowerPanel = CreateDoomSection(doomFrame, 10, 110, "MANA")

-- HEALTH (Panel 3)
local doomHealthBar, doomHealthText, _, doomHealthPanel = CreateDoomSection(doomFrame, 125, 110, "HEALTH")
doomHealthBar:SetStatusBarColor(0.85, 0.1, 0.1)

-- 3D PORTRAIT (Panel 4)
local doomPortraitPanel = CreateFrame("Frame", "GobNukedEm3DDoomPortrait", doomFrame)
doomPortraitPanel:SetSize(70, 50)
doomPortraitPanel:SetPoint("LEFT", doomFrame, "TOPLEFT", 240, -29)

local portraitBg = doomPortraitPanel:CreateTexture(nil, "BACKGROUND")
portraitBg:SetAllPoints(doomPortraitPanel)
portraitBg:SetColorTexture(0.04, 0.04, 0.04, 1)

local portraitBorder = doomPortraitPanel:CreateTexture(nil, "BORDER")
portraitBorder:SetPoint("TOPLEFT", doomPortraitPanel, "TOPLEFT", -1, 1)
portraitBorder:SetPoint("BOTTOMRIGHT", doomPortraitPanel, "BOTTOMRIGHT", 1, -1)
portraitBorder:SetColorTexture(0.4, 0.4, 0.4, 1)

local portraitLabel = doomPortraitPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
portraitLabel:SetPoint("BOTTOM", doomPortraitPanel, "TOP", 0, 3)
portraitLabel:SetText("HERO")
portraitLabel:SetTextColor(0.7, 0.7, 0.7, 1)

local doomPortraitModel = CreateFrame("PlayerModel", nil, doomPortraitPanel)
doomPortraitModel:SetAllPoints(doomPortraitPanel)

-- ARMOR (Panel 5)
local doomArmorBar, doomArmorText, _, doomArmorPanel = CreateDoomSection(doomFrame, 315, 135, "ARMOR")
doomArmorBar:SetStatusBarColor(0.2, 0.55, 0.9)

-- Dragging Handlers
doomFrame:SetScript("OnDragStart", function(self)
    if not GobNukedEm3DDB.lockDoomBar then
        self:StartMoving()
    end
end)

doomFrame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relativePoint, x, y = self:GetPoint()
    GobNukedEm3DDB.doomBarPos = { point = point, relativePoint = relativePoint, x = x, y = y }
end)

local function UpdateDoomPortrait()
    if not doomFrame:IsShown() then return end
    pcall(function()
        doomPortraitModel:ClearModel()
        doomPortraitModel:SetUnit("player")
        if doomPortraitModel.SetPortraitZoom then doomPortraitModel:SetPortraitZoom(1) end
        if doomPortraitModel.SetCamera then doomPortraitModel:SetCamera(0) end
        doomPortraitModel:SetPosition(0, 0, 0)
    end)
end

local function UpdateDoomHealth()
    if not doomFrame:IsShown() then return end
    
    local okHp, hp = pcall(UnitHealth, "player")
    local okMax, maxHp = pcall(UnitHealthMax, "player")
    
    if okHp and okMax then
        pcall(function()
            doomHealthBar:SetMinMaxValues(0, maxHp or 1)
            doomHealthBar:SetValue(hp or 0)
        end)
    end

    if UnitHealthPercent then
        local curve = CurveConstants and CurveConstants.ScaleTo100
        local okPct, pct = pcall(UnitHealthPercent, "player", true, curve)
        
        if okPct and issecretvalue(pct) then
            pcall(function() doomHealthText:SetFormattedText("%.0f%%", pct) end)
        elseif okPct and type(pct) == "number" then
            local val = (pct <= 1.0 and not curve) and (pct * 100) or pct
            pcall(function() doomHealthText:SetText(math.floor(val + 0.5) .. "%") end)
        elseif okPct and pct then
            pcall(function() doomHealthText:SetFormattedText("%.0f%%", pct) end)
        end
    elseif okHp and okMax and not issecretvalue(hp) and not issecretvalue(maxHp) then
        local maxVal = (maxHp and maxHp > 0) and maxHp or 1
        local currentHp = hp or 0
        local pct = math.floor(((currentHp / maxVal) * 100) + 0.5)
        pcall(function() doomHealthText:SetText(pct .. "%") end)
    else
        pcall(function()
            if hp then doomHealthText:SetFormattedText("%.0f%%", hp) end
        end)
    end
end

local lastHasAmmo = nil

local function UpdateDoomPowerAndAmmo()
    if not doomFrame:IsShown() then return end
    
    local hasAmmo = false
    local ammoCount = 0

    -- Primary Check: Stack size in Ammo slot (Slot 0)
    local okSlot0, count0 = pcall(GetInventoryItemCount, "player", 0)
    if okSlot0 and type(count0) == "number" and count0 > 0 then
        hasAmmo = true
        ammoCount = count0
        
        -- Try to get total bag count instead of just slot stack
        local okId, itemID = pcall(GetInventoryItemID, "player", 0)
        if okId and itemID then
            local okTotal, totalCount = pcall(GetItemCount, itemID)
            if okTotal and type(totalCount) == "number" and totalCount > 0 then
                ammoCount = totalCount
            end
        end
    end

    -- Secondary Check: Thrown weapons stack size (Slot 18)
    if not hasAmmo then
        local okRanged, rangedCount = pcall(GetInventoryItemCount, "player", 18)
        if okRanged and type(rangedCount) == "number" and rangedCount > 1 then
            hasAmmo = true
            ammoCount = rangedCount
        end
    end

    if lastHasAmmo ~= hasAmmo then
        if hasAmmo then
            doomFrame:SetWidth(575)
            doomAmmoPanel:Show()
            doomPowerPanel:SetPoint("LEFT", doomFrame, "TOPLEFT", 125, -29)
            doomHealthPanel:SetPoint("LEFT", doomFrame, "TOPLEFT", 240, -29)
            doomPortraitPanel:SetPoint("LEFT", doomFrame, "TOPLEFT", 355, -29)
            doomArmorPanel:SetPoint("LEFT", doomFrame, "TOPLEFT", 430, -29)
        else
            doomFrame:SetWidth(460)
            doomAmmoPanel:Hide()
            doomPowerPanel:SetPoint("LEFT", doomFrame, "TOPLEFT", 10, -29)
            doomHealthPanel:SetPoint("LEFT", doomFrame, "TOPLEFT", 125, -29)
            doomPortraitPanel:SetPoint("LEFT", doomFrame, "TOPLEFT", 240, -29)
            doomArmorPanel:SetPoint("LEFT", doomFrame, "TOPLEFT", 315, -29)
        end
        lastHasAmmo = hasAmmo
    end

    if hasAmmo then
        pcall(function()
            doomAmmoBar:SetMinMaxValues(0, 2000)
            doomAmmoBar:SetValue(math.min(ammoCount, 2000))
            doomAmmoText:SetText(tostring(ammoCount))
        end)
    end
    
    local power, maxPower = 0, 1
    local pType = 0
    
    if UnitPower then
        pcall(function()
            pType = UnitPowerType("player") or 0
            power = UnitPower("player", pType) or 0
            maxPower = UnitPowerMax("player", pType) or 1
        end)
    elseif UnitMana then
        pcall(function()
            power = UnitMana("player") or 0
            maxPower = UnitManaMax("player") or 1
        end)
    end
    
    local powerName = "MANA"
    local r, g, b = 0.2, 0.4, 0.9
    
    if pType == 1 then powerName = "RAGE"; r, g, b = 0.9, 0.1, 0.1
    elseif pType == 3 then powerName = "ENERGY"; r, g, b = 0.9, 0.9, 0.1
    elseif pType == 6 then powerName = "RUNIC"; r, g, b = 0.1, 0.8, 0.9
    end
    
    pcall(function()
        doomPowerLabel:SetText(powerName)
        doomPowerBar:SetStatusBarColor(r, g, b)
    end)
    
    if issecretvalue(power) or issecretvalue(maxPower) then
        pcall(function()
            doomPowerBar:SetMinMaxValues(0, maxPower)
            doomPowerBar:SetValue(power)
            doomPowerText:SetFormattedText("%.0f", power)
        end)
    else
        pcall(function()
            local maxVal = tonumber(maxPower) or 1
            local curVal = tonumber(power) or 0
            doomPowerBar:SetMinMaxValues(0, maxVal > 0 and maxVal or 1)
            doomPowerBar:SetValue(curVal)
            doomPowerText:SetText(tostring(math.floor(curVal + 0.5)))
        end)
    end
end

local function UpdateDoomArmor()
    if not doomFrame:IsShown() then return end
    
    local okArmor, arg1, arg2 = pcall(UnitArmor, "player")
    if not okArmor then return end

    local effectiveArmor = arg2 or arg1 or 0
    
    if issecretvalue(effectiveArmor) then
        pcall(function()
            doomArmorBar:SetMinMaxValues(0, 100000)
            doomArmorBar:SetValue(effectiveArmor)
            doomArmorText:SetFormattedText("%.0f%%", effectiveArmor)
        end)
    else
        local okLevel, level = pcall(UnitLevel, "player")
        level = (okLevel and level) and level or 60
        local armorPct = 0
        
        if C_PaperDollInfo and C_PaperDollInfo.GetArmorEffectiveness then
            local okMit, mit = pcall(C_PaperDollInfo.GetArmorEffectiveness, effectiveArmor, level)
            if okMit and mit and not issecretvalue(mit) and type(mit) == "number" then
                armorPct = (mit <= 1.0) and (mit * 100) or mit
            end
        end

        if armorPct == 0 and effectiveArmor > 0 then
            local mitigation = effectiveArmor / (effectiveArmor + 400 + (85 * level))
            if mitigation > 0.75 then mitigation = 0.75 end 
            armorPct = mitigation * 100
        end

        local displayPct = math.floor(armorPct + 0.5)
        displayPct = math.min(100, math.max(0, displayPct))
        
        pcall(function()
            doomArmorBar:SetMinMaxValues(0, 100)
            doomArmorBar:SetValue(displayPct)
            doomArmorText:SetText(displayPct .. "%")
        end)
    end
end

local function UpdateAllDoomStats()
    UpdateDoomHealth()
    UpdateDoomPowerAndAmmo()
    UpdateDoomArmor()
    UpdateDoomPortrait()
end

local function UpdateDoomBarVisibility()
    if GobNukedEm3DDB.showDoomBar then
        doomFrame:Show()
        UpdateAllDoomStats()
    else
        doomFrame:Hide()
    end
end

local function RestoreDoomFramePosition()
    GobNukedEm3DDB = GobNukedEm3DDB or GetDefaultDB()
    local pos = GobNukedEm3DDB.doomBarPos or { point = "BOTTOM", relativePoint = "BOTTOM", x = 0, y = 25 }
    doomFrame:ClearAllPoints()
    doomFrame:SetPoint(pos.point or "BOTTOM", UIParent, pos.relativePoint or "BOTTOM", pos.x or 0, pos.y or 25)
    doomFrame:SetScale(GobNukedEm3DDB.doomBarScale or 1.0)

    UpdateDoomBarVisibility()
end

-------------------------------------------------------------------------------
-- 7. FPS CONTROLS & CAMERA DYNAMICS
-------------------------------------------------------------------------------
local savedCVars = {}

local function EnableFPSControls()
    wasMountedState = false
    
    GobNukedEm3DDB.savedZoom = GetCameraZoom()

    savedCVars.cameraSmoothStyle = GetCVar("cameraSmoothStyle")
    savedCVars.cameraTerrainTilt = GetCVar("cameraTerrainTilt")
    savedCVars.cameraMode = GetCVar("cameraMode")
    savedCVars.test_cameraDynamicPitch = GetCVar("test_cameraDynamicPitch")

    SetCVar("cameraSmoothStyle", 4)
    SetCVar("cameraTerrainTilt", 1)
    SetCVar("cameraMode", 1)
    SetCVar("test_cameraDynamicPitch", 1)

    ResetView(5)
    SetView(5)

    CameraZoomIn(50)

    fpFrame:Show()
    UpdateWeaponModels()
    UpdateStealthAlpha()
    UpdateMountVisibility()
    UpdateDoomBarVisibility()
end

local function DisableFPSControls()
    fpFrame:Hide()
    UpdateDoomBarVisibility()
    wasMountedState = false

    if savedCVars.cameraSmoothStyle ~= nil then SetCVar("cameraSmoothStyle", savedCVars.cameraSmoothStyle) else SetCVar("cameraSmoothStyle", 1) end
    if savedCVars.cameraTerrainTilt ~= nil then SetCVar("cameraTerrainTilt", savedCVars.cameraTerrainTilt) else SetCVar("cameraTerrainTilt", 0) end
    if savedCVars.cameraMode ~= nil then SetCVar("cameraMode", savedCVars.cameraMode) else SetCVar("cameraMode", 0) end
    if savedCVars.test_cameraDynamicPitch ~= nil then SetCVar("test_cameraDynamicPitch", savedCVars.test_cameraDynamicPitch) else SetCVar("test_cameraDynamicPitch", 0) end

    ResetView(5)
    if GobNukedEm3DDB.savedZoom and GobNukedEm3DDB.savedZoom > 0 then
        CameraZoomOut(GobNukedEm3DDB.savedZoom)
    end
end

local function ToggleFPSMode()
    if InCombatLockdown() then
        DEFAULT_CHAT_FRAME:AddMessage("|cffff0000[GobNukedEm3D]|r Cannot toggle FPS Mode while in combat!")
        return
    end

    if fpFrame:IsShown() then
        DisableFPSControls()
    else
        EnableFPSControls()
    end
end

-------------------------------------------------------------------------------
-- 8. TAINT-PROOF CUSTOM CONFIGURATION PANEL
-------------------------------------------------------------------------------
local configPanel = CreateFrame("Frame", "GobNukedEm3DConfig", UIParent)
configPanel:SetSize(340, 750)
configPanel:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
configPanel:SetMovable(true)
configPanel:EnableMouse(true)
configPanel:RegisterForDrag("LeftButton")
configPanel:SetScript("OnDragStart", configPanel.StartMoving)
configPanel:SetScript("OnDragStop", configPanel.StopMovingOrSizing)
configPanel:Hide()

local bg = configPanel:CreateTexture(nil, "BACKGROUND")
bg:SetAllPoints(configPanel)
bg:SetColorTexture(0.05, 0.05, 0.05, 0.95)

local border = configPanel:CreateTexture(nil, "BORDER")
border:SetPoint("TOPLEFT", configPanel, "TOPLEFT", -2, 2)
border:SetPoint("BOTTOMRIGHT", configPanel, "BOTTOMRIGHT", 2, -2)
border:SetColorTexture(0.3, 0.3, 0.3, 1)

local title = configPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
title:SetPoint("TOPLEFT", configPanel, "TOPLEFT", 15, -12)
title:SetText("Gob Nuked 'Em 3D - Settings")

local closeBtn = CreateFrame("Button", nil, configPanel, "UIPanelCloseButton")
closeBtn:SetPoint("TOPRIGHT", configPanel, "TOPRIGHT", -5, -5)

local currentTab = "MH"

local WEAPON_TYPES = {
    { text = "None / Hidden (No Animation)", value = "NONE" },
    { text = "Gun / Crossbow (Recoil)", value = "GUN" },
    { text = "Bow (Draw / Release)", value = "BOW" },
    { text = "1H Melee (Combo Swings)", value = "MELEE_1H" },
    { text = "1H Melee / Caster (Pulses)", value = "MELEE_1H_CASTER" },
    { text = "2H Melee (Combo Swings)", value = "MELEE_2H" },
    { text = "Staff / Wand (Cast Pulses)", value = "STAFF" },
    { text = "Shield / Offhand (Bashes)", value = "SHIELD" },
}

local dropdownLabel = configPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
dropdownLabel:SetPoint("TOPLEFT", configPanel, "TOPLEFT", 30, -75)
dropdownLabel:SetText("Weapon Type (For Animations):")

local typeButton = CreateFrame("Button", nil, configPanel, "UIPanelButtonTemplate")
typeButton:SetSize(280, 24)
typeButton:SetPoint("TOPLEFT", dropdownLabel, "BOTTOMLEFT", 0, -5)

local typeMenu = CreateFrame("Frame", nil, configPanel)
typeMenu:SetSize(280, 204)
typeMenu:SetPoint("TOPLEFT", typeButton, "BOTTOMLEFT", 0, -2)
typeMenu:SetFrameStrata("DIALOG")
typeMenu:Hide()

local menuBg = typeMenu:CreateTexture(nil, "BACKGROUND")
menuBg:SetAllPoints(typeMenu)
menuBg:SetColorTexture(0.1, 0.1, 0.1, 0.98)

local overrideLabel = configPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
overrideLabel:SetPoint("TOPLEFT", typeButton, "BOTTOMLEFT", 0, -10)
overrideLabel:SetText("Custom Item ID / Link for Active Type:")

local overrideEditBox = CreateFrame("EditBox", "GN3D_OverrideInput", configPanel, "InputBoxTemplate")
overrideEditBox:SetSize(280, 22)
overrideEditBox:SetPoint("TOPLEFT", overrideLabel, "BOTTOMLEFT", 0, -5)
overrideEditBox:SetAutoFocus(false)

local RefreshUIValues -- Forward declaration

local function UpdateDropdownText()
    local typeKey = (currentTab == "MH") and "mh_type" or "oh_type"
    local currentVal = GobNukedEm3DDB[typeKey] or (currentTab == "MH" and "GUN" or "MELEE_1H")
    for _, item in ipairs(WEAPON_TYPES) do
        if item.value == currentVal then
            typeButton:SetText(item.text .. "  v")
            break
        end
    end
end

for i, item in ipairs(WEAPON_TYPES) do
    local btn = CreateFrame("Button", nil, typeMenu, "UIPanelButtonTemplate")
    btn:SetSize(260, 20)
    btn:SetPoint("TOPLEFT", typeMenu, "TOPLEFT", 10, -10 - ((i - 1) * 22))
    btn:SetText(item.text)
    btn:SetScript("OnClick", function()
        local isMH = (currentTab == "MH")
        local typeKey = isMH and "mh_type" or "oh_type"
        local overridesKey = isMH and "mh_overrides" or "oh_overrides"

        local oldType = GobNukedEm3DDB[typeKey] or (isMH and "GUN" or "MELEE_1H")
        GobNukedEm3DDB[overridesKey] = GobNukedEm3DDB[overridesKey] or {}
        GobNukedEm3DDB[overridesKey][oldType] = overrideEditBox:GetText():trim()

        GobNukedEm3DDB[typeKey] = item.value
        typeMenu:Hide()

        RefreshUIValues()
        UpdateWeaponModels()
    end)
end

typeButton:SetScript("OnClick", function()
    if typeMenu:IsShown() then typeMenu:Hide() else typeMenu:Show() end
end)

overrideEditBox:SetScript("OnEnterPressed", function(self)
    local isMH = (currentTab == "MH")
    local typeKey = isMH and "mh_type" or "oh_type"
    local overridesKey = isMH and "mh_overrides" or "oh_overrides"
    local currentType = GobNukedEm3DDB[typeKey] or (isMH and "GUN" or "MELEE_1H")

    GobNukedEm3DDB[overridesKey] = GobNukedEm3DDB[overridesKey] or {}
    GobNukedEm3DDB[overridesKey][currentType] = self:GetText():trim()

    self:ClearFocus()
    UpdateWeaponModels()
end)

local function CreateSlider(parent, name, label, minVal, maxVal, step, yOffset)
    local slider = CreateFrame("Slider", name, parent, "OptionsSliderTemplate")
    slider:SetPoint("TOPLEFT", parent, "TOPLEFT", 30, yOffset)
    slider:SetSize(280, 20)
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValueStep(step)
    _G[name .. "Low"]:SetText(tostring(minVal))
    _G[name .. "High"]:SetText(tostring(maxVal))
    return slider
end

local sScale = CreateSlider(configPanel, "GN3D_S_Scale", "Model Scale", 0.5, 6.0, 0.1, -200)
local sFacing = CreateSlider(configPanel, "GN3D_S_Facing", "Rotation / Facing", 0.0, 6.28, 0.05, -250)
local sPosX = CreateSlider(configPanel, "GN3D_S_PosX", "Position X (Left / Right)", -2.0, 2.0, 0.05, -300)
local sPosY = CreateSlider(configPanel, "GN3D_S_PosY", "Position Y (Depth)", -2.0, 2.0, 0.05, -350)
local sPosZ = CreateSlider(configPanel, "GN3D_S_PosZ", "Position Z (Up / Down)", -2.0, 2.0, 0.05, -400)

local bobCheck = CreateFrame("CheckButton", "GN3D_BobCheck", configPanel, "UICheckButtonTemplate")
bobCheck:SetPoint("TOPLEFT", configPanel, "TOPLEFT", 30, -440)
_G[bobCheck:GetName() .. "Text"]:SetText(" Enable Walking Bobbing")

local sBobIntensity = CreateSlider(configPanel, "GN3D_S_BobIntensity", "Bob Intensity", 0.1, 3.0, 0.1, -490)

-- Doom Bar Config Checkboxes & Scale Slider
local doomCheck = CreateFrame("CheckButton", "GN3D_DoomCheck", configPanel, "UICheckButtonTemplate")
doomCheck:SetPoint("TOPLEFT", configPanel, "TOPLEFT", 30, -525)
_G[doomCheck:GetName() .. "Text"]:SetText(" Enable Doom-Style Status Bar")

local doomLockCheck = CreateFrame("CheckButton", "GN3D_DoomLockCheck", configPanel, "UICheckButtonTemplate")
doomLockCheck:SetPoint("TOPLEFT", configPanel, "TOPLEFT", 30, -550)
_G[doomLockCheck:GetName() .. "Text"]:SetText(" Lock Doom Bar Position")

local sDoomScale = CreateSlider(configPanel, "GN3D_S_DoomScale", "Doom Bar Scale", 0.5, 2.0, 0.05, -595)

-- Voice Lines Checkboxes
local voiceEnterCheck = CreateFrame("CheckButton", "GN3D_VoiceEnterCheck", configPanel, "UICheckButtonTemplate")
voiceEnterCheck:SetPoint("TOPLEFT", configPanel, "TOPLEFT", 30, -640)
_G[voiceEnterCheck:GetName() .. "Text"]:SetText(" Enable Combat Enter Voice Lines")

local voiceExitCheck = CreateFrame("CheckButton", "GN3D_VoiceExitCheck", configPanel, "UICheckButtonTemplate")
voiceExitCheck:SetPoint("TOPLEFT", configPanel, "TOPLEFT", 30, -665)
_G[voiceExitCheck:GetName() .. "Text"]:SetText(" Enable Combat Exit Voice Lines")

bobCheck:SetScript("OnClick", function(self)
    GobNukedEm3DDB.enableBob = self:GetChecked()
    ApplyTransforms()
end)

sBobIntensity:SetScript("OnValueChanged", function(self, value)
    value = math.floor(value / 0.1 + 0.5) * 0.1
    GobNukedEm3DDB.bobIntensity = value
    GN3D_S_BobIntensityText:SetText("Bob Intensity: " .. string.format("%.1f", value))
    ApplyTransforms()
end)

doomCheck:SetScript("OnClick", function(self)
    GobNukedEm3DDB.showDoomBar = self:GetChecked()
    UpdateDoomBarVisibility()
end)

doomLockCheck:SetScript("OnClick", function(self)
    GobNukedEm3DDB.lockDoomBar = self:GetChecked()
end)

sDoomScale:SetScript("OnValueChanged", function(self, value)
    value = math.floor(value / 0.05 + 0.5) * 0.05
    GobNukedEm3DDB.doomBarScale = value
    GN3D_S_DoomScaleText:SetText("Doom Bar Scale: " .. string.format("%.2f", value))
    doomFrame:SetScale(value)
end)

voiceEnterCheck:SetScript("OnClick", function(self)
    GobNukedEm3DDB.enableCombatEnterVoice = self:GetChecked()
end)

voiceExitCheck:SetScript("OnClick", function(self)
    GobNukedEm3DDB.enableCombatExitVoice = self:GetChecked()
end)

RefreshUIValues = function()
    local isMH = (currentTab == "MH")
    local typeKey = isMH and "mh_type" or "oh_type"
    local overridesKey = isMH and "mh_overrides" or "oh_overrides"

    local currentType = GobNukedEm3DDB[typeKey] or (isMH and "GUN" or "MELEE_1H")
    GobNukedEm3DDB[overridesKey] = GobNukedEm3DDB[overridesKey] or {}

    overrideEditBox:SetText(GobNukedEm3DDB[overridesKey][currentType] or "")
    UpdateDropdownText()

    bobCheck:SetChecked(GobNukedEm3DDB.enableBob == true)
    doomCheck:SetChecked(GobNukedEm3DDB.showDoomBar == true)
    doomLockCheck:SetChecked(GobNukedEm3DDB.lockDoomBar == true)
    voiceEnterCheck:SetChecked(GobNukedEm3DDB.enableCombatEnterVoice ~= false)
    voiceExitCheck:SetChecked(GobNukedEm3DDB.enableCombatExitVoice ~= false)

    local valDoomScale = GobNukedEm3DDB.doomBarScale or 1.0
    sDoomScale:SetValue(valDoomScale)
    GN3D_S_DoomScaleText:SetText("Doom Bar Scale: " .. string.format("%.2f", valDoomScale))

    local valBob = GobNukedEm3DDB.bobIntensity or 1.0
    sBobIntensity:SetValue(valBob)
    GN3D_S_BobIntensityText:SetText("Bob Intensity: " .. string.format("%.1f", valBob))

    local transform = GetActiveTransforms(isMH)

    sScale:SetValue(transform.scale)
    GN3D_S_ScaleText:SetText("Model Scale: " .. string.format("%.2f", transform.scale))

    sFacing:SetValue(transform.facing)
    GN3D_S_FacingText:SetText("Rotation / Facing: " .. string.format("%.2f", transform.facing))

    sPosX:SetValue(transform.posX)
    GN3D_S_PosXText:SetText("Position X (Left / Right): " .. string.format("%.2f", transform.posX))

    sPosY:SetValue(transform.posY)
    GN3D_S_PosYText:SetText("Position Y (Depth): " .. string.format("%.2f", transform.posY))

    sPosZ:SetValue(transform.posZ)
    GN3D_S_PosZText:SetText("Position Z (Up / Down): " .. string.format("%.2f", transform.posZ))
end

configPanel:SetScript("OnShow", RefreshUIValues)

local function BindSlider(slider, textGlobal, label, dbKey, step)
    slider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value / step + 0.5) * step
        local isMH = (currentTab == "MH")
        local transform = GetActiveTransforms(isMH)
        
        transform[dbKey] = value
        _G[textGlobal]:SetText(label .. ": " .. string.format("%.2f", value))
        ApplyTransforms()
    end)
end

BindSlider(sScale, "GN3D_S_ScaleText", "Model Scale", "scale", 0.1)
BindSlider(sFacing, "GN3D_S_FacingText", "Rotation / Facing", "facing", 0.05)
BindSlider(sPosX, "GN3D_S_PosXText", "Position X (Left / Right)", "posX", 0.05)
BindSlider(sPosY, "GN3D_S_PosYText", "Position Y (Depth)", "posY", 0.05)
BindSlider(sPosZ, "GN3D_S_PosZText", "Position Z (Up / Down)", "posZ", 0.05)

-- Tab Buttons
local mhTab = CreateFrame("Button", nil, configPanel, "UIPanelButtonTemplate")
mhTab:SetSize(130, 24)
mhTab:SetPoint("TOPLEFT", configPanel, "TOPLEFT", 30, -38)
mhTab:SetText("Mainhand (Right)")

local ohTab = CreateFrame("Button", nil, configPanel, "UIPanelButtonTemplate")
ohTab:SetSize(130, 24)
ohTab:SetPoint("TOPRIGHT", configPanel, "TOPRIGHT", -30, -38)
ohTab:SetText("Offhand (Left)")

local function SelectTab(tab)
    currentTab = tab
    typeMenu:Hide()

    mhTab:Enable()
    ohTab:Enable()

    if tab == "MH" then mhTab:Disable() end
    if tab == "OH" then ohTab:Disable() end

    RefreshUIValues()
end

mhTab:SetScript("OnClick", function() SelectTab("MH") end)
ohTab:SetScript("OnClick", function() SelectTab("OH") end)

SelectTab("MH")

-- Reset Buttons
local resetHandBtn = CreateFrame("Button", nil, configPanel, "UIPanelButtonTemplate")
resetHandBtn:SetSize(135, 22)
resetHandBtn:SetPoint("BOTTOMLEFT", configPanel, "BOTTOMLEFT", 25, 15)
resetHandBtn:SetText("Reset Current Hand")

local resetAllBtn = CreateFrame("Button", nil, configPanel, "UIPanelButtonTemplate")
resetAllBtn:SetSize(135, 22)
resetAllBtn:SetPoint("BOTTOMRIGHT", configPanel, "BOTTOMRIGHT", -25, 15)
resetAllBtn:SetText("Reset All Defaults")

resetHandBtn:SetScript("OnClick", function()
    local isMH = (currentTab == "MH")
    local typeKey = isMH and "mh_type" or "oh_type"
    local overridesKey = isMH and "mh_overrides" or "oh_overrides"
    local transformsKey = isMH and "mh_transforms" or "oh_transforms"

    GobNukedEm3DDB[typeKey] = isMH and "GUN" or "MELEE_1H"
    GobNukedEm3DDB[overridesKey] = {}
    GobNukedEm3DDB[transformsKey] = {}

    typeMenu:Hide()
    RefreshUIValues()
    UpdateWeaponModels()
end)

resetAllBtn:SetScript("OnClick", function()
    GobNukedEm3DDB = GetDefaultDB()
    typeMenu:Hide()
    RefreshUIValues()
    UpdateWeaponModels()
    RestoreDoomFramePosition()
end)

-------------------------------------------------------------------------------
-- 9. SLASH COMMANDS & EVENT LISTENERS
-------------------------------------------------------------------------------
toggleBtn:SetScript("OnClick", ToggleFPSMode)

configBtn:SetScript("OnClick", function()
    if configPanel:IsShown() then
        configPanel:Hide()
    else
        configPanel:Show()
    end
end)

doomToggleBtn:SetScript("OnClick", function()
    GobNukedEm3DDB.showDoomBar = not GobNukedEm3DDB.showDoomBar
    if doomCheck then
        doomCheck:SetChecked(GobNukedEm3DDB.showDoomBar == true)
    end
    UpdateDoomBarVisibility()
end)

SLASH_GOBNUKED1 = "/gn3d"
SLASH_GOBNUKED2 = "/gobnuked"
SlashCmdList["GOBNUKED"] = function(msg)
    if msg == "config" or msg == "settings" or msg == "options" then
        if configPanel:IsShown() then configPanel:Hide() else configPanel:Show() end
    else
        ToggleFPSMode()
    end
end

-- Event frame for model updates, stealth changes, mount visibility, spellcasts, combat voice & Doom stats
local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
eventFrame:RegisterEvent("TRANSMOGRIFY_UPDATE")
eventFrame:RegisterEvent("TRANSMOGRIFY_SUCCESS")
eventFrame:RegisterEvent("UNIT_INVENTORY_CHANGED")
eventFrame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
eventFrame:RegisterEvent("UPDATE_STEALTH")
eventFrame:RegisterEvent("UNIT_AURA")
eventFrame:RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
eventFrame:RegisterEvent("VEHICLE_UPDATE")

-- Combat Voice Events
eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")

-- Doom Bar Status & Portrait Events
eventFrame:RegisterEvent("UNIT_HEALTH")
eventFrame:RegisterEvent("UNIT_MAXHEALTH")

-- Modern Retail Events
eventFrame:RegisterEvent("UNIT_POWER_UPDATE")
eventFrame:RegisterEvent("UNIT_MAXPOWER")
eventFrame:RegisterEvent("UNIT_DISPLAYPOWER")

-- Older Classic/WotLK Events (WoW: Forever compatibility)
eventFrame:RegisterEvent("UNIT_MANA")
eventFrame:RegisterEvent("UNIT_ENERGY")
eventFrame:RegisterEvent("UNIT_RAGE")
eventFrame:RegisterEvent("BAG_UPDATE")

eventFrame:RegisterEvent("UNIT_STATS")
eventFrame:RegisterEvent("UNIT_MODEL_CHANGED")
eventFrame:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")

eventFrame:SetScript("OnEvent", function(self, event, ...)
    local arg1 = ...
    if event == "ADDON_LOADED" and arg1 == "GobNukedEm3D" then
        GobNukedEm3DDB = GobNukedEm3DDB or GetDefaultDB()
        GobNukedEm3DDB.mh_overrides = GobNukedEm3DDB.mh_overrides or {}
        GobNukedEm3DDB.oh_overrides = GobNukedEm3DDB.oh_overrides or {}
        GobNukedEm3DDB.mh_transforms = GobNukedEm3DDB.mh_transforms or {}
        GobNukedEm3DDB.oh_transforms = GobNukedEm3DDB.oh_transforms or {}
        if GobNukedEm3DDB.enableCombatEnterVoice == nil then
            GobNukedEm3DDB.enableCombatEnterVoice = true
        end
        if GobNukedEm3DDB.enableCombatExitVoice == nil then
            GobNukedEm3DDB.enableCombatExitVoice = true
        end
        RestoreDoomFramePosition()
    elseif event == "PLAYER_ENTERING_WORLD" then
        RestoreDoomFramePosition()
        UpdateAllDoomStats()
    elseif event == "PLAYER_REGEN_DISABLED" then
        if GobNukedEm3DDB.enableCombatEnterVoice and fpFrame:IsShown() then
            PlayRandomCombatSound(COMBAT_ENTER_SOUNDS)
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if GobNukedEm3DDB.enableCombatExitVoice and fpFrame:IsShown() then
            PlayRandomCombatSound(COMBAT_EXIT_SOUNDS)
        end
    elseif event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
        if arg1 == "player" then UpdateDoomHealth() end
    elseif event == "UNIT_POWER_UPDATE" or event == "UNIT_MAXPOWER" or event == "UNIT_DISPLAYPOWER" or event == "BAG_UPDATE" 
        or event == "UNIT_MANA" or event == "UNIT_ENERGY" or event == "UNIT_RAGE" then
        if arg1 == "player" or event == "BAG_UPDATE" then UpdateDoomPowerAndAmmo() end
    elseif event == "UNIT_STATS" then
        if arg1 == "player" then UpdateDoomArmor() end
    elseif event == "UNIT_MODEL_CHANGED" or event == "PLAYER_SPECIALIZATION_CHANGED" then
        if arg1 == "player" or not arg1 then UpdateDoomPortrait() end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if arg1 == "player" and fpFrame:IsShown() then
            TriggerAttackAnimation()
        end
    elseif event == "UPDATE_STEALTH" or (event == "UNIT_AURA" and arg1 == "player") then
        UpdateStealthAlpha()
    elseif event == "PLAYER_MOUNT_DISPLAY_CHANGED" or event == "VEHICLE_UPDATE" then
        UpdateMountVisibility()
    elseif event == "PLAYER_EQUIPMENT_CHANGED" and arg1 ~= 16 and arg1 ~= 17 and arg1 ~= 18 then
        UpdateDoomArmor()
        UpdateDoomPortrait()
    elseif event == "UNIT_INVENTORY_CHANGED" then
        if arg1 == "player" then
            UpdateDoomPowerAndAmmo()
            UpdateDoomArmor()
        end
        if fpFrame:IsShown() then
            C_Timer.After(0.25, UpdateWeaponModels)
        end
    else
        if fpFrame:IsShown() then
            if event == "PLAYER_EQUIPMENT_CHANGED" or event == "TRANSMOGRIFY_SUCCESS" then
                C_Timer.After(0.25, UpdateWeaponModels)
            end
        end
    end
end)
