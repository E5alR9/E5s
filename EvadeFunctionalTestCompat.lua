-- EvadeFunctionalTest.lua
-- 獨立功能測試：不修改 Evade.txt，不執行其中的正式遊戲指令。
-- 主程式會在記憶體中的模擬 Roblox 環境執行，Remote、按鍵、角色、UI 與外部載入均為測試替身。

local CONFIG = {
    SourcePath = [[C:\Users\qiwai\OneDrive\Desktop\Evade.txt]],
    CheckRemoteScripts = true, -- 額外檢查外部腳本能下載且語法可編譯，但不執行它們
    MaxRemoteDepth = 4,
    MaxRemoteScripts = 50,
}

local Suite = {
    Passed = 0,
    Failed = 0,
    Failures = {},
}

local function pass(name)
    Suite.Passed = Suite.Passed + 1
    print("[PASS] " .. name)
end

local function fail(name, err)
    Suite.Failed = Suite.Failed + 1
    table.insert(Suite.Failures, name .. "｜" .. tostring(err))
    warn("[FAIL] " .. name .. "｜" .. tostring(err))
end

local function test(name, callback)
    local ok, err = pcall(callback)
    if ok then
        pass(name)
    else
        fail(name, err)
    end
end

local function expect(condition, message)
    if not condition then
        error(message or "條件不符合", 2)
    end
end

local function equal(actual, expected, message)
    if actual ~= expected then
        error(string.format("%s｜預期=%s，實際=%s", message or "數值不同", tostring(expected), tostring(actual)), 2)
    end
end

local REAL_LOADSTRING = loadstring

local function createSandbox()
    local registry = {}
    local services = {}
    local spawned = {}
    local remoteCalls = {}
    local keyEvents = {}
    local httpRequests = {}
    local executedRemoteSources = {}
    local logs = {}
    local waitControl = {Count = 0, ThrowAfter = nil}
    local LOOP_STOP = {}

    local Enum
    Enum = setmetatable({}, {
        __index = function(self, key)
            local branch = setmetatable({}, {
                __index = function(branchSelf, childKey)
                    local value = {EnumType = key, Name = childKey}
                    rawset(branchSelf, childKey, value)
                    return value
                end,
            })
            rawset(self, key, branch)
            return branch
        end,
    })

    local function newEvent()
        local event = {Callbacks = {}}

        function event:Connect(callback)
            table.insert(self.Callbacks, callback)
            local connection = {Connected = true}
            function connection:Disconnect()
                self.Connected = false
            end
            return connection
        end

        function event:Fire(...)
            local callbacks = {}
            for _, callback in ipairs(self.Callbacks) do
                table.insert(callbacks, callback)
            end
            for _, callback in ipairs(callbacks) do
                callback(...)
            end
        end

        return event
    end

    local function newObject(className, name, parent)
        local object = {
            ClassName = className,
            Name = name or className,
            Parent = parent,
            Attributes = {},
            Visible = true,
            Enabled = true,
        }
        table.insert(registry, object)

        setmetatable(object, {
            __index = function(self, key)
                for _, candidate in ipairs(registry) do
                    if rawget(candidate, "Parent") == self and candidate.Name == key then
                        return candidate
                    end
                end
                return nil
            end,
        })

        function object:GetChildren()
            local children = {}
            for _, candidate in ipairs(registry) do
                if rawget(candidate, "Parent") == self then
                    table.insert(children, candidate)
                end
            end
            return children
        end

        function object:FindFirstChild(childName)
            for _, candidate in ipairs(registry) do
                if rawget(candidate, "Parent") == self and candidate.Name == childName then
                    return candidate
                end
            end
            return nil
        end

        function object:WaitForChild(childName, _)
            return self:FindFirstChild(childName)
        end

        function object:IsA(expectedClass)
            if expectedClass == "Instance" or expectedClass == self.ClassName then
                return true
            end
            if expectedClass == "GuiObject" then
                return self.ClassName == "Frame"
                    or self.ClassName == "TextButton"
                    or self.ClassName == "TextLabel"
                    or self.ClassName == "TextBox"
            end
            return false
        end

        function object:GetAttribute(attributeName)
            return self.Attributes[attributeName]
        end

        function object:SetAttribute(attributeName, value)
            self.Attributes[attributeName] = value
        end

        function object:GetState()
            return self.HumanoidState or Enum.HumanoidStateType.None
        end

        function object:GetFullName()
            if self.Parent then
                return self.Parent:GetFullName() .. "." .. self.Name
            end
            return self.Name
        end

        function object:Destroy()
            self.Parent = nil
        end

        if className == "RemoteEvent" then
            function object:FireServer(...)
                table.insert(remoteCalls, {
                    Remote = self,
                    Args = {N = select("#", ...), ...},
                })
            end
        elseif className == "TextButton" then
            object.MouseButton1Click = newEvent()
        end

        return object
    end

    local gameObject = newObject("DataModel", "game")
    function gameObject:GetService(serviceName)
        local service = services[serviceName]
        if not service then
            error("Mock service not found: " .. serviceName)
        end
        return service
    end

    function gameObject:HttpGet(url)
        table.insert(httpRequests, url)
        return "-- SANDBOX_REMOTE\n-- " .. url
    end

    local players = newObject("Players", "Players", gameObject)
    local replicatedStorage = newObject("ReplicatedStorage", "ReplicatedStorage", gameObject)
    local virtualInputManager = newObject("VirtualInputManager", "VirtualInputManager", gameObject)
    local coreGui = newObject("CoreGui", "CoreGui", gameObject)
    local workspace = newObject("Workspace", "Workspace", gameObject)

    services.Players = players
    services.ReplicatedStorage = replicatedStorage
    services.VirtualInputManager = virtualInputManager
    services.CoreGui = coreGui
    services.Workspace = workspace

    local localPlayer = newObject("Player", "TestPlayer", players)
    localPlayer.Name = "TestPlayer"
    localPlayer.UserId = 123456
    localPlayer.Character = nil
    localPlayer.CharacterAdded = newEvent()
    players.LocalPlayer = localPlayer

    local playerGui = newObject("PlayerGui", "PlayerGui", localPlayer)
    local remotes = newObject("Folder", "Remotes", replicatedStorage)
    local session = newObject("Folder", "Session", remotes)
    local admin = newObject("Folder", "Admin", remotes)
    local setPlayerMode = newObject("RemoteEvent", "SetPlayerMode", session)
    local vipCommand = newObject("RemoteEvent", "VIPCommand", admin)

    function players:GetPlayerFromCharacter(character)
        if character and character.IsRealPlayer then
            return localPlayer
        end
        return nil
    end

    function virtualInputManager:SendKeyEvent(isDown, keyCode, _, _)
        table.insert(keyEvents, {
            IsDown = isDown,
            KeyCode = keyCode,
        })
    end

    local taskMock = {}
    function taskMock.spawn(callback)
        table.insert(spawned, callback)
    end

    function taskMock.wait(seconds)
        waitControl.Count = waitControl.Count + 1
        if waitControl.ThrowAfter and waitControl.Count >= waitControl.ThrowAfter then
            error(LOOP_STOP)
        end
        return seconds
    end

    local Instance = {
        new = function(className)
            return newObject(className, className, nil)
        end,
    }
    local UDim2 = {
        new = function(...)
            return {Type = "UDim2", Values = {...}}
        end,
    }
    local UDim = {
        new = function(...)
            return {Type = "UDim", Values = {...}}
        end,
    }
    local Color3 = {
        new = function(...)
            return {Type = "Color3", Values = {...}}
        end,
        fromRGB = function(...)
            return {Type = "Color3", Values = {...}}
        end,
    }

    local function printMock(...)
        local pieces = {}
        for index = 1, select("#", ...) do
            table.insert(pieces, tostring(select(index, ...)))
        end
        table.insert(logs, table.concat(pieces, "\t"))
    end

    local function loadstringMock(code)
        return function()
            table.insert(executedRemoteSources, code)
        end
    end

    local deps = {
        game = gameObject,
        workspace = workspace,
        Instance = Instance,
        Enum = Enum,
        UDim2 = UDim2,
        UDim = UDim,
        Color3 = Color3,
        task = taskMock,
        print = printMock,
        loadstring = loadstringMock,
    }

    local api = {
        Deps = deps,
        Enum = Enum,
        NewObject = newObject,
        LocalPlayer = localPlayer,
        PlayerGui = playerGui,
        Workspace = workspace,
        ReplicatedStorage = replicatedStorage,
        Remotes = remotes,
        SetPlayerMode = setPlayerMode,
        VIPCommand = vipCommand,
        Spawned = spawned,
        RemoteCalls = remoteCalls,
        KeyEvents = keyEvents,
        HttpRequests = httpRequests,
        ExecutedRemoteSources = executedRemoteSources,
        Logs = logs,
    }

    function api.ResetWait(throwAfter)
        waitControl.Count = 0
        waitControl.ThrowAfter = throwAfter
    end

    function api.RunSpawn(index, throwAfter)
        local callback = spawned[index]
        expect(type(callback) == "function", "找不到第 " .. tostring(index) .. " 個 task.spawn 工作")
        api.ResetWait(throwAfter)
        local ok, err = pcall(callback)
        if not ok and err ~= LOOP_STOP then
            error("背景工作執行錯誤：" .. tostring(err), 2)
        end
        if throwAfter and err ~= LOOP_STOP then
            error("背景循環沒有在預定的測試中斷點停止", 2)
        end
    end

    function api.ClearRemoteCalls()
        for index = #remoteCalls, 1, -1 do
            remoteCalls[index] = nil
        end
    end

    function api.ClearKeyEvents()
        for index = #keyEvents, 1, -1 do
            keyEvents[index] = nil
        end
    end

    function api.ClearLogs()
        for index = #logs, 1, -1 do
            logs[index] = nil
        end
    end

    function api.ClearChildren(parent)
        for _, child in ipairs(parent:GetChildren()) do
            child.Parent = nil
        end
    end

    function api.EnsurePlayersFolder()
        local folder = workspace:FindFirstChild("Players")
        if not folder then
            folder = newObject("Folder", "Players", workspace)
        end
        return folder
    end

    function api.SetMonsterPresent(present)
        local folder = api.EnsurePlayersFolder()
        api.ClearChildren(folder)
        if present then
            newObject("Model", "TestMonster", folder)
        end
        return folder
    end

    function api.SetRoundTimerVisible(visible)
        local current = playerGui
        for _, name in ipairs({"Game", "HUD", "Overlay", "RoundOverlay"}) do
            local child = current:FindFirstChild(name)
            if not child then
                child = newObject("Frame", name, current)
            end
            child.Visible = true
            current = child
        end

        local roundTimer = current:FindFirstChild("RoundTimer")
        if not roundTimer then
            roundTimer = newObject("Frame", "RoundTimer", current)
        end
        roundTimer.Visible = visible
        return roundTimer
    end

    function api.HasLog(text)
        for _, message in ipairs(logs) do
            if string.find(message, text, 1, true) then
                return true
            end
        end
        return false
    end

    return api
end

local function hasRemoteCall(sandbox, remote, expectedArgs)
    for _, call in ipairs(sandbox.RemoteCalls) do
        if call.Remote == remote then
            if not expectedArgs then
                return true
            end
            if call.Args.N == #expectedArgs then
                local matches = true
                for index, expected in ipairs(expectedArgs) do
                    if call.Args[index] ~= expected then
                        matches = false
                        break
                    end
                end
                if matches then
                    return true
                end
            end
        end
    end
    return false
end

local function expectRemoteCall(sandbox, remote, expectedArgs, message)
    expect(hasRemoteCall(sandbox, remote, expectedArgs), message or "沒有找到預期的 Remote 呼叫")
end

local function setReviveScenario(sandbox, scenario)
    local folder = sandbox.EnsurePlayersFolder()
    sandbox.ClearChildren(folder)

    if scenario.RemovePlayersFolder then
        folder.Parent = nil
        return
    end
    if scenario.MissingCharacter then
        return
    end

    local characterName = scenario.UseUserId and tostring(sandbox.LocalPlayer.UserId) or sandbox.LocalPlayer.Name
    local character = sandbox.NewObject("Model", characterName, folder)
    character.IsRealPlayer = true
    character.Attributes.State = scenario.State
    character.Attributes.Downed = scenario.Downed

    if not scenario.WithoutHumanoid then
        local humanoid = sandbox.NewObject("Humanoid", "Humanoid", character)
        humanoid.Health = scenario.Health or 100
        humanoid.HumanoidState = scenario.HumanoidState
    end
end

local function runReviveOnce(sandbox, exports, scenario)
    setReviveScenario(sandbox, scenario)
    sandbox.ClearRemoteCalls()
    sandbox.RunSpawn(4, 2)
end

local function trim(value)
    return value:match("^%s*(.-)%s*$")
end

local function collectStringVariables(source)
    local variables = {}
    for name, value in source:gmatch('local%s+([%a_][%w_]*)%s*=%s*"([^"\r\n]-)"') do
        variables[name] = value
    end
    return variables
end

local function resolveHttpExpression(expression, variables)
    local pieces = {}
    for part in (expression .. ".."):gmatch("(.-)%.%.") do
        part = trim(part)
        local literal = part:match('^"(.-)"$') or part:match("^'(.-)'$")
        if literal then
            table.insert(pieces, literal)
        elseif variables[part] then
            table.insert(pieces, variables[part])
        else
            return nil
        end
    end
    local url = table.concat(pieces)
    return url:match("^https?://") and url or nil
end

local function extractLoadstringUrls(source)
    local variables = collectStringVariables(source)
    local urls = {}
    for expression in source:gmatch('loadstring%s*%(%s*game%s*:%s*HttpGet%s*%((.-)%)%s*%)') do
        local url = resolveHttpExpression(expression, variables)
        if url then
            table.insert(urls, url)
        end
    end
    return urls
end

local function checkRemoteDependencies(mainSource)
    local queue = {}
    local queued = {}
    local fetched = 0

    for _, url in ipairs(extractLoadstringUrls(mainSource)) do
        if not queued[url] then
            queued[url] = true
            table.insert(queue, {Url = url, Depth = 1})
        end
    end

    local index = 1
    while index <= #queue and fetched < CONFIG.MaxRemoteScripts do
        local item = queue[index]
        index = index + 1
        fetched = fetched + 1

        test("外部腳本可下載且語法正確：" .. item.Url, function()
            local ok, body = pcall(function()
                return game:HttpGet(item.Url)
            end)
            expect(ok, "HttpGet 失敗：" .. tostring(body))
            expect(type(body) == "string" and body:find("%S"), "回傳內容為空")
            expect(not body:match("^%s*404%s*:"), "網址回傳 404")
            expect(not body:lower():match("^%s*<html") and not body:lower():match("^%s*<!doctype"), "網址回傳 HTML 而非 Luau")

            local chunk, compileError = REAL_LOADSTRING(body)
            expect(chunk ~= nil, "語法錯誤：" .. tostring(compileError))

            if item.Depth < CONFIG.MaxRemoteDepth then
                for _, nestedUrl in ipairs(extractLoadstringUrls(body)) do
                    if not queued[nestedUrl] then
                        queued[nestedUrl] = true
                        table.insert(queue, {Url = nestedUrl, Depth = item.Depth + 1})
                    end
                end
            end
        end)
    end

    if index <= #queue then
        fail("外部依賴檢查上限", string.format("仍有 %d 個網址未檢查，請提高 MaxRemoteScripts", #queue - index + 1))
    end
end

print("============================================================")
print("Evade 獨立功能測試（沙盒）")
print("原始檔：" .. CONFIG.SourcePath)
print("============================================================")

if type(readfile) ~= "function" then
    fail("環境檢查", "沒有 readfile，無法讀取 Evade.txt")
    return Suite
end
if type(REAL_LOADSTRING) ~= "function" then
    fail("環境檢查", "沒有 loadstring，無法建立記憶體測試沙盒")
    return Suite
end

local readOk, source = pcall(readfile, CONFIG.SourcePath)
if not readOk or type(source) ~= "string" then
    fail("讀取原始檔", tostring(source))
    return Suite
end
pass("讀取 Evade.txt，未修改原檔")

if source:sub(1, 3) == "\239\187\191" then
    source = source:sub(4)
end

local sandbox = createSandbox()
local prefix = [[
local __deps = ...
local game = __deps.game
local workspace = __deps.workspace
local Instance = __deps.Instance
local Enum = __deps.Enum
local UDim2 = __deps.UDim2
local UDim = __deps.UDim
local Color3 = __deps.Color3
local task = __deps.task
local print = __deps.print
local loadstring = __deps.loadstring
]]

local suffix = [[
return {
    getRemote = getRemote,
    fireSetPlayerMode = fireSetPlayerMode,
    fireVIPCommand = fireVIPCommand,
    simulateCombo = simulateCombo,
    IsTrulyVisible = IsTrulyVisible,
    IsFieldClean = IsFieldClean,
    TriggerMapChange = TriggerMapChange,
    TriggerMapScale = TriggerMapScale,
    GetState = function()
        return {
            CurrentRounds = currentRounds,
            WasMonsterPresent = wasMonsterPresent,
            IsAutoKeyEnabled = isAutoKeyEnabled,
            KeyText = KeyBtn.Text,
            CounterText = counterLabel.Text,
        }
    end,
    SetRoundState = function(rounds, monsterPresent)
        currentRounds = rounds
        wasMonsterPresent = monsterPresent
    end,
    SetAutoKey = function(enabled)
        isAutoKeyEnabled = enabled
    end,
    Refs = {
        KeyButton = KeyBtn,
        EvadeGui = ScreenGui,
        RoundGui = screenGui,
        CounterLabel = counterLabel,
    },
}
]]

local mainChunk, compileError = REAL_LOADSTRING(prefix .. "\n" .. source .. "\n" .. suffix)
if not mainChunk then
    fail("Evade.txt 語法編譯", tostring(compileError))
    return Suite
end
pass("Evade.txt 語法編譯成功")

local loadOk, exports = pcall(mainChunk, sandbox.Deps)
if not loadOk then
    fail("沙盒載入 Evade.txt", tostring(exports))
    return Suite
end
pass("Evade.txt 已在隔離沙盒完成頂層載入")

-- task.spawn 順序對應目前 Evade.txt：
-- 1 初始 SetPlayerMode、2 script.txt、3 specialround、4 復活、5 加速、6 回合計數。
test("啟動流程建立 6 個背景工作", function()
    equal(#sandbox.Spawned, 6, "task.spawn 數量")
end)

test("啟動 UI 與預設 G5 開關", function()
    local state = exports.GetState()
    equal(state.IsAutoKeyEnabled, true, "G5 預設狀態")
    equal(state.KeyText, "G5按鍵: 開啟on", "G5 初始文字")
    equal(exports.Refs.EvadeGui.ResetOnSpawn, false, "EvadeMergedGui.ResetOnSpawn")
    equal(exports.Refs.RoundGui.ResetOnSpawn, false, "RoundCounterGui.ResetOnSpawn")
end)

test("啟動 VIP 指令內容與順序可執行", function()
    expectRemoteCall(sandbox, sandbox.VIPCommand, {"AddMap", "ValleyViewMall"}, "缺少 AddMap")
    expectRemoteCall(sandbox, sandbox.VIPCommand, {"!map ValleyViewMall"}, "缺少初始 !map")
    expectRemoteCall(sandbox, sandbox.VIPCommand, {"!Gamemode Pro"}, "缺少 !Gamemode Pro")
end)

test("初始背景工作發送 SetPlayerMode(true)", function()
    sandbox.ClearRemoteCalls()
    sandbox.RunSpawn(1)
    expectRemoteCall(sandbox, sandbox.SetPlayerMode, {true}, "初始 SetPlayerMode 未正確呼叫")
end)

test("外部 script.txt 載入工作會執行", function()
    local before = #sandbox.ExecutedRemoteSources
    sandbox.RunSpawn(2)
    equal(#sandbox.ExecutedRemoteSources, before + 1, "script.txt 執行次數")
end)

test("getRemote 支援分類、根目錄備援與缺失回傳", function()
    equal(exports.getRemote("Session", "SetPlayerMode"), sandbox.SetPlayerMode, "分類 Remote")
    local rootRemote = sandbox.NewObject("RemoteEvent", "RootFallback", sandbox.Remotes)
    equal(exports.getRemote("Anything", "RootFallback"), rootRemote, "根目錄備援")
    equal(exports.getRemote("Session", "NotExists"), nil, "缺失 Remote 應回傳 nil")
end)

test("fireVIPCommand 保留多參數與型別", function()
    sandbox.ClearRemoteCalls()
    exports.fireVIPCommand("AddMap", "ValleyViewMall")
    expectRemoteCall(sandbox, sandbox.VIPCommand, {"AddMap", "ValleyViewMall"})
    sandbox.ClearRemoteCalls()
    exports.fireSetPlayerMode(false)
    expectRemoteCall(sandbox, sandbox.SetPlayerMode, {false})
end)

test("G5 按鈕可切換開關與文字", function()
    exports.SetAutoKey(true)
    local button = exports.Refs.KeyButton
    button.MouseButton1Click:Fire()
    equal(exports.GetState().IsAutoKeyEnabled, false, "第一次點擊後狀態")
    equal(exports.GetState().KeyText, "G5按鍵: 關閉off", "關閉文字")
    button.MouseButton1Click:Fire()
    equal(exports.GetState().IsAutoKeyEnabled, true, "第二次點擊後狀態")
    equal(exports.GetState().KeyText, "G5按鍵: 開啟on", "開啟文字")
end)

test("G5 組合鍵順序為 G down/up、5 down/up", function()
    exports.SetAutoKey(true)
    sandbox.ClearKeyEvents()
    sandbox.ResetWait()
    exports.simulateCombo()
    equal(#sandbox.KeyEvents, 4, "按鍵事件數量")
    equal(sandbox.KeyEvents[1].IsDown, true, "G down")
    equal(sandbox.KeyEvents[1].KeyCode, sandbox.Enum.KeyCode.G, "第一鍵為 G")
    equal(sandbox.KeyEvents[2].IsDown, false, "G up")
    equal(sandbox.KeyEvents[2].KeyCode, sandbox.Enum.KeyCode.G, "第二鍵為 G")
    equal(sandbox.KeyEvents[3].IsDown, true, "5 down")
    equal(sandbox.KeyEvents[3].KeyCode, sandbox.Enum.KeyCode.Five, "第三鍵為 5")
    equal(sandbox.KeyEvents[4].IsDown, false, "5 up")
    equal(sandbox.KeyEvents[4].KeyCode, sandbox.Enum.KeyCode.Five, "第四鍵為 5")
end)

test("G5 關閉時不發送按鍵", function()
    exports.SetAutoKey(false)
    sandbox.ClearKeyEvents()
    sandbox.ResetWait()
    exports.simulateCombo()
    equal(#sandbox.KeyEvents, 0, "關閉後仍發送按鍵")
    exports.SetAutoKey(true)
end)

test("CharacterAdded 會觸發 G5 組合鍵", function()
    exports.SetAutoKey(true)
    sandbox.ClearKeyEvents()
    sandbox.ResetWait()
    sandbox.LocalPlayer.CharacterAdded:Fire()
    equal(#sandbox.KeyEvents, 4, "重生後按鍵事件數量")
end)

test("specialround 循環每輪發送正確指令", function()
    sandbox.ClearRemoteCalls()
    sandbox.RunSpawn(3, 1)
    expectRemoteCall(sandbox, sandbox.VIPCommand, {"!specialround Plushie Hell"})
end)

test("IsTrulyVisible 檢查本身、父物件與 ScreenGui", function()
    local gui = sandbox.NewObject("ScreenGui", "VisibilityGui", nil)
    gui.Enabled = true
    local frame = sandbox.NewObject("Frame", "Frame", gui)
    local label = sandbox.NewObject("TextLabel", "Label", frame)
    expect(exports.IsTrulyVisible(label), "全部可見時應為 true")
    frame.Visible = false
    expect(not exports.IsTrulyVisible(label), "父物件隱藏時應為 false")
    frame.Visible = true
    gui.Enabled = false
    expect(not exports.IsTrulyVisible(label), "ScreenGui.Enabled=false 時應為 false")
    gui.Enabled = true
    label.Visible = false
    expect(not exports.IsTrulyVisible(label), "自身隱藏時應為 false")
end)

test("IsFieldClean 能區分空場、玩家與鬼", function()
    local folder = sandbox.SetMonsterPresent(false)
    expect(exports.IsFieldClean(), "空 Players 應視為無鬼")
    local playerCharacter = sandbox.NewObject("Model", "RealPlayer", folder)
    playerCharacter.IsRealPlayer = true
    expect(exports.IsFieldClean(), "只有玩家時應視為無鬼")
    sandbox.NewObject("Model", "Monster", folder)
    expect(not exports.IsFieldClean(), "有非玩家實體時應視為有鬼")
    folder.Parent = nil
    expect(not exports.IsFieldClean(), "Players 缺失時應回傳 false")
end)

test("復活：Players 資料夾不存在會發送 revive", function()
    runReviveOnce(sandbox, exports, {RemovePlayersFolder = true})
    expectRemoteCall(sandbox, sandbox.SetPlayerMode, {true})
    expect(sandbox.HasLog("revive"), "缺少 revive 記錄")
end)

test("復活：玩家不在場上會發送 revive", function()
    runReviveOnce(sandbox, exports, {MissingCharacter = true})
    expectRemoteCall(sandbox, sandbox.SetPlayerMode, {true})
end)

test("復活：活著且未倒地不應發送", function()
    runReviveOnce(sandbox, exports, {Health = 100})
    equal(#sandbox.RemoteCalls, 0, "活著時不應呼叫 Remote")
end)

test("復活：Health=0 會發送 respawn", function()
    runReviveOnce(sandbox, exports, {Health = 0})
    expectRemoteCall(sandbox, sandbox.SetPlayerMode, {true})
    expect(sandbox.HasLog("respawn"), "缺少 respawn 記錄")
end)

test("復活：HumanoidStateType.Dead 會發送", function()
    runReviveOnce(sandbox, exports, {
        Health = 100,
        HumanoidState = sandbox.Enum.HumanoidStateType.Dead,
    })
    expectRemoteCall(sandbox, sandbox.SetPlayerMode, {true})
end)

test("復活：Downed 屬性會發送", function()
    runReviveOnce(sandbox, exports, {Health = 100, Downed = true})
    expectRemoteCall(sandbox, sandbox.SetPlayerMode, {true})
end)

test("復活：State=Dead 會發送", function()
    runReviveOnce(sandbox, exports, {Health = 100, State = "Dead"})
    expectRemoteCall(sandbox, sandbox.SetPlayerMode, {true})
end)

test("復活：可用 UserId 找到角色", function()
    runReviveOnce(sandbox, exports, {Health = 0, UseUserId = true})
    expectRemoteCall(sandbox, sandbox.SetPlayerMode, {true})
end)

test("復活：沒有 Humanoid 且無異常屬性時不誤判", function()
    runReviveOnce(sandbox, exports, {WithoutHumanoid = true})
    equal(#sandbox.RemoteCalls, 0, "沒有死亡依據時不應呼叫")
end)

test("自動加速：無鬼且計時器可見時發送 !time 1", function()
    sandbox.SetMonsterPresent(false)
    sandbox.SetRoundTimerVisible(true)
    sandbox.ClearRemoteCalls()
    sandbox.RunSpawn(5, 4)
    expectRemoteCall(sandbox, sandbox.VIPCommand, {"!time 1"})
end)

test("自動加速：計時器隱藏時不發送", function()
    sandbox.SetMonsterPresent(false)
    sandbox.SetRoundTimerVisible(false)
    sandbox.ClearRemoteCalls()
    sandbox.RunSpawn(5, 1)
    equal(#sandbox.RemoteCalls, 0, "隱藏計時器仍觸發加速")
end)

test("自動加速：場上有鬼時不發送", function()
    sandbox.SetMonsterPresent(true)
    sandbox.SetRoundTimerVisible(true)
    sandbox.ClearRemoteCalls()
    sandbox.RunSpawn(5, 1)
    equal(#sandbox.RemoteCalls, 0, "有鬼時仍觸發加速")
end)

test("回合計數：鬼無到有會 +1 並觸發 mapscale 記錄", function()
    sandbox.SetMonsterPresent(true)
    exports.SetRoundState(0, false)
    sandbox.ClearRemoteCalls()
    sandbox.ClearLogs()
    sandbox.RunSpawn(6, 1)
    local state = exports.GetState()
    equal(state.CurrentRounds, 1, "第一回合計數")
    equal(state.WasMonsterPresent, true, "有鬼狀態應被記住")
    equal(state.CounterText, "目前累計回合: 1", "計數 UI")
    expect(sandbox.HasLog("mapscale 0.01"), "第 1 回合缺少 mapscale 記錄")
end)

test("回合計數：鬼持續存在不重複 +1", function()
    sandbox.SetMonsterPresent(true)
    exports.SetRoundState(1, true)
    sandbox.RunSpawn(6, 1)
    equal(exports.GetState().CurrentRounds, 1, "持續有鬼時計數不應改變")
end)

test("回合計數：鬼消失後狀態會歸零", function()
    sandbox.SetMonsterPresent(false)
    exports.SetRoundState(1, true)
    sandbox.RunSpawn(6, 1)
    equal(exports.GetState().CurrentRounds, 1, "無鬼時不應增加")
    equal(exports.GetState().WasMonsterPresent, false, "無鬼狀態應被記住")
end)

test("回合計數：再次出鬼可累計第 2 回合", function()
    sandbox.SetMonsterPresent(true)
    exports.SetRoundState(1, false)
    sandbox.RunSpawn(6, 1)
    equal(exports.GetState().CurrentRounds, 2, "第二回合計數")
end)

test("換圖：第 3 回合發送 !map ValleyViewMall", function()
    sandbox.SetMonsterPresent(true)
    exports.SetRoundState(2, false)
    sandbox.ClearRemoteCalls()
    sandbox.RunSpawn(6, 2)
    equal(exports.GetState().CurrentRounds, 3, "第三回合計數")
    expectRemoteCall(sandbox, sandbox.VIPCommand, {"!map ValleyViewMall"})
    equal(exports.GetState().CounterText, "目前累計回合: 3", "第三回合 UI")
end)

test("外部載入：5 個直接依賴都請求並執行於沙盒", function()
    local expected = {
        "https://raw.githubusercontent.com/E5alR9/E5s/refs/heads/main/script.txt",
        "https://raw.githubusercontent.com/E5alR9/E5s/refs/heads/main/V7L",
        "https://raw.githubusercontent.com/E5alR9/E5s/refs/heads/main/event",
        "https://raw.githubusercontent.com/E5alR9/E5s/refs/heads/main/LP",
        "https://raw.githubusercontent.com/E5alR9/E5s/refs/heads/main/timer",
    }

    for _, url in ipairs(expected) do
        local requested = false
        local executed = false
        for _, requestedUrl in ipairs(sandbox.HttpRequests) do
            if requestedUrl == url then
                requested = true
                break
            end
        end
        for _, code in ipairs(sandbox.ExecutedRemoteSources) do
            if string.find(code, url, 1, true) then
                executed = true
                break
            end
        end
        expect(requested, "沒有請求：" .. url)
        expect(executed, "沒有執行載入結果：" .. url)
    end
end)

if CONFIG.CheckRemoteScripts then
    print("\n--- 外部真實依賴檢查（只下載與編譯，不執行） ---")
    checkRemoteDependencies(source)
end

print("\n============================================================")
print(string.format("功能測試結果：%d 通過／%d 失敗", Suite.Passed, Suite.Failed))
if Suite.Failed == 0 then
    print("✅ 所有已列出的沙盒功能測試通過。")
else
    warn("❌ 有失敗項目，請依 [FAIL] 修正。")
end
print("限制：沙盒能驗證主程式邏輯與送出內容，不能保證正式伺服器接受指令。")
print("外部模組只驗證真實下載與語法；其內部遊戲行為仍需各自測試。")
print("原檔未修改，且沙盒測試沒有對正式 Remote 呼叫 FireServer。")

local storedGlobally = pcall(function()
    _G.EvadeFunctionalTestResults = Suite
end)
if storedGlobally then
    print("結果物件：_G.EvadeFunctionalTestResults")
end

return Suite
