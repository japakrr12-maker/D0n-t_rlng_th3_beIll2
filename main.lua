local player = game.Players.LocalPlayer
local virtualInput = game:GetService("VirtualInputManager")
local Rayfield = loadstring(game:HttpGet('https://sirius.menu/rayfield'))()
local Window = Rayfield:CreateWindow({ Name = "Developer japaskr", LoadingTitle = "Carregando..." })
local mainTab = Window:CreateTab("Main")
local autoFarmActive = false
local autoDefenseActive = false
local autoJoinActive = false
local roundActive = false
local hasBeenActive = false
local currentTable = nil
local anchorListener = nil

local defenseMonitorRunning = false
local defenseMonitorThread = nil
local proactiveThread = nil
local proactiveRunning = false

local joinListener = nil
local joinConnection = nil

-- Constantes
local REACTION_DELAY = 0.1
local PRESS_DURATION = 0.2
local PROACTIVE_WAIT_MIN = 7.0
local PROACTIVE_WAIT_MAX = 10.0
local INITIAL_ATTACK_DELAY = 1.4
local COUNTER_ATTACK_DELAY_MIN = 1.8
local COUNTER_ATTACK_DELAY_MAX = 3.4

local function fireButton(btn)
    pcall(function()
        for _, conn in ipairs(getconnections(btn.Activated)) do
            conn:Fire()
        end
    end)
    pcall(function()
        for _, conn in ipairs(getconnections(btn.MouseButton1Click)) do
            conn:Fire()
        end
    end)
    if btn:IsA("ImageButton") then
        local vim = game:GetService("VirtualInputManager")
        local pos = btn.AbsolutePosition
        local size = btn.AbsoluteSize
        if size.X > 0 then
            local x = pos.X + size.X/2
            local y = pos.Y + size.Y/2
            vim:SendMouseButtonEvent(x, y, 0, true, game, 0)
            task.wait(0.05)
            vim:SendMouseButtonEvent(x, y, 0, false, game, 0)
        end
    end
end

local function pressKey(keyCode)
    task.wait(REACTION_DELAY)
    pcall(function()
        virtualInput:SendKeyEvent(true, keyCode, false, nil)
        task.wait(PRESS_DURATION)
        virtualInput:SendKeyEvent(false, keyCode, false, nil)
    end)
end

local function getCharacterName(part)
    local model = part and part:FindFirstAncestorWhichIsA("Model")
    if model and model:FindFirstChild("Humanoid") then return model.Name end
    return "desconhecido"
end

local function startProactiveTimer()
    if proactiveThread then
        proactiveRunning = false
        proactiveThread = nil
    end
    proactiveRunning = true
    proactiveThread = task.spawn(function()
        local waitTime = math.random(PROACTIVE_WAIT_MIN * 10, PROACTIVE_WAIT_MAX * 10) / 10
        local startTime = tick()
        while proactiveRunning and roundActive and autoFarmActive do
            if tick() - startTime >= waitTime then
                if roundActive and autoFarmActive then
                    pressKey(Enum.KeyCode.Q)
                    startProactiveTimer()
                end
                break
            end
            task.wait(0.1)
        end
        if not proactiveRunning then
            proactiveThread = nil
        end
    end)
end

local function stopProactiveTimer()
    proactiveRunning = false
    proactiveThread = nil
end

local function onOpponentTakeCup()
    if not autoDefenseActive then return end
    task.spawn(function()
        pressKey(Enum.KeyCode.E)
        if autoFarmActive then
            stopProactiveTimer()
            local delay = math.random(COUNTER_ATTACK_DELAY_MIN * 10, COUNTER_ATTACK_DELAY_MAX * 10) / 10
            task.wait(delay)
            if autoFarmActive and roundActive then
                pressKey(Enum.KeyCode.Q)
                startProactiveTimer()
            end
        end
    end)
end

local function findClosestTable()
    local char = player.Character
    if not char or not char:FindFirstChild("HumanoidRootPart") then return nil end
    local myPos = char.HumanoidRootPart.Position
    local playSlots = workspace.Center:FindFirstChild("PlaySlots")
    if not playSlots then return nil end
    local bestTable, bestDistSq = nil, 64
    for _, obj in ipairs(playSlots:GetChildren()) do
        if obj:IsA("Model") or obj:IsA("Folder") then
            local refPart = obj:FindFirstChild("VisBox") or obj:FindFirstChildWhichIsA("BasePart")
            if refPart then
                local delta = refPart.Position - myPos
                local distSq = delta:Dot(delta)
                if distSq < bestDistSq then
                    bestDistSq = distSq
                    bestTable = obj
                end
            end
        end
    end
    return bestTable
end

local function setupListener(tableObj)
    if anchorListener then anchorListener:Disconnect() end
    local anchorPart = tableObj:FindFirstChild("SoloCup") and tableObj.SoloCup:FindFirstChild("AnchorPart")
    if not anchorPart then return end
    anchorListener = anchorPart.ChildAdded:Connect(function(child)
        if not autoDefenseActive or not roundActive then return end
        if child.Name == "PlayCupWeld" and child:IsA("Weld") then
            local belongsToMe = false
            local myChar = player.Character
            if myChar then
                belongsToMe = (child.Part0 and child.Part0:IsDescendantOf(myChar)) or
                              (child.Part1 and child.Part1:IsDescendantOf(myChar))
            else
                local p0Name = getCharacterName(child.Part0)
                local p1Name = getCharacterName(child.Part1)
                belongsToMe = (p0Name == player.Name) or (p1Name == player.Name)
            end
            if not belongsToMe then
                onOpponentTakeCup()
            end
        end
    end)
end

local function startDefenseMonitor()
    if defenseMonitorThread then return end
    defenseMonitorRunning = true
    defenseMonitorThread = task.spawn(function()
        while defenseMonitorRunning do
            local newTable = findClosestTable()
            if newTable ~= currentTable then
                currentTable = newTable
                if currentTable then
                    setupListener(currentTable)
                elseif anchorListener then
                    anchorListener:Disconnect()
                    anchorListener = nil
                end
            end
            task.wait(0.5)
        end
    end)
end

local function stopDefenseMonitor()
    defenseMonitorRunning = false
    defenseMonitorThread = nil
    if anchorListener then
        anchorListener:Disconnect()
        anchorListener = nil
    end
    currentTable = nil
end

local function findConfirmPopup()
    local confirm = player.PlayerGui:FindFirstChild("Gui") and
                    player.PlayerGui.Gui:FindFirstChild("Center") and
                    player.PlayerGui.Gui.Center:FindFirstChild("Confirm")
    if confirm then return confirm end
    for _, obj in ipairs(player.PlayerGui:GetDescendants()) do
        if obj.Name == "Confirm" and obj:IsA("Frame") and obj:FindFirstChild("Btn") then
            return obj
        end
    end
    return nil
end

local function processPopup()
    local confirm = findConfirmPopup()
    if not confirm then return false end
    local btnContainer = confirm:FindFirstChild("Btn")
    if not btnContainer then return false end
    local yes = btnContainer:FindFirstChild("Yes")
    local no = btnContainer:FindFirstChild("No")
    if (not yes or not yes.Visible) and (not no or not no.Visible) then
        return false
    end

    local hasUltra, hasRainbow, hasRematch = false, false, false
    for _, label in ipairs(confirm:GetDescendants()) do
        if label:IsA("TextLabel") and label.Visible and label.Text then
            local text = label.Text:lower()
            if text:find("ultra instinct") then
                hasUltra = true
            elseif text:find("rainbow stool") then
                hasRainbow = true
            elseif text:find("revanche") or text:find("rematch") then
                hasRematch = true
            end
        end
    end

    if hasUltra then
        if no then fireButton(no) end
        return true
    elseif hasRainbow then
        return true
    elseif hasRematch and hasBeenActive then
        if no then fireButton(no) end
        hasBeenActive = false
        return true
    end
    return false
end

local function onRoundStart()
    if roundActive then return end
    roundActive = true
    hasBeenActive = true
    if autoFarmActive then
        task.spawn(function()
            pressKey(Enum.KeyCode.Q)
            task.wait(INITIAL_ATTACK_DELAY)
            startProactiveTimer()
        end)
    end
end

local function onRoundEnd()
    if not roundActive then return end
    roundActive = false
    stopProactiveTimer()
end

player:GetAttributeChangedSignal("PlayState"):Connect(function()
    local state = player:GetAttribute("PlayState")
    if state == "Active" then
        onRoundStart()
    elseif state == "Seated" then
        if hasBeenActive then
            task.wait(1.0)
            if player:GetAttribute("PlayState") == "Seated" then
                task.spawn(processPopup)
            end
        end
    elseif state ~= "Active" and roundActive then
        onRoundEnd()
    end
end)

player.PlayerGui.ChildAdded:Connect(function()
    task.wait(0.3)
    if player:GetAttribute("PlayState") == "Seated" then
        task.spawn(processPopup)
    end
end)

task.spawn(function()
    while true do
        task.wait(1.0)
        if player:GetAttribute("PlayState") == "Seated" then
            task.spawn(processPopup)
        end
    end
end)

local function canJoin()
    return autoJoinActive and player:GetAttribute("PlayState") == "None"
end

local function setupJoin(joinFrame)
    if joinListener then joinListener:Disconnect() end
    local btn = joinFrame:FindFirstChild("Btn")
    joinListener = joinFrame:GetPropertyChangedSignal("Visible"):Connect(function()
        if joinFrame.Visible and canJoin() then
            task.wait(0.1)
            fireButton(btn)
        end
    end)
    if joinFrame.Visible and canJoin() then
        task.wait(0.1)
        fireButton(btn)
    end
end

local function enableJoin()
    if autoJoinActive then return end
    autoJoinActive = true
    local bottomCenter = player.PlayerGui:FindFirstChild("Gui") and
                         player.PlayerGui.Gui:FindFirstChild("BottomCenter")
    if bottomCenter then
        local join = bottomCenter:FindFirstChild("Join")
        if join then setupJoin(join) end
        if not joinConnection then
            joinConnection = bottomCenter.ChildAdded:Connect(function(child)
                if child.Name == "Join" and canJoin() then
                    task.wait(0.1)
                    setupJoin(child)
                end
            end)
        end
    end
end

local function disableJoin()
    if not autoJoinActive then return end
    autoJoinActive = false
    if joinListener then joinListener:Disconnect() end
    joinListener = nil
    if joinConnection then joinConnection:Disconnect() end
    joinConnection = nil
end

local function enableAutoFarm()
    if autoFarmActive then return end
    autoFarmActive = true
    if autoDefenseActive then startDefenseMonitor() end
    if player:GetAttribute("PlayState") == "Active" then onRoundStart() end
end

local function disableAutoFarm()
    if not autoFarmActive then return end
    autoFarmActive = false
    stopDefenseMonitor()
    if roundActive then stopProactiveTimer() end
end

mainTab:CreateToggle({
    Name = "Auto Farm",
    CurrentValue = false,
    Callback = function(v) if v then enableAutoFarm() else disableAutoFarm() end end
})
mainTab:CreateToggle({
    Name = "Ultra Instinct",
    CurrentValue = false,
    Callback = function(v)
        autoDefenseActive = v
        if autoFarmActive then
            if v then startDefenseMonitor() else stopDefenseMonitor() end
        end
    end
})
mainTab:CreateToggle({
    Name = "Auto Join",
    CurrentValue = false,
    Callback = function(v) if v then enableJoin() else disableJoin() end end
})

disableAutoFarm()
disableJoin()
