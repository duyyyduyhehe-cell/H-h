--[[
    HỆ THỐNG COMBAT RAGE THẦN THÁNH VVIP (AUTO RESPAWN CLICKER INTEGRATED)
    - TỰ ĐỘNG ẤN NÚT HỒI SINH TRÊN MÀN HÌNH NGAY KHI DIE (Auto Respawn Click).
    - Tự động kích hoạt lại hệ thống ghim và xả đạn ngay sau khi hồi sinh (Auto Play).
    - Duy trì khoảng cách ghim cố định 5 studs chống kẹt địa hình.
    - Giữ cơ chế Tự sát (Self-Kill) tức thì nếu phát hiện lỗi sát thương (Server nuốt dame).
    - CHỈ GHIM NGƯỜI CHƠI THỰC (Bỏ qua hoàn toàn NPC).
--]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

local isLocked = false
local currentTarget = nil
local espObjects = {}

-- CẤU HÌNH HỆ THỐNG
local MAX_DISTANCE = 500       
local KEEP_DISTANCE = 5        
local HEIGHT_OFFSET = 2        

-- CẤU HÌNH CHỐNG LỖI DAME & TỰ ĐỘNG CHƠI LẠI
local DAMAGE_CHECK_DELAY = 1.5 
local lastHealthValue = nil
local lastHealthTime = 0
local isFiring = false
local isResetting = false

-- 1. GIAO DIỆN NÚT BẤM (MOBILE UI)
local ScreenGui = Instance.new("ScreenGui")
local success, err = pcall(function() ScreenGui.Parent = CoreGui end)
if not success then ScreenGui.Parent = LocalPlayer:WaitForChild("PlayerGui") end
ScreenGui.Name = "GodCombatUI"
ScreenGui.ResetOnSpawn = false

local ToggleButton = Instance.new("TextButton")
ToggleButton.Parent = ScreenGui
ToggleButton.Size = UDim2.new(0, 140, 0, 55)
ToggleButton.Position = UDim2.new(0.85, -70, 0.45, -27)
ToggleButton.BackgroundColor3 = Color3.fromRGB(80, 0, 150)
ToggleButton.Text = "GOD MODE: OFF"
ToggleButton.TextColor3 = Color3.fromRGB(255, 255, 255)
ToggleButton.Font = Enum.Font.GothamBold
ToggleButton.TextSize = 12

local UICorner = Instance.new("UICorner")
UICorner.CornerRadius = UDim.new(0, 14)
UICorner.Parent = ToggleButton

local UIStroke = Instance.new("UIStroke")
UIStroke.Color = Color3.fromRGB(255, 255, 255)
UIStroke.Thickness = 2
UIStroke.Parent = ToggleButton

local startCombatLoop, StopCombatSystem

-- 2. HỆ THỐNG ESP XUYÊN TƯỜNG (CHỈ NGƯỜI CHƠI THỰC)
local function CreateESP(model)
    if espObjects[model] or model == LocalPlayer.Character then return end
    if not Players:GetPlayerFromCharacter(model) then return end

    local highlight = Instance.new("Highlight")
    highlight.Name = "CombatESP"
    highlight.Parent = CoreGui
    highlight.Adornee = model
    highlight.FillColor = Color3.fromRGB(170, 0, 255)
    highlight.FillTransparency = 0.4
    highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
    highlight.OutlineTransparency = 0.1
    espObjects[model] = highlight
end

local function RemoveESP(model)
    if espObjects[model] then
        espObjects[model]:Destroy()
        espObjects[model] = nil
    end
end

local function ClearAllESP()
    for model, esp in pairs(espObjects) do
        if esp then esp:Destroy() end
    end
    espObjects = {}
end

-- 3. QUÉT NGƯỜI CHƠI THỰC
local function getNearestRealPlayer()
    local character = LocalPlayer.Character
    local rootPart = character and character:FindFirstChild("HumanoidRootPart")
    if not rootPart then return nil end
    
    local nearestPlayerModel = nil
    local shortestDistance = MAX_DISTANCE
    
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer then
            local pChar = player.Character
            if pChar then
                local humanoid = pChar:FindFirstChildOfClass("Humanoid")
                local head = pChar:FindFirstChild("Head") or pChar:FindFirstChild("HumanoidRootPart")
                
                if humanoid and humanoid.Health > 0 and head then
                    local distance = (head.Position - rootPart.Position).Magnitude
                    if distance < shortestDistance then
                        shortestDistance = distance
                        nearestPlayerModel = pChar
                    end
                end
            end
        end
    end
    return nearestPlayerModel
end

-- 4. LUỒNG TỰ ĐỘNG TÌM VÀ CLICK NÚT HỒI SINH GAME (AUTO RESPAWN CLICKER)
local function autoClickRespawnButton()
    task.spawn(function()
        -- Quét liên tục trong giao diện người chơi để tìm nút hồi sinh
        for _, gui in ipairs(PlayerGui:GetDescendants()) do
            if gui:IsA("TextButton") or gui:IsA("ImageButton") then
                local nameLower = string.lower(gui.Name)
                local textLower = gui:IsA("TextButton") and string.lower(gui.Text) or ""
                
                -- Danh sách từ khóa nhận diện nút hồi sinh của các game
                if string.find(nameLower, "spawn") or string.find(textLower, "spawn") or
                   string.find(nameLower, "respawn") or string.find(textLower, "respawn") or
                   string.find(nameLower, "play") or string.find(textLower, "play") or
                   string.find(nameLower, "retry") or string.find(textLower, "retry") or
                   string.find(nameLower, "load") or string.find(nameLower, "revive") then
                    
                    if gui.Visible then
                        pcall(function()
                            -- Kích hoạt tất cả các kiểu sự kiện click của nút bấm để ép hồi sinh
                            gui:Activate()
                            for _, connection in ipairs(getconnections(gui.MouseButton1Click or gui.MouseButton1Down)) do
                                connection:Fire()
                            end
                        end)
                    end
                end
            end
        end
    end)
end

-- 5. LUỒNG KIỂM TRA LỖI SÁT THƯƠNG ĐỂ TỰ SÁT (SELF-KILL) LẬP TỨC
local function startDamageValidatorLoop()
    task.spawn(function()
        while isLocked do
            if currentTarget and isFiring and not isResetting then
                local targetHumanoid = currentTarget:FindFirstChildOfClass("Humanoid")
                if targetHumanoid and targetHumanoid.Health > 0 then
                    local currentHealth = targetHumanoid.Health
                    
                    if not lastHealthValue or lastHealthValue < currentHealth then
                        lastHealthValue = currentHealth
                        lastHealthTime = tick()
                    elseif currentHealth < lastHealthValue then
                        lastHealthValue = currentHealth
                        lastHealthTime = tick()
                    else
                        if tick() - lastHealthTime >= DAMAGE_CHECK_DELAY then
                            local myChar = LocalPlayer.Character
                            local myHumanoid = myChar and myChar:FindFirstChildOfClass("Humanoid")
                            
                            if myHumanoid and myHumanoid.Health > 0 then
                                isResetting = true
                                ToggleButton.Text = "⚡ DAMAGE BUG! SELF-KILLING..."
                                ToggleButton.BackgroundColor3 = Color3.fromRGB(255, 0, 0)
                                
                                currentTarget = nil
                                lastHealthValue = nil
                                isFiring = false
                                
                                pcall(function()
                                    myHumanoid.Health = 0
                                    myChar:BreakJoints()
                                end)
                                
                                -- Gọi click nút hồi sinh ngay sau khi tự sát
                                task.wait(0.2)
                                autoClickRespawnButton()
                            end
                        end
                    end
                end
            else
                lastHealthValue = nil
            end
            task.wait(0.2)
        end
    end)
end

-- 6. LUỒNG XẢ ĐẠN SIÊU TỐC
local function startUltraFastFireLoop()
    task.spawn(function()
        while isLocked do
            if currentTarget and not isResetting then
                local character = LocalPlayer.Character
                local equippedTool = character and character:FindFirstChildOfClass("Tool")
                if equippedTool then
                    isFiring = true
                    equippedTool:Activate()
                    
                    local targetHead = currentTarget:FindFirstChild("Head")
                    if targetHead then
                        for _, remote in ipairs(equippedTool:GetDescendants()) do
                            if remote:IsA("RemoteEvent") then
                                pcall(function()
                                    remote:FireServer(targetHead.Position, targetHead)
                                end)
                            end
                        end
                    end
                else
                    isFiring = false
                end
            else
                isFiring = false
            end
            task.wait(0.01)
        end
    end)
end

-- 7. LUỒNG SỬA LỖI NẠP ĐẠN (HARDCORE NO RELOAD)
local function startNoReloadLoop()
    task.spawn(function()
        while isLocked do
            local character = LocalPlayer.Character
            local equippedTool = character and character:FindFirstChildOfClass("Tool")
            
            if equippedTool then
                for _, child in ipairs(equippedTool:GetDescendants()) do
                    if child:IsA("IntValue") or child:IsA("NumberValue") then
                        local nameLower = string.lower(child.Name)
                        if string.find(nameLower, "ammo") or string.find(nameLower, "clip") or string.find(nameLower, "count") then
                            child.Value = 999
                        end
                        if string.find(nameLower, "reload") or string.find(nameLower, "state") then
                            child.Value = false
                        end
                    end
                end
                
                local attributes = equippedTool:GetAttributes()
                for attrName, _ in pairs(attributes) do
                    local attrLower = string.lower(attrName)
                    if string.find(attrLower, "ammo") or string.find(attrLower, "clip") then
                        equippedTool:SetAttribute(attrName, 999)
                    end
                    if string.find(attrLower, "reload") then
                        equippedTool:SetAttribute(attrName, false)
                    end
                end
            end
            task.wait(0.05)
        end
    end)
end

-- Luồng cập nhật ESP
local function startESPLoop()
    task.spawn(function()
        while isLocked do
            for _, obj in ipairs(Workspace:GetDescendants()) do
                if obj:IsA("Model") and obj ~= LocalPlayer.Character then
                    local humanoid = obj:FindFirstChildOfClass("Humanoid")
                    if humanoid and humanoid.Health > 0 then
                        CreateESP(obj)
                    else
                        RemoveESP(obj)
                    end
                end
            end
            task.wait(1)
        end
    end)
end

-- LẮNG NGHE TRẠNG THÁI CHẾT ĐỂ CLICK HỒI SINH
local function listenToDeath(character)
    local humanoid = character:WaitForChild("Humanoid", 5)
    if humanoid then
        humanoid.Died:Connect(function()
            if isLocked then
                isResetting = true
                currentTarget = nil
                lastHealthValue = nil
                isFiring = false
                RunService:UnbindFromRenderStep("MobileGodCombat")
                ToggleButton.Text = "💀 DIED! RESPONDING..."
                ToggleButton.BackgroundColor3 = Color3.fromRGB(255, 100, 0)
                
                -- Kích hoạt vòng lặp bấm nút hồi sinh ngay khi vừa chết
                autoClickRespawnButton()
            end
        end)
    end
end

-- 8. VÒNG LẶP CHÍNH
function startCombatLoop()
    startESPLoop()
    startNoReloadLoop()
    startUltraFastFireLoop()
    startDamageValidatorLoop()

    if LocalPlayer.Character then
        listenToDeath(LocalPlayer.Character)
    end

    RunService:BindToRenderStep("MobileGodCombat", Enum.RenderPriority.Camera.Value + 1, function()
        if not isLocked then
            RunService:UnbindFromRenderStep("MobileGodCombat")
            return
        end

        local character = LocalPlayer.Character
        local rootPart = character and character:FindFirstChild("HumanoidRootPart")
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        
        if not rootPart or (humanoid and humanoid.Health <= 0) or isResetting then return end
        
        local bestTarget = getNearestRealPlayer()
        if bestTarget and bestTarget ~= currentTarget then
            currentTarget = bestTarget
            lastHealthValue = nil 
            ToggleButton.Text = "☠️ LOCKING: " .. string.sub(bestTarget.Name, 1, 6)
            ToggleButton.BackgroundColor3 = Color3.fromRGB(200, 0, 0)
        end
        
        if currentTarget then
            local currentHumanoid = currentTarget:FindFirstChildOfClass("Humanoid")
            if not currentHumanoid or currentHumanoid.Health <= 0 or not currentTarget.Parent then
                currentTarget = nil
            end
        end
        
        if not currentTarget or not currentTarget.Parent then
            currentTarget = nil
            ToggleButton.Text = "SCANNING REAL P..."
            ToggleButton.BackgroundColor3 = Color3.fromRGB(80, 0, 150)
            return
        end
        
        local targetHRP = currentTarget:FindFirstChild("HumanoidRootPart")
        local targetHead = currentTarget:FindFirstChild("Head")
        
        if targetHRP and targetHead then
            local targetLookVector = targetHRP.CFrame.LookVector
            local safeTelePosition = targetHRP.Position - (targetLookVector * KEEP_DISTANCE) + Vector3.new(0, HEIGHT_OFFSET, 0)
            
            rootPart.CFrame = CFrame.new(safeTelePosition, targetHRP.Position)
            Camera.CFrame = CFrame.new(Camera.CFrame.Position, targetHead.Position)
            
            pcall(function()
                rootPart.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
                rootPart.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
            end)
        end
    end)
end

function StopCombatSystem()
    isLocked = false
    currentTarget = nil
    lastHealthValue = nil
    isFiring = false
    isResetting = false
    RunService:UnbindFromRenderStep("MobileGodCombat")
    ClearAllESP()
    ToggleButton.Text = "GOD MODE: OFF"
    ToggleButton.BackgroundColor3 = Color3.fromRGB(80, 0, 150)
end

-- 9. TỰ ĐỘNG CHƠI LẠI KHI XUẤT HIỆN MẠNG MỚI
LocalPlayer.CharacterAdded:Connect(function(newCharacter)
    if isLocked then
        isResetting = false 
        
        newCharacter:WaitForChild("HumanoidRootPart")
        newCharacter:WaitForChild("Humanoid")
        
        ToggleButton.Text = "🔄 AUTO PLAYING..."
        ToggleButton.BackgroundColor3 = Color3.fromRGB(0, 120, 255)
        task.wait(0.5)
        
        startCombatLoop()
    end
end)

if LocalPlayer.Character then
    listenToDeath(LocalPlayer.Character)
end

-- 10. SỰ KIỆN BẤM NÚT ON/OFF TRÊN GIAO DIỆN
ToggleButton.MouseButton1Click:Connect(function()
    if isLocked then
        StopCombatSystem()
    else
        isLocked = true
        isResetting = false
        local firstTarget = getNearestRealPlayer()
        if firstTarget then
            currentTarget = firstTarget
            ToggleButton.Text = "☠️ LOCKING: " .. string.sub(firstTarget.Name, 1, 6)
            ToggleButton.BackgroundColor3 = Color3.fromRGB(200, 0, 0)
        else
            currentTarget = nil
            ToggleButton.Text = "SCANNING REAL P..."
            ToggleButton.BackgroundColor3 = Color3.fromRGB(80, 0, 150)
        end
        startCombatLoop()
    end
end)
