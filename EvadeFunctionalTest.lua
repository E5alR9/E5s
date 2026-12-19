-- Evade Timer 完整路徑診斷工具
-- 只讀取目前遊戲狀態，不執行原腳本、不傳送 Remote、不修改任何遊戲功能。
-- 執行後會把完整報告複製到剪貼簿，直接貼上傳回即可。

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer

local function copyReport(report)
    local copier = nil
    if type(setclipboard) == "function" then
        copier = setclipboard
    elseif type(toclipboard) == "function" then
        copier = toclipboard
    end

    if copier then
        local ok, err = pcall(copier, report)
        if ok then
            print("============================================================")
            print("✅ Evade 完整路徑報告已複製到剪貼簿")
            print("報告字元數：" .. tostring(#report))
            print("請直接貼上傳回；若內容太長，可貼到記事本後上傳文字檔。")
            print("============================================================")
            return true
        end
        warn("❌ 剪貼簿複製失敗：" .. tostring(err))
    else
        warn("❌ 此執行器沒有 setclipboard 或 toclipboard")
    end

    warn("以下輸出完整報告，請手動複製：")
    print(report)
    return false
end

local okGui, PlayerGui = pcall(function()
    return LocalPlayer:WaitForChild("PlayerGui", 10)
end)
if not okGui or not PlayerGui then
    copyReport("找不到 LocalPlayer.PlayerGui：" .. tostring(PlayerGui))
    return
end

local lines = {}
local function add(text)
    table.insert(lines, tostring(text))
end

local function oneLine(value)
    return tostring(value):gsub("\r", "\\r"):gsub("\n", "\\n"):gsub("\t", "\\t")
end

local function isTextObject(object)
    return object:IsA("TextLabel") or object:IsA("TextButton") or object:IsA("TextBox")
end

local function getText(object)
    if not isTextObject(object) then
        return nil
    end
    local ok, text = pcall(function()
        return object.Text
    end)
    return ok and text or "<讀取失敗>"
end

local function getContentText(object)
    if not isTextObject(object) then
        return nil
    end
    local ok, text = pcall(function()
        return object.ContentText
    end)
    return ok and text or "<讀取失敗>"
end

local function isActuallyVisible(object)
    local current = object
    while current do
        if current:IsA("GuiObject") then
            if not current.Visible then
                return false
            end
        elseif current:IsA("ScreenGui") then
            return current.Enabled
        end
        current = current.Parent
    end
    return true
end

local function relevantPath(path)
    local lower = path:lower()
    return lower:find("timer", 1, true) ~= nil
        or lower:find("time", 1, true) ~= nil
        or lower:find("round", 1, true) ~= nil
        or lower:find("clock", 1, true) ~= nil
end

local function hasClockText(text)
    return type(text) == "string" and text:match("%d+%s*:%s*%d+") ~= nil
end

local function getValueText(object)
    if not object:IsA("ValueBase") then
        return nil
    end
    local ok, value = pcall(function()
        return object.Value
    end)
    return ok and oneLine(value) or "<讀取失敗>"
end

local function getAttributeText(object)
    local ok, attributes = pcall(function()
        return object:GetAttributes()
    end)
    if not ok or type(attributes) ~= "table" then
        return "{}"
    end
    local parts = {}
    for key, value in pairs(attributes) do
        table.insert(parts, tostring(key) .. "=" .. oneLine(value))
    end
    table.sort(parts)
    return "{" .. table.concat(parts, ", ") .. "}"
end

local function describeObject(object)
    local parts = {
        object:GetFullName(),
        "[" .. object.ClassName .. "]",
    }

    if object:IsA("ScreenGui") then
        table.insert(parts, "Enabled=" .. tostring(object.Enabled))
        table.insert(parts, "ResetOnSpawn=" .. tostring(object.ResetOnSpawn))
        table.insert(parts, "DisplayOrder=" .. tostring(object.DisplayOrder))
    elseif object:IsA("GuiObject") then
        table.insert(parts, "Visible=" .. tostring(object.Visible))
        table.insert(parts, "實際可見=" .. tostring(isActuallyVisible(object)))
    end

    local text = getText(object)
    if text ~= nil then
        table.insert(parts, "Text=" .. oneLine(text))
        table.insert(parts, "ContentText=" .. oneLine(getContentText(object)))
    end

    local value = getValueText(object)
    if value ~= nil then
        table.insert(parts, "Value=" .. value)
    end

    return table.concat(parts, "｜")
end

local function addVisibilityChain(object)
    local current = object
    local depth = 0
    while current and depth < 30 do
        if current:IsA("GuiObject") then
            add("    ↳ " .. current:GetFullName() .. "｜Visible=" .. tostring(current.Visible))
        elseif current:IsA("ScreenGui") then
            add("    ↳ " .. current:GetFullName() .. "｜Enabled=" .. tostring(current.Enabled))
        end
        current = current.Parent
        depth = depth + 1
    end
end

local allPlayerGuiObjects = {PlayerGui}
for _, object in ipairs(PlayerGui:GetDescendants()) do
    table.insert(allPlayerGuiObjects, object)
end
table.sort(allPlayerGuiObjects, function(a, b)
    return a:GetFullName() < b:GetFullName()
end)

add("=== Evade Timer 完整路徑診斷 ===")
add("時間：" .. os.date("%Y-%m-%d %H:%M:%S"))
add("PlaceId：" .. tostring(game.PlaceId))
add("PlayerGui：" .. PlayerGui:GetFullName())
add("PlayerGui 物件總數（含根本身）：" .. tostring(#allPlayerGuiObjects))
add("此工具只有讀取，沒有修改原腳本或遊戲物件。")

-- 先看 V2 目前實際選到了什麼；獨立執行時若不存在也會明確記錄。
add("\n=== V2 Timer 選擇器目前結果 ===")
if type(_G.EvadeGetVisibleRoundTimer) == "function" then
    local ok, selected = pcall(_G.EvadeGetVisibleRoundTimer)
    if ok and typeof(selected) == "Instance" then
        add("選中：" .. describeObject(selected))
    elseif ok then
        add("選中：無（回傳 nil）")
    else
        add("選擇器執行錯誤：" .. tostring(selected))
    end
else
    add("目前沒有 _G.EvadeGetVisibleRoundTimer；可能尚未在同一遊戲工作階段執行 V2")
end

-- 已知路徑逐段列出，確認究竟是在哪一層中斷。
add("\n=== 已知 Timer 路徑逐段檢查 ===")
local knownPaths = {
    {"GameHud", "Round", "RoundTimer", "IngameRoundTimer", "Timer"},
    {"GameHud", "Round", "RoundTimer", "RoundTimer", "Timer"},
    {"Game", "HUD", "Overlay", "RoundOverlay", "RoundTimer", "IngameRoundTimer", "Timer"},
    {"Menu", "Views", "Spectate", "Top", "RoundTimer", "Timer"},
    {"Menu", "IntermissionTimer", "RoundTimer", "Timer"},
}
for _, names in ipairs(knownPaths) do
    local current = PlayerGui
    add("路徑：PlayerGui." .. table.concat(names, "."))
    for _, name in ipairs(names) do
        current = current and current:FindFirstChild(name)
        if current then
            add("  [有] " .. describeObject(current))
        else
            add("  [無] " .. name .. "（此層開始不存在）")
            break
        end
    end
end

-- 將所有可能的 Timer、時間文字及 Round 相關物件放在報告前面，避免完整樹狀資料太長而漏看。
add("\n=== PlayerGui 所有 Timer／Time／Round／Clock 與分:秒候選 ===")
local candidateCount = 0
for _, object in ipairs(allPlayerGuiObjects) do
    if object ~= PlayerGui then
        local path = object:GetFullName()
        local text = getText(object)
        if relevantPath(path) or hasClockText(text) then
            candidateCount = candidateCount + 1
            add("\n候選 #" .. tostring(candidateCount))
            add(describeObject(object))
            add("Attributes=" .. getAttributeText(object))
            if object:IsA("GuiObject") or object:IsA("ScreenGui") then
                addVisibilityChain(object)
            end
        end
    end
end
add("\n候選總數：" .. tostring(candidateCount))

-- 完整列出 PlayerGui，不再只靠猜測的固定路徑。
add("\n=== PlayerGui 完整物件路徑（全部物件） ===")
for _, object in ipairs(allPlayerGuiObjects) do
    add(describeObject(object))
end

-- 尋找 UI 以外可直接讀取的時間資料，例如 NumberValue、StringValue、IntValue 或 Attributes。
add("\n=== UI 以外的 Timer／Time／Round／Clock 路徑 ===")
local externalRoots = {ReplicatedStorage, Workspace, LocalPlayer}
local externalCount = 0
for _, root in ipairs(externalRoots) do
    for _, object in ipairs(root:GetDescendants()) do
        if not object:IsDescendantOf(PlayerGui) then
            local path = object:GetFullName()
            if relevantPath(path) then
                externalCount = externalCount + 1
                add(describeObject(object) .. "｜Attributes=" .. getAttributeText(object))
            end
        end
    end
end
add("UI 以外候選總數：" .. tostring(externalCount))
add("\n=== 報告結束 ===")

local report = table.concat(lines, "\n")
copyReport(report)
