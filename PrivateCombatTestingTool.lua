-- Private Roblox combat-testing tool
-- Standalone Lua for an experience you own/control.
-- Supports player characters and NPC models with Humanoid + HumanoidRootPart.
-- Optional executor gethui() is used when available; otherwise CoreGui/PlayerGui.

if _G.PrivateCombatToolRunning then
    warn("PrivateCombatTool is already running")
    return
end
_G.PrivateCombatToolRunning = true

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer

local S = {
    ESP = true, Names = true, Distance = true, Highlight = true,
    Aim = true, AimKey = Enum.UserInputType.MouseButton2,
    AimMode = "Hold", FOV = 160, Smoothness = 8,
    Part = "Smart", Wallcheck = true,
    IncludePlayers = true, IncludeNPCs = true,
    Teams = {Police=true, Criminal=true, Prisoners=true}
}
local colors = {
    Police=Color3.fromRGB(70,155,255),
    Criminal=Color3.fromRGB(255,75,75),
    Prisoners=Color3.fromRGB(255,175,65)
}
local esp, connections = {}, {}
local alive, held, toggled = true, false, false
local gui, status

local function guiParent()
    if typeof(gethui) == "function" then
        local ok, result = pcall(gethui)
        if ok and result then return result end
    end
    local ok, result = pcall(function() return game:GetService("CoreGui") end)
    if ok and result then return result end
    return LocalPlayer:WaitForChild("PlayerGui")
end

local function playerFor(model)
    return Players:GetPlayerFromCharacter(model)
end

local function teamFor(model)
    local p = playerFor(model)
    if p then return p.Team and p.Team.Name or "Neutral" end
    local a = model:GetAttribute("Team")
    if typeof(a) == "string" then return a end
    local v = model:FindFirstChild("Team")
    if v and v:IsA("StringValue") then return v.Value end
    return "Neutral"
end

local function parts(model)
    if not model or not model:IsA("Model") then return end
    local h = model:FindFirstChildOfClass("Humanoid")
    local r = model:FindFirstChild("HumanoidRootPart")
    if not h or h.Health <= 0 or not r then return end
    return h, r
end

local function valid(model)
    if not model or model == LocalPlayer.Character then return false end
    local h = parts(model)
    if not h then return false end
    local p = playerFor(model)
    if p and not S.IncludePlayers then return false end
    if not p and not S.IncludeNPCs then return false end
    return S.Teams[teamFor(model)] == true
end

local function colorFor(model)
    return colors[teamFor(model)] or Color3.new(1,1,1)
end

local function removeESP(model)
    local d = esp[model]
    if not d then return end
    for _, obj in pairs(d) do pcall(function() obj:Destroy() end) end
    esp[model] = nil
end

local function addESP(model)
    if esp[model] then return end
    local _, root = parts(model)
    if not root then return end
    local hi = Instance.new("Highlight")
    hi.Name = "PrivateCombatHighlight"
    hi.Adornee = model
    hi.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    hi.FillTransparency = 0.72
    hi.Parent = model

    local bb = Instance.new("BillboardGui")
    bb.Name = "PrivateCombatLabel"
    bb.Adornee = root
    bb.Size = UDim2.fromOffset(190, 34)
    bb.StudsOffset = Vector3.new(0, 3, 0)
    bb.AlwaysOnTop = true
    bb.Parent = guiParent()

    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.Size = UDim2.fromScale(1,1)
    label.Font = Enum.Font.GothamSemibold
    label.TextSize = 13
    label.TextStrokeTransparency = 0.2
    label.Parent = bb
    esp[model] = {hi, bb, label}
end

local function updateESP(model)
    local d = esp[model]
    if not d then return end
    if not S.ESP or not valid(model) then removeESP(model); return end
    local _, root = parts(model)
    if not root then removeESP(model); return end
    local myRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
    if not myRoot then return end
    local dist = (root.Position - myRoot.Position).Magnitude
    local enabled = dist <= 3000
    d[1].Enabled = enabled and S.Highlight
    d[2].Enabled = enabled and (S.Names or S.Distance)
    d[1].FillColor, d[1].OutlineColor = colorFor(model), colorFor(model)
    d[3].TextColor3 = colorFor(model)
    local name = model.Name
    local p = playerFor(model)
    if p then name = p.DisplayName end
    local text = S.Names and name or ""
    if S.Distance then
        if text ~= "" then text ..= "  " end
        text ..= string.format("[%.0f]", dist)
    end
    d[3].Text = text
end

local function visible(model, part, camera)
    if not S.Wallcheck then return true end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {LocalPlayer.Character, camera}
    params.IgnoreWater = true
    local origin = camera.CFrame.Position
    local hit = Workspace:Raycast(origin, part.Position-origin, params)
    return hit ~= nil and hit.Instance:IsDescendantOf(model)
end

local function targetPart(model, camera)
    local head = model:FindFirstChild("Head")
    local root = model:FindFirstChild("HumanoidRootPart")
    if S.Part == "Head" then
        if head and visible(model, head, camera) then return head end
        return nil
    elseif S.Part == "HumanoidRootPart" then
        if root and visible(model, root, camera) then return root end
        return nil
    end
    if head and visible(model, head, camera) then return head end
    if root and visible(model, root, camera) then return root end
    return nil
end

local function candidates()
    local out, seen = {}, {}
    if S.IncludePlayers then
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LocalPlayer and p.Character then
                seen[p.Character] = true
                table.insert(out, p.Character)
            end
        end
    end
    if S.IncludeNPCs then
        for _, obj in ipairs(Workspace:GetDescendants()) do
            if obj:IsA("Model") and not seen[obj] and not playerFor(obj)
                and obj:FindFirstChildOfClass("Humanoid")
                and obj:FindFirstChild("HumanoidRootPart") then
                seen[obj] = true
                table.insert(out, obj)
            end
        end
    end
    return out
end

local function closest(camera)
    local mouse = UIS:GetMouseLocation()
    local best, bestPart, bestDist = nil, nil, S.FOV
    for _, model in ipairs(candidates()) do
        if valid(model) then
            local part = targetPart(model, camera)
            if part then
                local pos, onScreen = camera:WorldToViewportPoint(part.Position)
                if onScreen and pos.Z > 0 then
                    local delta = (Vector2.new(pos.X,pos.Y)-mouse).Magnitude
                    if delta <= bestDist then best, bestPart, bestDist = model, part, delta end
                end
            end
        end
    end
    return best, bestPart
end

local function make(class, props, parent)
    local o = Instance.new(class)
    for k,v in pairs(props) do o[k] = v end
    o.Parent = parent
    return o
end

local function buildUI()
    local parent = guiParent()
    local old = parent:FindFirstChild("PrivateCombatTestingUI")
    if old then old:Destroy() end
    gui = make("ScreenGui", {Name="PrivateCombatTestingUI", ResetOnSpawn=false}, parent)
    local frame = make("Frame", {
        Size=UDim2.fromOffset(270,440), Position=UDim2.new(0,25,0.3,0),
        BackgroundColor3=Color3.fromRGB(27,23,36), BorderSizePixel=0
    }, gui)
    make("UICorner",{CornerRadius=UDim.new(0,9)},frame)
    make("UIStroke",{Color=Color3.fromRGB(165,90,205)},frame)
    make("TextLabel",{
        Size=UDim2.new(1,-16,0,32),Position=UDim2.fromOffset(8,4),
        BackgroundTransparency=1,Text="PRIVATE COMBAT TESTER",
        TextColor3=Color3.fromRGB(245,230,255),Font=Enum.Font.GothamBold,
        TextSize=14,TextXAlignment=Enum.TextXAlignment.Left
    },frame)
    local body = make("Frame",{
        Position=UDim2.fromOffset(10,40),Size=UDim2.new(1,-20,1,-48),
        BackgroundTransparency=1
    },frame)
    make("UIListLayout",{Padding=UDim.new(0,5)},body)
    status = make("TextLabel",{
        Size=UDim2.new(1,0,0,25),BackgroundTransparency=1,
        TextColor3=Color3.fromRGB(205,185,220),Font=Enum.Font.Gotham,
        TextSize=10,Text="Aim enabled | RMB | Hold"
    },body)

    local function refresh()
        status.Text = ("Aim %s | %s | %s | FOV %d | Smooth %d"):format(
            S.Aim and "ON" or "OFF", S.AimKey.Name, S.AimMode, S.FOV, S.Smoothness)
    end
    local function button(label, fn)
        local b = make("TextButton",{
            Size=UDim2.new(1,0,0,27),BackgroundColor3=Color3.fromRGB(53,43,67),
            BorderSizePixel=0,Text=label,TextColor3=Color3.new(1,1,1),
            Font=Enum.Font.Gotham,TextSize=11
        },body)
        make("UICorner",{CornerRadius=UDim.new(0,5)},b)
        b.MouseButton1Click:Connect(fn)
    end

    button("Aim Assist: ON/OFF",function() S.Aim=not S.Aim; refresh() end)
    button("ESP: ON/OFF",function() S.ESP=not S.ESP end)
    button("Names: ON/OFF",function() S.Names=not S.Names end)
    button("Distance: ON/OFF",function() S.Distance=not S.Distance end)
    button("Highlights: ON/OFF",function() S.Highlight=not S.Highlight end)
    button("Wallcheck: ON/OFF",function() S.Wallcheck=not S.Wallcheck end)
    button("Target Part: "..S.Part,function()
        local modes={"Smart","Head","HumanoidRootPart"}
        local i=table.find(modes,S.Part) or 1
        S.Part=modes[i%#modes+1]
    end)
    button("Aim Mode: Hold / Toggle",function()
        S.AimMode=S.AimMode=="Hold" and "Toggle" or "Hold"; refresh()
    end)
    button("Set Aim Key (press next key)",function()
        status.Text="Press a keyboard key or mouse button..."
        local c
        c=UIS.InputBegan:Connect(function(input,processed)
            if processed then return end
            if input.UserInputType==Enum.UserInputType.Keyboard
                or input.UserInputType==Enum.UserInputType.MouseButton1
                or input.UserInputType==Enum.UserInputType.MouseButton2
                or input.UserInputType==Enum.UserInputType.MouseButton3 then
                S.AimKey=input.UserInputType==Enum.UserInputType.Keyboard and input.KeyCode or input.UserInputType
                c:Disconnect(); refresh()
            end
        end)
    end)
    button("FOV - 10",function() S.FOV=math.max(20,S.FOV-10); refresh() end)
    button("FOV + 10",function() S.FOV=math.min(600,S.FOV+10); refresh() end)
    button("Smoothness - 1 (faster)",function() S.Smoothness=math.max(1,S.Smoothness-1); refresh() end)
    button("Smoothness + 1 (slower)",function() S.Smoothness=math.min(30,S.Smoothness+1); refresh() end)
    for _, team in ipairs({"Police","Criminal","Prisoners"}) do
        button(team.." ESP/Aim filter: ON/OFF",function()
            S.Teams[team]=not S.Teams[team]
        end)
    end
    button("Include NPCs: ON/OFF",function() S.IncludeNPCs=not S.IncludeNPCs end)
    button("Include Players: ON/OFF",function() S.IncludePlayers=not S.IncludePlayers end)
    button("Close / unload",function() alive=false end)
    refresh()
end

local function matchesKey(input)
    if S.AimKey.EnumType == Enum.KeyCode then return input.KeyCode==S.AimKey end
    return input.UserInputType==S.AimKey
end

connections[#connections+1]=UIS.InputBegan:Connect(function(input,processed)
    if processed or not S.Aim then return end
    if matchesKey(input) then
        if S.AimMode=="Hold" then held=true else toggled=not toggled end
    end
end)
connections[#connections+1]=UIS.InputEnded:Connect(function(input)
    if matchesKey(input) and S.AimMode=="Hold" then held=false end
end)

buildUI()

connections[#connections+1]=RunService.RenderStepped:Connect(function()
    if not alive then return end
    local camera=Workspace.CurrentCamera
    if not camera then return end

    local models=candidates()
    local seen={}
    for _,model in ipairs(models) do
        seen[model]=true
        if S.ESP and valid(model) then
            if not esp[model] then addESP(model) end
            updateESP(model)
        elseif esp[model] then
            removeESP(model)
        end
    end
    for model in pairs(esp) do
        if not seen[model] or not model.Parent then removeESP(model) end
    end

    local active=S.Aim and ((S.AimMode=="Hold" and held) or (S.AimMode=="Toggle" and toggled))
    if active then
        local _,part=closest(camera)
        if part and part.Parent then
            local goal=CFrame.lookAt(camera.CFrame.Position,part.Position)
            local alpha=math.clamp(1/math.max(S.Smoothness,1),0.02,1)
            camera.CFrame=camera.CFrame:Lerp(goal,alpha)
        end
    end
end)

local function cleanup()
    for _,c in ipairs(connections) do pcall(function() c:Disconnect() end) end
    for model in pairs(esp) do removeESP(model) end
    if gui then gui:Destroy() end
    _G.PrivateCombatToolRunning=nil
end

task.spawn(function()
    while alive do task.wait(0.2) end
    cleanup()
end)

print("Private Combat Tester loaded. Default aim key: Right Mouse Button.")
