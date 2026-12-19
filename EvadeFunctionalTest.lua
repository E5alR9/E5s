-- EvadeClipboardDiagnostics.lua
-- 在 Roblox Evade 內執行；Timer 診斷建議在回合中執行。
-- 不讀寫任何電腦檔案，只收集遊戲物件資訊並複製到剪貼簿。

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui", 5)

local Lines = {}
local function add(text)
    table.insert(Lines, tostring(text or ""))
end

local function safeProperty(object, propertyName)
    local ok, value = pcall(function()
        return object[propertyName]
    end)
    if ok then
        return tostring(value)
    end
    return "<無法讀取>"
end

local function describe(object)
    if not object then
        return "nil"
    end

    local details = {
        object:GetFullName(),
        "[" .. object.ClassName .. "]",
    }

    if object:IsA("GuiObject") then
        table.insert(details, "Visible=" .. safeProperty(object, "Visible"))
    end
    if object:IsA("ScreenGui") then
        table.insert(details, "Enabled=" .. safeProperty(object, "Enabled"))
    end
    if object:IsA("TextLabel") or object:IsA("TextButton") or object:IsA("TextBox") then
        table.insert(details, "Text=" .. safeProperty(object, "Text"))
        table.insert(details, "ContentText=" .. safeProperty(object, "ContentText"))
    end
    return table.concat(details, " | ")
end

local function getPath(root, names)
    local current = root
    for _, name in ipairs(names) do
        if not current then
            return nil
        end
        current = current:FindFirstChild(name)
    end
    return current
end

local function dumpTree(root, maxDepth, maxLines)
    if not root then
        add("  <不存在>")
        return
    end

    local count = 0
    local function walk(object, depth)
        if count >= maxLines then
            return
        end

        add(string.rep("  ", depth + 1) .. "- " .. describe(object))
        count = count + 1
        if depth >= maxDepth then
            return
        end

        local children = object:GetChildren()
        table.sort(children, function(a, b)
            return a.Name:lower() < b.Name:lower()
        end)
        for _, child in ipairs(children) do
            walk(child, depth + 1)
        end
    end

    walk(root, 0)
    if count >= maxLines then
        add("  ...已達列出行數上限，其餘省略")
    end
end

local function dumpSearch(root, title, predicate, maxMatches)
    add(title)
    if not root then
        add("  <搜尋根物件不存在>")
        return
    end

    local matches = 0
    for _, object in ipairs(root:GetDescendants()) do
        if predicate(object) then
            matches = matches + 1
            if matches <= maxMatches then
                add("  " .. describe(object))
            end
        end
    end

    if matches == 0 then
        add("  <沒有符合的物件>")
    elseif matches > maxMatches then
        add(string.format("  ...共有 %d 個，只列出前 %d 個", matches, maxMatches))
    else
        add("  共 " .. matches .. " 個")
    end
end

local function checkExpectedPath(label, root, names)
    local object = getPath(root, names)
    add(label .. "：" .. (object and describe(object) or "不存在"))
    return object
end

add("=== Evade SetPlayerMode / Timer 遊戲診斷 ===")
add("PlaceId：" .. tostring(game.PlaceId))
add("PlaceVersion：" .. tostring(game.PlaceVersion))
add("")

add("=== 1. SetPlayerMode：原腳本預期路徑 ===")
checkExpectedPath("Remotes.Session.SetPlayerMode", ReplicatedStorage, {"Remotes", "Session", "SetPlayerMode"})
checkExpectedPath("Remotes.SetPlayerMode", ReplicatedStorage, {"Remotes", "SetPlayerMode"})
checkExpectedPath("Events.Session.SetPlayerMode", ReplicatedStorage, {"Events", "Session", "SetPlayerMode"})
checkExpectedPath("Events.SetPlayerMode", ReplicatedStorage, {"Events", "SetPlayerMode"})
add("")

dumpSearch(ReplicatedStorage, "=== 2. 全部名稱包含 mode / revive / respawn 的物件 ===", function(object)
    local name = object.Name:lower()
    return name:find("mode", 1, true)
        or name:find("revive", 1, true)
        or name:find("respawn", 1, true)
end, 100)
add("")

add("=== 3. ReplicatedStorage.Remotes 結構（深度 3） ===")
dumpTree(ReplicatedStorage:FindFirstChild("Remotes"), 3, 300)
add("")

add("=== 4. ReplicatedStorage.Events 結構（深度 3） ===")
dumpTree(ReplicatedStorage:FindFirstChild("Events"), 3, 300)
add("")

add("=== 5. Timer：原腳本預期路徑 ===")
checkExpectedPath("PlayerGui.Game", PlayerGui, {"Game"})
checkExpectedPath("Game.HUD", PlayerGui, {"Game", "HUD"})
checkExpectedPath("HUD.Overlay", PlayerGui, {"Game", "HUD", "Overlay"})
local roundOverlay = checkExpectedPath("Overlay.RoundOverlay", PlayerGui, {"Game", "HUD", "Overlay", "RoundOverlay"})
local roundTimer = checkExpectedPath("RoundOverlay.RoundTimer", PlayerGui, {"Game", "HUD", "Overlay", "RoundOverlay", "RoundTimer"})
checkExpectedPath("RoundTimer.IngameRoundTimer", PlayerGui, {"Game", "HUD", "Overlay", "RoundOverlay", "RoundTimer", "IngameRoundTimer"})
checkExpectedPath("IngameRoundTimer.Timer", PlayerGui, {"Game", "HUD", "Overlay", "RoundOverlay", "RoundTimer", "IngameRoundTimer", "Timer"})
checkExpectedPath("自訂 DisplayTimer", PlayerGui, {"CustomTimerGui", "DisplayTimer"})
add("")

add("=== 6. PlayerGui 直接子物件 ===")
dumpTree(PlayerGui, 0, 100)
add("")

add("=== 7. RoundOverlay 結構（深度 5） ===")
dumpTree(roundOverlay, 5, 250)
add("")

add("=== 8. RoundTimer 結構（深度 5） ===")
dumpTree(roundTimer, 5, 250)
add("")

dumpSearch(PlayerGui, "=== 9. PlayerGui 內名稱包含 timer 的物件 ===", function(object)
    return object.Name:lower():find("timer", 1, true) ~= nil
end, 120)
add("")

add("=== 10. 原 Timer 可見狀態的父物件鏈 ===")
if roundTimer then
    local current = roundTimer
    local depth = 0
    while current and depth < 20 do
        add("  " .. describe(current))
        current = current.Parent
        depth = depth + 1
    end
else
    add("  <RoundTimer 不存在，無法建立父物件鏈>")
end

local report = table.concat(Lines, "\n")
local copyToClipboard = setclipboard or toclipboard

if type(copyToClipboard) == "function" then
    local ok, err = pcall(copyToClipboard, report)
    if ok then
        print("============================================================")
        print("✅ SetPlayerMode／Timer 診斷已複製到剪貼簿")
        print("請直接用 Ctrl+V 貼上，把完整文字傳給我。")
        print("報告行數：" .. #Lines)
        print("============================================================")
    else
        warn("複製到剪貼簿失敗，以下輸出完整報告：" .. tostring(err))
        print(report)
    end
else
    warn("此執行器沒有 setclipboard／toclipboard，以下輸出完整報告，請手動複製：")
    print(report)
end

return report
