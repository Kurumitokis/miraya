--!nocheck
--[[
    FIND THE ANOMALY - HINT PAYLOAD EXPLOITER, PARSER & TELEMETRY SUITE (v2)
    Nâng cấp: Highlight nhân vật kích hoạt hàm + Popup UI mỗi khi qua cửa.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer

-- ============================================================================
-- 1. CẤU HÌNH & DỮ LIỆU ĐÃ CUNG CẤP
-- ============================================================================
local CONFIG = {
    AutoHookHint = true,
    AutoScanWorld = true,
    ExportJsonOnDemand = true,
    OutputFile = "FTA_HintTelemetry.json",
    ReplayCooldown = 0.25,
    DedupeWindow = 0.4,

    -- Highlight nhân vật kích hoạt
    EnableHighlight = true,
    HighlightTTL = 12,
    HighlightMaxActive = 8,
    HighlightHitColor = Color3.fromRGB(255, 70, 70),
    HighlightMissColor = Color3.fromRGB(255, 190, 45),
    HighlightDefaultColor = Color3.fromRGB(65, 220, 255),

    -- UI qua cửa
    EnableDoorUI = true,
    DoorCooldown = 2.0,
    AutoHideSeconds = 0, -- 0 = giữ đến khi bấm, >0 = tự ẩn sau N giây

    SafeRemoteKeywords = { "hint", "anomaly", "scan", "ping", "hit", "shoot", "tag", "spot", "report", "stat" },
    BlockedRemoteKeywords = { "ban", "kick", "anticheat", "ac_", "detect", "flag", "wipe", "reportabuse" },
    DoorKeywords = { "door", "exit", "gate", "checkpoint", "stage", "round", "wave", "next", "portal" },
}

local CAPTURED_PAYLOADS = {
    HitDiscovery = {
        Id = "HIT_DISCOVERY",
        Message = "NEW ANOMALY DISCOVERED\nThe Twitcher   +25 coins",
        Duration = 4,
    },
    MissReload = {
        Id = "MISS_RELOAD",
        Message = "Missed. Reloading...",
        Duration = 2.5,
    },
    MissWrongPassenger = {
        Id = "MISS_WRONG_TARGET",
        Message = "Miraya111107 picked the wrong passenger.",
        Duration = 3,
    },
}

-- ============================================================================
-- 2. BỘ PHÂN TÍCH NỘI DUNG HINT (PARSER)
-- ============================================================================
local function trim(s)
    return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function parseHintPayload(message, duration)
    local msg = tostring(message or "")
    local normalized = string.gsub(msg, "\r\n", "\n")

    local anomalyName, rewardCoins = string.match(
        normalized,
        "NEW%s+ANOMALY%s+DISCOVERED%s*\n%s*(.-)%s+%+%s*(%d+)%s*coins?"
    )
    if anomalyName then
        return {
            Category = "HIT_DISCOVERY",
            AnomalyName = trim(anomalyName),
            RewardCoins = tonumber(rewardCoins) or 0,
            Duration = tonumber(duration) or 0,
            RawMessage = msg,
        }
    end

    if string.find(string.lower(msg), "missed%.%s*reloading") then
        return {
            Category = "MISS_RELOAD",
            Reason = "Reloading / Missed shot",
            Duration = tonumber(duration) or 0,
            RawMessage = msg,
        }
    end

    local wrongPlayer = string.match(msg, "^(.-)%s+picked%s+the%s+wrong%s+passenger")
    if wrongPlayer then
        return {
            Category = "MISS_WRONG_TARGET",
            TargetPlayer = trim(wrongPlayer),
            Duration = tonumber(duration) or 0,
            RawMessage = msg,
        }
    end

    return {
        Category = "UNKNOWN",
        Duration = tonumber(duration) or 0,
        RawMessage = msg,
    }
end

-- ============================================================================
-- 3. TRẠNG THÁI & SNAPSHOT (LEADERSTATS / ATTRIBUTES)
-- ============================================================================
local Telemetry = {
    StartedAt = os.clock(),
    Hits = 0,
    Misses = 0,
    TotalCoinsParsed = 0,
    DiscoveredAnomalies = {},
    WrongTargets = {},
    HintLogs = {},
    DiscoveredRemotes = {},
    WorldCandidates = {},
    LastFireClock = 0,
    LastDedupeKey = "",
    LastDedupeClock = 0,
    LastTriggeredTargets = {},
    DoorCount = 0,
    LastDoorClock = 0,
}

local function snapshotStats()
    local snap = { Attributes = {}, Leaderstats = {} }
    if LocalPlayer then
        for k, v in pairs(LocalPlayer:GetAttributes()) do
            snap.Attributes[k] = tostring(v)
        end
        local ls = LocalPlayer:FindFirstChild("leaderstats")
        if ls then
            for _, child in ipairs(ls:GetChildren()) do
                if child:IsA("ValueBase") then
                    snap.Leaderstats[child.Name] = tostring(child.Value)
                end
            end
        end
    end
    return snap
end

local function diffStats(beforeSnap, afterSnap)
    local changes = {}
    for k, vAfter in pairs(afterSnap.Leaderstats) do
        local vBefore = beforeSnap.Leaderstats[k]
        if vBefore ~= vAfter then
            changes["leaderstats." .. k] = { Before = vBefore, After = vAfter }
        end
    end
    for k, vAfter in pairs(afterSnap.Attributes) do
        local vBefore = beforeSnap.Attributes[k]
        if vBefore ~= vAfter then
            changes["attr." .. k] = { Before = vBefore, After = vAfter }
        end
    end
    return next(changes) ~= nil and changes or nil
end

-- ============================================================================
-- 4. HỆ THỐNG PHÁT SÁNG MỤC TIÊU ANOMALY (KHÔNG BAO GỒM NGƯỜI CHƠI)
-- ============================================================================
local ActiveHighlights = {} -- [Model] = { Highlight = Highlight, Billboard = BillboardGui, ExpiresAt = number }

local function isPlayerCharacter(model)
    if not model then return false end
    if Players:GetPlayerFromCharacter(model) ~= nil then
        return true
    end
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr.Character and (model == plr.Character or model:IsDescendantOf(plr.Character)) then
            return true
        end
    end
    return false
end

local function isAnomalyModel(model, targetName)
    if not model or not model:IsA("Model") then return false end
    if isPlayerCharacter(model) then return false end

    local low = string.lower(model.Name)
    if targetName ~= "" and (low == targetName or string.find(low, targetName, 1, true)) then
        return true
    end

    if model:GetAttribute("Anomaly") ~= nil or model:GetAttribute("IsAnomaly") == true then
        return true
    end

    for _, tag in ipairs(CollectionService:GetTags(model)) do
        if string.find(string.lower(tag), "anomaly", 1, true) then
            return true
        end
    end

    for _, kw in ipairs(CONFIG.AnomalyKeywords or {}) do
        if string.find(low, kw, 1, true) then
            return true
        end
    end

    return false
end

local function clearHighlightForModel(model)
    local entry = ActiveHighlights[model]
    if not entry then return end
    if entry.Highlight and entry.Highlight.Parent then
        pcall(function() entry.Highlight:Destroy() end)
    end
    if entry.Billboard and entry.Billboard.Parent then
        pcall(function() entry.Billboard:Destroy() end)
    end
    ActiveHighlights[model] = nil
end

local function clearAllHighlights()
    for model in pairs(ActiveHighlights) do
        clearHighlightForModel(model)
    end
end

local function resolveColorByCategory(category)
    if category == "HIT_DISCOVERY" then
        return CONFIG.HighlightHitColor
    elseif category == "MISS_RELOAD" or category == "MISS_WRONG_TARGET" then
        return CONFIG.HighlightMissColor
    end
    return CONFIG.HighlightDefaultColor
end

local function attachGlowToModel(model, labelText, category)
    if not CONFIG.EnableHighlight or isPlayerCharacter(model) then return false end
    if not model or not model:IsA("Model") then return false end
    if not model.PrimaryPart and not model:FindFirstChildWhichIsA("BasePart", true) then
        return false
    end

    clearHighlightForModel(model)

    local color = resolveColorByCategory(category)
    local hl = Instance.new("Highlight")
    hl.Name = "FTA_AnomalyGlow"
    hl.Adornee = model
    hl.FillColor = color
    hl.OutlineColor = Color3.new(1, 1, 1)
    hl.FillTransparency = 0.35
    hl.OutlineTransparency = 0
    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    hl.Parent = model

    local adorneePart = model.PrimaryPart or model:FindFirstChild("Head") or model:FindFirstChildWhichIsA("BasePart", true)
    local bb
    if adorneePart then
        bb = Instance.new("BillboardGui")
        bb.Name = "FTA_AnomalyTag"
        bb.Adornee = adorneePart
        bb.Size = UDim2.new(0, 190, 0, 28)
        bb.StudsOffset = Vector3.new(0, 3.2, 0)
        bb.AlwaysOnTop = true
        bb.Parent = model

        local txt = Instance.new("TextLabel")
        txt.Size = UDim2.fromScale(1, 1)
        txt.BackgroundColor3 = Color3.fromRGB(18, 20, 28)
        txt.BackgroundTransparency = 0.2
        txt.TextColor3 = color
        txt.Font = Enum.Font.GothamBold
        txt.TextSize = 12
        txt.Text = string.format("[ANOMALY] %s", labelText or model.Name)
        txt.Parent = bb

        Instance.new("UICorner", txt).CornerRadius = UDim.new(0, 6)
    end

    local expiresAt = os.clock() + CONFIG.HighlightTTL
    ActiveHighlights[model] = {
        Highlight = hl,
        Billboard = bb,
        ExpiresAt = expiresAt,
    }

    local count = 0
    local oldestModel, oldestExp = nil, math.huge
    for m, info in pairs(ActiveHighlights) do
        count += 1
        if info.ExpiresAt < oldestExp then
            oldestExp = info.ExpiresAt
            oldestModel = m
        end
    end
    if count > CONFIG.HighlightMaxActive and oldestModel then
        clearHighlightForModel(oldestModel)
    end

    task.delay(CONFIG.HighlightTTL, function()
        local current = ActiveHighlights[model]
        if current and current.Highlight == hl then
            clearHighlightForModel(model)
        end
    end)

    return true
end

local function findMatchingAnomalyModels(parsed)
    -- Chỉ phát sáng anomaly khi có tín hiệu anomaly hoặc tên anomaly rõ ràng; bỏ qua MISS_WRONG_TARGET
    if parsed.Category == "MISS_WRONG_TARGET" then
        return {}
    end

    local targetName = string.lower(trim(parsed.AnomalyName or ""))
    local matches, seen = {}, {}

    -- 1. Ưu tiên các candidate đã quét từ Workspace
    for _, cand in ipairs(Telemetry.WorldCandidates) do
        local inst = Workspace:FindFirstChild(cand.Name, true)
        if inst and inst:IsA("Model") and not seen[inst] and isAnomalyModel(inst, targetName) then
            seen[inst] = true
            table.insert(matches, inst)
        end
    end

    -- 2. Quét bổ sung trong Workspace
    for _, inst in ipairs(Workspace:GetDescendants()) do
        if inst:IsA("Model") and not seen[inst] and isAnomalyModel(inst, targetName) then
            seen[inst] = true
            table.insert(matches, inst)
        end
    end

    return matches
end

local function highlightTriggeredCharacters(parsed, sourceTag)
    if not CONFIG.EnableHighlight then return 0 end

    local models = findMatchingAnomalyModels(parsed)
    local applied = 0
    local label = parsed.AnomalyName or sourceTag or "Anomaly"

    for _, model in ipairs(models) do
        if attachGlowToModel(model, label, parsed.Category) then
            applied += 1
            table.insert(Telemetry.LastTriggeredTargets, {
                Time = os.clock() - Telemetry.StartedAt,
                Name = model.Name,
                Path = model:GetFullName(),
                Category = parsed.Category,
                Source = sourceTag,
            })
        end
    end

    return applied
end
-- ============================================================================
-- 5. LÕI KÍCH HOẠT HINT (FIRESIGNAL + FALLBACK CONNECTIONS)
-- ============================================================================
local function resolveHintRemote()
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    local hint = remotes and remotes:FindFirstChild("Hint")
    return hint
end

local function fireHintLocal(message, duration, sourceTag)
    local hintEvent = resolveHintRemote()
    if not hintEvent or not hintEvent:IsA("RemoteEvent") then
        warn("[FTA] Không tìm thấy ReplicatedStorage.Remotes.Hint")
        return false
    end

    local beforeSnap = snapshotStats()
    local fired = false

    if type(firesignal) == "function" then
        fired = pcall(firesignal, hintEvent.OnClientEvent, message, duration)
    end

    if not fired and type(getconnections) == "function" then
        local ok, conns = pcall(getconnections, hintEvent.OnClientEvent)
        if ok and type(conns) == "table" then
            for _, conn in ipairs(conns) do
                if type(conn.Function) == "function" then
                    pcall(conn.Function, message, duration)
                    fired = true
                end
            end
        end
    end

    local parsed = parseHintPayload(message, duration)
    local glowCount = highlightTriggeredCharacters(parsed, sourceTag or "Replay")

    task.delay(0.15, function()
        local afterSnap = snapshotStats()
        local statDiff = diffStats(beforeSnap, afterSnap)

        if parsed.Category == "HIT_DISCOVERY" then
            Telemetry.Hits += 1
            Telemetry.TotalCoinsParsed += parsed.RewardCoins
            Telemetry.DiscoveredAnomalies[parsed.AnomalyName] = (Telemetry.DiscoveredAnomalies[parsed.AnomalyName] or 0) + 1
        elseif parsed.Category == "MISS_RELOAD" or parsed.Category == "MISS_WRONG_TARGET" then
            Telemetry.Misses += 1
            if parsed.TargetPlayer then
                Telemetry.WrongTargets[parsed.TargetPlayer] = (Telemetry.WrongTargets[parsed.TargetPlayer] or 0) + 1
            end
        end

        table.insert(Telemetry.HintLogs, {
            Time = os.clock() - Telemetry.StartedAt,
            Source = sourceTag or "Replay",
            Parsed = parsed,
            HighlightedCount = glowCount,
            ServerStateDiff = statDiff,
        })
    end)

    return fired
end

local function replayPreset(presetKey)
    local preset = CAPTURED_PAYLOADS[presetKey]
    if not preset then return false end
    if (os.clock() - Telemetry.LastFireClock) < CONFIG.ReplayCooldown then
        return false
    end
    Telemetry.LastFireClock = os.clock()
    return fireHintLocal(preset.Message, preset.Duration, "Preset:" .. preset.Id)
end

-- ============================================================================
-- 6. HOOK REAL ONCLIENTEVENT & QUÉT REMOTES / ANOMALIES
-- ============================================================================
local function hookRealHintEvent()
    local hintEvent = resolveHintRemote()
    if not hintEvent or not hintEvent:IsA("RemoteEvent") then return end

    hintEvent.OnClientEvent:Connect(function(message, duration)
        local dedupeKey = tostring(message) .. "|" .. tostring(duration)
        local now = os.clock()
        if dedupeKey == Telemetry.LastDedupeKey and (now - Telemetry.LastDedupeClock) < CONFIG.DedupeWindow then
            return
        end
        Telemetry.LastDedupeKey = dedupeKey
        Telemetry.LastDedupeClock = now

        local parsed = parseHintPayload(message, duration)
        local glowCount = highlightTriggeredCharacters(parsed, "LiveServerEvent")

        if parsed.Category == "HIT_DISCOVERY" then
            Telemetry.Hits += 1
            Telemetry.TotalCoinsParsed += parsed.RewardCoins
            Telemetry.DiscoveredAnomalies[parsed.AnomalyName] = (Telemetry.DiscoveredAnomalies[parsed.AnomalyName] or 0) + 1
        elseif parsed.Category == "MISS_RELOAD" or parsed.Category == "MISS_WRONG_TARGET" then
            Telemetry.Misses += 1
            if parsed.TargetPlayer then
                Telemetry.WrongTargets[parsed.TargetPlayer] = (Telemetry.WrongTargets[parsed.TargetPlayer] or 0) + 1
            end
        end

        table.insert(Telemetry.HintLogs, {
            Time = now - Telemetry.StartedAt,
            Source = "LiveServerEvent",
            Parsed = parsed,
            HighlightedCount = glowCount,
        })
    end)
end

local function isBlockedName(name)
    local low = string.lower(name)
    for _, kw in ipairs(CONFIG.BlockedRemoteKeywords) do
        if string.find(low, kw, 1, true) then
            return true
        end
    end
    return false
end

local function scanRemotesAndWorkspace()
    table.clear(Telemetry.DiscoveredRemotes)
    table.clear(Telemetry.WorldCandidates)

    for _, inst in ipairs(ReplicatedStorage:GetDescendants()) do
        if inst:IsA("RemoteEvent") or inst:IsA("RemoteFunction") or inst:IsA("UnreliableRemoteEvent") then
            local name = inst.Name
            if not isBlockedName(name) then
                local low = string.lower(name)
                local matched = false
                for _, kw in ipairs(CONFIG.SafeRemoteKeywords) do
                    if string.find(low, kw, 1, true) then
                        matched = true
                        break
                    end
                end
                table.insert(Telemetry.DiscoveredRemotes, {
                    Name = name,
                    ClassName = inst.ClassName,
                    Path = inst:GetFullName(),
                    RelevantHintMatch = matched,
                })
            end
        end
    end

    for _, model in ipairs(Workspace:GetDescendants()) do
        if model:IsA("Model") then
            local low = string.lower(model.Name)
            local tags = CollectionService:GetTags(model)
            local hasTag = #tags > 0
            if hasTag
                or string.find(low, "anomaly", 1, true)
                or string.find(low, "twitcher", 1, true)
                or string.find(low, "passenger", 1, true)
                or model:GetAttribute("Anomaly") ~= nil then
                local pivotPos = "N/A"
                pcall(function()
                    pivotPos = tostring(model:GetPivot().Position)
                end)
                table.insert(Telemetry.WorldCandidates, {
                    Name = model.Name,
                    Path = model:GetFullName(),
                    Position = pivotPos,
                    Tags = tags,
                    Attributes = model:GetAttributes(),
                })
            end
        end
    end
end

-- ============================================================================
-- 7. API ĐIỀU KHIỂN & XUẤT BÁO CÁO JSON
-- ============================================================================
local FTA_Suite = {}

function FTA_Suite.ReplayHit()
    return replayPreset("HitDiscovery")
end

function FTA_Suite.ReplayMissReload()
    return replayPreset("MissReload")
end

function FTA_Suite.ReplayMissWrongPassenger()
    return replayPreset("MissWrongPassenger")
end

function FTA_Suite.CustomHint(msg, dur)
    return fireHintLocal(msg, dur or 3, "Custom")
end

function FTA_Suite.ClearHighlights()
    clearAllHighlights()
end

function FTA_Suite.Rescan()
    scanRemotesAndWorkspace()
    return {
        Remotes = #Telemetry.DiscoveredRemotes,
        WorldCandidates = #Telemetry.WorldCandidates,
    }
end

function FTA_Suite.Stats()
    local total = Telemetry.Hits + Telemetry.Misses
    local accuracy = total > 0 and (Telemetry.Hits / total) * 100 or 0
    return {
        Hits = Telemetry.Hits,
        Misses = Telemetry.Misses,
        AccuracyPercent = math.floor(accuracy * 100) / 100,
        TotalCoinsParsed = Telemetry.TotalCoinsParsed,
        DoorsPassed = Telemetry.DoorCount,
        ActiveHighlights = (function()
            local n = 0
            for _ in pairs(ActiveHighlights) do n += 1 end
            return n
        end)(),
        DiscoveredAnomalies = Telemetry.DiscoveredAnomalies,
        WrongTargets = Telemetry.WrongTargets,
        LogsCount = #Telemetry.HintLogs,
    }
end

function FTA_Suite.ExportJSON()
    if type(writefile) ~= "function" then
        warn("[FTA] Executor không hỗ trợ writefile()")
        return false
    end
    local payload = {
        PlaceId = game.PlaceId,
        CapturedPayloads = CAPTURED_PAYLOADS,
        Summary = FTA_Suite.Stats(),
        Remotes = Telemetry.DiscoveredRemotes,
        WorldCandidates = Telemetry.WorldCandidates,
        TriggeredTargets = Telemetry.LastTriggeredTargets,
        Logs = Telemetry.HintLogs,
    }
    local ok, encoded = pcall(HttpService.JSONEncode, HttpService, payload)
    if not ok then return false end
    return pcall(writefile, CONFIG.OutputFile, encoded)
end

-- ============================================================================
-- 8. POPUP UI KHI QUA CỬA (CÓ KÉO THẢ & NÚT THAO TÁC)
-- ============================================================================
local DoorUI = {
    ShowPopup = function(_reason) end,
    SetStatus = function(_text) end,
}

local function buildDoorPopupUI()
    if not CONFIG.EnableDoorUI then return end

    local parentGui = nil
    if type(gethui) == "function" then
        pcall(function() parentGui = gethui() end)
    end
    if not parentGui then
        parentGui = LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui") or CoreGui
    end

    local old = parentGui:FindFirstChild("FTA_DoorPopupGui")
    if old then old:Destroy() end

    local gui = Instance.new("ScreenGui")
    gui.Name = "FTA_DoorPopupGui"
    gui.ResetOnSpawn = false
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.Parent = parentGui

    local panel = Instance.new("Frame")
    panel.Name = "PopupPanel"
    panel.Size = UDim2.new(0, 320, 0, 152)
    panel.Position = UDim2.new(0.5, -160, 0.14, 0)
    panel.BackgroundColor3 = Color3.fromRGB(20, 23, 33)
    panel.BorderSizePixel = 0
    panel.Visible = false
    panel.Parent = gui

    local panelCorner = Instance.new("UICorner")
    panelCorner.CornerRadius = UDim.new(0, 10)
    panelCorner.Parent = panel

    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(78, 168, 255)
    stroke.Thickness = 1.5
    stroke.Parent = panel

    local header = Instance.new("TextLabel")
    header.Size = UDim2.new(1, -44, 0, 32)
    header.Position = UDim2.new(0, 12, 0, 6)
    header.BackgroundTransparency = 1
    header.TextXAlignment = Enum.TextXAlignment.Left
    header.Font = Enum.Font.GothamBold
    header.TextSize = 14
    header.TextColor3 = Color3.fromRGB(235, 242, 255)
    header.Text = "QUA CỬA MỚI - FTA SUITE"
    header.Parent = panel

    local closeBtn = Instance.new("TextButton")
    closeBtn.Size = UDim2.new(0, 28, 0, 28)
    closeBtn.Position = UDim2.new(1, -36, 0, 8)
    closeBtn.BackgroundColor3 = Color3.fromRGB(48, 54, 74)
    closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    closeBtn.Font = Enum.Font.GothamBold
    closeBtn.TextSize = 13
    closeBtn.Text = "X"
    closeBtn.Parent = panel
    Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)

    local infoLabel = Instance.new("TextLabel")
    infoLabel.Size = UDim2.new(1, -24, 0, 38)
    infoLabel.Position = UDim2.new(0, 12, 0, 38)
    infoLabel.BackgroundTransparency = 1
    infoLabel.TextXAlignment = Enum.TextXAlignment.Left
    infoLabel.TextWrapped = true
    infoLabel.Font = Enum.Font.Gotham
    infoLabel.TextSize = 12
    infoLabel.TextColor3 = Color3.fromRGB(178, 192, 218)
    infoLabel.Text = "Sẵn sàng quét & phát sáng mục tiêu."
    infoLabel.Parent = panel

    local function makeBtn(text, xScale, yPos, color)
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(0.47, -6, 0, 30)
        btn.Position = UDim2.new(xScale, 10, 0, yPos)
        btn.BackgroundColor3 = color
        btn.TextColor3 = Color3.fromRGB(255, 255, 255)
        btn.Font = Enum.Font.GothamBold
        btn.TextSize = 12
        btn.Text = text
        btn.Parent = panel
        Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 7)
        return btn
    end

    local btnReplay = makeBtn("Replay Hit + Glow", 0, 80, Color3.fromRGB(46, 125, 233))
    local btnRescan = makeBtn("Rescan World", 0.5, 80, Color3.fromRGB(58, 155, 110))
    local btnClear = makeBtn("Xóa Glow", 0, 115, Color3.fromRGB(165, 68, 68))
    local btnExport = makeBtn("Export JSON", 0.5, 115, Color3.fromRGB(92, 82, 168))

    -- Kéo thả panel
    local dragging, dragStart, startPos = false, nil, nil
    panel.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = panel.Position
        end
    end)
    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            panel.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end)

    local hideToken = 0
    function DoorUI.ShowPopup(reason)
        local now = os.clock()
        if (now - Telemetry.LastDoorClock) < CONFIG.DoorCooldown then
            return
        end
        Telemetry.LastDoorClock = now
        Telemetry.DoorCount += 1

        local scan = FTA_Suite.Rescan()
        header.Text = string.format("CỬA #%d - FTA SUITE", Telemetry.DoorCount)
        infoLabel.Text = string.format("Trigger: %s | Candidates: %d", tostring(reason or "Door"), scan.WorldCandidates)
        panel.Visible = true

        if CONFIG.AutoHideSeconds > 0 then
            hideToken += 1
            local token = hideToken
            task.delay(CONFIG.AutoHideSeconds, function()
                if hideToken == token then
                    panel.Visible = false
                end
            end)
        end
    end

    function DoorUI.SetStatus(text)
        infoLabel.Text = tostring(text)
    end

    closeBtn.MouseButton1Click:Connect(function()
        panel.Visible = false
    end)
    btnReplay.MouseButton1Click:Connect(function()
        local ok = FTA_Suite.ReplayHit()
        DoorUI.SetStatus(ok and "Đã Replay Hit & Highlight." or "Cooldown hoặc thiếu Remote.")
    end)
    btnRescan.MouseButton1Click:Connect(function()
        local res = FTA_Suite.Rescan()
        DoorUI.SetStatus(string.format("Remotes: %d | World: %d", res.Remotes, res.WorldCandidates))
    end)
    btnClear.MouseButton1Click:Connect(function()
        FTA_Suite.ClearHighlights()
        DoorUI.SetStatus("Đã xóa toàn bộ Highlight.")
    end)
    btnExport.MouseButton1Click:Connect(function()
        local ok = FTA_Suite.ExportJSON()
        DoorUI.SetStatus(ok and ("Đã lưu " .. CONFIG.OutputFile) or "Export thất bại (thiếu writefile).")
    end)
end

local function isDoorLikeName(name)
    local low = string.lower(tostring(name or ""))
    for _, kw in ipairs(CONFIG.DoorKeywords) do
        if string.find(low, kw, 1, true) then
            return true
        end
    end
    return false
end

local function hookDoorTransitions()
    if not CONFIG.EnableDoorUI then return end

    -- Theo dõi thay đổi Attribute trên Workspace & LocalPlayer
    Workspace.AttributeChanged:Connect(function(attrName)
        if isDoorLikeName(attrName) then
            DoorUI.ShowPopup("Workspace." .. attrName)
        end
    end)

    if LocalPlayer then
        LocalPlayer.AttributeChanged:Connect(function(attrName)
            if isDoorLikeName(attrName) then
                DoorUI.ShowPopup("Player." .. attrName)
            end
        end)

        local function bindLeaderstats(ls)
            for _, child in ipairs(ls:GetChildren()) do
                if child:IsA("ValueBase") and isDoorLikeName(child.Name) then
                    child.Changed:Connect(function()
                        DoorUI.ShowPopup("leaderstats." .. child.Name)
                    end)
                end
            end
        end

        local existingLs = LocalPlayer:FindFirstChild("leaderstats")
        if existingLs then bindLeaderstats(existingLs) end
        LocalPlayer.ChildAdded:Connect(function(child)
            if child.Name == "leaderstats" then
                bindLeaderstats(child)
            end
        end)
    end

    -- Theo dõi khi chạm ProximityPrompt / ClickDetector gắn trên cửa trong Workspace
    local function bindDoorInstance(inst)
        if not isDoorLikeName(inst.Name) and not (inst.Parent and isDoorLikeName(inst.Parent.Name)) then
            return
        end
        if inst:IsA("ProximityPrompt") then
            inst.Triggered:Connect(function(player)
                if player == LocalPlayer then
                    DoorUI.ShowPopup("Prompt:" .. inst.Parent.Name)
                end
            end)
        elseif inst:IsA("ClickDetector") then
            inst.MouseClick:Connect(function(player)
                if player == LocalPlayer then
                    DoorUI.ShowPopup("Click:" .. inst.Parent.Name)
                end
            end)
        end
    end

    for _, d in ipairs(Workspace:GetDescendants()) do
        bindDoorInstance(d)
    end
    Workspace.DescendantAdded:Connect(bindDoorInstance)
end

-- ============================================================================
-- 9. KHỞI CHẠY
-- ============================================================================
buildDoorPopupUI()
hookDoorTransitions()

if CONFIG.AutoHookHint then
    hookRealHintEvent()
end
if CONFIG.AutoScanWorld then
    scanRemotesAndWorkspace()
end

FTA_Suite.ShowDoorUI = function(reason)
    DoorUI.ShowPopup(reason or "Manual")
end

getgenv().FTA_Suite = FTA_Suite
print("[FTA v2] Ready. Highlight + Door Popup UI đã bật. Test UI: FTA_Suite.ShowDoorUI('Test')")
