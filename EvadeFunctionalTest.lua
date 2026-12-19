
-- EvadeInGameAllInOne.lua
-- 原腳本執行後，只需要再執行這一支：先修正，再自動測試。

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
            local timer = getOriginalTimer()
            if timer and isTrulyVisible(timer) then
                bindTimer(timer)
            else
                bindTimer(nil)
                customLabel.Text = "--:--"
            end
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

        local visibilityHelper = [[
local function __EvadeFix23TimerVisible(element)
    if not element or not element.Visible then return false end
    local current = element.Parent
    while current do
        if current:IsA("ScreenGui") then return current.Enabled end
        if current:IsA("GuiObject") and not current.Visible then return false end
        current = current.Parent
    end
    return true
end
]]
        local oldCondition = 'if targetTimer and targetTimer:IsA("TextLabel") and targetTimer:IsDescendantOf(game) then'
        local newCondition = 'if targetTimer and targetTimer:IsA("TextLabel") and targetTimer:IsDescendantOf(game) and __EvadeFix23TimerVisible(targetTimer) then'
        local conditionStart, conditionEnd = patchedSource:find(oldCondition, 1, true)

        if not conditionStart then
            warn("[3] event 找不到時間讀取條件，為避免誤改，略過重啟")
            _G.EvadeFix23EventPatchRunning = false
            return
        end

        patchedSource = visibilityHelper .. "\n"
            .. patchedSource:sub(1, conditionStart - 1)
            .. newCondition
            .. patchedSource:sub(conditionEnd + 1)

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

print("修正階段完成，準備自動執行遊戲內測試。")

print("等待 Timer 與 event 修正完成...")
local fixWaitStart = os.clock()
while _G.EvadeFix23EventPatchRunning and os.clock() - fixWaitStart < 20 do
    task.wait(0.1)
end
if _G.EvadeFix23EventPatchRunning then
    warn("event 修正等待逾時，仍會繼續測試；請留意結果")
end
task.wait(1)

-- EvadeInGameTest.lua
-- 用法：先在 Roblox Evade 執行原腳本，再執行這個測試腳本。
-- 不讀取或修改任何電腦檔案，直接測試目前遊戲中正在運行的功能。

local CONFIG = {
    TestG5 = true,
    TestRevive = true,
    TestAutoTime = true,
    TestRoundCounterAndMap = true,

    -- true：只確認原腳本有送出換圖指令，但攔截該指令，避免測試時真的換圖。
    -- false：把換圖指令真正送給伺服器。
    BlockMapCommand = true,

    RemoteTimeout = 3,
    G5Timeout = 5,
    AutoTimeTimeout = 12,
    RoundTimeout = 3,
}

local Results = {
    Passed = 0,
    Failed = 0,
    Skipped = 0,
    Failures = {},
}

local function pass(message)
    Results.Passed = Results.Passed + 1
    print("[PASS] " .. message)
end

local function fail(message)
    Results.Failed = Results.Failed + 1
    table.insert(Results.Failures, message)
    warn("[FAIL] " .. message)
end

local function skip(message)
    Results.Skipped = Results.Skipped + 1
    warn("[SKIP] " .. message)
end

local function expect(condition, message)
    if not condition then
        error(message or "條件不符合", 2)
    end
end

local function skipTest(reason)
    error({SkipReason = reason}, 2)
end

local function test(name, callback)
    local ok, err = pcall(callback)
    if ok then
        pass(name)
    elseif type(err) == "table" and err.SkipReason then
        skip(name .. "｜" .. err.SkipReason)
    else
        fail(name .. "｜" .. tostring(err))
    end
end

local function waitUntil(predicate, timeout)
    local startTime = os.clock()
    repeat
        if predicate() then
            return true
        end
        task.wait(0.05)
    until os.clock() - startTime >= timeout
    return predicate()
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VirtualInputManager = game:GetService("VirtualInputManager")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui", 5)

local CoreGui = nil
pcall(function()
    CoreGui = game:GetService("CoreGui")
end)

local function findRemote(category, name)
    local root = ReplicatedStorage:FindFirstChild("Remotes") or ReplicatedStorage:FindFirstChild("Events")
    if not root then
        return nil
    end
    local categoryFolder = root:FindFirstChild(category)
    return (categoryFolder and categoryFolder:FindFirstChild(name)) or root:FindFirstChild(name)
end

local SetPlayerMode = findRemote("Session", "SetPlayerMode")
local VIPCommand = findRemote("Admin", "VIPCommand")

local function findGui(name)
    local found = PlayerGui and PlayerGui:FindFirstChild(name)
    if found then
        return found
    end
    if CoreGui then
        return CoreGui:FindFirstChild(name)
    end
    return nil
end

local EvadeGui = findGui("EvadeMergedGui")
local KeyButton = EvadeGui and EvadeGui:FindFirstChild("AutoKeyToggle")
local RoundGui = findGui("RoundCounterGui")
local CounterLabel = RoundGui and RoundGui:FindFirstChild("CounterLabel")
local CustomTimerGui = findGui("CustomTimerGui")
local CustomTimerLabel = CustomTimerGui and CustomTimerGui:FindFirstChild("DisplayTimer")

if not EvadeGui then
    fail("找不到 EvadeMergedGui。請先在同一個遊戲工作階段執行原腳本，再執行此測試")
    return Results
end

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

local function getRoundTimerFrame()
    return getChildPath(PlayerGui, {"GameHud", "Round", "RoundTimer"})
        or getChildPath(PlayerGui, {"Game", "HUD", "Overlay", "RoundOverlay", "RoundTimer"})
end

local function getOriginalTimer()
    local roundTimer = getRoundTimerFrame()
    if not roundTimer then
        return nil
    end
    local ingameTimer = roundTimer:FindFirstChild("IngameRoundTimer")
    return ingameTimer and ingameTimer:FindFirstChild("Timer")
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

local function getPlayersFolder()
    return Workspace:FindFirstChild("Players")
end

local function getInGameCharacter()
    local folder = getPlayersFolder()
    if not folder then
        return nil
    end
    return folder:FindFirstChild(LocalPlayer.Name) or folder:FindFirstChild(tostring(LocalPlayer.UserId))
end

local function isFieldClean()
    local folder = getPlayersFolder()
    if not folder then
        return false
    end
    for _, entity in ipairs(folder:GetChildren()) do
        if entity.Name ~= "EvadeInGameTestMonster" and not Players:GetPlayerFromCharacter(entity) then
            return false
        end
    end
    return true
end

local FireLogs = {}
local KeyLogs = {}
local RoundTestRunning = false
local OldNamecall = nil
local HookAvailable = false

-- 只觀察原腳本實際送出的 Remote 與 VIM 按鍵；除了可設定的測試換圖指令外，其餘全部照常轉發。
if type(hookmetamethod) == "function" and type(getnamecallmethod) == "function" then
    local ok, err = pcall(function()
        OldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
            local method = getnamecallmethod()
            local args = {N = select("#", ...), ...}

            if method == "FireServer" then
                table.insert(FireLogs, {
                    Time = os.clock(),
                    Remote = self,
                    Args = args,
                })

                if RoundTestRunning
                    and CONFIG.BlockMapCommand
                    and self == VIPCommand
                    and args[1] == "!map ValleyViewMall" then
                    return nil
                end
            elseif method == "SendKeyEvent" and self == VirtualInputManager then
                table.insert(KeyLogs, {
                    Time = os.clock(),
                    IsDown = args[1],
                    KeyCode = args[2],
                })
            end

            return OldNamecall(self, ...)
        end)
    end)
    HookAvailable = ok and OldNamecall ~= nil
    if not HookAvailable then
        warn("[HOOK] Remote／按鍵觀察功能無法啟用：" .. tostring(err))
    end
end

local function hasFire(remote, command)
    for _, entry in ipairs(FireLogs) do
        if entry.Remote == remote and entry.Args[1] == command then
            return true
        end
    end
    return false
end

local function waitForFire(remote, command, timeout)
    return waitUntil(function()
        return hasFire(remote, command)
    end, timeout)
end

local function hasSetPlayerModeTrue()
    for _, entry in ipairs(FireLogs) do
        if entry.Remote == SetPlayerMode and entry.Args[1] == true then
            return true
        end
    end
    return false
end

local function hasG5Combo()
    local expected = {
        {true, Enum.KeyCode.G},
        {false, Enum.KeyCode.G},
        {true, Enum.KeyCode.Five},
        {false, Enum.KeyCode.Five},
    }

    for startIndex = 1, math.max(0, #KeyLogs - 3) do
        local matches = true
        for offset = 0, 3 do
            local actual = KeyLogs[startIndex + offset]
            local wanted = expected[offset + 1]
            if actual.IsDown ~= wanted[1] or actual.KeyCode ~= wanted[2] then
                matches = false
                break
            end
        end
        if matches then
            return true
        end
    end
    return false
end

local TestMonsters = {}
local OriginalDowned = nil
local HasSavedDowned = false
local SavedCharacter = nil
local InitialKeyText = KeyButton and KeyButton.Text or nil

local function removeTestMonsters()
    for _, monster in ipairs(TestMonsters) do
        pcall(function()
            monster:Destroy()
        end)
    end
    TestMonsters = {}

    local folder = getPlayersFolder()
    if folder then
        local oldMonster = folder:FindFirstChild("EvadeInGameTestMonster")
        if oldMonster then
            oldMonster:Destroy()
        end
    end
end

local function createTestMonster()
    removeTestMonsters()
    local folder = getPlayersFolder()
    expect(folder, "Workspace.Players 不存在")
    local monster = Instance.new("Model")
    monster.Name = "EvadeInGameTestMonster"
    monster.Parent = folder
    table.insert(TestMonsters, monster)
end

local function restoreState()
    RoundTestRunning = false
    removeTestMonsters()

    if HasSavedDowned and SavedCharacter then
        pcall(function()
            SavedCharacter:SetAttribute("Downed", OriginalDowned)
        end)
    end

    if InitialKeyText and KeyButton and KeyButton.Text ~= InitialKeyText and type(firesignal) == "function" then
        pcall(function()
            firesignal(KeyButton.MouseButton1Click)
        end)
    end

    if HookAvailable then
        pcall(function()
            hookmetamethod(game, "__namecall", OldNamecall)
        end)
    end
end

print("============================================================")
print("Evade 遊戲內功能測試")
print("測試對象：目前遊戲中已運行的原腳本")
print("不讀取任何電腦檔案")
print("============================================================")

removeTestMonsters()

test("主 UI、G5 按鈕與回合計數 UI 已建立", function()
    expect(EvadeGui and EvadeGui:IsA("ScreenGui"), "EvadeMergedGui 不存在")
    expect(KeyButton and KeyButton:IsA("TextButton"), "AutoKeyToggle 不存在")
    expect(CounterLabel and CounterLabel:IsA("TextLabel"), "CounterLabel 不存在")
    expect(CounterLabel.Text:match("%d+") ~= nil, "回合計數文字沒有數字")
end)

test("G5 按鈕可在遊戲中切換並還原", function()
    expect(KeyButton, "找不到 G5 按鈕")
    if type(firesignal) ~= "function" then
        skipTest("執行器沒有 firesignal，無法自動點擊")
    end
    local oldText = KeyButton.Text
    firesignal(KeyButton.MouseButton1Click)
    task.wait(0.1)
    expect(KeyButton.Text ~= oldText, "點擊後文字沒有切換")
    firesignal(KeyButton.MouseButton1Click)
    task.wait(0.1)
    expect(KeyButton.Text == oldText, "第二次點擊後沒有還原")
end)

test("自訂 Timer 與遊戲原 Timer 同步", function()
    expect(CustomTimerLabel and CustomTimerLabel:IsA("TextLabel"), "CustomTimerGui.DisplayTimer 不存在")
    local originalTimer = getOriginalTimer()
    if not originalTimer then
        skipTest("目前找不到遊戲原 Timer；請在回合中再測")
    end
    if not isTrulyVisible(originalTimer) then
        skipTest("遊戲原 Timer 目前隱藏；請在實際回合倒數時再測")
    end
    local synchronized = waitUntil(function()
        return CustomTimerLabel.Text == originalTimer.Text
    end, 2)
    expect(synchronized, "自訂 Timer 文字沒有跟上原 Timer")
end)

test("V7L 高空平台與混沌軌道正在遊戲中運作", function()
    local platform = Workspace:FindFirstChild("SafeAFKPlatform")
    local system = Workspace:FindFirstChild("SphericalChaosSystem")
    expect(platform and platform:IsA("BasePart"), "SafeAFKPlatform 不存在")
    expect(platform.Anchored, "平台不是 Anchored")
    expect(system, "SphericalChaosSystem 不存在")
    local orbitTrail = system:FindFirstChildWhichIsA("Trail", true)
    local movingPart = orbitTrail and orbitTrail.Parent
    expect(movingPart and movingPart:IsA("BasePart"), "混沌系統內沒有帶 Trail 的軌道節點")
    local firstPosition = movingPart.Position
    task.wait(0.25)
    expect((movingPart.Position - firstPosition).Magnitude > 0.0001, "軌道節點沒有移動")
end)

test("FPS 優化已套用至遊戲 Lighting", function()
    expect(Lighting.GlobalShadows == false, "GlobalShadows 不是 false")
    expect(Lighting.FogEnd >= 1000000000, "FogEnd 沒有設定為超大距離")
end)

test("自動收集模組正在遊戲中運行", function()
    local active = _G.AutoFarmActive
    expect(active ~= nil, "_G.AutoFarmActive 不存在，event 模組可能沒有載入")
    if active == false then
        skipTest("event 模組目前被切換為停止")
    end
    expect(type(_G.IsBusy) == "boolean", "_G.IsBusy 不是 boolean")
end)

test("specialround 循環實際向遊戲 Remote 送出指令", function()
    expect(VIPCommand and VIPCommand:IsA("RemoteEvent"), "VIPCommand 不存在")
    if not HookAvailable then
        skipTest("需要 hookmetamethod 與 getnamecallmethod 才能觀察 FireServer")
    end
    FireLogs = {}
    expect(waitForFire(VIPCommand, "!specialround Plushie Hell", CONFIG.RemoteTimeout), "3 秒內沒有觀察到 specialround 指令")
end)

if CONFIG.TestRevive then
    test("死亡／倒地狀態會在遊戲中觸發復活 Remote", function()
        SetPlayerMode = findRemote("Session", "SetPlayerMode")
        if not SetPlayerMode then
            local actualRemote = ReplicatedStorage:FindFirstChild("SetPlayerMode", true)
            if actualRemote then
                error("原腳本預期路徑找不到 SetPlayerMode；實際位置是 "
                    .. actualRemote:GetFullName()
                    .. " [" .. actualRemote.ClassName .. "]，原腳本 getRemote 路徑需要更新")
            end

            local root = ReplicatedStorage:FindFirstChild("Remotes") or ReplicatedStorage:FindFirstChild("Events")
            local session = root and root:FindFirstChild("Session")
            local childNames = {}
            if session then
                for _, child in ipairs(session:GetChildren()) do
                    table.insert(childNames, child.Name .. "[" .. child.ClassName .. "]")
                end
            else
                table.insert(childNames, "Session 資料夾不存在")
            end
            error("ReplicatedStorage 內找不到 SetPlayerMode；Session 目前內容："
                .. table.concat(childNames, ", "))
        end
        expect(SetPlayerMode:IsA("RemoteEvent") or SetPlayerMode:IsA("UnreliableRemoteEvent"),
            "SetPlayerMode 不是 RemoteEvent 或 UnreliableRemoteEvent")
        if not HookAvailable then
            skipTest("需要 hookmetamethod 才能觀察復活 Remote")
        end

        FireLogs = {}
        local character = getInGameCharacter()
        if not character then
            expect(waitUntil(hasSetPlayerModeTrue, CONFIG.RemoteTimeout), "不在場上時沒有送出復活")
            return
        end

        SavedCharacter = character
        OriginalDowned = character:GetAttribute("Downed")
        HasSavedDowned = true

        local ok, err = pcall(function()
            character:SetAttribute("Downed", true)
            expect(waitUntil(hasSetPlayerModeTrue, CONFIG.RemoteTimeout), "設定 Downed 後沒有送出 SetPlayerMode(true)")
        end)

        character:SetAttribute("Downed", OriginalDowned)
        HasSavedDowned = false
        if not ok then
            error(err)
        end
    end)
end

if CONFIG.TestG5 then
    test("CharacterAdded 會讓遊戲收到 G、5 按下與放開", function()
        if not HookAvailable then
            skipTest("需要 hookmetamethod 才能觀察 VirtualInputManager")
        end
        if type(firesignal) ~= "function" then
            skipTest("需要 firesignal 才能模擬 CharacterAdded")
        end
        expect(KeyButton, "找不到 G5 按鈕")

        if KeyButton.Text ~= "G5按鍵: 開啟on" then
            firesignal(KeyButton.MouseButton1Click)
            task.wait(0.1)
        end

        KeyLogs = {}
        firesignal(LocalPlayer.CharacterAdded)
        expect(waitUntil(hasG5Combo, CONFIG.G5Timeout), "沒有收到完整 G down/up、5 down/up 順序")
    end)
end

if CONFIG.TestAutoTime then
    test("符合條件時原腳本會向遊戲送出 !time 1", function()
        expect(VIPCommand, "VIPCommand 不存在")
        if not HookAvailable then
            skipTest("需要 hookmetamethod 才能觀察加速指令")
        end
        if not isFieldClean() then
            skipTest("場上目前有鬼或非玩家實體，不符合加速條件")
        end
        local timerFrame = getRoundTimerFrame()
        if not timerFrame or not isTrulyVisible(timerFrame) then
            skipTest("RoundTimer 目前不可見，不符合加速條件")
        end
        FireLogs = {}
        expect(waitForFire(VIPCommand, "!time 1", CONFIG.AutoTimeTimeout), "符合條件但 12 秒內沒有送出 !time 1")
    end)
end

if CONFIG.TestRoundCounterAndMap then
    test("遊戲內模擬 3 次鬼出現：計數與每 3 回合換圖", function()
        expect(CounterLabel, "CounterLabel 不存在")
        expect(VIPCommand, "VIPCommand 不存在")
        if not HookAvailable then
            skipTest("需要 hookmetamethod 才能確認換圖指令")
        end
        if not getPlayersFolder() then
            skipTest("Workspace.Players 不存在")
        end
        if not isFieldClean() then
            skipTest("請在場上無鬼時執行，才能測試無到有的邊緣計數")
        end

        local initialRounds = tonumber(CounterLabel.Text:match("%d+"))
        expect(initialRounds ~= nil, "讀不到目前回合數")
        local expectedMapRound = initialRounds + (3 - initialRounds % 3)
        local mapObserved = false

        RoundTestRunning = true
        local ok, err = pcall(function()
            task.wait(0.8) -- 等原腳本記錄無鬼狀態

            for offset = 1, 3 do
                local expectedRound = initialRounds + offset
                FireLogs = {}
                createTestMonster()

                local counted = waitUntil(function()
                    return tonumber(CounterLabel.Text:match("%d+")) == expectedRound
                end, CONFIG.RoundTimeout)
                expect(counted, "第 " .. tostring(offset) .. " 次模擬沒有正確計數")

                if expectedRound == expectedMapRound then
                    mapObserved = waitForFire(VIPCommand, "!map ValleyViewMall", CONFIG.RemoteTimeout)
                    expect(mapObserved, "到達 3 的倍數時沒有送出換圖指令")
                end

                removeTestMonsters()
                task.wait(0.8) -- 讓原腳本記錄無鬼，下一次才算新的出現
            end
        end)

        RoundTestRunning = false
        removeTestMonsters()
        if not ok then
            error(err)
        end
        expect(mapObserved, "沒有觀察到換圖指令")
    end)
end

restoreState()

print("============================================================")
print(string.format("遊戲內測試結果：%d 通過／%d 失敗／%d 略過", Results.Passed, Results.Failed, Results.Skipped))
if Results.Failed == 0 then
    print("✅ 已執行的遊戲功能沒有發現失敗。SKIP 代表當下條件不足，不是通過。")
else
    warn("❌ 有遊戲功能測試失敗，請看上方 [FAIL]。")
end
if CONFIG.BlockMapCommand then
    print("換圖測試只確認指令觸發，已攔截實際換圖；要測伺服器換圖請把 BlockMapCommand 改成 false。")
end
print("回合測試使用本地假鬼，會讓原腳本計數器增加 3；測試物件已清除。")
print("原腳本與電腦檔案都沒有被修改。")

return Results
