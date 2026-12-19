-- EvadeInGameFix23.lua
-- 先執行原腳本，再執行此遊戲內修正。
-- 不讀寫任何電腦檔案，不修改原腳本；只補上新版 Timer 路徑相容。

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui", 5)

local function getChildPath(root, names)
    local current = root
    for _, name in ipairs(names) do
        if not current then
            return nil
        end
        current = current:FindFirstChild(name)
    end
    return current
end

local function getNewRoundTimerFrame()
    return getChildPath(PlayerGui, {"GameHud", "Round", "RoundTimer"})
end

local function getOldRoundTimerFrame()
    return getChildPath(PlayerGui, {"Game", "HUD", "Overlay", "RoundOverlay", "RoundTimer"})
end

local function getOriginalTimer()
    local frame = getNewRoundTimerFrame() or getOldRoundTimerFrame()
    if not frame then
        return nil
    end
    local ingame = frame:FindFirstChild("IngameRoundTimer")
    return ingame and ingame:FindFirstChild("Timer")
end

local function findRemote(category, name)
    local root = ReplicatedStorage:FindFirstChild("Remotes") or ReplicatedStorage:FindFirstChild("Events")
    if not root then
        return nil
    end
    local folder = root:FindFirstChild(category)
    return (folder and folder:FindFirstChild(name)) or root:FindFirstChild(name)
end

local function fireVIPCommand(...)
    local args = {...}
    pcall(function()
        local remote = findRemote("Admin", "VIPCommand")
        if remote then
            remote:FireServer(table.unpack(args))
        end
    end)
end

local function isTrulyVisible(element)
    if not element or not element.Visible then
        return false
    end
    local current = element.Parent
    while current do
        if current:IsA("ScreenGui") then
            return current.Enabled
        elseif current:IsA("GuiObject") and not current.Visible then
            return false
        end
        current = current.Parent
    end
    return true
end

local function isFieldClean()
    local folder = Workspace:FindFirstChild("Players")
    if not folder then
        return false
    end
    for _, entity in ipairs(folder:GetChildren()) do
        if not Players:GetPlayerFromCharacter(entity) then
            return false
        end
    end
    return true
end

print("============================================================")
print("Evade 遊戲內修正：SetPlayerMode 檢查＋新版 Timer 相容")
print("============================================================")

-- 2. SetPlayerMode：路徑沒有改，只是新版類別為 UnreliableRemoteEvent。
local setPlayerMode = findRemote("Session", "SetPlayerMode")
if setPlayerMode then
    print("[2] SetPlayerMode：" .. setPlayerMode:GetFullName())
    print("[2] 類別：" .. setPlayerMode.ClassName .. "；FireServer 用法相容，不需要修改原腳本")
else
    warn("[2] 找不到 SetPlayerMode，請重新執行剪貼簿診斷工具")
end

-- 3A. 自訂 Timer：改綁新版 GameHud.Round.RoundTimer.IngameRoundTimer.Timer。
local customGui = PlayerGui:FindFirstChild("CustomTimerGui")
local customLabel = customGui and customGui:FindFirstChild("DisplayTimer")

if customLabel and not _G.EvadeFix23TimerSync then
    _G.EvadeFix23TimerSync = true
    local boundTimer = nil
    local connection = nil

    local function bindTimer(timer)
        if timer == boundTimer then
            return
        end

        if connection then
            connection:Disconnect()
            connection = nil
        end
        boundTimer = timer

        if timer then
            customLabel.Text = timer.Text
            connection = timer:GetPropertyChangedSignal("Text"):Connect(function()
                if customLabel and customLabel.Parent then
                    customLabel.Text = timer.Text
                end
            end)
            print("[3] Timer 已綁定：" .. timer:GetFullName())
        end
    end

    task.spawn(function()
        while _G.EvadeFix23TimerSync and customLabel and customLabel.Parent do
            bindTimer(getOriginalTimer())
            task.wait(0.5)
        end
        _G.EvadeFix23TimerSync = false
    end)
elseif customLabel then
    print("[3] Timer 新路徑修正已經在運行")
else
    warn("[3] 找不到 CustomTimerGui.DisplayTimer；請先執行原腳本")
end

-- 3B. 主腳本自動加速：只有新版 RoundTimer 存在時才啟用，避免舊版雙重執行。
if getNewRoundTimerFrame() and not _G.EvadeFix23AutoTime then
    _G.EvadeFix23AutoTime = true

    task.spawn(function()
        while _G.EvadeFix23AutoTime do
            local timerFrame = getNewRoundTimerFrame()

            if timerFrame and isFieldClean() and isTrulyVisible(timerFrame) then
                task.wait(0.1)

                if timerFrame.Parent and isFieldClean() and isTrulyVisible(timerFrame) then
                    pcall(function()
                        task.wait(2.5)
                        fireVIPCommand("!time 1")
                        print("[3] 新版 Timer 路徑觸發：!time 1")
                        task.wait(2)
                    end)
                    task.wait(4)
                end
            else
                task.wait(1)
            end
        end
    end)

    print("[3] 新版 RoundTimer 自動加速偵測已啟動")
elseif not getNewRoundTimerFrame() then
    print("[3] 目前使用舊版 Timer UI，沿用原腳本，不另外啟動加速循環")
else
    print("[3] 新版自動加速修正已經在運行")
end

local currentTimer = getOriginalTimer()
if currentTimer then
    print("[3] 目前原 Timer：" .. currentTimer:GetFullName() .. "｜Text=" .. currentTimer.Text)
else
    warn("[3] 目前找不到原 Timer；若正在大廳，請進入回合後再觀察")
end

-- 3C. event 自動收集模組：原碼也把剩餘時間繫結在舊路徑，需要在記憶體中更新後重啟。
local EVENT_URL = "https://raw.githubusercontent.com/E5alR9/E5s/refs/heads/main/event"
local OLD_TIMER_EXPRESSION = "PlayerGui.Game.HUD.Overlay.RoundOverlay.RoundTimer.IngameRoundTimer.Timer"
local NEW_TIMER_EXPRESSION = "PlayerGui.GameHud.Round.RoundTimer.IngameRoundTimer.Timer"

if getNewRoundTimerFrame() and _G.AutoFarmActive == true and not _G.EvadeFix23EventPatchRunning then
    _G.EvadeFix23EventPatchRunning = true

    task.spawn(function()
        local ok, eventSource = pcall(function()
            return game:HttpGet(EVENT_URL)
        end)

        if not ok or type(eventSource) ~= "string" then
            warn("[3] event 模組下載失敗，舊自動收集仍繼續運行：" .. tostring(eventSource))
            _G.EvadeFix23EventPatchRunning = false
            return
        end

        local startPos, endPos = eventSource:find(OLD_TIMER_EXPRESSION, 1, true)
        if not startPos then
            if eventSource:find(NEW_TIMER_EXPRESSION, 1, true) then
                print("[3] 線上 event 模組已經使用新版 Timer 路徑，不需替換")
            else
                warn("[3] event 模組內找不到預期的 Timer 路徑，為避免誤改，略過重啟")
            end
            _G.EvadeFix23EventPatchRunning = false
            return
        end

        local patchedSource = eventSource:sub(1, startPos - 1)
            .. NEW_TIMER_EXPRESSION
            .. eventSource:sub(endPos + 1)
        local chunk, compileError = loadstring(patchedSource)

        if not chunk then
            warn("[3] event 修正版語法錯誤，舊自動收集仍繼續運行：" .. tostring(compileError))
            _G.EvadeFix23EventPatchRunning = false
            return
        end

        -- 舊 event 的兩個 while 循環都會在旗標 false 後停止，再由修正版重新啟動。
        _G.AutoFarmActive = false
        task.wait(0.6)
        local runOk, runError = pcall(chunk)

        if runOk then
            _G.EvadeFix23EventPatched = true
            print("[3] event 自動收集已改用新版 Timer，最後 5 秒避難與新回合重置恢復")
        else
            warn("[3] event 修正版執行失敗：" .. tostring(runError))
        end
        _G.EvadeFix23EventPatchRunning = false
    end)
elseif _G.AutoFarmActive == false then
    print("[3] event 自動收集目前是手動停止狀態，不自動重新啟動")
elseif not getNewRoundTimerFrame() then
    print("[3] 舊版 UI 的 event 不需替換 Timer 路徑")
end

print("修正完成。現在可重新執行 EvadeInGameTest.lua 驗證。")
