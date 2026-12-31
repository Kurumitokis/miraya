--!nocheck
--[[
    ============================================================================
    FIND THE ANOMALY - LOADER & LOADING SCREEN
    ============================================================================
    Fetches and executes Main.lua from GitHub Raw with a clean loading overlay
    and safe error reporting.
    ============================================================================
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local CoreGui = game:GetService("CoreGui")

local TARGET_URL = "https://raw.githubusercontent.com/Kurumitokis/miraya/refs/heads/main/find-the-anomaly-repo/Main.lua"
local CACHE_BUST = false

local function mountGui(gui)
    local candidates = {}
    if type(gethui) == "function" then
        local ok, hui = pcall(gethui)
        if ok and typeof(hui) == "Instance" then
            table.insert(candidates, hui)
        end
    end
    table.insert(candidates, CoreGui)

    local lp = Players.LocalPlayer
    if lp then
        local pg = lp:FindFirstChildOfClass("PlayerGui") or lp:WaitForChild("PlayerGui", 5)
        if pg then
            table.insert(candidates, pg)
        end
    end

    for _, parentCandidate in ipairs(candidates) do
        pcall(function()
            local old = parentCandidate:FindFirstChild("FTA_Loader_Gui")
            if old then
                old:Destroy()
            end
        end)
        local ok = pcall(function()
            gui.Parent = parentCandidate
        end)
        if ok and gui.Parent == parentCandidate then
            return true
        end
    end
    return false
end

local gui = Instance.new("ScreenGui")
gui.Name = "FTA_Loader_Gui"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local mounted = mountGui(gui)

local card = Instance.new("Frame")
card.Size = UDim2.new(0, 340, 0, 108)
card.Position = UDim2.new(0.5, -170, 0.5, -54)
card.BackgroundColor3 = Color3.fromRGB(16, 19, 27)
card.BorderSizePixel = 0
card.Parent = gui

local cardCorner = Instance.new("UICorner")
cardCorner.CornerRadius = UDim.new(0, 10)
cardCorner.Parent = card

local cardStroke = Instance.new("UIStroke")
cardStroke.Color = Color3.fromRGB(64, 130, 220)
cardStroke.Thickness = 1.2
cardStroke.Transparency = 0.25
cardStroke.Parent = card

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -24, 0, 26)
title.Position = UDim2.new(0, 12, 0, 10)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 14
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = Color3.fromRGB(235, 242, 255)
title.Text = "FTA Suite  •  Loading..."
title.Parent = card

local status = Instance.new("TextLabel")
status.Size = UDim2.new(1, -24, 0, 20)
status.Position = UDim2.new(0, 12, 0, 38)
status.BackgroundTransparency = 1
status.Font = Enum.Font.Gotham
status.TextSize = 12
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextTruncate = Enum.TextTruncate.AtEnd
status.TextColor3 = Color3.fromRGB(170, 188, 218)
status.Text = "Connecting to GitHub Raw..."
status.Parent = card

local barBg = Instance.new("Frame")
barBg.Size = UDim2.new(1, -24, 0, 10)
barBg.Position = UDim2.new(0, 12, 0, 72)
barBg.BackgroundColor3 = Color3.fromRGB(28, 34, 48)
barBg.BorderSizePixel = 0
barBg.Parent = card

local barBgCorner = Instance.new("UICorner")
barBgCorner.CornerRadius = UDim.new(0, 5)
barBgCorner.Parent = barBg

local barFill = Instance.new("Frame")
barFill.Size = UDim2.new(0.15, 0, 1, 0)
barFill.BackgroundColor3 = Color3.fromRGB(64, 140, 235)
barFill.BorderSizePixel = 0
barFill.Parent = barBg

local barFillCorner = Instance.new("UICorner")
barFillCorner.CornerRadius = UDim.new(0, 5)
barFillCorner.Parent = barFill

local function setProgress(frac, text, color)
    if not mounted then
        return
    end
    status.Text = tostring(text)
    if color then
        barFill.BackgroundColor3 = color
    end
    pcall(function()
        TweenService:Create(
            barFill,
            TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            { Size = UDim2.new(math.clamp(frac, 0, 1), 0, 1, 0) }
        ):Play()
    end)
end

local function closeLoader(delaySec)
    task.delay(delaySec or 0.35, function()
        if gui and gui.Parent then
            pcall(gui.Destroy, gui)
        end
    end)
end

task.spawn(function()
    setProgress(0.3, "Downloading Main.lua...")
    local url = CACHE_BUST and (TARGET_URL .. "?t=" .. tostring(os.time())) or TARGET_URL

    local okFetch, source = pcall(function()
        return game:HttpGet(url)
    end)
    if not okFetch or type(source) ~= "string" or #source == 0 then
        setProgress(1, "Download failed: " .. tostring(source), Color3.fromRGB(215, 72, 72))
        warn("[FTA Loader] HttpGet failed:", source)
        closeLoader(3)
        return
    end

    setProgress(0.65, "Compiling script...")
    local loaderFn = loadstring or load
    if type(loaderFn) ~= "function" then
        setProgress(1, "Executor missing loadstring()", Color3.fromRGB(215, 72, 72))
        closeLoader(3)
        return
    end

    local compiled, compileErr = loaderFn(source)
    if type(compiled) ~= "function" then
        setProgress(1, "Compile error: " .. tostring(compileErr), Color3.fromRGB(215, 72, 72))
        warn("[FTA Loader] Compile error:", compileErr)
        closeLoader(4)
        return
    end

    setProgress(0.9, "Starting FTA Suite...")
    local okRun, runErr = pcall(compiled)
    if not okRun then
        setProgress(1, "Runtime error: " .. tostring(runErr), Color3.fromRGB(215, 72, 72))
        warn("[FTA Loader] Runtime error:", runErr)
        closeLoader(4)
        return
    end

    setProgress(1, "Ready!", Color3.fromRGB(72, 200, 125))
    closeLoader(0.5)
end)
