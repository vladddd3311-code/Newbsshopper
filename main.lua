local HopperData = {} -- Private storage keeps the chunk below the 200-local limit.
-- Autoexec and teleport startup can both enter this chunk for the same job.
do
    local prev = rawget(_G, "BSS_HOPPER_START")
    if type(prev) == "table" and prev.at and prev.job == game.JobId and os.clock() - prev.at < 20 then return end
    HopperData.start = {job=game.JobId, at=os.clock()}
    _G.BSS_HOPPER_START = HopperData.start
end
function HopperData.setRendering(enabled)
    enabled=enabled==true
    if HopperData.lastRendering==enabled then return end
    game:GetService("RunService"):Set3dRenderingEnabled(enabled)
    HopperData.lastRendering=enabled
end

--[[
═══════════════════════════════════════════════════════════════════════
  🐍 BSS HOPPER v1.3.89 Standby Solo Farm for Looter
═══════════════════════════════════════════════════════════════════════
  ЛКМ по змейке  → вкл / выкл
  ПКМ по змейке  → меню    |    F — меню    |    P — вкл/выкл
  Escape         → свернуть окно
  Настройки сохраняются в файл и переживают перезаход

  v1.3.18:
   • Перезапуск цикла фарма, если сбор токенов завершился, а росток ещё жив
   • Сброс старой точки маршрута при начале нового сбора
   • Ограничение патруля вокруг поля, если FlowerZones не найдены
v1.3.32:
   • Игнорирует Vicious вне Clover / Spider / Cactus / Mountain Top / Pepper
   • Не принимает цель, если поле нельзя уверенно определить
   • Сохраняет фильтр ложных моделей и временный noclip
v1.1:
   • Session Lock Bypass (ошибки 279 / 267 / disconnect)
   • Лутающий и Соло сами занимают улей и делают Honey
   • Сбор токенов с приоритетами встроен в оба режима
   • Ускорение x4 бега / x3 полёта
   • Автокопание Scooper/Shovel
   • Поиск свободного улья через HivePlatforms.PlayerRef и проверка назначения
   • Автоподлёт/поливалка/сбор токенов у спрута; активный бой с Vicious
═══════════════════════════════════════════════════════════════════════
]]

-- ══════════════════════════════════════════════════════════════════════
--  1. РАННИЙ СТОРОЖЕВОЙ ТАЙМЕР (WATCHDOG) ОТ ОШИБОК 279/267/DISCONNECT
-- ══════════════════════════════════════════════════════════════════════
local CoreGui = game:GetService("CoreGui")
local TeleportService = game:GetService("TeleportService")
local PlaceId = game.PlaceId > 0 and game.PlaceId or 1537690962

local Bypass = _G.ExtraHopBypass
if not Bypass then
    pcall(function()
        if isfile and isfile("session_bypass.lua") then
            Bypass = loadstring(readfile("session_bypass.lua"))()
        elseif isfile and isfile("Bss_hop/session_bypass.lua") then
            Bypass = loadstring(readfile("Bss_hop/session_bypass.lua"))()
        end
    end)
    if Bypass and Bypass.init then
        pcall(function() Bypass:init() end)
    end
    _G.ExtraHopBypass = Bypass
end

-- Внутренний bypass-слой: перехватываем ошибки телепорта до того,
-- как Roblox выкинет на экран "Disconnected".
local bypassActive = type(Bypass) == "table"

function bypassNotify()
    if bypassActive and Bypass.Notify then
        pcall(Bypass.Notify, Bypass)
    end
end

function bypassRecover(reason)
    if bypassActive and Bypass.Recover then
        pcall(Bypass.Recover, Bypass, reason)
    end
end

-- ──────────────────────────────────────────────────────────────────────
--  1.1 ЧИСТАЯ ПЕРСИСТЕНТНОСТЬ В ПАМЯТИ (QUEUE_ON_TELEPORT & BYPASS 267)
--  Скрипт остается заинжекченным при перезаходе БЕЗ участия autoexec!
-- ──────────────────────────────────────────────────────────────────────
local queueOnTeleport = (syn and syn.queue_on_teleport)
    or queue_on_teleport
    or (fluxus and fluxus.queue_on_teleport)
    or (identifyexecutor and queue_on_teleport)
    or queueonteleport

-- Читаем исходный код скрипта из файла (если доступен), чтобы передать его целиком в память экзекутора
local cachedScriptSource = nil
pcall(function()
    if isfile and readfile then
        local candidates = {
            "BSS_HOPPER_v1.3.33_hard_stop_toggle.lua",
            "BSS_HOPPER_v1.3.33_hard_stop_toggle (1).lua",
            "Hopper.lua",
            "bss_hopper.lua",
            "bss_hopper_autorun.lua",
            "Bss_hop/Hopper.lua",
            "Bss_hop/BSS_HOPPER_v1.3.33_hard_stop_toggle.lua",
            "BSS_HOPPER_v1.3.34_sprout_claim_loot_fix.lua"
        }
        for _, fname in ipairs(candidates) do
            if isfile(fname) then
                local ok, content = pcall(readfile, fname)
                if ok and content and #content > 5000 and string.find(content, "BSS_HOPPER", 1, true) then
                    cachedScriptSource = content
                    break
                end
            end
        end
    end
end)

local PERSIST_PAYLOAD = [==[
task.spawn(function()
    repeat task.wait(0.5) until game:IsLoaded()

    -- 1. Инициализация Session Lock Bypass Engine на новом сервере
    pcall(function()
        local Bypass = _G.ExtraHopBypass
        if not Bypass then
            if isfile and isfile("session_bypass.lua") then
                Bypass = loadstring(readfile("session_bypass.lua"))()
            elseif isfile and isfile("Bss_hop/session_bypass.lua") then
                Bypass = loadstring(readfile("Bss_hop/session_bypass.lua"))()
            end
            if Bypass and Bypass.init then pcall(function() Bypass:init() end) end
            _G.ExtraHopBypass = Bypass
        end
    end)

    -- 2. Автозапуск скрипта BSS Hopper прямо из памяти экзекутора
    local loaded = false
    if isfile and readfile then
        local candidates = {
            "BSS_HOPPER_v1.3.33_hard_stop_toggle.lua",
            "BSS_HOPPER_v1.3.33_hard_stop_toggle (1).lua",
            "Hopper.lua",
            "bss_hopper.lua",
            "bss_hopper_autorun.lua",
            "Bss_hop/Hopper.lua",
            "Bss_hop/BSS_HOPPER_v1.3.33_hard_stop_toggle.lua",
            "BSS_HOPPER_v1.3.34_sprout_claim_loot_fix.lua"
        }
        for _, fname in ipairs(candidates) do
            if isfile(fname) then
                local ok, code = pcall(readfile, fname)
                if ok and code and #code > 2000 and string.find(code, "BSS_HOPPER", 1, true) then
                    local fn, err = loadstring(code)
                    if fn then
                        task.spawn(fn)
                        loaded = true
                        break
                    end
                end
            end
        end
    end

    -- 3. Резервный вызов через Bypass Engine
    if not loaded then
        pcall(function()
            if _G.ExtraHopBypass and _G.ExtraHopBypass.Run then
                _G.ExtraHopBypass:Run()
            end
        end)
    end
end)
]==]

local saveNow, applySettings
local useSprinklerBuilder, collectTokensFor
local teleportSnapshot
local teleportArmed = false
local teleportQueueStatus = "Not armed"
local function resolveTeleportQueue()
    local env = _G
    pcall(function() if type(getgenv)=="function" then env=getgenv() end end)
    for _, scope in ipairs({env,_G}) do
        for _, key in ipairs({"queue_on_teleport","queueonteleport"}) do
            if type(scope[key])=="function" then return scope[key],key end
        end
        for _, key in ipairs({"syn","fluxus","executor"}) do
            local provider=scope[key]
            if type(provider)=="table" and type(provider.queue_on_teleport)=="function" then
                return provider.queue_on_teleport,key..".queue_on_teleport"
            end
        end
    end
    if type(queueOnTeleport)=="function" then return queueOnTeleport,"queue_on_teleport" end
end

function armTeleportPersistence()
    if not teleportSnapshot then return false end
    if saveNow then pcall(saveNow) end
    local okSnapshot,json=pcall(teleportSnapshot)
    if not okSnapshot then teleportQueueStatus="Config snapshot failed"; return false end
    local userId=game:GetService("Players").LocalPlayer.UserId
    local snapshotFile="bss_hopper_teleport_"..tostring(userId)..".json"
    if type(writefile)=="function" then pcall(writefile,snapshotFile,json) end
    if teleportArmed then return true end
    local enqueue, provider=resolveTeleportQueue()
    if not enqueue then
        teleportQueueStatus="Executor has no queue_on_teleport"
        warn("[BSS Hopper] "..teleportQueueStatus)
        return false
    end
    local payload=string.format([==[
task.spawn(function()
    if not game:IsLoaded() then game.Loaded:Wait() end
    local players=game:GetService("Players")
    local me=players.LocalPlayer or players.PlayerAdded:Wait()
    local marker=tostring(game.JobId)..":"..tostring(me.UserId)
    if _G.BSS_HOPPER_TELEPORT_BOOT==marker then return end
    _G.BSS_HOPPER_TELEPORT_BOOT=marker
    local json=%q
    if type(readfile)=="function" then
        local ok,value=pcall(readfile,%q)
        if ok and type(value)=="string" and #value>0 then json=value end
    end
    _G.BSS_HOPPER_PERSIST_CONFIG=json
    task.wait(3)
    for attempt=1,4 do
        local ok,source=pcall(function()
            return game:HttpGet("https://raw.githubusercontent.com/vladddd3311-code/Newbsshopper/main/main.lua?t="..os.time().."&retry="..attempt)
        end)
        if ok and type(source)=="string" and #source>1000 then
            local run,err=loadstring(source)
            if run then
                local started,problem=pcall(run)
                if started then return end
                warn("[BSS Hopper] Teleport startup: "..tostring(problem))
                break
            else warn("[BSS Hopper] Compile: "..tostring(err)) end
        end
        task.wait(attempt*2)
    end
    _G.BSS_HOPPER_TELEPORT_BOOT=nil
    warn("[BSS Hopper] Auto-start failed; manual execution required")
end)
]==],json,snapshotFile)
    local ok,err=pcall(enqueue,payload)
    teleportArmed=ok
    teleportQueueStatus=ok and ("Ready · "..provider) or ("Queue failed: "..tostring(err))
    if not ok then warn("[BSS Hopper] "..teleportQueueStatus) end
    return ok
end

-- Сразу вооружаем очередь телепорта в памяти экзекутора
armTeleportPersistence()

-- ══════════════════════════════════════════════════════════════════════
--  2. СТАНДАРТНЫЙ ЗАПУСК
-- ══════════════════════════════════════════════════════════════════════
local Players          = game:GetService("Players")
local HttpService      = game:GetService("HttpService")
local Workspace        = game:GetService("Workspace")
local TweenService     = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer

local STEP = 0
function trace(msg)
    STEP += 1
    print(string.format("[ШАГ %02d] %s", STEP, msg))
end
trace("Скрипт стартовал")

_G.BSS_FATAL = nil
function showFatal(msg)
    _G.BSS_FATAL = msg
    pcall(function()
        print("[ФАТАЛЬНО] " .. tostring(msg))
        local plr = game:GetService("Players").LocalPlayer
        local pg = plr:WaitForChild("PlayerGui")
        local old = pg:FindFirstChild("BssFatalGui")
        if old then old:Destroy() end
        local g = Instance.new("ScreenGui")
        g.Name = "BssFatalGui"; g.DisplayOrder = 9999999
        g.IgnoreGuiInset = true; g.Parent = pg
        local f = Instance.new("Frame")
        f.Size = UDim2.new(0, 560, 0, 150)
        f.Position = UDim2.new(0.5, -280, 0, 90)
        f.BackgroundColor3 = Color3.fromRGB(46, 18, 18)
        f.BorderSizePixel = 0; f.Active = true; f.Parent = g
        Instance.new("UICorner", f).CornerRadius = UDim.new(0, 12)
        local t = Instance.new("TextLabel", f)
        t.Size = UDim2.new(1, -24, 0, 24); t.Position = UDim2.new(0, 12, 0, 10)
        t.BackgroundTransparency = 1
        t.Text = "ОШИБКА ЗАПУСКА СКРИПТА"
        t.TextColor3 = Color3.fromRGB(255, 120, 120)
        t.Font = Enum.Font.GothamBold; t.TextSize = 14
        t.TextXAlignment = Enum.TextXAlignment.Left
        local d = Instance.new("TextLabel", f)
        d.Size = UDim2.new(1, -24, 1, -46); d.Position = UDim2.new(0, 12, 0, 38)
        d.BackgroundTransparency = 1; d.Text = tostring(msg)
        d.TextColor3 = Color3.fromRGB(230, 200, 200)
        d.Font = Enum.Font.Gotham; d.TextSize = 11
        d.TextWrapped = true; d.TextXAlignment = Enum.TextXAlignment.Left
        d.TextYAlignment = Enum.TextYAlignment.Top
    end)
end

-- ══════════════════════════════════════════════════════════════════════
--  КОНФИГУРАЦИЯ
-- ══════════════════════════════════════════════════════════════════════
local CONFIG = {
    MODE = "searcher",
    API_URL = "https://hopper-railway-production.up.railway.app",
    API_KEY = "REPLACE_WITH_YOUR_API_KEY",
    SELF_TAG = "searcher1",
    VICIOUS_CHANNEL_ID = "",
    VICIOUS_FIELD_FROM = 1, VICIOUS_FIELD_TO = 5,
    PUFFSHROOM_CHANNEL_ID = "1558633541577740318",
    CHECK_PUFFSHROOMS = true,
    PUFF_MIN_RARITY = "common",
    FIXED_LEVEL = "basic",
    MIN_RARITY = "basic",
    RED_HQ_ENABLED = false,
    SPROUT_FIELDS = {},
    ALLOWED_SPROUT_RARITIES = {
        basic = true,
        moon = true,
        rare = true,
        gummy = true,
        epic = true,
        legendary = true,
        supreme = true,
    },
    PLACE_ID = 1537690962,

    HOP_DELAY = 0.05, POLL_INTERVAL = 3, BROKEN_WAIT = 20,
    INITIAL_CHECK = 0.05, REPORT_DELAY = 0.2,
    CONNECT_TIMEOUT = 20, MAX_ATTEMPTS = 3, FAILED_TTL = 600,

    DEBUG_SPROUT = true, CHECK_VICIOUS = true, CHECK_SPROUTS = true,
    AUTO_START = true,

    WALK_SPEED_MULT = 5.625, FLY_SPEED = 100, JUMP_POWER = 60,

    BACKPACK_FILL_THRESHOLD = 0.95, HONEY_MAX_WAIT = 180,

    TOKEN_SCAN_INTERVAL = 0.14, TOKEN_PATROL_TIME = 20,
    FARM_REGION = "center", -- center / left / right
    ANTI_LAG = true,
    SUPER_OPTIMIZE = false,
    ATLAS_GRAPHICS = {},
    ATLAS_CONVERT = {},
    ATLAS_PRIORITY_TOKENS = {},
    ATLAS_PLANTERS = {},
    IGNORE_HONEY_TOKENS = false,
    CLOSE_ON_DISCONNECT = true,
    SWAP_ON_ERROR_256 = true,
    REQUIRE_SERVER_SYNC = false,
    FAST_RARE_TWEEN = false,
    ATLAS_IDLE_ENABLED = true,
    FAST_RARE_ITEMS = {},
    DISABLE_3D_RENDERING = false,
    AVOID_FRIENDS = true,
    ENABLE_AUTO_SPRINKLER = true, SPRINKLER_COUNT = 3,

    SPRINKLER_KEYWORD = "sprinkler", DIG_TOOL_KEYWORD = "scooper",
    ENABLE_AUTO_DIG = true,
    FALLBACK_FARM_FIELD = "None",
    IGNORE_TREAT_TOKENS = false,

    EMPTY_SLOT_KEYWORD = "claim hive", MY_HIVE_KEYWORD = "make honey",
    CLAIM_TIMEOUT = 8, CLAIM_APPROACH = 6, CLAIM_PROMPT_WAIT = 6,

    -- Bypass
    ENABLE_BYPASS = true, BYPASS_RETRY = 5,

    PUFF_MIN_LEVEL_COMMON=0, PUFF_MIN_LEVEL_RARE=0,
    PUFF_MIN_LEVEL_EPIC=0, PUFF_MIN_LEVEL_LEGENDARY=0, PUFF_MIN_LEVEL_MYTHIC=0,
    PUFF_MIN_LEVEL = 1,
    PUFF_MAX_LEVEL = 20,
    PUFF_AUTO_BOOST_EPIC = true,
    PUFF_SELECTED_BOOSTS = {
        ["Glitter"] = true,
        ["Red Extract"] = true,
        ["Blue Extract"] = true,
        ["Oil"] = true,
        ["Enzymes"] = true,
        ["Glue"] = true,
        ["Tropical Drink"] = true,
        ["Purple Potion"] = true,
        ["Super Smoothie"] = true,
    },
    CHECK_METEORS = true,
    CHECK_WINDY = true,
    WINDY_HOVER_HEIGHT = 32,
    AUTO_HARVEST_PLANTERS = true,
    SHOW_PLANTER_HUD = true,
    PLANTER_HUD_COLLAPSED = false,
    PLANTERS_CONFIG = {
        ["Paper Planter"] = { enabled = false, field = "Sunflower Field", percent = 100 },
        ["Plastic Planter"] = { enabled = false, field = "Dandelion Field", percent = 100 },
        ["Candy Planter"] = { enabled = false, field = "Stump Field", percent = 100 },
        ["Tacky Planter"] = { enabled = false, field = "Dandelion Field", percent = 100 },
        ["Pesticide Planter"] = { enabled = false, field = "Spider Field", percent = 100 },
        ["Red Clay Planter"] = { enabled = false, field = "Strawberry Field", percent = 100 },
        ["Blue Clay Planter"] = { enabled = false, field = "Pine Tree Forest", percent = 100 },
        ["Petal Planter"] = { enabled = false, field = "Coconut Field", percent = 100 },
        ["Hydroponic Planter"] = { enabled = false, field = "Pine Tree Forest", percent = 100 },
        ["Heat-Treated Planter"] = { enabled = false, field = "Pepper Patch", percent = 100 },
        ["Ticket Planter"] = { enabled = false, field = "Clover Field", percent = 100 },
        ["Sticker Planter"] = { enabled = false, field = "Dandelion Field", percent = 100 },
        ["Festive Planter"] = { enabled = false, field = "Mountain Top Field", percent = 100 },
        ["The Planter of Plenty"] = { enabled = false, field = "Pine Tree Forest", percent = 100 },
    },
    DISCORD_WEBHOOK_URL = "",
    TELEGRAM_BOT_TOKEN = "",
    TELEGRAM_CHAT_ID = "",
    SMOOTH_MOVEMENT = true,

    -- Burst-сбор, фильтрация серверов и кастомные приоритеты токенов
    BURST_LOOT_ENABLED = true,
    BURST_LOOT_TIME = 7,
    PREFER_LOW_PLAYERS = true,
    MAX_PLAYERS = 5,
    MIN_PLAYERS = 2,
    TOKEN_PRIORITIES = {},
    PERIODIC_REPORT_ENABLED = true,
    PERIODIC_REPORT_INTERVAL = 15,

    -- Potato Mode & Multi-Instance Performance (4 Searchers + 1 Looter)
    POTATO_MODE = false,
    TARGET_FPS = 60,
    AUTO_POTATO_ON_SEARCHER = false,

    -- Searcher Broadcast Mode: "Only You" (Local queue) vs "All" (Telegram + Discord + Railway API)
    SEARCHER_BROADCAST_MODE = "Only You",

    -- Telegram Remote Control & Ultra-Rare Alerts
    TELEGRAM_BOT_POLLING = true,
    ALERT_ULTRA_RARE_ITEMS = true,
}

HopperData.SAVE_FILE = "bss_hopper_config.json"
local uiState = { snakePos = nil, winPos = nil }
local lastMode = "searcher"

function packPosition(pos)
    if not pos then return nil end
    return { xScale=pos.X.Scale, xOffset=pos.X.Offset,
             yScale=pos.Y.Scale, yOffset=pos.Y.Offset }
end
function unpackPosition(pos)
    if type(pos) ~= "table" then return nil end
    local xs, xo = tonumber(pos.xScale), tonumber(pos.xOffset)
    local ys, yo = tonumber(pos.yScale), tonumber(pos.yOffset)
    if not xs or not xo or not ys or not yo then return nil end
    return UDim2.new(xs, xo, ys, yo)
end

-- ══════════════════════════════════════════════════════════════════════
--  ЗАЩИТА ОТ ДУБЛЕЙ
-- ══════════════════════════════════════════════════════════════════════
local Hopper, gui
local OLD = rawget(_G, "BSS_Hopper")
if type(OLD) == "table" and type(OLD.Destroy) == "function" then pcall(OLD.Destroy) end
OLD = nil

local MY_TOKEN = {}
_G.BSS_HOPPER_TOKEN = MY_TOKEN
local function alive() return rawget(_G, "BSS_HOPPER_TOKEN") == MY_TOKEN end

local myConns = {}
function trackConn(conn)
    if conn then
        if alive() then myConns[conn] = true else pcall(function() conn:Disconnect() end) end
    end
    return conn
end

function safeConnect(obj, signal, fn, name)
    local ok = pcall(function() trackConn(obj[signal]:Connect(fn)) end)
    if not ok and log then pcall(log, "TP", "Не удалось подписаться: " .. tostring(name or signal)) end
end

-- Hold primary mouse button while the hopper is enabled. This uses the executor's
-- input bridge when available; tool:Activate() remains the fallback for harvesting.
local leftMouseHeld = false
local isConvertingHoney = false
function setLeftMouseHeld(shouldHold)
    local vim
    pcall(function() vim = game:GetService("VirtualInputManager") end)
    local uis = game:GetService("UserInputService")
    local pos = Vector2.new(uis:GetMouseLocation().X, uis:GetMouseLocation().Y)
    if shouldHold and not leftMouseHeld then
        if vim then
            local ok = pcall(function() vim:SendMouseButtonEvent(pos.X, pos.Y, 0, true, game, 0) end)
            leftMouseHeld = ok
        end
        if not leftMouseHeld then
            local vu
            pcall(function() vu = game:GetService("VirtualUser") end)
            if vu then
                leftMouseHeld = pcall(function() vu:CaptureController(); vu:Button1Down(pos) end)
            end
        end
    elseif not shouldHold and leftMouseHeld then
        if vim then pcall(function() vim:SendMouseButtonEvent(pos.X, pos.Y, 0, false, game, 0) end) end
        local vu
        pcall(function() vu = game:GetService("VirtualUser") end)
        if vu then pcall(function() vu:Button1Up(pos) end) end
        leftMouseHeld = false
    end
end

function stopEverything()
    if not alive() then return end
    _G.BSS_HOPPER_TOKEN = nil
    if _G.BSS_HOPPER_START == HopperData.start then _G.BSS_HOPPER_START = nil end
    _G.BSS_Hopper = nil
    if stopFlightNow then pcall(stopFlightNow) end
    if cancelRareTween then pcall(cancelRareTween) end
    if restoreAtlasGraphics then pcall(restoreAtlasGraphics) end
    pcall(function() setLeftMouseHeld(false) end)
    if type(Hopper) == "table" and Hopper.Mode then
        pcall(function() Hopper.Mode:Stop() end)
    end
    for c in pairs(myConns) do pcall(function() c:Disconnect() end) end
    myConns = {}
    pcall(function() if gui then gui:Destroy() end end)
end

function log(tag, msg)
    print(string.format("[BSS Hopper][%s][%.1f] %s", tostring(tag), os.clock(), tostring(msg)))
end

-- Защита от 20-минутного AFK-кика Roblox (Anti-AFK)
pcall(function()
    trackConn(player.Idled:Connect(function()
        pcall(function()
            local vu = game:GetService("VirtualUser")
            if vu then
                vu:CaptureController()
                vu:ClickButton2(Vector2.zero)
            end
        end)
    end))
end)

-- ══════════════════════════════════════════════════════════════════════
--  СОХРАНЕНИЕ
-- ══════════════════════════════════════════════════════════════════════
local HAS_FS = (type(writefile) == "function") and (type(readfile) == "function")
local PERSIST_ENV = _G
pcall(function() if type(getgenv) == "function" then PERSIST_ENV = getgenv() end end)

HopperData.SAVED_KEYS = {
    "MODE","API_URL","API_KEY","SELF_TAG","VICIOUS_CHANNEL_ID","VICIOUS_FIELD_FROM","VICIOUS_FIELD_TO","FIXED_LEVEL","MIN_RARITY","RED_HQ_ENABLED","SPROUT_FIELDS","ALLOWED_SPROUT_RARITIES",
    "PLACE_ID","HOP_DELAY","POLL_INTERVAL","BROKEN_WAIT","INITIAL_CHECK",
    "REPORT_DELAY","CONNECT_TIMEOUT","MAX_ATTEMPTS","FAILED_TTL",
    "DEBUG_SPROUT","AUTO_START","CHECK_VICIOUS","CHECK_SPROUTS","CHECK_PUFFSHROOMS",
    "PUFFSHROOM_CHANNEL_ID","PUFF_MIN_RARITY","PUFF_MIN_LEVEL_COMMON","PUFF_MIN_LEVEL_RARE",
    "PUFF_MIN_LEVEL_EPIC","PUFF_MIN_LEVEL_LEGENDARY","PUFF_MIN_LEVEL_MYTHIC",
    "WALK_SPEED_MULT","FLY_SPEED","JUMP_POWER","BACKPACK_FILL_THRESHOLD","HONEY_MAX_WAIT",
    "TOKEN_SCAN_INTERVAL","TOKEN_PATROL_TIME","FARM_REGION","ANTI_LAG","SUPER_OPTIMIZE","DISABLE_3D_RENDERING","AVOID_FRIENDS","SPRINKLER_KEYWORD","DIG_TOOL_KEYWORD",
    "ENABLE_AUTO_SPRINKLER","SPRINKLER_COUNT","ATLAS_GRAPHICS","FAST_RARE_TWEEN","FAST_RARE_ITEMS","ATLAS_IDLE_ENABLED",
    "ENABLE_AUTO_DIG","FALLBACK_FARM_FIELD","IGNORE_TREAT_TOKENS","EMPTY_SLOT_KEYWORD","MY_HIVE_KEYWORD","CLAIM_TIMEOUT",
    "BURST_LOOT_ENABLED","BURST_LOOT_TIME","PREFER_LOW_PLAYERS","MAX_PLAYERS","MIN_PLAYERS","ATLAS_PRIORITY_TOKENS","ATLAS_PLANTERS","ATLAS_CONVERT","IGNORE_HONEY_TOKENS","CLOSE_ON_DISCONNECT","SWAP_ON_ERROR_256","REQUIRE_SERVER_SYNC",
    "CHECK_METEORS","CHECK_WINDY","WINDY_HOVER_HEIGHT","AUTO_HARVEST_PLANTERS","SHOW_PLANTER_HUD","PLANTER_HUD_COLLAPSED",
    "PLANTERS_CONFIG","PUFF_AUTO_BOOST_EPIC","PUFF_SELECTED_BOOSTS","PUFF_MIN_LEVEL","PUFF_MAX_LEVEL",
    "DISCORD_WEBHOOK_URL","TELEGRAM_BOT_TOKEN","TELEGRAM_CHAT_ID",
    "PERIODIC_REPORT_ENABLED","PERIODIC_REPORT_INTERVAL",
    "SEARCHER_DISABLE_3D","POTATO_MODE","TARGET_FPS","AUTO_POTATO_ON_SEARCHER","SEARCHER_BROADCAST_MODE","TELEGRAM_BOT_POLLING","ALERT_ULTRA_RARE_ITEMS",
}

teleportSnapshot = function()
    local data = {}
    for _, key in ipairs(HopperData.SAVED_KEYS) do data[key] = CONFIG[key] end
    data.LAST_ACTIVE_MODE = lastMode
    data.MODE = lastMode
    return HttpService:JSONEncode(data)
end

function applySavedData(data, source)
    if type(data) ~= "table" then return false end
    for _, key in ipairs(HopperData.SAVED_KEYS) do
        if data[key] ~= nil then CONFIG[key] = data[key] end
    end
    local savedMode = data.LAST_ACTIVE_MODE
    local valid = { searcher=true, looter=true, solo=true }
    if not valid[savedMode] then savedMode = data.MODE end
    if valid[savedMode] then lastMode = savedMode; CONFIG.MODE = savedMode end
    uiState.snakePos = unpackPosition(data.snakePos) or uiState.snakePos
    uiState.winPos = unpackPosition(data.winPos) or uiState.winPos
    if data.winOpen ~= nil then uiState.winOpen = (data.winOpen ~= false) end
    log("CFG", "Настройки загружены: " .. tostring(source))
    if applyAtlasGraphics then applyAtlasGraphics() end
    return true
end

function loadSaved()
    pcall(function()
        if _G.BSS_HOPPER_PERSIST_CONFIG and _G.BSS_HOPPER_PERSIST_CONFIG ~= "" then
            local okD, d = pcall(function() return HttpService:JSONDecode(_G.BSS_HOPPER_PERSIST_CONFIG) end)
            if okD and type(d) == "table" then
                applySavedData(d, "память телепорта queue_on_teleport")
            end
        end
    end)
    local envData
    pcall(function() envData = PERSIST_ENV.BSS_HOPPER_SAVED_CONFIG end)
    applySavedData(envData, "память executor")
    if not HAS_FS then return envData end
    local ok, content = pcall(readfile, HopperData.SAVE_FILE)
    if not ok or not content or content == "" then return envData end
    local ok2, data = pcall(function() return HttpService:JSONDecode(content) end)
    if not ok2 or type(data) ~= "table" then return envData end
    applySavedData(data, "файл " .. HopperData.SAVE_FILE)
    return data
end
loadSaved()

-- ══════════════════════════════════════════════════════════════════════
--  СИСТЕМА КОНФИГУРАЦИЙ И ПРИВЯЗКИ К НИКАМ (PROFILE / NICK-BIND ENGINE)
-- ══════════════════════════════════════════════════════════════════════
HopperData.CFG_PREFIX = "bss_hopper_cfg_"
HopperData.BIND_FILE = "bss_hopper_nick_binds.json"
HopperData.INDEX_FILE = "bss_hopper_cfg_list.json"
local currentActiveConfig = "default"
local nickBinds = {}
local syncGuiWithConfig = nil

local function loadNickBinds()
    if not HAS_FS then return {} end
    local ok, content = pcall(readfile, HopperData.BIND_FILE)
    if ok and content and content ~= "" then
        local okJ, data = pcall(function() return HttpService:JSONDecode(content) end)
        if okJ and type(data) == "table" then
            nickBinds = data
            return nickBinds
        end
    end
    nickBinds = {}
    return nickBinds
end

local function saveNickBinds()
    if not HAS_FS then return false end
    local ok, json = pcall(function() return HttpService:JSONEncode(nickBinds) end)
    if ok and json then
        return pcall(writefile, HopperData.BIND_FILE, json)
    end
    return false
end

local function getSavedConfigList()
    local list = {}
    local seen = {}
    local function add(name)
        if name and name ~= "" and not seen[name] then
            seen[name] = true
            table.insert(list, name)
        end
    end

    if HAS_FS then
        local ok, content = pcall(readfile, HopperData.INDEX_FILE)
        if ok and content and content ~= "" then
            local okJ, arr = pcall(function() return HttpService:JSONDecode(content) end)
            if okJ and type(arr) == "table" then
                for _, n in ipairs(arr) do add(tostring(n)) end
            end
        end
        if type(listfiles) == "function" then
            pcall(function()
                for _, file in ipairs(listfiles("")) do
                    local name = string.match(tostring(file), "bss_hopper_cfg_([%w_%-]+)%.json$")
                    if name then add(name) end
                end
            end)
        end
    end
    add("default")
    table.sort(list)
    return list
end

local function saveConfigList(list)
    if not HAS_FS then return end
    pcall(function()
        local json = HttpService:JSONEncode(list)
        writefile(HopperData.INDEX_FILE, json)
    end)
end

local function saveNamedConfig(cfgName)
    cfgName = string.gsub(tostring(cfgName or ""), "[^%w_%-]", "")
    if cfgName == "" then return false, "Введите корректное имя конфига!" end

    local data = {}
    for _, key in ipairs(HopperData.SAVED_KEYS) do data[key] = CONFIG[key] end
    local valid = { searcher=true, looter=true, solo=true }
    data.MODE = valid[lastMode] and lastMode or (valid[CONFIG.MODE] and CONFIG.MODE or "searcher")
    data.LAST_ACTIVE_MODE = data.MODE
    data.snakePos = packPosition(uiState.snakePos)
    data.winPos = packPosition(uiState.winPos)
    data.winOpen = uiState.winOpen ~= false
    data.CONFIG_NAME = cfgName

    if not HAS_FS then
        pcall(function() PERSIST_ENV["BSS_HOPPER_CFG_" .. cfgName] = data end)
        currentActiveConfig = cfgName
        return true, "Конфиг '" .. cfgName .. "' сохранен в память!"
    end

    local encoded, json = pcall(function() return HttpService:JSONEncode(data) end)
    if not encoded then return false, "Ошибка кодирования JSON" end

    local ok = pcall(writefile, HopperData.CFG_PREFIX .. cfgName .. ".json", json)
    if not ok then return false, "Ошибка записи файла" end

    local list = getSavedConfigList()
    local found = false
    for _, n in ipairs(list) do if n == cfgName then found = true; break end end
    if not found then table.insert(list, cfgName); saveConfigList(list) end

    currentActiveConfig = cfgName
    log("CFG", "Конфиг '" .. cfgName .. "' успешно сохранен на диск!")
    return true, "Конфиг '" .. cfgName .. "' успешно сохранен!"
end

local function loadNamedConfig(cfgName)
    cfgName = string.gsub(tostring(cfgName or ""), "[^%w_%-]", "")
    if cfgName == "" then return false, "Не указано имя конфига" end

    local data = nil
    if HAS_FS then
        local ok, content = pcall(readfile, HopperData.CFG_PREFIX .. cfgName .. ".json")
        if ok and content and content ~= "" then
            local okJ, decoded = pcall(function() return HttpService:JSONDecode(content) end)
            if okJ and type(decoded) == "table" then
                data = decoded
            end
        end
    end

    if not data then
        pcall(function()
            local envData = PERSIST_ENV["BSS_HOPPER_CFG_" .. cfgName]
            if type(envData) == "table" then data = envData end
        end)
    end

    if not data then
        return false, "Конфиг '" .. cfgName .. "' не найден!"
    end

    applySavedData(data, "профиль " .. cfgName)
    currentActiveConfig = cfgName
    if syncGuiWithConfig then pcall(syncGuiWithConfig) end
    if refresh then pcall(refresh) end
    log("CFG", "Конфиг '" .. cfgName .. "' успешно загружен и применен!")
    return true, "Конфиг '" .. cfgName .. "' успешно загружен!"
end

local function deleteNamedConfig(cfgName)
    cfgName = string.gsub(tostring(cfgName or ""), "[^%w_%-]", "")
    if cfgName == "" or cfgName == "default" then return false, "Нельзя удалить стандартный конфиг" end

    if HAS_FS and type(delfile) == "function" then
        pcall(delfile, HopperData.CFG_PREFIX .. cfgName .. ".json")
    end

    local list = getSavedConfigList()
    local newList = {}
    for _, n in ipairs(list) do
        if n ~= cfgName then table.insert(newList, n) end
    end
    saveConfigList(newList)

    log("CFG", "Конфиг '" .. cfgName .. "' удален")
    return true, "Конфиг '" .. cfgName .. "' удален"
end

local function bindNickToConfig(nick, cfgName)
    nick = string.gsub(tostring(nick or ""), "^%s*(.-)%s*$", "%1")
    cfgName = string.gsub(tostring(cfgName or ""), "[^%w_%-]", "")
    if nick == "" then return false, "Введите никнейм!" end
    if cfgName == "" then return false, "Введите имя конфига!" end

    loadNickBinds()
    nickBinds[string.lower(nick)] = cfgName
    saveNickBinds()
    log("CFG", string.format("Привязка сохранена: ник '%s' -> конфиг '%s'", nick, cfgName))
    return true, string.format("Ник '%s' привязан к конфигу '%s'!", nick, cfgName)
end

local function unbindNick(nick)
    nick = string.gsub(tostring(nick or ""), "^%s*(.-)%s*$", "%1")
    loadNickBinds()
    nickBinds[string.lower(nick)] = nil
    saveNickBinds()
    return true, "Привязка для ника '" .. nick .. "' удалена"
end

local function checkAutoLoadNickConfig()
    loadNickBinds()
    local myName = player and player.Name
    local myDisplay = player and player.DisplayName
    local targetCfg = (myName and nickBinds[string.lower(myName)])
                   or (myDisplay and nickBinds[string.lower(myDisplay)])
                   or (myName and nickBinds[myName])
    if targetCfg and targetCfg ~= "" then
        log("CFG", string.format("🎯 Найден привязанный конфиг '%s' для игрока '%s' (%s)! Авто-загрузка...", targetCfg, tostring(myName), tostring(myDisplay)))
        local ok, msg = loadNamedConfig(targetCfg)
        if ok then
            currentActiveConfig = targetCfg
        end
        return targetCfg
    end
    return nil
end

-- Авто-загрузка конфига по нику при инжекте
checkAutoLoadNickConfig()
-- The live pre-teleport snapshot takes precedence over an older saved profile.
pcall(function()
    local snapshot=rawget(_G,"BSS_HOPPER_PERSIST_CONFIG")
    if type(snapshot)=="string" and #snapshot>0 then
        applySavedData(HttpService:JSONDecode(snapshot),"teleport snapshot")
        _G.BSS_HOPPER_PERSIST_CONFIG=nil
    end
end)

-- ══════════════════════════════════════════════════════════════════════
--  СВЕРХ-ОПТИМИЗАЦИЯ (FPS BOOSTER & ОЧИСТКА ПАМЯТИ)
-- ══════════════════════════════════════════════════════════════════════
function applySuperOptimization(enabled)
    CONFIG.SUPER_OPTIMIZE = (enabled == true)
    pcall(function()
        local Lighting = game:GetService("Lighting")
        local Terrain = Workspace:FindFirstChildOfClass("Terrain")

        if CONFIG.SUPER_OPTIMIZE then
            Lighting.GlobalShadows = false
            Lighting.FogEnd = 9e9
            Lighting.Brightness = 1
            for _, effect in ipairs(Lighting:GetChildren()) do
                if effect:IsA("PostEffect") or effect:IsA("BloomEffect") or effect:IsA("BlurEffect")
                    or effect:IsA("ColorCorrectionEffect") or effect:IsA("DepthOfFieldEffect")
                    or effect:IsA("SunRaysEffect") then
                    effect.Enabled = false
                end
            end
            if Terrain then
                Terrain.WaterWaveSize = 0
                Terrain.WaterWaveSpeed = 0
                Terrain.WaterReflectance = 0
                Terrain.WaterTransparency = 1
                pcall(function() Terrain.Decoration = false end)
            end
            for i, obj in ipairs(Workspace:GetDescendants()) do
                if i % 256 == 0 then
                    task.wait()
                    if not alive() or not CONFIG.SUPER_OPTIMIZE then return end
                end
                if obj:IsA("ParticleEmitter") or obj:IsA("Smoke") or obj:IsA("Fire")
                    or obj:IsA("Sparkles") or obj:IsA("Trail") or obj:IsA("Beam") then
                    obj.Enabled = false
                elseif obj:IsA("Highlight") then
                    obj.Enabled = false
                elseif obj:IsA("BasePart") then
                    obj.CastShadow = false
                end
            end
            pcall(function() settings().Network.IncomingReplicationLag = 0 end)
            if type(setfpscap) == "function" then
                pcall(setfpscap, math.clamp(tonumber(CONFIG.TARGET_FPS) or 30,15,60))
            end

            log("Оптимизация", "⚡ Ультра-оптимизация включена: тени, частицы и тяжелые эффекты отключены, FPS ограничен для снижения нагрузки!")
        else
            Lighting.GlobalShadows = true
            if Terrain then
                pcall(function() Terrain.Decoration = true end)
            end
            log("Оптимизация", "Оптимизация отключена: возвращена стандартная графика")
        end
    end)
end

-- Оптимизация графики клиента. Не удаляет игровые объекты/токены и не меняет логику фарма.
function applyAntiLag(enabled)
    CONFIG.ANTI_LAG = enabled == true
    pcall(function()
        local Lighting = game:GetService("Lighting")
        if CONFIG.ANTI_LAG then
            Lighting.GlobalShadows = false
            Lighting.FogEnd = 100000
            for _, effect in ipairs(Lighting:GetChildren()) do
                if effect:IsA("BloomEffect") or effect:IsA("BlurEffect")
                    or effect:IsA("ColorCorrectionEffect") or effect:IsA("DepthOfFieldEffect")
                    or effect:IsA("SunRaysEffect") then
                    effect.Enabled = false
                end
            end
            local terrain = Workspace:FindFirstChildOfClass("Terrain")
            if terrain then
                terrain.WaterWaveSize = 0
                terrain.WaterWaveSpeed = 0
                terrain.WaterReflectance = 0
                terrain.WaterTransparency = 1
            end
        else
            -- При выключении возвращаем базовую графику
            Lighting.GlobalShadows = true
        end
    end)
end
if CONFIG.ANTI_LAG then applyAntiLag(true) end
if CONFIG.SUPER_OPTIMIZE then applySuperOptimization(true) end

local potatoBlackoutGui = nil
-- Atlas-style visual controls. Keep world instances available to Hopper scanners.
do
    local originals = setmetatable({}, {__mode="k"})
    local pending = setmetatable({}, {__mode="k"})
    local requested, stopped, active = false, false, false
    local function disabledIf(condition)
        if condition then return false end
        return nil
    end
    local lighting = game:GetService("Lighting")
    local function property(obj, key, value)
        pcall(function()
            local saved = originals[obj]
            if value ~= nil then
                if not saved then saved = {}; originals[obj] = saved end
                if saved[key] == nil then saved[key] = obj[key] end
                if obj[key] ~= value then obj[key] = value end
            elseif saved and saved[key] ~= nil then
                obj[key] = saved[key]; saved[key] = nil
            end
        end)
    end
    local decoNames = {FieldDecos=true, Decorations=true, HiveDeco=true,
        Amulets=true, ["Shell Amulets"]=true, ["Stickbug Amulets"]=true,
        BallArrowFolder=true, Leaderboards=true, Faces=true}
    local function categories(obj)
        local flags = {}
        local ancestor = obj
        for _ = 1, 18 do
            if not ancestor or ancestor == Workspace or ancestor == game then break end
            local name = ancestor.Name
            local low = string.lower(name)
            if name == "Collectibles" then flags.tokens = true end
            if string.find(low,"duped",1,true) then flags.dupedtokens = true end
            if name == "Bees" then flags.bees = true end
            if name == "Flowers" then flags.flowers = true end
            if name == "FieldBalloons" then flags.balloons = true end
            if decoNames[name] then flags.decorations = true end
            if string.find(low,"precis",1,true) or string.find(low,"targetpractice",1,true) then flags.precise = true end
            if string.find(low,"mark",1,true) or name == "Stations" then flags.stations = true end
            if ancestor:IsA("Model") then
                local owner = Players:GetPlayerFromCharacter(ancestor)
                if owner and owner ~= player then flags.players = true end
            end
            ancestor = ancestor.Parent
        end
        return flags
    end
    local function update(obj)
        if stopped or not obj.Parent then return end
        if not active and not originals[obj] then return end
        local cfg = type(CONFIG.ATLAS_GRAPHICS)=="table" and CONFIG.ATLAS_GRAPHICS or {}
        local flags = categories(obj)
        local hidden = false
        for key in pairs(flags) do if cfg[key] then hidden = true; break end end
        if obj:IsA("BasePart") then
            property(obj,"LocalTransparencyModifier",hidden and 1 or nil)
            property(obj,"CastShadow",disabledIf(cfg.main))
            -- Preserve token materials/textures used by rarity and token detectors.
            if not flags.tokens and not flags.dupedtokens then
                property(obj,"Material",cfg.textures and Enum.Material.Plastic or nil)
                property(obj,"Reflectance",cfg.textures and 0 or nil)
            end
        elseif obj:IsA("Decal") or obj:IsA("Texture") then
            property(obj,"Transparency",(hidden or (cfg.textures and not flags.tokens and not flags.dupedtokens)) and 1 or nil)
        elseif obj:IsA("ParticleEmitter") or obj:IsA("Trail") or obj:IsA("Beam")
            or obj:IsA("Smoke") or obj:IsA("Fire") or obj:IsA("Sparkles") then
            property(obj,"Enabled",disabledIf(hidden or cfg.particles))
        elseif obj:IsA("BillboardGui") or obj:IsA("SurfaceGui") then
            property(obj,"Enabled",disabledIf(hidden))
        elseif obj:IsA("PostEffect") then
            property(obj,"Enabled",disabledIf(cfg.main))
        end
        if obj:IsA("ScreenGui") and obj.Name == "ScreenGui" and obj.Parent == player:FindFirstChild("PlayerGui") then
            property(obj,"Enabled",disabledIf(cfg.bssui))
        end
    end
    function applyAtlasGraphics()
        if not stopped then requested = true end
    end
    function restoreAtlasGraphics()
        stopped = true
        for obj, values in pairs(originals) do
            for key, value in pairs(values) do pcall(function() obj[key]=value end) end
        end
        table.clear(originals)
    end
    trackConn(Workspace.DescendantAdded:Connect(function(obj) if active then pending[obj]=true end end))
    trackConn(lighting.DescendantAdded:Connect(function(obj) if active then pending[obj]=true end end))
    local pg = player:WaitForChild("PlayerGui")
    trackConn(pg.ChildAdded:Connect(function(obj) if active then pending[obj]=true end end))
    task.spawn(function()
        while alive() and not stopped do
            if requested then
                requested = false
                local cfg = type(CONFIG.ATLAS_GRAPHICS)=="table" and CONFIG.ATLAS_GRAPHICS or {}
                active=false
                for _, value in pairs(cfg) do if value == true then active=true; break end end
                property(lighting,"GlobalShadows",disabledIf(cfg.main))
                property(lighting,"FogEnd",cfg.main and 100000 or nil)
                local terrain = Workspace:FindFirstChildOfClass("Terrain")
                if terrain then
                    for _, key in ipairs({"WaterWaveSize","WaterWaveSpeed","WaterReflectance"}) do
                        property(terrain,key,cfg.main and 0 or nil)
                    end
                end
                if not active then
                    for obj in pairs(originals) do
                        if obj.Parent then
                            for key,value in pairs(originals[obj]) do pcall(function() obj[key]=value end) end
                        end
                    end
                    table.clear(originals)
                    table.clear(pending)
                    continue
                end
                local objects = Workspace:GetDescendants()
                for _, obj in ipairs(lighting:GetDescendants()) do objects[#objects+1]=obj end
                for _, obj in ipairs(pg:GetChildren()) do objects[#objects+1]=obj end
                for i,obj in ipairs(objects) do
                    if stopped or not alive() then break end
                    update(obj)
                    if i % 96 == 0 then task.wait() end
                end
            end
            local count = 0
            for obj in pairs(pending) do
                pending[obj]=nil; update(obj); count+=1
                if count % 96==0 then task.wait() end
                if stopped or not alive() then break end
            end
            task.wait(0.25)
        end
    end)
    applyAtlasGraphics()
end
function applyPotatoMode(enabled)
    CONFIG.POTATO_MODE = (enabled == true)
    CONFIG.DISABLE_3D_RENDERING = (enabled == true)

    -- 1. Безопасный черный оверлей (Blackout): 0% нагрузка на видеокарту БЕЗ краша DirectX!
    pcall(function()
        local coreGui = game:GetService("CoreGui")
        local pGui = player and player:FindFirstChild("PlayerGui")
        local parentTarget = coreGui or pGui
        if enabled then
            if not potatoBlackoutGui or not potatoBlackoutGui.Parent then
                potatoBlackoutGui = Instance.new("ScreenGui")
                potatoBlackoutGui.Name = "BSS_PotatoBlackout"
                potatoBlackoutGui.DisplayOrder = 1
                potatoBlackoutGui.IgnoreGuiInset = true
                potatoBlackoutGui.ResetOnSpawn = false

                local bg = Instance.new("Frame")
                bg.Size = UDim2.new(1, 0, 1, 0)
                bg.BackgroundColor3 = Color3.new(0, 0, 0)
                bg.BorderSizePixel = 0
                bg.ZIndex = 1
                bg.Parent = potatoBlackoutGui

                local lbl = Instance.new("TextLabel")
                lbl.Size = UDim2.new(1, 0, 0, 35)
                lbl.Position = UDim2.new(0, 0, 0, 8)
                lbl.BackgroundTransparency = 1
                lbl.Text = "🥔 POTATO MODE ACTIVE (ZERO GPU LOAD)"
                lbl.TextColor3 = Color3.fromRGB(0, 245, 160)
                lbl.Font = Enum.Font.GothamBold
                lbl.TextSize = 13
                lbl.ZIndex = 2
                lbl.Parent = bg

                pcall(function() potatoBlackoutGui.Parent = parentTarget end)
            end
        else
            if potatoBlackoutGui then
                pcall(function() potatoBlackoutGui:Destroy() end)
                potatoBlackoutGui = nil
            end
        end
    end)

    -- 2. Ограничение FPS (15 FPS экономит 80% ресурсов процессора и видеокарты)
    pcall(function()
        if type(setfpscap) == "function" then
            if enabled then
                local fps = tonumber(CONFIG.TARGET_FPS) or 15
                setfpscap(fps)
            else
                setfpscap(60)
            end
        end
    end)

    -- 3. Отключение теней и тумана
    pcall(function()
        local Lighting = game:GetService("Lighting")
        if enabled then
            Lighting.GlobalShadows = false
            Lighting.FogEnd = 100000
        else
            Lighting.GlobalShadows = true
        end
    end)

    -- 4. Управление 3D рендерингом (при выключении всегда возвращаем true)
    pcall(function()
        local rs = game:GetService("RunService")
        if not enabled then
            HopperData.setRendering(true)
        end
    end)

end

function apply3dRendering(disabled)
    applyPotatoMode(disabled == true)
end
if CONFIG.POTATO_MODE or CONFIG.DISABLE_3D_RENDERING then applyPotatoMode(true) end

saveNow = function()
    local data = {}
    for _, key in ipairs(HopperData.SAVED_KEYS) do data[key] = CONFIG[key] end
    local valid = { searcher=true, looter=true, solo=true }
    data.MODE = valid[lastMode] and lastMode or (valid[CONFIG.MODE] and CONFIG.MODE or "searcher")
    data.LAST_ACTIVE_MODE = data.MODE
    data.snakePos = packPosition(uiState.snakePos)
    data.winPos = packPosition(uiState.winPos)
    data.winOpen = uiState.winOpen ~= false
    local cacheOk = pcall(function() PERSIST_ENV.BSS_HOPPER_SAVED_CONFIG = data end)
    if not HAS_FS then return cacheOk end
    local encoded, json = pcall(function() return HttpService:JSONEncode(data) end)
    if not encoded then return false end
    return pcall(writefile, HopperData.SAVE_FILE, json)
end
function flushSettings()
    if applySettings then pcall(applySettings) end
    if saveNow then pcall(saveNow) end
end

-- Периодически фиксируем конфигурацию на диск, чтобы переживала телепорт/перезаход.
task.spawn(function()
    while alive() do
        task.wait(15)
        if alive() then pcall(saveNow) end
    end
end)

-- ══════════════════════════════════════════════════════════════════════
--  ПОИСК СПРУТА / МИРА
-- ══════════════════════════════════════════════════════════════════════
local sproutFolders = {}
local freshSprout = nil
local isSprout

function addFolder(path)
    local node = Workspace
    for piece in path:gmatch("[^%.]+") do
        node = node:FindFirstChild(piece)
        if not node then return false end
    end
    if node:IsA("Folder") or node:IsA("Model") then
        for _, existing in ipairs(sproutFolders) do
            if existing == node then return false end
        end
        table.insert(sproutFolders, node)
        pcall(function()
            trackConn(node.DescendantAdded:Connect(function(child)
                if alive() and isSprout(child) then freshSprout = child end
            end))
        end)
        return true
    end
    return false
end

isSprout = function(obj)
    if not obj then return false end
    if obj:IsA("Folder") or obj:IsA("Workspace") then return false end
    local ok, name, parent, isPart, isModel = pcall(function()
        return obj.Name, obj.Parent, obj:IsA("BasePart"), obj:IsA("Model")
    end)
    if not ok or type(name) ~= "string" or not parent then return false end

    local n = string.lower(name)
    if n == "sprouts" or n == "folder2" or n == "happenings" then return false end

    -- Строго отсекаем любые плантеры (Pesticide Planter, Paper Planter и т.д.)
    local cur = obj
    while cur and cur ~= Workspace do
        local cn = string.lower(cur.Name or "")
        if string.find(cn, "planter", 1, true) then return false end
        cur = cur.Parent
    end

    -- Проверяем, находится ли объект внутри папки Sprouts
    local inSproutsFolder = false
    cur = parent
    while cur and cur ~= Workspace do
        local pn = string.lower(cur.Name or "")
        if pn == "sprouts" or pn == "folder2" then
            inSproutsFolder = true
            break
        end
        cur = cur.Parent
    end

    if not inSproutsFolder then
        local hasSproutName = string.find(n, "sprout", 1, true) ~= nil
        if not hasSproutName then
            local okAttr, isSproutAttr = pcall(function()
                return obj:GetAttribute("Sprout") or obj:GetAttribute("Rarity") or obj:GetAttribute("SproutType")
            end)
            if not (okAttr and isSproutAttr) then return false end
        end
    end

    if isPart then return true end
    if isModel then
        local okParts, descendants = pcall(function() return obj:GetDescendants() end)
        if not okParts then return true end
        for _, d in ipairs(descendants) do
            if d:IsA("BasePart") then return true end
        end
        return false
    end
    return false
end

local watchedFolders = {}
function watchFolders()
    for _, p in ipairs({ "Particles.Folder2", "Happenings.Sprouts", "Sprouts" }) do
        addFolder(p)
    end
    for _, folder in ipairs(sproutFolders) do
        if not watchedFolders[folder] then
            watchedFolders[folder] = true
            pcall(function()
                trackConn(folder.ChildAdded:Connect(function(child)
                    if not alive() then return end
                    if isSprout(child) then freshSprout = child end
                end))
            end)
        end
    end
end
watchFolders()
task.spawn(function()
    for _ = 1, 30 do
        if not alive() then return end
        task.wait(2)
        if #sproutFolders < 3 then watchFolders() end
    end
end)

function findSprout()
    if freshSprout then
        if freshSprout.Parent and isSprout(freshSprout) then return freshSprout end
        freshSprout = nil
    end
    for _, folder in ipairs(sproutFolders) do
        local ok, descendants = pcall(function() return folder:GetDescendants() end)
        if ok then
            for _, child in ipairs(descendants) do
                if isSprout(child) then return child end
            end
        end
        if isSprout(folder) then return folder end
    end
    return nil
end

function isSproutAlive(sprout, anchorPos)
    if sprout and sprout.Parent then
        local ok, isDesc = pcall(function() return sprout:IsDescendantOf(Workspace) end)
        if ok and isDesc then return true end
    end
    if anchorPos then
        for _, folder in ipairs(sproutFolders) do
            if folder and folder.Parent then
                local ok, descendants = pcall(function() return folder:GetDescendants() end)
                if ok and descendants then
                    for _, child in ipairs(descendants) do
                        if isSprout(child) then
                            local p = worldPos(child)
                            if p and (p - anchorPos).Magnitude <= 65 then
                                return true
                            end
                        end
                    end
                end
            end
        end
    end
    return false
end

HopperData.TOKEN_POS_CACHE = setmetatable({}, { __mode = "k" })

function _rawWorldPos(obj)
    if not obj then return nil end
    local cached = HopperData.TOKEN_POS_CACHE[obj]
    if cached and obj.Parent then return cached end

    local p = nil
    if obj:IsA("BasePart") then
        p = obj.Position
    elseif obj:IsA("Model") then
        local prim = obj.PrimaryPart
        if prim then
            p = prim.Position
        else
            local ok, piv = pcall(function() return obj:GetPivot().Position end)
            if ok and piv then p = piv end
        end
    else
        local bp = obj:FindFirstChildWhichIsA("BasePart")
        if bp then
            p = bp.Position
        else
            local ok, bp2 = pcall(function() return obj:FindFirstChildWhichIsA("BasePart", true) end)
            if ok and bp2 then p = bp2.Position end
        end
    end

    if p then HopperData.TOKEN_POS_CACHE[obj] = p end
    return p
end

function worldPos(obj)
    if not obj then return nil end
    local cached = HopperData.TOKEN_POS_CACHE[obj]
    if cached and obj.Parent then return cached end
    local ok, p = pcall(_rawWorldPos, obj)
    if ok and p then
        HopperData.TOKEN_POS_CACHE[obj] = p
        return p
    end
    return nil
end

function normalizeJobId(id)
    if type(id) ~= "string" then return "" end
    return string.lower(id):gsub("[{}]", ""):gsub("%s+", "")
end

local RunService = game:GetService("RunService")

-- Flight noclip: temporarily disable collision on character body parts only.
-- Original CanCollide values are restored after each flight segment.
local flightStopRequested = false
local noclipSteppedConn = nil
local noclipCharacter, noclipParts, noclipPartsAt = nil, {}, 0
function setFlightNoclip(enabled)
    if enabled then
        if not noclipSteppedConn then
            noclipSteppedConn = RunService.Stepped:Connect(function()
                local character = player and player.Character
                if character then
                    if character ~= noclipCharacter or os.clock() - noclipPartsAt >= 0.5 then
                        noclipCharacter, noclipPartsAt = character, os.clock()
                        noclipParts = {}
                        for _, part in ipairs(character:GetDescendants()) do
                            if part:IsA("BasePart") then noclipParts[#noclipParts+1] = part end
                        end
                    end
                    for _, part in ipairs(noclipParts) do
                        if part.Parent and part.CanCollide then
                            pcall(function() part.CanCollide = false end)
                        end
                    end
                end
            end)
            trackConn(noclipSteppedConn)
        end
    else
        if noclipSteppedConn then
            pcall(function() noclipSteppedConn:Disconnect() end)
            myConns[noclipSteppedConn] = nil
            noclipSteppedConn = nil
        end
        local character = player and player.Character
        if character then
            for _, part in ipairs(character:GetDescendants()) do
                if part:IsA("BasePart") then
                    local n = part.Name
                    if n == "Head" or n == "Torso" or n == "UpperTorso" or n == "LowerTorso" then
                        pcall(function() part.CanCollide = true end)
                    else
                        pcall(function() part.CanCollide = false end)
                    end
                end
            end
            local hum = character:FindFirstChildOfClass("Humanoid")
            if hum then
                pcall(function()
                    hum:ChangeState(Enum.HumanoidStateType.Landed)
                    hum:ChangeState(Enum.HumanoidStateType.Running)
                end)
            end
        end
    end
end

function stopFlightNow()
    flightStopRequested = true
    pcall(function() setFlightNoclip(false) end)
    local character = player and player.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local hum = character and character:FindFirstChildOfClass("Humanoid")
    if root then
        pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
        pcall(function() root.AssemblyAngularVelocity = Vector3.zero end)
    end
    if hum then pcall(function() hum:Move(Vector3.zero, false) end) end
end

function getFieldForPos(pos, maxExtra)
    if not pos then return nil end
    local zones = Workspace:FindFirstChild("FlowerZones")
    if not zones then return nil end
    maxExtra = maxExtra or 18
    local ok, children = pcall(function() return zones:GetChildren() end)
    if not ok or not children then return nil end
    for _, zone in ipairs(children) do
        if zone:IsA("BasePart") then
            local lp = zone.CFrame:PointToObjectSpace(pos)
            local half = zone.Size * 0.5
            if math.abs(lp.X) <= half.X + maxExtra
                and math.abs(lp.Z) <= half.Z + maxExtra
                and math.abs(lp.Y) <= 80 then
                return zone.Name, zone
            end
        end
    end
    return nil
end

-- Raycast down to find the exact top surface of the field (с защитой от проваливания под поле)
function getGroundPos(pos)
    if not pos then return pos end
    local ground = pos + Vector3.new(0, 3.2, 0)
    local zName, zone = getFieldForPos(pos, 35)
    local minAllowedY = (zone and (zone.Position.Y + (zone.Size.Y * 0.5))) or (pos.Y - 1.0)

    local ok, hit = pcall(function()
        local rayParams = RaycastParams.new()
        rayParams.FilterType = RaycastFilterType.Exclude
        local filterList = {}
        if player and player.Character then table.insert(filterList, player.Character) end
        local happens = Workspace:FindFirstChild("Happenings")
        if happens then table.insert(filterList, happens) end
        rayParams.FilterDescendantsInstances = filterList
        local origin = Vector3.new(pos.X, math.max(pos.Y + 45, minAllowedY + 45), pos.Z)
        return Workspace:Raycast(origin, Vector3.new(0, -90, 0), rayParams)
    end)
    if ok and hit and hit.Position then
        -- Не позволяем приземляться под поле в пещеру/пустоту
        if hit.Position.Y >= minAllowedY - 2.5 then
            ground = hit.Position + Vector3.new(0, 3.2, 0)
        else
            ground = Vector3.new(pos.X, minAllowedY + 3.2, pos.Z)
        end
    else
        ground = Vector3.new(pos.X, minAllowedY + 3.2, pos.Z)
    end
    return ground
end

function getFieldPart(fieldName)
    if not fieldName or fieldName == "" then return nil end
    local zones = Workspace:FindFirstChild("FlowerZones")
    if not zones then return nil end
    local clean = string.lower(fieldName):gsub("%s*field%s*", ""):gsub("%s*patch%s*", ""):gsub("%s*forest%s*", "")
    for _, z in ipairs(zones:GetChildren()) do
        local zn = string.lower(z.Name)
        if zn == string.lower(fieldName) or string.find(zn, clean, 1, true) then
            return z
        end
    end
    return nil
end

local isReroutingFlight = false

HopperData.UPPER_15_BEE_FIELDS = {
    ["pine tree forest"] = true,
    ["pumpkin patch"] = true,
    ["cactus field"] = true,
}

HopperData.LOWER_10_BEE_FIELDS = {
    ["pineapple patch"] = true,
    ["stump field"] = true,
}

function isUpper15BeeField(posOrName)
    if typeof(posOrName) == "string" then
        return HopperData.UPPER_15_BEE_FIELDS[string.lower(posOrName)] == true
    end
    if typeof(posOrName) == "Vector3" then
        local fName = getFieldForPos(posOrName, 45)
        if fName then
            return HopperData.UPPER_15_BEE_FIELDS[string.lower(fName)] == true
        end
    end
    return false
end

function isLower10BeeField(posOrName)
    if typeof(posOrName) == "string" then
        return HopperData.LOWER_10_BEE_FIELDS[string.lower(posOrName)] == true
    end
    if typeof(posOrName) == "Vector3" then
        local fName = getFieldForPos(posOrName, 45)
        if fName then
            return HopperData.LOWER_10_BEE_FIELDS[string.lower(fName)] == true
        end
    end
    return false
end

function needsMountainTopReroute(startPos, endPos)
    if not startPos or not endPos then return false end
    local aToB = isUpper15BeeField(startPos) and isLower10BeeField(endPos)
    local bToA = isLower10BeeField(startPos) and isUpper15BeeField(endPos)
    return aToB or bToA
end

-- Плавный покадровый полёт через стены: без проваливания под текстуры
function moveRootToPosition(root, destination, maxDuration)
    if not root or not root.Parent or typeof(destination) ~= "Vector3" then return false end
    flightStopRequested = false

    local startPos = root.Position

    -- Безопасный облёт через Mountain Top Field (над пещерой со смертоносным пауком/оборотнем)
    if not isReroutingFlight and needsMountainTopReroute(startPos, destination) then
        local mtnPart = getFieldPart("Mountain Top Field")
        local mtnPos = mtnPart and (mtnPart.Position + Vector3.new(0, 25, 0)) or Vector3.new(76, 195, -178)
        log("Маршрут", "🏔️ Безопасный перелёт через Mountain Top Field (облёт пещеры с мобом)!")
        isReroutingFlight = true
        moveRootToPosition(root, mtnPos, (maxDuration or 12) * 0.55)
        isReroutingFlight = false
        if not alive() or flightStopRequested then return false end
        return moveRootToPosition(root, destination, (maxDuration or 12) * 0.55)
    end

    -- Защита от полета под текстуры: проверяем, не направлена ли цель под поле
    local zName, zone = getFieldForPos(destination, 35)
    if zone then
        local minSurfaceY = zone.Position.Y + (zone.Size.Y * 0.5) + 3.2
        if destination.Y < zone.Position.Y - 1.5 then
            destination = Vector3.new(destination.X, minSurfaceY, destination.Z)
        end
    end

    setFlightNoclip(true)
    local offset = destination - startPos
    local distance = offset.Magnitude
    if distance < 2.5 then
        setFlightNoclip(false)
        pcall(function()
            root.AssemblyLinearVelocity = Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
        end)
        return true
    end

    local speed = tonumber(CONFIG.FLY_SPEED) or 55
    local duration = math.clamp(distance / speed, 0.25, maxDuration or 12)
    local direction = offset.Unit
    local targetCFrame = CFrame.new(destination, destination + direction)
    local started = os.clock()

    while alive() and not flightStopRequested and root.Parent do
        local elapsed = os.clock() - started
        local alpha = math.clamp(elapsed / duration, 0, 1)
        local pos = startPos:Lerp(destination, alpha)
        local look = (destination - pos)
        local cf = CFrame.new(pos, pos + (look.Magnitude > 0.05 and look.Unit or direction))
        local ok = pcall(function()
            root.CFrame = cf
            root.AssemblyLinearVelocity = Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
        end)
        if not ok then
            setFlightNoclip(false)
            return false
        end
        if alpha >= 1 then break end
        RunService.Heartbeat:Wait()
    end

    if not flightStopRequested and root.Parent then
        pcall(function()
            root.CFrame = targetCFrame
            root.AssemblyLinearVelocity = Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
        end)
    end
    setFlightNoclip(false)
    pcall(function()
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
    end)
    return not flightStopRequested and root.Parent ~= nil and (root.Position - destination).Magnitude < 18
end

function waitForGameReady(timeout, fastMode)
    local t0 = os.clock()
    timeout = timeout or 25
    local isSearcher = fastMode or (Hopper and Hopper.Mode == "searcher") or (CONFIG and CONFIG.MODE == "searcher")
    while not game:IsLoaded() and os.clock() - t0 < timeout do
        if not alive() then return end
        task.wait(0.05)
    end
    while os.clock() - t0 < timeout do
        if not alive() then return end
        local char = player.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if root and hum and hum.Health > 0 then
            local zones = Workspace:FindFirstChild("FlowerZones")
            if zones and #zones:GetChildren() > 5 then
                break
            end
        end
        task.wait(isSearcher and 0.05 or 0.2)
    end
    if alive() then
        if isSearcher then
            task.wait(0.05)
        else
            task.wait(1.2)
        end
    end
end

function waitForRespawn(timeout)
    timeout = timeout or 8
    local t0 = os.clock()
    while alive() and (os.clock() - t0 < timeout) do
        local c = player.Character
        local h = c and c:FindFirstChildOfClass("Humanoid")
        local r = c and c:FindFirstChild("HumanoidRootPart")
        if c and h and r and h.Health > 0 then
            return c, r, h
        end
        task.wait(0.2)
    end
    local c = player.Character
    return c, c and c:FindFirstChild("HumanoidRootPart"), c and c:FindFirstChildOfClass("Humanoid")
end


-- ПОСТОЯННАЯ ФОНОВАЯ ЗАЩИТА ОТ ПРОВАЛИВАНИЯ ПОД ПОЛЕ
task.spawn(function()
    while true do
        if not alive() then return end
        task.wait(0.5)
        pcall(function()
            local char = player.Character
            local root = char and char:FindFirstChild("HumanoidRootPart")
            if root and root.Parent and lastActiveTargetPos then
                local zName, zone = getFieldForPos(lastActiveTargetPos, 40)
                if zone then
                    local minZoneY = zone.Position.Y - 2.5
                    if root.Position.Y < minZoneY and (Vector3.new(root.Position.X, zone.Position.Y, root.Position.Z) - zone.Position).Magnitude < (zone.Size.Magnitude * 0.65) then
                        root.AssemblyLinearVelocity = Vector3.zero
                        root.AssemblyAngularVelocity = Vector3.zero
                        local surfaceY = zone.Position.Y + (zone.Size.Y * 0.5) + 3.5
                        root.CFrame = CFrame.new(root.Position.X, surfaceY, root.Position.Z)
                        setFlightNoclip(false)
                    end
                end
            end
        end)
    end
end)

function moveToSprout(sprout)
    if not sprout then return false end
    local targetPos = worldPos(sprout) or lastActiveTargetPos
    if not targetPos then return false end
    lastActiveTargetPos = targetPos

    local char, root, hum = waitForRespawn(6)
    if not root or not hum or hum.Health <= 0 then return false end

    local safeLanding = getGroundPos(targetPos)
    local ok = moveRootToPosition(root, safeLanding, 10)
    return ok or ((root.Position - safeLanding).Magnitude < 25)
end

function getFieldForPos(pos, maxExtra)
    if not pos then return nil end
    local zones = Workspace:FindFirstChild("FlowerZones")
    if not zones then return nil end
    maxExtra = maxExtra or 18
    local ok, children = pcall(function() return zones:GetChildren() end)
    if not ok or not children then return nil end
    for _, zone in ipairs(children) do
        if zone:IsA("BasePart") then
            local lp = zone.CFrame:PointToObjectSpace(pos)
            local half = zone.Size * 0.5
            if math.abs(lp.X) <= half.X + maxExtra
                and math.abs(lp.Z) <= half.Z + maxExtra
                and math.abs(lp.Y) <= 80 then
                return zone.Name, zone
            end
        end
    end
    return nil
end

function detectField(sprout)
    -- Read the current position instead of the token-position cache.
    local okPos, pos = pcall(_rawWorldPos, sprout)
    if not okPos or not pos then return nil end
    local zones = Workspace:FindFirstChild("FlowerZones")
    if not zones then return nil end

    local bestName, bestDistance, bestHeight = nil, math.huge, math.huge
    for _, zone in ipairs(zones:GetChildren()) do
        if zone:IsA("BasePart") then
            local lp = zone.CFrame:PointToObjectSpace(pos)
            local half = zone.Size * 0.5
            local dx = math.max(math.abs(lp.X) - half.X, 0)
            local dz = math.max(math.abs(lp.Z) - half.Z, 0)
            local distance = dx * dx + dz * dz
            local height = math.abs(lp.Y)
            -- Prefer true containment. A small margin handles sprouts at field edges.
            if height <= 80 and distance <= 25
                and (distance < bestDistance or (distance == bestDistance and height < bestHeight)) then
                bestName, bestDistance, bestHeight = zone.Name, distance, height
            end
        end
    end
    return bestName
end

-- ══════════════════════════════════════════════════════════════════════
--  СКОРОСТЬ
-- ══════════════════════════════════════════════════════════════════════
lastActiveTargetPos = nil

function getCalculatedWalkSpeed(boostPriority)
    local mult = tonumber(CONFIG.WALK_SPEED_MULT) or 5.625
    local base = 16 * mult
    if base < 50 then base = 90 end -- быстрая скорость бега (90 studs/s) по требованию пользователя
    if boostPriority then
        return math.max(base * 1.2, 110)
    end
    return base
end

function applyWalkSpeed(boostPriority)
    local char = player.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if hum and hum.Health > 0 then
        local targetSpd = getCalculatedWalkSpeed(boostPriority)
        if math.abs(hum.WalkSpeed - targetSpd) > 0.5 then
            hum.WalkSpeed = targetSpd
        end
        hum.JumpPower = tonumber(CONFIG.JUMP_POWER) or 60
        hum.UseJumpPower = true
    end
end

task.spawn(function()
    applyWalkSpeed()
    trackConn(player.CharacterAdded:Connect(function(newChar)
        task.wait(0.35)
        applyWalkSpeed()
        local newRoot = newChar:WaitForChild("HumanoidRootPart", 6)
        local newHum = newChar:WaitForChild("Humanoid", 6)
        if newRoot and newHum and lastActiveTargetPos and typeof(lastActiveTargetPos) == "Vector3" then
            local dist = (newRoot.Position - lastActiveTargetPos).Magnitude
            if dist > 45 and alive() and Hopper.Mode and Hopper.currentKey ~= "off" then
                log("Смерть", string.format("Персонаж возродился после гибели! Лечу обратно на рабочую позицию (%.0f ст.)...", dist))
                task.spawn(function()
                    task.wait(0.2)
                    local ground = getGroundPos(lastActiveTargetPos)
                    moveRootToPosition(newRoot, ground, 10)
                end)
            end
        end
        for _ = 1, 5 do
            if not alive() then return end
            applyWalkSpeed()
            task.wait(0.5)
        end
    end))
end)

-- ══════════════════════════════════════════════════════════════════════
--  PUFFSHROOMS
-- ══════════════════════════════════════════════════════════════════════
HopperData.PUFF_RARITY_PRIORITY = { common=1, rare=2, epic=3, legendary=4, mythic=5 }
local puffReported = {}

function puffTextOf(root)
    local chunks = { tostring(root.Name or "") }
    local function addAttrs(obj)
        local ok, attrs = pcall(function() return obj:GetAttributes() end)
        if ok and type(attrs) == "table" then
            for k, v in pairs(attrs) do
                local key = string.lower(tostring(k))
                if string.find(key,"rarity",1,true) or string.find(key,"level",1,true)
                    or string.find(key,"type",1,true) or string.find(key,"puff",1,true) then
                    table.insert(chunks, tostring(k) .. " " .. tostring(v))
                end
            end
        end
    end
    addAttrs(root)
    local ok, descendants = pcall(function() return root:GetDescendants() end)
    if ok then
        for _, d in ipairs(descendants) do
            if #chunks > 180 then break end
            local n = string.lower(tostring(d.Name or ""))
            if string.find(n,"puff",1,true) or string.find(n,"rarity",1,true)
                or string.find(n,"level",1,true) then table.insert(chunks, tostring(d.Name)) end
            addAttrs(d)
            if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
                pcall(function() table.insert(chunks, d.Text) end)
            end
        end
    end
    return table.concat(chunks, " | ")
end

function isPuffshroomRoot(obj)
    local name = string.lower(tostring(obj and obj.Name or ""))
    if string.find(name,"puffshroom",1,true) or string.find(name,"puff shroom",1,true) then return true end
    if name ~= "sprout" then return false end
    local ok, descendants = pcall(function() return obj:GetDescendants() end)
    if not ok then return false end
    for _, d in ipairs(descendants) do
        local n = string.lower(tostring(d.Name or ""))
        if string.find(n,"puffshroom",1,true) or string.find(n,"puff shroom",1,true) then return true end
        if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
            local v = string.lower(tostring(d.Text or ""))
            if string.find(v,"puffshroom",1,true) or string.find(v,"puff shroom",1,true) then return true end
        end
    end
    return false
end

function parsePuffshroom(root)
    local text = string.lower(puffTextOf(root))
    local rootName = string.lower(tostring(root and root.Name or ""))
    if not string.find(text,"puff",1,true)
        and not string.find(rootName,"puffshroom",1,true)
        and not string.find(rootName,"puff shroom",1,true)
        and rootName ~= "sprout" then return nil end
    local rarity
    for _, r in ipairs({"mythic","legendary","epic","rare","common"}) do
        if string.find(text, r, 1, true) then rarity = r; break end
    end
    local level
    for _, pattern in ipairs({"level%s*[:=]?%s*(%d+)","lvl%s*[:=]?%s*(%d+)","puffshroomlevel%s*[:=]?%s*(%d+)"}) do
        local v = string.match(text, pattern)
        if v then level = tonumber(v); break end
    end
    if not level then
        pcall(function()
            for _, key in ipairs({"Level","Lvl","PuffshroomLevel"}) do
                local v = root:GetAttribute(key)
                if tonumber(v) then level = tonumber(v); break end
            end
        end)
    end
    if (not level or level < 1 or level > 30) and rootName == "sprout" then
        rarity = "common"; level = 1
    end
    if not level or level < 1 or level > 30 then level = 1 end
    rarity = rarity or "common"
    return rarity, math.floor(level)
end

function findPuffshroomTimer(root)
    local ok, descendants = pcall(function() return root:GetDescendants() end)
    if ok then
        for _, obj in ipairs(descendants) do
            if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then
                local v = tostring(obj.Text or "")
                local m, s = string.match(v, "(%d+):(%d%d)")
                if m and s and tonumber(s) < 60 then
                    return tostring(tonumber(m)) .. ":" .. tostring(s)
                end
            end
        end
    end
    return nil
end

function findPuffshrooms()
    local searchRoots = {}
    local h = Workspace:FindFirstChild("Happenings")
    if h then
        local hp = h:FindFirstChild("Puffshrooms")
        if hp then table.insert(searchRoots, hp) else table.insert(searchRoots, h) end
    end
    local p = Workspace:FindFirstChild("Puffshrooms")
    if p then table.insert(searchRoots, p) end
    if #searchRoots == 0 then return {} end

    local candidates, results, seen = {}, {}, {}
    for _, rootFolder in ipairs(searchRoots) do
        local ok, descendants = pcall(function() return rootFolder:GetDescendants() end)
        if ok and descendants then
            for _, obj in ipairs(descendants) do
                if isPuffshroomRoot(obj) then
                    if obj:IsA("Model") then table.insert(candidates, 1, obj)
                    else table.insert(candidates, obj) end
                end
            end
        end
    end
    for _, root in ipairs(candidates) do
        local ancestor, nested = root.Parent, false
        while ancestor and ancestor ~= Workspace do
            if isPuffshroomRoot(ancestor) then nested = true; break end
            ancestor = ancestor.Parent
        end
        if not nested and not seen[root] then
            local rarity, level = parsePuffshroom(root)
            local timer = findPuffshroomTimer(root)
            if rarity and level and timer then
                seen[root] = true
                table.insert(results, { root=root, rarity=rarity, level=level, timer=timer })
            end
        end
    end
    return results
end


-- ══════════════════════════════════════════════════════════════════════
--  ВЕБХУКИ DISCORD & TELEGRAM
-- ══════════════════════════════════════════════════════════════════════
function sendDiscordWebhook(title, description, colorHex)
    local url=tostring(CONFIG.DISCORD_WEBHOOK_URL or ""):match("^%s*(.-)%s*$")
    if url=="" then return false,"Enter a Discord webhook URL" end
    if not url:match("^https://[%w%.%-]*discord%.com/api/webhooks/") and not url:match("^https://discordapp%.com/api/webhooks/") then
        return false,"Use the full Discord webhook URL"
    end
    url=url .. (url:find("?",1,true) and "&" or "?") .. "wait=true"
    local req
    local function choose(candidate)
        if not req and type(candidate)=="function" then req=candidate end
    end
    choose(request); choose(http_request)
    if type(syn)=="table" then choose(syn.request) end
    if type(http)=="table" then choose(http.request) end
    if type(fluxus)=="table" then choose(fluxus.request) end
    if not req then return false,"Executor HTTP request unavailable" end
    local encoded,payload=pcall(function()
        return HttpService:JSONEncode({allowed_mentions={parse={}},embeds={{
            title=tostring(title),description=tostring(description),
            color=tonumber(colorHex or "72adff",16),footer={text="BSS Hopper"},
        }}})
    end)
    if not encoded then return false,"Cannot encode webhook payload" end
    local ok,response=pcall(req,{
        Url=url,Method="POST",Headers={["Content-Type"]="application/json"},Body=payload,
    })
    if not ok then return false,"Executor HTTP request failed (see network/executor settings)" end
    if type(response)~="table" then return false,"Executor returned no HTTP response" end
    local status=tonumber(response.StatusCode or response.status_code or response.Status or response.status)
    if status and status>=200 and status<300 then return true end
    local detail=""
    pcall(function()
        local body=HttpService:JSONDecode(response.Body or response.body or "{}")
        if body.message then detail=": " .. tostring(body.message):sub(1,180) end
    end)
    return false,"HTTP " .. tostring(status or "unknown") .. detail
end

function sendTelegramMessage(text)
    local token=tostring(CONFIG.TELEGRAM_BOT_TOKEN or ""):match("^%s*(.-)%s*$")
    local chatId=tostring(CONFIG.TELEGRAM_CHAT_ID or ""):match("^%s*(.-)%s*$")
    if token=="" or chatId=="" then return false,"Enter Telegram bot token and chat ID" end
    local req
    local function choose(fn) if not req and type(fn)=="function" then req=fn end end
    choose(request);choose(http_request)
    if type(syn)=="table" then choose(syn.request) end
    if type(http)=="table" then choose(http.request) end
    if type(fluxus)=="table" then choose(fluxus.request) end
    if not req then return false,"Executor HTTP request unavailable" end
    local ok,response=pcall(function()
        return req({Url="https://api.telegram.org/bot" .. token .. "/sendMessage",Method="POST",
            Headers={["Content-Type"]="application/json"},
            Body=HttpService:JSONEncode({chat_id=chatId,text="BSS Hopper\n" .. tostring(text)})})
    end)
    if not ok or type(response)~="table" then return false,"Telegram HTTP request failed" end
    local decoded,body=pcall(function() return HttpService:JSONDecode(response.Body or response.body or "") end)
    if decoded and type(body)=="table" and body.ok==true then return true end
    return false,"Telegram rejected request (check bot token, chat ID and /start)"
end

function sendConfiguredNotifications(title,text,color)
    local jobs={}
    if tostring(CONFIG.DISCORD_WEBHOOK_URL or ""):match("%S") then
        jobs[#jobs+1]={name="Discord",send=function() return sendDiscordWebhook(title,text,color) end}
    end
    if tostring(CONFIG.TELEGRAM_BOT_TOKEN or ""):match("%S") and tostring(CONFIG.TELEGRAM_CHAT_ID or ""):match("%S") then
        jobs[#jobs+1]={name="Telegram",send=function() return sendTelegramMessage(title .. "\n" .. text) end}
    end
    if #jobs==0 then return false,"Configure Discord OR Telegram" end
    for _,job in ipairs(jobs) do
        task.spawn(function()
            local ran,ok,reason=pcall(job.send)
            job.ok=ran and ok==true
            job.reason=ran and reason or "Send failed"
            job.done=true
        end)
    end
    local deadline=os.clock()+14
    repeat
        local complete=true
        for _,job in ipairs(jobs) do if not job.done then complete=false end end
        if complete then break end
        task.wait(0.1)
    until os.clock()>=deadline
    local messages={};local success=true
    for _,job in ipairs(jobs) do
        success=success and job.ok==true
        messages[#messages+1]=job.name .. ": " .. (job.ok and "Delivered" or tostring(job.reason or "No response"))
    end
    return success,table.concat(messages," · ")
end

function notifyAllWebhooks(title,text,colorHex)
    task.spawn(function() sendConfiguredNotifications(title,text,colorHex) end)
end

-- ══════════════════════════════════════════════════════════════════════
--  ПЕРИОДИЧЕСКИЙ ОТЧЕТ О ДОБЫТЫХ РЕСУРСАХ (DISCORD & TELEGRAM)
-- ══════════════════════════════════════════════════════════════════════
local function formatNumber(n)
    local str = tostring(math.floor(math.abs(tonumber(n) or 0)))
    local formatted = str:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return (n < 0 and "-" or "") .. formatted
end

local function getPlayerHoney()
    local ls = player:FindFirstChild("leaderstats")
    if ls then
        local h = ls:FindFirstChild("Honey")
        if h and typeof(h.Value) == "number" then return h.Value end
    end
    local cs = player:FindFirstChild("CoreStats")
    if cs then
        local h = cs:FindFirstChild("Honey")
        if h and typeof(h.Value) == "number" then return h.Value end
    end
    return 0
end

HopperData.ULTRA_RARE_ITEMS = {
    ["Mythic Egg"] = true,
    ["Star Egg"] = true,
    ["Gifted Silver Egg"] = true,
    ["Gifted Gold Egg"] = true,
    ["Gifted Diamond Egg"] = true,
    ["Diamond Egg"] = true,
    ["Gold Egg"] = true,
    ["Silver Egg"] = true,
    ["Turpentine"] = true,
    ["Super Smoothie"] = true,
    ["Star Jelly"] = true,
    ["Atomic Treat"] = true,
    ["Purple Potion"] = true,
    ["Night Bell"] = true,
}

HopperData.LOOT_HISTORY = {}
local updateLootedUI = nil

HopperData.LOOT_REPORT_STATS = {
    startTime = os.clock(),
    lastReportTime = os.clock(),
    startHoney = 0,
    lastHoney = 0,
    sprouts = 0,
    sproutsByRarity = {
        basic = 0,
        silver = 0,
        gold = 0,
        diamond = 0,
        epic = 0,
        legendary = 0,
        supreme = 0,
        moon = 0,
    },
    vicious = 0,
    viciousByKind = { wild = 0, rogue = 0 },
    windy = 0,
    meteors = 0,
    planters = 0,
    items = {},
    periodItems = {},
}

function addLootHistory(text, item, rarity)
    local entry = {
        time = os.time(),
        text = tostring(text or ""),
        item = item,
        rarity = rarity or "normal"
    }
    table.insert(HopperData.LOOT_HISTORY, 1, entry)
    if #HopperData.LOOT_HISTORY > 80 then table.remove(HopperData.LOOT_HISTORY) end
    if updateLootedUI then pcall(updateLootedUI) end
end

function recordSproutPopped(rarity, fieldName)
    if HopperData.report then
        local key=normalizeRarity(rarity)
        HopperData.report.sprouts[key]=(HopperData.report.sprouts[key] or 0)+1
    end
    local r = normalizeRarity(rarity)
    HopperData.LOOT_REPORT_STATS.sprouts = (HopperData.LOOT_REPORT_STATS.sprouts or 0) + 1
    if not HopperData.LOOT_REPORT_STATS.sproutsByRarity then
        HopperData.LOOT_REPORT_STATS.sproutsByRarity = {}
    end
    HopperData.LOOT_REPORT_STATS.sproutsByRarity[r] = (HopperData.LOOT_REPORT_STATS.sproutsByRarity[r] or 0) + 1
    local fStr = fieldName and (" in " .. tostring(fieldName)) or ""
    addLootHistory(string.format("🌱 Popped %s Sprout%s", string.upper(r), fStr), r, r)
end

function recordViciousDefeated(kind, fieldName)
    if HopperData.report then
        local key=string.lower(tostring(kind or "wild"))
        HopperData.report.vicious[key]=(HopperData.report.vicious[key] or 0)+1
    end
    local k = string.lower(tostring(kind or "wild"))
    HopperData.LOOT_REPORT_STATS.vicious = (HopperData.LOOT_REPORT_STATS.vicious or 0) + 1
    if not HopperData.LOOT_REPORT_STATS.viciousByKind then
        HopperData.LOOT_REPORT_STATS.viciousByKind = {}
    end
    HopperData.LOOT_REPORT_STATS.viciousByKind[k] = (HopperData.LOOT_REPORT_STATS.viciousByKind[k] or 0) + 1
    local fStr = fieldName and (" in " .. tostring(fieldName)) or ""
    addLootHistory(string.format("🐝 Defeated %s Vicious Bee%s", string.upper(k), fStr), k, "vicious")
end

function recordLootItem(name, count)
    if not name or name == "" then return end
    count = count or 1
    HopperData.LOOT_REPORT_STATS.items[name] = (HopperData.LOOT_REPORT_STATS.items[name] or 0) + count
    HopperData.LOOT_REPORT_STATS.periodItems[name] = (HopperData.LOOT_REPORT_STATS.periodItems[name] or 0) + count
    local isUltra = HopperData.ULTRA_RARE_ITEMS[name] == true
    addLootHistory(string.format("+%d %s", count, name), name, isUltra and "ultra" or "normal")

    if isUltra and CONFIG.ALERT_ULTRA_RARE_ITEMS ~= false then
        local alertMsg = string.format(
            "🚨 *ULTRA RARE DROP ACQUIRED!* 🚨\n\n" ..
            "👤 *Account:* `%s`\n" ..
            "🎁 *Item:* *%s* (x%d)\n" ..
            "🌐 *Server:* `%s`",
            player.Name, name, count, tostring(game.JobId or "")
        )
        sendTelegramMessage(alertMsg)
        sendDiscordWebhook("🚨 ULTRA RARE DROP!", string.format("Account: %s\nItem: %s (x%d)\nJobId: %s", player.Name, name, count, tostring(game.JobId or "")), "ff0055")
        log("Loot", "🎉 СВЕРХРЕДКИЙ ДРОП: " .. tostring(name) .. " x" .. tostring(count))
    end
end

-- ══════════════════════════════════════════════════════════════════════
--  ЛОКАЛЬНАЯ ОЧЕРЕДЬ ЦЕЛЕЙ ДЛЯ РЕЖИМА "ONLY YOU"
-- ══════════════════════════════════════════════════════════════════════
HopperData.LOCAL_QUEUE_FILE = "bss_local_queue.json"
local localVisitedTasks = {}

function isTaskVisited(jobId)
    if not jobId or jobId == "" then return true end
    local norm = normalizeJobId(jobId)
    if norm == "" or norm == normalizeJobId(game.JobId) then return true end
    if failedServers and failedServers[jobId] and (os.clock() - failedServers[jobId] < 30) then return true end
    if localVisitedTasks[norm] or (wasPersonallyVisited and wasPersonallyVisited(jobId)) then return true end
    return false
end

function markTaskVisited(jobId)
    if jobId and jobId ~= "" then
        local norm = normalizeJobId(jobId)
        localVisitedTasks[norm] = os.clock()
        if addVisitedServer then pcall(function() addVisitedServer(jobId) end) end
    end
end

function removeLocalQueueTarget(jobId)
    if not HAS_FS or not jobId then return end
    local ok, content = pcall(readfile, HopperData.LOCAL_QUEUE_FILE)
    if not ok or not content or content == "" then return end
    local okD, list = pcall(function() return HttpService:JSONDecode(content) end)
    if not okD or type(list) ~= "table" then return end
    local norm = normalizeJobId(jobId)
    local updated = {}
    for _, item in ipairs(list) do
        if normalizeJobId(item.jobId) ~= norm then
            table.insert(updated, item)
        end
    end
    pcall(writefile, HopperData.LOCAL_QUEUE_FILE, HttpService:JSONEncode(updated))
end

function writeLocalQueueTarget(targetData)
    if not HAS_FS or not targetData then return end
    local list = {}
    local ok, content = pcall(readfile, HopperData.LOCAL_QUEUE_FILE)
    if ok and content and content ~= "" then
        local okD, d = pcall(function() return HttpService:JSONDecode(content) end)
        if okD and type(d) == "table" then list = d end
    end
    local now = os.time()
    local filtered = {}
    for _, item in ipairs(list) do
        if item.timestamp and (now - item.timestamp < 240) and item.jobId ~= targetData.jobId then
            table.insert(filtered, item)
        end
    end
    targetData.timestamp = now
    table.insert(filtered, 1, targetData)
    pcall(writefile, HopperData.LOCAL_QUEUE_FILE, HttpService:JSONEncode(filtered))
end

function readLocalQueueTarget(targetType, filterFn)
    if not HAS_FS then return nil end
    local ok, content = pcall(readfile, HopperData.LOCAL_QUEUE_FILE)
    if not ok or not content or content == "" then return nil end
    local okD, list = pcall(function() return HttpService:JSONDecode(content) end)
    if not okD or type(list) ~= "table" then return nil end
    local now = os.time()
    for _, item in ipairs(list) do
        local age = now - (tonumber(item.timestamp) or now)
        if age <= 240 and not isTaskVisited(item.jobId) then
            if not targetType or item.type == targetType then
                if not filterFn or filterFn(item) then
                    item.age = age
                    return item
                end
            end
        end
    end
    return nil
end

-- ══════════════════════════════════════════════════════════════════════
--  TELEGRAM REMOTE CONTROL BOT (ПОЛЛИНГ КОМАНД getUpdates)
-- ══════════════════════════════════════════════════════════════════════
local tgLastUpdateId = 0
function pollTelegramUpdates()
    if true then return end
    local token = CONFIG.TELEGRAM_BOT_TOKEN
    local targetChatId = tostring(CONFIG.TELEGRAM_CHAT_ID or "")
    if not token or token == "" or targetChatId == "" then return end
    if CONFIG.TELEGRAM_BOT_POLLING == false then return end

    local req = (syn and syn.request) or (http and http.request) or http_request or request
    if not req then return end

    local url = string.format("https://api.telegram.org/bot%s/getUpdates?offset=%d&timeout=2", token, tgLastUpdateId)
    local ok, resp = pcall(function()
        return req({
            Url = url,
            Method = "GET",
            Headers = { ["Content-Type"] = "application/json" }
        })
    end)

    if not ok or not resp or not resp.Body then return end
    local okJson, data = pcall(function() return HttpService:JSONDecode(resp.Body) end)
    if not okJson or not data or not data.ok or not data.result then return end

    for _, update in ipairs(data.result) do
        if update.update_id and update.update_id >= tgLastUpdateId then
            tgLastUpdateId = update.update_id + 1
        end

        local msg = update.message
        if msg and msg.text and msg.chat and tostring(msg.chat.id) == targetChatId then
            local text = string.gsub(msg.text, "^%s+", ""):gsub("%s+$", "")
            local cmd = string.lower(string.match(text, "^(/%w+)") or text)

            if cmd == "/status" then
                local curHoney = getPlayerHoney()
                local totalHoney = math.max(0, curHoney - (HopperData.LOOT_REPORT_STATS.startHoney > 0 and HopperData.LOOT_REPORT_STATS.startHoney or curHoney))
                local uptimeMins = math.floor((os.clock() - HopperData.LOOT_REPORT_STATS.startTime) / 60)
                local hours = math.floor(uptimeMins / 60)
                local mins = uptimeMins % 60
                local ping = 0
                pcall(function() ping = math.floor(player:GetNetworkPing() * 1000) end)

                local sText = string.format(
                    "🤖 *BSS Hopper Remote Status*\n\n" ..
                    "👤 *Account:* `%s`\n" ..
                    "⚙️ *Mode:* `%s`\n" ..
                    "📍 *Status:* %s\n" ..
                    "🌐 *JobId:* `%s`\n" ..
                    "📶 *Ping:* %d ms | ⏱ *Uptime:* %dh %dm\n\n" ..
                    "🍯 *Honey Gained:* +%s\n" ..
                    "🌱 *Sprouts:* %d (Supreme: %d, Moon: %d)\n" ..
                    "🐝 *Vicious Defeated:* %d\n" ..
                    "🌪️ *Windy Bees:* %d\n" ..
                    "📦 *Stingers:* %d | *Star Jellies:* %d",
                    player.Name,
                    string.upper(tostring(CONFIG.MODE or lastMode)),
                    tostring(Hopper.GetStatus and Hopper.GetStatus() or "Running"),
                    string.sub(tostring(game.JobId), 1, 10) .. "...",
                    ping, hours, mins,
                    formatNumber(totalHoney),
                    HopperData.LOOT_REPORT_STATS.sprouts or 0,
                    (HopperData.LOOT_REPORT_STATS.sproutsByRarity and HopperData.LOOT_REPORT_STATS.sproutsByRarity.supreme) or 0,
                    (HopperData.LOOT_REPORT_STATS.sproutsByRarity and HopperData.LOOT_REPORT_STATS.sproutsByRarity.moon) or 0,
                    HopperData.LOOT_REPORT_STATS.vicious or 0,
                    HopperData.LOOT_REPORT_STATS.windy or 0,
                    (HopperData.LOOT_REPORT_STATS.items and HopperData.LOOT_REPORT_STATS.items["Stinger"]) or 0,
                    (HopperData.LOOT_REPORT_STATS.items and HopperData.LOOT_REPORT_STATS.items["Star Jelly"]) or 0
                )
                sendTelegramMessage(sText)

            elseif cmd == "/searcher" then
                if Hopper and Hopper.SwitchMode then Hopper.SwitchMode("searcher") end
                sendTelegramMessage(string.format("✅ *%s* switched to *Searcher* mode!", player.Name))

            elseif cmd == "/looter" then
                if Hopper and Hopper.SwitchMode then Hopper.SwitchMode("looter") end
                sendTelegramMessage(string.format("✅ *%s* switched to *Looter* mode!", player.Name))

            elseif cmd == "/solo" then
                if Hopper and Hopper.SwitchMode then Hopper.SwitchMode("solo") end
                sendTelegramMessage(string.format("✅ *%s* switched to *Solo* mode!", player.Name))

            elseif cmd == "/pause" then
                if Hopper and Hopper.Toggle then Hopper.Toggle() end
                local isRunning = (Hopper and Hopper.Mode ~= nil)
                sendTelegramMessage(string.format("⏸ *%s* Hopper is now *%s*!", player.Name, isRunning and "RUNNING" or "PAUSED"))

            elseif cmd == "/hop" then
                sendTelegramMessage(string.format("🚀 *%s* forcing immediate server hop...", player.Name))
                task.spawn(function()
                    task.wait(0.5)
                    if rejoinDifferent then rejoinDifferent() end
                end)
            end
        end
    end
end

HopperData.report = {inventory=nil, honey=nil, lastReport=os.time(), gained={}, sent={}, sprouts={}, vicious={}}
HopperData.reportFile = "bss_report_" .. tostring(player.UserId) .. ".json"
pcall(function()
    if HAS_FS and isfile(HopperData.reportFile) then
        local saved=HttpService:JSONDecode(readfile(HopperData.reportFile))
        for key,value in pairs(saved) do HopperData.report[key]=value end
    end
end)
function sampleReportInventory()
    local ok, stats=pcall(function()
        return require(game:GetService("ReplicatedStorage").ClientStatCache).Get()
    end)
    if not ok or type(stats)~="table" or type(stats.Eggs)~="table" then return end
    local report=HopperData.report
    local current={}
    for name,value in pairs(stats.Eggs) do
        if type(value)=="number" then current[name]=value end
    end
    if report.inventory then
        for name,value in pairs(current) do
            local delta=value-(report.inventory[name] or 0)
            if delta>0 then report.gained[name]=(report.gained[name] or 0)+delta end
        end
    end
    report.inventory=current
    local honey=getPlayerHoney()
    if report.honey and honey>report.honey then
        report.gained.Honey=(report.gained.Honey or 0)+honey-report.honey
    end
    report.honey=honey
end
function persistReport()
    if HAS_FS then pcall(function()
        writefile(HopperData.reportFile,HttpService:JSONEncode(HopperData.report))
    end) end
end
function sendPeriodicLootReport()
    sampleReportInventory()
    local report=HopperData.report
    local snapshot={gained=table.clone(report.gained),sprouts=table.clone(report.sprouts),vicious=table.clone(report.vicious)}
    local lines={player.Name .. " · " .. tostring(math.floor((os.time()-report.lastReport)/60)) .. " min"}
    for _,group in ipairs({{"Sprouts",snapshot.sprouts,report.sentSprouts or {}},{"Vicious",snapshot.vicious,report.sentVicious or {}},{"Resources",snapshot.gained,report.sent}}) do
        table.insert(lines,"\n" .. group[1])
        local entries={}
        for name,total in pairs(group[2]) do
            local delta=total-(group[3][name] or 0)
            if delta>0 then entries[#entries+1]=name .. " +" .. tostring(delta) end
        end
        table.sort(entries)
        table.insert(lines,#entries>0 and table.concat(entries,"\n") or "0")
    end
    -- Split on line boundaries to respect Discord embed limits.
    local pages={}; local page=""
    for line in (table.concat(lines,"\n") .. "\n"):gmatch("(.-)\n") do
        if #page+#line>3500 then pages[#pages+1]=page; page="" end
        page=page .. line .. "\n"
    end
    if page~="" then pages[#pages+1]=page end
    for index,description in ipairs(pages) do
        if not sendConfiguredNotifications("Farm report " .. index .. "/" .. #pages,description,"72adff") then
            log("Report","Webhook failed; totals retained for retry")
            return false
        end
    end
    report.sent=snapshot.gained
    report.sentSprouts=snapshot.sprouts
    report.sentVicious=snapshot.vicious
    report.lastReport=os.time()
    persistReport()
    return true
end

task.spawn(function()
    local retryAt=0
    while alive() do
        pcall(sampleReportInventory)
        persistReport()
        local interval=math.max(1,tonumber(CONFIG.PERIODIC_REPORT_INTERVAL) or 15)*60
        if CONFIG.PERIODIC_REPORT_ENABLED~=false and (tostring(CONFIG.DISCORD_WEBHOOK_URL or ""):match("%S") or (tostring(CONFIG.TELEGRAM_BOT_TOKEN or ""):match("%S") and tostring(CONFIG.TELEGRAM_CHAT_ID or ""):match("%S")))
            and os.time()-HopperData.report.lastReport>=interval and os.clock()>=retryAt then
            retryAt=os.clock()+30
            pcall(sendPeriodicLootReport)
        end
        task.wait(1)
    end
end)


HopperData.BOOST_ITEM_NAMES = {
    "Glitter", "Red Extract", "Blue Extract", "Oil",
    "Enzymes", "Glue", "Tropical Drink", "Purple Potion", "Super Smoothie"
}
local lastBoostUsedAt = {}

function autoUseBoostItems()
    local rep = game:GetService("ReplicatedStorage")
    local ev = rep:FindFirstChild("Events")
    local act = ev and ev:FindFirstChild("PlayerActivesCommand")
    if not act then return end

    local selected = CONFIG.PUFF_SELECTED_BOOSTS or {}
    local now = os.clock()
    for _, item in ipairs(HopperData.BOOST_ITEM_NAMES) do
        if selected[item] ~= false then
            if not lastBoostUsedAt[item] or (now - lastBoostUsedAt[item] > 70) then
                pcall(function()
                    act:FireServer({ Name = item })
                end)
                lastBoostUsedAt[item] = now
                log("Бусты", "⚡ Использован бафф: " .. tostring(item))
                task.wait(0.12)
            end
        end
    end
end

-- ══════════════════════════════════════════════════════════════════════
--  БОЙ С PUFFSHROOMS (ОРБИТАЛЬНАЯ АТАКА + 10 СЕК ЛУТА)
-- ══════════════════════════════════════════════════════════════════════
function fightPuffshroom(puffRoot, rarity, level)
    if not puffRoot or not puffRoot.Parent then return false end
    local pName = HopperData.RARITY_LABEL[rarity] or rarity or "гриб"
    log("Puffshrooms", string.format("Начинаю бой с грибом: %s (Уровень: %d)...", pName, level or 1))

    -- Авто-использование бустов из инвентаря для Epic, Legendary, Mythic грибов
    if (rarity == "epic" or rarity == "legendary" or rarity == "mythic") and CONFIG.PUFF_AUTO_BOOST_EPIC ~= false then
        autoUseBoostItems()
        notifyAllWebhooks("Редкий гриб!", string.format("Найден гриб %s (Уровень %d)! Прожаты боевые бусты.", pName, level or 1), "ff00bb")
    end

    local anchor = worldPos(puffRoot)
    local started = os.clock()
    local orbitAngle = 0

    while alive() and puffRoot.Parent and os.clock() - started < 95 do
        local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        if not root then task.wait(0.3); continue end

        anchor = worldPos(puffRoot) or anchor
        if not anchor then break end

        -- Бег по плотной орбите (радиус 6 studs) вокруг ножки гриба
        orbitAngle = orbitAngle + 0.35
        local orbitPos = anchor + Vector3.new(math.cos(orbitAngle) * 6, 2.5, math.sin(orbitAngle) * 6)
        local safePos = getGroundPos(orbitPos)

        moveRootToPosition(root, safePos, 0.25)
        pcall(swingDigTool)

        -- Микро-сбор спор и токенов вокруг гриба
        collectTokensFor(0.8, function()
            return not alive() or not puffRoot.Parent
        end, anchor)

        task.wait(0.04)
    end

    -- Фаза 2: Гриб сломан! Ровно 10 секунд турбо-сбора лута
    log("Puffshrooms", "Гриб сломан! Турбо-сбор спор и наград ровно 10 секунд...")
    local lootStart = os.clock()
    isBurstLootActive = true
    collectTokensFor(10, function()
        return not alive() or (os.clock() - lootStart >= 10)
    end, anchor)
    isBurstLootActive = false

    notifyAllWebhooks("Гриб повержен!", string.format("Гриб %s (Уровень %d) успешно сломан и залутан!", pName, level or 1), "00f5a0")
    return true
end

-- ══════════════════════════════════════════════════════════════════════
--  WINDY BEE (БЕГ ПО ПОЛЮ КАК НА РОСТКАХ, УВОРОТ ОТ ТОРНАДО, БЕЗ ПОЛЕТОВ И ПРЫЖКОВ)
-- ══════════════════════════════════════════════════════════════════════
local poppedWindyClouds = {}

local function isWindyAlreadyHatched(windy)
    if not windy or not windy.Parent then return true end
    if poppedWindyClouds[windy] then return true end

    -- 0. Метод Atlas BSS: Если модель находится в Workspace.Monsters — это 100% активный боевой моб
    local monstersFolder = Workspace:FindFirstChild("Monsters")
    if monstersFolder and (windy.Parent == monstersFolder or windy:IsDescendantOf(monstersFolder)) then
        return true
    end

    -- 1. Если на сервере уже есть торнадо — значит пчела 100% вылупилась и атакует
    local tornadoes = Workspace:FindFirstChild("Tornadoes") or (Workspace:FindFirstChild("Happenings") and Workspace.Happenings:FindFirstChild("Tornadoes"))
    if tornadoes and #tornadoes:GetChildren() > 0 then
        return true
    end

    -- 2. Если пчела перемещается в пространстве (активный полет, а не статичное облако)
    local p1 = worldPos(windy)
    if p1 then
        task.wait(0.2)
        local p2 = worldPos(windy)
        if p2 and (p1 - p2).Magnitude > 5 then
            return true
        end
    end

    -- 3. Если у модели есть боевые элементы / индикатор уровня / здоровья
    for _, child in ipairs(windy:GetChildren()) do
        local cn = string.lower(child.Name)
        if string.find(cn, "combat", 1, true) or string.find(cn, "level", 1, true) or string.find(cn, "enemy", 1, true) or string.find(cn, "health", 1, true) then
            return true
        end
    end

    return false
end

function findWindyBee()
    -- 1. Метод Atlas BSS: Сначала проверяем Workspace.Monsters (боевая модель Windy Bee с уровнем и хитбоксом)
    local monstersFolder = Workspace:FindFirstChild("Monsters")
    if monstersFolder then
        for _, mob in ipairs(monstersFolder:GetChildren()) do
            local n = string.lower(mob.Name)
            if string.find(n, "windy", 1, true) then
                return mob
            end
        end
    end

    -- 2. Метод Atlas BSS: Проверяем Workspace.NPCBees (NPC модель дикой Windy Bee)
    local npcFolder = Workspace:FindFirstChild("NPCBees")
    if npcFolder then
        for _, bee in ipairs(npcFolder:GetChildren()) do
            local n = string.lower(bee.Name)
            if string.find(n, "windy", 1, true) then
                return bee
            end
        end
    end

    -- 3. Проверяем Happenings
    local hap = Workspace:FindFirstChild("Happenings")
    if hap then
        for _, ch in ipairs(hap:GetChildren()) do
            local n = string.lower(ch.Name)
            if string.find(n, "windy", 1, true) then
                return ch
            end
        end
    end

    return nil
end

function fightWindyBee(windy)
    if not windy or not windy.Parent then return false end
    log("Windy", "🌪️ Найдена Windy Bee! Лечу на поле, подбегаю под неё по земле, затем взлетаю парить прямо над ней...")
    notifyAllWebhooks("Windy Bee!", "Обнаружена дикая Windy Bee! Лечу на поле, подбегаю под неё и взлетаю парить над ней...", "00e5ff")
    local started = os.clock()

    -- ШАГ 1: Летим на поле, где находится Windy Bee
    local wPos = worldPos(windy)
    if wPos then
        local fieldZone = getActiveFlowerZone(wPos)
        local targetGround = (fieldZone and getGroundPos(fieldZone.Position)) or getGroundPos(wPos)
        local char = player.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        if root and targetGround then
            log("Windy", "Подлетаю к полю с Windy Bee...")
            moveRootToPosition(root, targetGround, 6)
            task.wait(0.2)
        end
    end

    -- ШАГ 2: Бежим по земле прямо ПОД Windy Bee
    setFlightNoclip(false)
    local char = player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if hum then
        pcall(function()
            hum.PlatformStand = false
            hum.Sit = false
            hum:ChangeState(Enum.HumanoidStateType.Landed)
            hum:ChangeState(Enum.HumanoidStateType.Running)
        end)
        pcall(applyWalkSpeed)
    end
    if char then
        pcall(function()
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") then
                    local n = part.Name
                    if n == "Head" or n == "Torso" or n == "UpperTorso" or n == "LowerTorso" then
                        part.CanCollide = true
                    else
                        part.CanCollide = false
                    end
                end
            end
        end)
    end

    local runUnderStart = os.clock()
    log("Windy", "Бегу по земле прямо под Windy Bee...")
    while alive() and windy.Parent and (os.clock() - runUnderStart < 5) do
        local curPos = worldPos(windy)
        local c = player.Character
        local r = c and c:FindFirstChild("HumanoidRootPart")
        local h = c and c:FindFirstChildOfClass("Humanoid")
        if not r or not h then break end

        if curPos then
            local flatDelta = Vector3.new(curPos.X - r.Position.X, 0, curPos.Z - r.Position.Z)
            if flatDelta.Magnitude <= 8 then
                pcall(function()
                    h:Move(Vector3.zero, false)
                    r.AssemblyLinearVelocity = Vector3.new(0, r.AssemblyLinearVelocity.Y, 0)
                end)
                log("Windy", string.format("✅ Добежали под Windy Bee (расстояние %.1f studs)! Взлетаю над ней...", flatDelta.Magnitude))
                break
            end
            local moveDir = flatDelta.Unit
            local curSpd = getCalculatedWalkSpeed(true)
            h.AutoRotate = true
            h:Move(moveDir, false)
            h:MoveTo(Vector3.new(curPos.X, r.Position.Y, curPos.Z))
            pcall(function()
                r.AssemblyLinearVelocity = Vector3.new(moveDir.X * curSpd, r.AssemblyLinearVelocity.Y, moveDir.Z * curSpd)
            end)
        end
        pcall(swingDigTool)
        task.wait(0.1)
    end

    -- ШАГ 3: Теперь взлетаем и парим прямо НАД Windy Bee на безопасной высоте (32 studs)!
    setFlightNoclip(true)
    local hoverHeight = math.clamp(tonumber(CONFIG.WINDY_HOVER_HEIGHT) or 32, 15, 60) -- Повышенная безопасная высота парения над телом Windy Bee и торнадо
    local smoothedTarget = nil
    local lastFacingAt = 0
    local speed = 110

    while alive() and not flightStopRequested and (windy.Parent or findWindyBee()) and (os.clock() - started < 600) do
        if not windy or not windy.Parent then
            local nextBee = findWindyBee()
            if nextBee then
                windy = nextBee
            else
                break -- Windy Bee повержена или исчезла по таймеру
            end
        end
        local targetPos = worldPos(windy)
        if not targetPos then
            local ok, p = pcall(function()
                if windy:IsA("Attachment") then return windy.WorldPosition end
                local part = windy:FindFirstAncestorWhichIsA("BasePart") or windy:FindFirstChildWhichIsA("BasePart", true)
                if part then return part.Position end
                local model = windy:FindFirstAncestorWhichIsA("Model") or (windy:IsA("Model") and windy)
                if model then return model:GetPivot().Position end
                return nil
            end)
            if ok and p then targetPos = p end
        end

        if not targetPos then task.wait(0.1); continue end
        lastActiveTargetPos = targetPos

        local character = player.Character
        local hum = character and character:FindFirstChildOfClass("Humanoid")
        local root = character and character:FindFirstChild("HumanoidRootPart")
        if not root or not hum or hum.Health <= 0 then
            character, root, hum = waitForRespawn(6)
            if not root then break end
        end

        local dt = RunService.Heartbeat:Wait()
        dt = math.clamp(dt, 1/240, 1/20)

        if not smoothedTarget then smoothedTarget = targetPos
        else
            local blend = 1 - math.exp(-dt * 14)
            smoothedTarget = smoothedTarget:Lerp(targetPos, blend)
        end

        local goal = smoothedTarget + Vector3.new(0, hoverHeight, 0)
        local delta = goal - root.Position
        local distance = delta.Magnitude

        local desiredVelocity = Vector3.zero
        if distance > 1.8 then
            local desiredSpeed = math.min(speed, math.max(25, distance * 3.0))
            desiredVelocity = delta.Unit * desiredSpeed
        end

        local currentVelocity = root.AssemblyLinearVelocity
        local response = 1 - math.exp(-dt * 8)
        local nextVelocity = currentVelocity:Lerp(desiredVelocity, response)

        pcall(function()
            hum:ChangeState(Enum.HumanoidStateType.Freefall)
            local gravityCompensation = Vector3.new(0, Workspace.Gravity * dt, 0)
            root.AssemblyLinearVelocity = nextVelocity + gravityCompensation
            root.AssemblyAngularVelocity = root.AssemblyAngularVelocity:Lerp(Vector3.zero, response)

            if os.clock() - lastFacingAt > 0.35 then
                lastFacingAt = os.clock()
                local flatDelta = Vector3.new(delta.X, 0, delta.Z)
                if flatDelta.Magnitude > 1 then
                    hum:Move(flatDelta.Unit, false)
                else
                    hum:Move(Vector3.zero, false)
                end
            end
        end)

        pcall(swingDigTool)
    end

    setFlightNoclip(false)
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if root then
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
    end

    log("Windy", "Windy Bee повержена или исчезла! Сбор Cloud Vials и жетонов 8 секунд...")
    collectTokensFor(8, function() return not alive() end, lastActiveTargetPos)
    HopperData.LOOT_REPORT_STATS.windy = (HopperData.LOOT_REPORT_STATS.windy or 0) + 1
    notifyAllWebhooks("Windy Bee залутана!", "Фаза Windy Bee завершена, собраны Cloud Vials и жетоны.", "00f5a0")
    return true
end

-- ══════════════════════════════════════════════════════════════════════
--  METEOR SHOWER (3 РАУНДА НА 3 ПОЛЯХ)
-- ══════════════════════════════════════════════════════════════════════
function findActiveMeteors()
    local meteorsFolder = Workspace:FindFirstChild("Meteors")
    if meteorsFolder and #meteorsFolder:GetChildren() > 0 then
        return meteorsFolder
    end
    local h = Workspace:FindFirstChild("Happenings")
    if h then
        local m = h:FindFirstChild("Meteors") or h:FindFirstChild("MeteorShower")
        if m and #m:GetChildren() > 0 then return m end
    end
    local pFolder = Workspace:FindFirstChild("Particles")
    if pFolder then
        for _, c in ipairs(pFolder:GetChildren()) do
            local cn = string.lower(c.Name)
            if string.find(cn, "warning", 1, true) or string.find(cn, "disk", 1, true) or string.find(cn, "meteor", 1, true) then
                return c
            end
        end
    end
    for _, child in ipairs(Workspace:GetChildren()) do
        local cn = string.lower(child.Name)
        if (string.find(cn, "meteor", 1, true) or string.find(cn, "impact", 1, true)) and not string.find(cn, "meteorshoweritem", 1, true) then
            if #child:GetChildren() > 0 or child:IsA("BasePart") then
                return child
            end
        end
    end
    return nil
end

function getFieldPart(fieldName)
    if not fieldName or fieldName == "" then return nil end
    local zones = Workspace:FindFirstChild("FlowerZones")
    if not zones then return nil end
    local clean = string.lower(fieldName):gsub("%s*field%s*", ""):gsub("%s*patch%s*", ""):gsub("%s*forest%s*", "")
    for _, z in ipairs(zones:GetChildren()) do
        local zn = string.lower(z.Name)
        if zn == string.lower(fieldName) or string.find(zn, clean, 1, true) then
            return z
        end
    end
    return nil
end

function findMeteorFields()
    local fieldsFound = {}
    local seen = {}
    local function checkPos(pos)
        if not pos then return end
        local zones = Workspace:FindFirstChild("FlowerZones")
        if zones then
            for _, zone in ipairs(zones:GetChildren()) do
                if zone:IsA("BasePart") then
                    local lp = zone.CFrame:PointToObjectSpace(pos)
                    local half = zone.Size * 0.5
                    if math.abs(lp.X) <= half.X + 25 and math.abs(lp.Z) <= half.Z + 25 then
                        local fName = zone.Name
                        if fName and not seen[fName] then
                            seen[fName] = true
                            table.insert(fieldsFound, fName)
                        end
                        return
                    end
                end
            end
        end
        local fName = getFieldForPos(pos, 50)
        if fName and not seen[fName] then
            seen[fName] = true
            table.insert(fieldsFound, fName)
        end
    end

    local mFolder = Workspace:FindFirstChild("Meteors") or (Workspace:FindFirstChild("Happenings") and (Workspace.Happenings:FindFirstChild("Meteors") or Workspace.Happenings:FindFirstChild("MeteorShower")))
    if mFolder then
        for _, m in ipairs(mFolder:GetChildren()) do
            checkPos(worldPos(m))
        end
    end
    local pFolder = Workspace:FindFirstChild("Particles")
    if pFolder then
        for _, d in ipairs(pFolder:GetChildren()) do
            local cn = string.lower(d.Name)
            if string.find(cn, "warning", 1, true) or string.find(cn, "disk", 1, true) or string.find(cn, "meteor", 1, true) then
                checkPos(worldPos(d))
            end
        end
    end
    for _, child in ipairs(Workspace:GetChildren()) do
        local cn = string.lower(child.Name)
        if (string.find(cn, "meteor", 1, true) or string.find(cn, "impact", 1, true)) and not string.find(cn, "meteorshoweritem", 1, true) then
            checkPos(worldPos(child))
            for _, gc in ipairs(child:GetChildren()) do
                checkPos(worldPos(gc))
            end
        end
    end
    return fieldsFound
end

function lootMeteorShower(meteors)
    log("Meteor", "☄️ Обнаружен Meteor Shower! Начинаю целевой сбор метеоритов...")
    notifyAllWebhooks("Метеоритный дождь!", "На сервере идет Meteor Shower! Бот облетает поля и собирает все метеоритные награды.", "ffaa00")
    local showerStart = os.clock()
    local roundsDone = 0

    while alive() and (os.clock() - showerStart < 150) do
        local activeFields = findMeteorFields()
        if #activeFields == 0 then
            if not findActiveMeteors() and (os.clock() - showerStart > 15) then
                break
            end
            task.wait(1.5)
            activeFields = findMeteorFields()
        end

        if #activeFields > 0 then
            roundsDone = roundsDone + 1
            log("Meteor", string.format("☄️ Метеоры на полях: %s (раунд %d)", table.concat(activeFields, ", "), roundsDone))

            for idx, fName in ipairs(activeFields) do
                if not alive() then break end
                local zPart = getFieldPart(fName)
                local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
                if zPart and root and alive() then
                    local safeGround = getGroundPos(zPart.Position)
                    log("Meteor", string.format("⚡ Перелет на метеоритное поле: %s...", fName))
                    moveRootToPosition(root, safeGround, 25)

                    -- Собираем падающие осколки и токены
                    local t0 = os.clock()
                    while alive() and (os.clock() - t0 < 12) do
                        local pFolder = Workspace:FindFirstChild("Particles")
                        if pFolder then
                            for _, disk in ipairs(pFolder:GetChildren()) do
                                local dn = string.lower(disk.Name)
                                if (string.find(dn, "warning", 1, true) or string.find(dn, "disk", 1, true) or string.find(dn, "meteor", 1, true)) then
                                    local dPos = worldPos(disk)
                                    if dPos then
                                        local d2 = (Vector3.new(dPos.X, 0, dPos.Z) - Vector3.new(safeGround.X, 0, safeGround.Z)).Magnitude
                                        if d2 < 70 then
                                            local targetG = Vector3.new(dPos.X, safeGround.Y, dPos.Z)
                                            moveRootToPosition(root, targetG, 4)
                                            task.wait(0.1)
                                        end
                                    end
                                end
                            end
                        end
                        collectTokensFor(2.5, function() return not alive() end, safeGround)
                    end
                end
            end
        else
            collectTokensFor(5, function() return not alive() end)
        end

        task.wait(1)
        if not findActiveMeteors() and (os.clock() - showerStart > 25) then
            break
        end
    end

    log("Meteor", "Метеоритный дождь завершен! Финальный сбор токенов 12 секунд...")
    collectTokensFor(12, function() return not alive() end)
    notifyAllWebhooks("Метеориты собраны!", "Метеоритный дождь успешно залутан!", "00f5a0")
    return true
end

-- ══════════════════════════════════════════════════════════════════════
--  ПЛАНТАТОРЫ (14 ТИПОВ: СБОР ПО % И АВТО-ПОСАДКА НА ПОЛЕ)
-- ══════════════════════════════════════════════════════════════════════
HopperData.ALL_PLANTER_TYPES = {
    "Paper Planter",
    "Plastic Planter",
    "Candy Planter",
    "Tacky Planter",
    "Pesticide Planter",
    "Red Clay Planter",
    "Blue Clay Planter",
    "Petal Planter",
    "Hydroponic Planter",
    "Heat-Treated Planter",
    "Ticket Planter",
    "Sticker Planter",
    "Festive Planter",
    "The Planter of Plenty",
}

HopperData.ALL_BSS_FIELDS = {
    "Sunflower Field", "Dandelion Field", "Mushroom Field", "Blue Flower Field",
    "Clover Field", "Strawberry Field", "Spider Field", "Bamboo Field",
    "Pineapple Patch", "Stump Field", "Cactus Field", "Pumpkin Patch",
    "Pine Tree Forest", "Rose Field", "Mountain Top Field", "Coconut Field", "Pepper Patch"
}

HopperData.ATLAS_PLANTER_INFO = {
	["Paper Planter"] = 1,
	["Ticket Planter"] = 2,
	["Sticker Planter"] = 3,
	["Festive Planter"] = 4,
	["Plastic Planter"] = 2,
	["Candy Planter"] = 4,
	["Red Clay Planter"] = 6,
	["Blue Clay Planter"] = 6,
	["Tacky Planter"] = 8,
	["Pesticide Planter"] = 10,
	["Hydroponic Planter"] = 12,
	["Heat-Treated Planter"] = 12,
	["Petal Planter"] = 14,
	["The Planter Of Plenty"] = 16,
	comforting = { "Pine Tree Forest", "Bamboo Field", "Dandelion Field" },
	invigorating = { "Pepper Patch", "Mountain Top Field", "Cactus Field", "Clover Field" },
	refreshing = { "Coconut Field", "Strawberry Field", "Blue Flower Field" },
	satisfying = { "Pumpkin Patch", "Pineapple Patch", "Sunflower Field" },
	motivating = { "Rose Field", "Spider Field", "Stump Field", "Mushroom Field" },
	timers = {},
	planters = {
		["Plastic Planter"] = {
			GrowthFields = {},
			NectarTypes = { satisfying = 1, comforting = 1, invigorating = 1, refreshing = 1, motivating = 1 },
		},
		["Ticket Planter"] = {
			GrowthFields = {},
			NectarTypes = { satisfying = 2, comforting = 2, invigorating = 2, refreshing = 2, motivating = 2 },
		},
		["Sticker Planter"] = {
			GrowthFields = {},
			NectarTypes = { satisfying = 2, comforting = 2, invigorating = 2, refreshing = 2, motivating = 2 },
		},
		["Festive Planter"] = {
			GrowthFields = {},
			NectarTypes = { satisfying = 3, comforting = 3, invigorating = 3, refreshing = 3, motivating = 3 },
		},
		["Candy Planter"] = {
			GrowthFields = { ["Coconut Field"] = 1.25, ["Strawberry Field"] = 1.25, ["Pineapple Patch"] = 1.25 },
			NectarTypes = { motivating = 1.2 },
		},
		["Red Clay Planter"] = {
			GrowthFields = {
				["Pepper Patch"] = 1.25,
				["Rose Field"] = 1.25,
				["Strawberry Field"] = 1.25,
				["Mushroom Field"] = 1.25,
			},
			NectarTypes = { invigorating = 1.2, satisfying = 1.2 },
		},
		["Blue Clay Planter"] = {
			GrowthFields = {
				["Blue Flower Field"] = 1.25,
				["Pine Tree Forest"] = 1.25,
				["Stump Field"] = 1.25,
				["Bamboo Field"] = 1.25,
			},
			NectarTypes = { refreshing = 1.2, comforting = 1.2 },
		},
		["Tacky Planter"] = {
			GrowthFields = {
				["Sunflower Field"] = 1.25,
				["Mushroom Field"] = 1.25,
				["Dandelion Field"] = 1.25,
				["Clover Field"] = 1.25,
				["Blue Flower Field"] = 1.25,
			},
			NectarTypes = { satisfying = 1.25, comforting = 1.25 },
		},
		["Pesticide Planter"] = {
			GrowthFields = { ["Strawberry Field"] = 1.3, ["Spider Field"] = 1.3, ["Bamboo Field"] = 1.3 },
			NectarTypes = { motivating = 1.3, satisfying = 1.3 },
		},
		["Hydroponic Planter"] = {
			GrowthFields = {
				["Blue Flower Field"] = 1.5,
				["Pine Tree Forest"] = 1.5,
				["Stump Field"] = 1.5,
				["Bamboo Field"] = 1.5,
			},
			NectarTypes = { refreshing = 1.4, comforting = 1.4 },
		},
		["Heat-Treated Planter"] = {
			GrowthFields = {
				["Pepper Patch"] = 1.5,
				["Rose Field"] = 1.5,
				["Strawberry Field"] = 1.5,
				["Mushroom Field"] = 1.5,
			},
			NectarTypes = { invigorating = 1.4, motivating = 1.4 },
		},
		["Petal Planter"] = {
			GrowthFields = {
				["Sunflower Field"] = 1.5,
				["Dandelion Field"] = 1.5,
				["Spider Field"] = 1.5,
				["Pineapple Patch"] = 1.5,
				["Coconut Field"] = 1.5,
			},
			NectarTypes = { satisfying = 1.5, comforting = 1.5 },
		},
		["The Planter Of Plenty"] = {
			GrowthFields = {
				["Mountain Top Field"] = 1.5,
				["Coconut Field"] = 1.5,
				["Pepper Patch"] = 1.5,
				["Stump Field"] = 1.5,
			},
			NectarTypes = {
				satisfying = 1.5,
				comforting = 1.5,
				invigorating = 1.5,
				refreshing = 1.5,
				motivating = 1.5,
			},
		},
	},
	swirled = {
		["Plastic Planter"] = { field = "Coconut Field", cooldown = 2628000 },
		["Candy Planter"] = { field = "Cactus Field", cooldown = 3110400 },
		["Red Clay Planter"] = { field = "Sunflower Field", cooldown = 2628000 },
		["Blue Clay Planter"] = { field = "Spider Field", cooldown = 2628000 },
		["Tacky Planter"] = { field = "Pumpkin Patch", cooldown = 2628000 },
		["Pesticide Planter"] = { field = "Strawberry Field", cooldown = 3110400 },
		["Heat-Treated Planter"] = { field = "Blue Flower Field", cooldown = 3110400 },
		["Hydroponic Planter"] = { field = "Mushroom Field", cooldown = 3110400 },
		["Petal Planter"] = { field = "Strawberry Field", cooldown = 2628000 },
	},
	caustic = {
		["Plastic Planter"] = { field = "Rose Field", cooldown = 2628000 },
		["Candy Planter"] = { field = "Mountain Top Field", cooldown = 3110400 },
		["Red Clay Planter"] = { field = "Clover Field", cooldown = 2628000 },
		["Blue Clay Planter"] = { field = "Clover Field", cooldown = 2628000 },
		["Tacky Planter"] = { field = "Bamboo Field", cooldown = 2628000 },
		["Heat-Treated Planter"] = { field = "Coconut Field", cooldown = 3110400 },
		["Hydroponic Planter"] = { field = "Coconut Field", cooldown = 3110400 },
		["Petal Planter"] = { field = "Dandelion Field", cooldown = 2628000 },
	},
}
HopperData.ATLAS_PLANTER_DEFAULTS = {
		enabled = false,
		method = "Manual",
		manual = {
			farmfield = false,
			planter1 = {
				harvest = false,
				plant = false,
				harvestatpercentage = true,
				harvestat = 100,
				harvestaftertime = false,
				timetoharvest = 4,
				ignoresmoking = false,
				planter = "Plastic Planter",
				field1 = "Dandelion Field",
				field2 = "None",
				field3 = "None",
				field4 = "None",
				lastfield = false,
			},
			planter2 = {
				harvest = false,
				plant = false,
				harvestatpercentage = true,
				harvestat = 100,
				harvestaftertime = false,
				timetoharvest = 4,
				ignoresmoking = false,
				planter = "Plastic Planter",
				field1 = "Dandelion Field",
				field2 = "None",
				field3 = "None",
				field4 = "None",
				lastfield = false,
			},
			planter3 = {
				harvest = false,
				plant = false,
				harvestatpercentage = true,
				harvestat = 100,
				harvestaftertime = false,
				timetoharvest = 4,
				ignoresmoking = false,
				planter = "Plastic Planter",
				field1 = "Dandelion Field",
				field2 = "None",
				field3 = "None",
				field4 = "None",
				lastfield = false,
			},
		},
		nectar = {
			preset = "Custom",
			allowedplanters = false,
			blacklistedfields = false,
			ignorefielddeg = true,
			ignoresmoking = false,
			farmfield = false,
			harvestatpercentage = false,
			harvestat = 100,
			harvestaftertime = true,
			timetoharvest = 2,
			comforting = false,
			motivating = false,
			satisfying = false,
			refreshing = false,
			invigorating = false,
			comfortingp = 1,
			motivatingp = 2,
			satisfyingp = 3,
			refreshingp = 4,
			invigoratingp = 5,
			comfortingmin2 = 16,
			motivatingmin2 = 16,
			satisfyingmin2 = 16,
			refreshingmin2 = 16,
			invigoratingmin2 = 16,
			comfortinglastfield = "",
			motivatinglastfield = "",
			satisfyinglastfield = "",
			refreshinglastfield = "",
			invigoratinglastfield = "",
		},
		cycles = {
			lastcycle = false,
			started = false,
			cycle1 = {
				planter1 = { planter = "None", field = "Dandelion Field" },
				planter2 = { planter = "None", field = "Dandelion Field" },
				planter3 = { planter = "None", field = "Dandelion Field" },
				ignoresmoking = false,
				harvestatpercentage = true,
				harvestat = 100,
				harvestaftertime = false,
				timetoharvest = 2,
			},
			cycle2 = {
				planter1 = { planter = "None", field = "Dandelion Field" },
				planter2 = { planter = "None", field = "Dandelion Field" },
				planter3 = { planter = "None", field = "Dandelion Field" },
				ignoresmoking = false,
				harvestatpercentage = true,
				harvestat = 100,
				harvestaftertime = false,
				timetoharvest = 2,
			},
			cycle3 = {
				planter1 = { planter = "None", field = "Dandelion Field" },
				planter2 = { planter = "None", field = "Dandelion Field" },
				planter3 = { planter = "None", field = "Dandelion Field" },
				ignoresmoking = false,
				harvestatpercentage = true,
				harvestat = 100,
				harvestaftertime = false,
				timetoharvest = 2,
			},
			cycle4 = {
				planter1 = { planter = "None", field = "Dandelion Field" },
				planter2 = { planter = "None", field = "Dandelion Field" },
				planter3 = { planter = "None", field = "Dandelion Field" },
				ignoresmoking = false,
				harvestatpercentage = true,
				harvestat = 100,
				harvestaftertime = false,
				timetoharvest = 2,
			},
			cycle5 = {
				planter1 = { planter = "None", field = "Dandelion Field" },
				planter2 = { planter = "None", field = "Dandelion Field" },
				planter3 = { planter = "None", field = "Dandelion Field" },
				ignoresmoking = false,
				harvestatpercentage = true,
				harvestat = 100,
				harvestaftertime = false,
				timetoharvest = 2,
			},
		},
		rewards = {
			enabled = false,
			smoothie = false,
			swirledwax = false,
			swirledwaxp = false,
			causticwax = false,
			causticwaxp = false,
		},
	}
HopperData.ATLAS_NECTAR_ICONS = {
			["8137322789"] = "Comforting",
			["8137317537"] = "Motivating",
			["8137320184"] = "Satisfying",
			["8137318809"] = "Refreshing",
			["8137321630"] = "Invigorating",
		}
-- Atlas planter data and harvest protocol adapted to Hopper's movement/collector.
local planterState={busy=false,nextCheck=0,cache={},cacheAt=0,status="Disabled",cycle=1,lastPlant={}}
local planterTypesCache
local function planterTypes()
    if planterTypesCache then return planterTypesCache end
    local ok,value=pcall(function() return require(game:GetService("ReplicatedStorage").PlanterTypes).GetTypes() end)
    if ok and type(value)=="table" then planterTypesCache=value; return value end
    return {}
end
local function getLocalPlantersTable()
    local ok,result=pcall(function()
        local module=require(game:GetService("ReplicatedStorage").LocalPlanters)
        local fn=module.CheckForNearbyHarvestablePlanters
        local getter=(debug and debug.getupvalue) or getupvalue
        if type(getter)~="function" then return nil end
        local a,b=getter(fn,1)
        if type(a)=="table" then return a end
        if type(b)=="table" then return b end
    end)
    return ok and result or nil
end
local function atlasPlanterCfg()
    if type(CONFIG.ATLAS_PLANTERS)~="table" then CONFIG.ATLAS_PLANTERS={} end
    local function merge(target,defaults)
        for key,value in pairs(defaults) do
            if target[key]==nil then target[key]=type(value)=="table" and {} or value end
            if type(value)=="table" then
                if type(target[key])~="table" then target[key]={} end
                merge(target[key],value)
            end
        end
    end
    merge(CONFIG.ATLAS_PLANTERS,HopperData.ATLAS_PLANTER_DEFAULTS)
    return CONFIG.ATLAS_PLANTERS
end
CONFIG.AUTO_HARVEST_PLANTERS=atlasPlanterCfg().enabled
local function planterPercent(model)
    local growth=model and model:FindFirstChild("GrowthPercent")
    return growth and math.clamp(tonumber(growth.Value) or 0,0,1)*100 or 0
end
function findMyActivePlanters(force)
    if not force and os.clock()-planterState.cacheAt<1 then return planterState.cache end
    local result={}
    local records=getLocalPlantersTable()
    local folder=Workspace:FindFirstChild("Planters")
    local types=planterTypes()
    if records then
        for _,record in pairs(records) do
            if type(record)=="table" and record.IsMine then
                local descriptor=types[record.Type]
                local name=descriptor and descriptor.DisplayName or tostring(record.Type or "")
                local pos=record.Position or (record.Model and worldPos(record.Model))
                local bulb
                if pos and folder then
                    for _,candidate in ipairs(folder:GetChildren()) do
                        if candidate.Name=="PlanterBulb" and candidate:FindFirstChild("Gui Attach")
                            and (candidate.Position-pos).Magnitude<10 then bulb=candidate; break end
                    end
                end
                if pos and record.ActorID~=nil then
                    local percent=planterPercent(bulb)
                    local field=getFieldForPos(pos,45)
                    local spores=bulb and bulb:FindFirstChild("PuffshroomSpores")
                    result[#result+1]={type=name,name=name,actorID=record.ActorID,model=bulb or record.Model,
                        position=pos,field=field or "Unknown Field",percent=percent,ready=percent>=100,
                        smoking=spores and spores.Enabled==true or false,
                        statusStr=string.format("%.0f%%",percent),growth=percent/100}
                end
            end
        end
    end
    table.sort(result,function(a,b) return tostring(a.actorID)<tostring(b.actorID) end)
    planterState.cache=result
    planterState.cacheAt=os.clock()
    return result
end
local function planterInventory()
    local ok,stats=pcall(function() return require(game:GetService("ReplicatedStorage").ClientStatCache).Get() end)
    local inventory={}
    if ok and type(stats)=="table" then
        for name,count in pairs(stats.Eggs or {}) do
            if string.find(name,"Planter",1,true) and (tonumber(count) or 0)>0 then inventory[name]=true end
        end
    end
    return inventory
end
local function currentNectars()
    local result={}
    local pg=player:FindFirstChild("PlayerGui")
    if not pg then return result end
    for i,obj in ipairs(pg:GetDescendants()) do
        if obj:IsA("ImageLabel") or obj:IsA("ImageButton") then
            local name=HopperData.ATLAS_NECTAR_ICONS[string.match(obj.Image,"%d+")]
            local bg=obj.Parent
            local bar=bg and bg:FindFirstChild("Bar")
            if name and bar and bar:IsA("GuiObject") then result[string.lower(name)]=bar.Size.Y.Scale*24 end
        end
        if i%128==0 then task.wait() end
    end
    return result
end
local function planterPresent(actor)
    for _,p in ipairs(findMyActivePlanters(true)) do if p.actorID==actor then return true end end
    return false
end
local function goPlanter(pos)
    local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if not root then return false end
    moveRootToPosition(root,getGroundPos(pos),12)
    return alive() and root.Parent and (root.Position-pos).Magnitude<18
end
local function harvestAtlasPlanter(planter)
    if not goPlanter(planter.position) then return false end
    local events=game:GetService("ReplicatedStorage"):FindFirstChild("Events")
    local remote=events and events:FindFirstChild("PlanterModelCollect")
    if not remote then planterState.status="PlanterModelCollect unavailable"; return false end
    for _=1,2 do
        if not planterPresent(planter.actorID) then break end
        remote:FireServer(planter.actorID)
        local untilAt=os.clock()+2
        repeat task.wait(0.2) until not alive() or not planterPresent(planter.actorID) or os.clock()>=untilAt
    end
    if not alive() or planterPresent(planter.actorID) then return false end
    HopperData.LOOT_REPORT_STATS.planters=(HopperData.LOOT_REPORT_STATS.planters or 0)+1
    collectTokensFor(planter.name=="The Planter Of Plenty" and 50 or 40,function() return not alive() end,planter.position,true)
    return true
end
local function plantAtlasPlanter(name,field)
    if not name or name=="None" or not field or field=="None" then return false end
    if os.clock()-(planterState.lastPlant[name] or -100)<30 then return false end
    local zone=getFieldPart(field)
    if not zone or not goPlanter(zone.Position) then return false end
    local events=game:GetService("ReplicatedStorage"):FindFirstChild("Events")
    local remote=events and events:FindFirstChild("PlayerActivesCommand")
    if not remote then return false end
    planterState.lastPlant[name]=os.clock()
    remote:FireServer({Name=name})
    local untilAt=os.clock()+3
    repeat
        task.wait(0.25)
        for _,p in ipairs(findMyActivePlanters(true)) do if p.name==name and p.field==field then return true end end
    until not alive() or os.clock()>untilAt
    return false
end
local function harvestDue(p,cfg)
    if cfg.ignoresmoking and p.smoking then return false end
    if p.ready then return true end
    if cfg.harvestatpercentage and p.percent>=(tonumber(cfg.harvestat) or 100) then return true end
    local hours=HopperData.ATLAS_PLANTER_INFO[p.name]
    return cfg.harvestaftertime and type(hours)=="number" and p.growth*hours>=(tonumber(cfg.timetoharvest) or 2)
end
local function slotFor(cfg,name)
    for i=1,3 do local slot=cfg["planter"..i]; if slot and slot.planter==name then return slot end end
end
function managePlanters()
    local cfg=atlasPlanterCfg()
    if not cfg.enabled or planterState.busy or os.clock()<planterState.nextCheck then return false end
    planterState.busy=true; planterState.nextCheck=os.clock()+10
    local ok,changed=pcall(function()
        local active=findMyActivePlanters(true)
        if not getLocalPlantersTable() then planterState.status="Real cannot read LocalPlanters"; return false end
        local method=cfg.method
        planterState.cycle=math.clamp(tonumber(cfg.cycles.lastcycle) or planterState.cycle,1,5)
        local cycle=cfg.cycles["cycle"..planterState.cycle]
        local harvested=false
        for _,p in ipairs(active) do
            local harvestCfg=method=="Nectar" and cfg.nectar or method=="Cycles" and cycle or slotFor(cfg.manual,p.name)
            if harvestCfg and (method~="Manual" or harvestCfg.harvest) and harvestDue(p,harvestCfg) then
                planterState.status="Harvesting "..p.name
                if harvestAtlasPlanter(p) then
                    harvested=true
                    if method=="Manual" then harvestCfg.lastfield=p.field end
                    for key,fields in pairs(HopperData.ATLAS_PLANTER_INFO) do
                        if type(fields)=="table" and table.find(fields,p.field) then cfg.nectar[key.."lastfield"]=p.field end
                    end
                end
            end
        end
        active=findMyActivePlanters(true)
        if method=="Cycles" and #active==0 and cfg.cycles.started and harvested then
            planterState.cycle=planterState.cycle%5+1
            cfg.cycles.lastcycle=planterState.cycle; cfg.cycles.started=false
            cycle=cfg.cycles["cycle"..planterState.cycle]
        end
        local inventory=planterInventory()
        local function occupied(name,field)
            for _,p in ipairs(active) do if p.name==name or p.field==field then return true end end
            return false
        end
        local function plant(name,field)
            if #active>=3 or not inventory[name] or occupied(name,field) then return false end
            planterState.status="Planting "..name.." · "..field
            if plantAtlasPlanter(name,field) then active=findMyActivePlanters(true); return true end
            return false
        end
        if method=="Nectar" and #active<3 then
            local n=cfg.nectar
            local levels=currentNectars()
            local candidates={}
            for _,key in ipairs({"comforting","motivating","satisfying","refreshing","invigorating"}) do
                if n[key] then candidates[#candidates+1]={key=key,level=levels[key] or 0,priority=n[key.."p"] or 5,min=n[key.."min2"] or 16} end
            end
            table.sort(candidates,function(a,b)
                local aLow,bLow=a.level<a.min,b.level<b.min
                if aLow~=bLow then return aLow end
                if a.priority~=b.priority then return a.priority<b.priority end
                return a.level<b.level
            end)
            for _=1,3 do
                if #active>=3 then break end
                local planted=false
                for _,candidate in ipairs(candidates) do
                    local key=candidate.key
                    local count=0
                    for _,p in ipairs(active) do if table.find(HopperData.ATLAS_PLANTER_INFO[key],p.field) then count+=1 end end
                    if count==0 or (count==1 and candidate.level<candidate.min) then
                        local best,bestField,bestScore=nil,nil,-1
                        for _,field in ipairs(HopperData.ATLAS_PLANTER_INFO[key]) do
                            if not (n.blacklistedfields and n.blacklistedfields[field]) and (n.ignorefielddeg or n[key.."lastfield"]~=field) then
                                for name,data in pairs(HopperData.ATLAS_PLANTER_INFO.planters) do
                                    if n.allowedplanters and n.allowedplanters[name] and inventory[name] and not occupied(name,field) then
                                        local score=(data.NectarTypes[key] or 0)+(data.GrowthFields[field] or 0)
                                        if score>bestScore then best,bestField,bestScore=name,field,score end
                                    end
                                end
                            end
                        end
                        if best and plant(best,bestField) then planted=true; break end
                    end
                end
                if not planted then break end
            end
        elseif method=="Manual" or method=="Cycles" then
            local slots=method=="Manual" and cfg.manual or cycle
            for i=1,3 do
                local slot=slots["planter"..i]
                if slot and (method~="Manual" or slot.plant) then
                    local field=slot.field or slot.field1
                    if method=="Manual" then
                        local fields={}
                        for j=1,4 do if slot["field"..j] and slot["field"..j]~="None" then fields[#fields+1]=slot["field"..j] end end
                        local last=table.find(fields,slot.lastfield)
                        field=fields[last and last%#fields+1 or 1]
                    end
                    if field and plant(slot.planter,field) then cfg.cycles.started=method=="Cycles" or cfg.cycles.started end
                end
            end
        end
        if saveNow then saveNow() end
        planterState.status="Ready · "..#active.."/3 planters"
        return harvested
    end)
    planterState.busy=false
    if not ok then planterState.status="Planters: "..tostring(changed); log("Planters",planterState.status); return false end
    return changed
end

local function atlasPlanterFarmField()
    local cfg=atlasPlanterCfg()
    if not cfg.enabled then return nil end
    if (cfg.method=="Manual" and cfg.manual.farmfield) or (cfg.method=="Nectar" and cfg.nectar.farmfield) then
        local first=findMyActivePlanters()[1]
        return first and first.field
    end
end

function findEligiblePuffshrooms()
    local results = {}
    local minR = HopperData.PUFF_RARITY_PRIORITY[CONFIG.PUFF_MIN_RARITY] or 1
    local minLvl = tonumber(CONFIG.PUFF_MIN_LEVEL) or 1
    local maxLvl = tonumber(CONFIG.PUFF_MAX_LEVEL) or 25

    for _, entry in ipairs(findPuffshrooms()) do
        local lk = "PUFF_MIN_LEVEL_" .. string.upper(entry.rarity)
        local minL = math.clamp(tonumber(CONFIG[lk]) or 0, 0, 30)
        if (HopperData.PUFF_RARITY_PRIORITY[entry.rarity] or 0) >= minR 
            and entry.level >= minL 
            and entry.level >= minLvl 
            and entry.level <= maxLvl then
            table.insert(results, entry)
        end
    end
    return results
end

function findPuffshroom()
    local ok, entries = pcall(findEligiblePuffshrooms)
    if not ok then return nil end
    if #entries > 0 then return entries[1].root, entries[1].rarity, entries[1].level end
    return nil
end

-- ══════════════════════════════════════════════════════════════════════
--  VICIOUS BEE (ШИП + РОУГ/ДИКИЙ ВИЦИУС, БЕЗ АТАКИ ПЧЕЛ ИГРОКОВ)
-- ══════════════════════════════════════════════════════════════════════
HopperData.VICIOUS_FIELD_ORDER = {
    ["clover field"] = 1, ["spider field"] = 2, ["cactus field"] = 3,
    ["mountain top field"] = 4, ["pepper patch"] = 5,
}

function isPlayerBee(obj)
    if not obj then return false end
    local ok, res = pcall(function()
        -- 1. Быстрые атрибуты и маркеры
        if obj:FindFirstChild("Owner") or obj:FindFirstChild("Player") or obj:FindFirstChild("Bot") then
            return true
        end
        if obj:GetAttribute("Owner") or obj:GetAttribute("Player") then
            return true
        end
        -- 2. Быстрая проверка предков (ульи, персонажи, пчелы)
        local cur = obj
        while cur and cur ~= Workspace do
            local n = string.lower(cur.Name)
            if n == "bees" or n == "characters" or n == "hiveplatforms" or n == "hives" or n == "honeycombs" then
                return true
            end
            cur = cur.Parent
        end
        -- 3. Descendant of any player's Character
        for _, plr in ipairs(game:GetService("Players"):GetPlayers()) do
            if plr.Character and obj:IsDescendantOf(plr.Character) then return true end
        end
        -- 4. Descendant of Workspace.Bees
        local beesFolder = Workspace:FindFirstChild("Bees")
        if beesFolder and obj:IsDescendantOf(beesFolder) then return true end
        return false
    end)
    return ok and res
end

function isViciousFieldAllowed(obj)
    local pos = worldPos(obj)
    if not pos then return false end
    local field = getFieldForPos(pos, 25)
    if not field then
        local dField = detectField(obj)
        if dField then
            local zones = Workspace:FindFirstChild("FlowerZones")
            local zPart = zones and zones:FindFirstChild(dField)
            if zPart and zPart:IsA("BasePart") then
                if (zPart.Position - pos).Magnitude <= 85 then
                    field = dField
                end
            end
        end
    end
    if type(field) ~= "string" or field == "" then return false end
    local normalized = string.lower(field):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    local idx = HopperData.VICIOUS_FIELD_ORDER[normalized]
    if not idx then return false end
    local first = math.clamp(math.floor(tonumber(CONFIG.VICIOUS_FIELD_FROM) or 1), 1, 5)
    local last = math.clamp(math.floor(tonumber(CONFIG.VICIOUS_FIELD_TO) or 5), 1, 5)
    if first > last then first, last = last, first end
    return idx >= first and idx <= last, normalized
end

local freshVicious = nil

function isViciousPart(obj)
    if not obj or isPlayerBee(obj) then return false end
    local ok, name = pcall(function() return obj.Name end)
    return ok and type(name) == "string"
        and string.find(string.lower(name), "vicious", 1, true) ~= nil
end

function getViciousTargetRoot(obj)
    if not obj or isPlayerBee(obj) then return nil end
    local current = obj
    local bestModel = nil
    while current and current ~= Workspace do
        if current:IsA("Model") and not isPlayerBee(current) then
            local n = string.lower(tostring(current.Name or ""))
            if string.find(n, "vicious", 1, true) then
                bestModel = current
            end
        end
        current = current.Parent
    end
    if bestModel then return bestModel end
    if obj:IsA("BasePart") and string.find(string.lower(tostring(obj.Name)), "vicious", 1, true) then
        return obj
    end
    local parentPart = obj:FindFirstAncestorWhichIsA("BasePart")
    if parentPart and not isPlayerBee(parentPart) and string.find(string.lower(tostring(parentPart.Name)), "vicious", 1, true) then
        return parentPart
    end
    return nil
end

-- Поиск шипа (Spike) дикого Вициуса строго в разрешенных полях
function findViciousSpikeInAllowedFields()
    local searchRoots = {}
    local p = Workspace:FindFirstChild("Particles")
    if p then
        local f2 = p:FindFirstChild("Folder2")
        if f2 then table.insert(searchRoots, f2) end
    end
    local m = Workspace:FindFirstChild("Monsters")
    if m then table.insert(searchRoots, m) end
    local h = Workspace:FindFirstChild("Happenings")
    if h then table.insert(searchRoots, h) end

    for _, root in ipairs(searchRoots) do
        local ok, children = pcall(function() return root:GetDescendants() end)
        if ok and children then
            for _, obj in ipairs(children) do
                local name = string.lower(tostring(obj.Name or ""))
                local isSpike = (name == "spike") or string.find(name, "vicious", 1, true)
                if isSpike and not isPlayerBee(obj) then
                    local pos = worldPos(obj)
                    if pos then
                        local allowed, fieldName = isViciousFieldAllowed(obj)
                        if allowed then
                            return obj, pos, fieldName
                        end
                    end
                end
            end
        end
    end
    return nil
end

function findVicious()
    -- 1. СТРОГАЯ ПРОВЕРКА: летим на Вициуса ТОЛЬКО если на нужном поле есть реальный шип!
    -- Это на 100% исключает атаку пчёл других игроков.
    local spikeObj, spikePos, fieldName = findViciousSpikeInAllowedFields()
    if not spikeObj then
        freshVicious = nil
        return nil
    end

    -- 2. Если шип есть, проверяем, не вылезла ли уже сама дикая пчела (модель монстра)
    local monstersFolder = Workspace:FindFirstChild("Monsters")
    local candidates = {}
    if monstersFolder then
        local okM, mDesc = pcall(function() return monstersFolder:GetDescendants() end)
        if okM and mDesc then
            for _, obj in ipairs(mDesc) do
                table.insert(candidates, obj)
            end
        end
    end
    local okW, wChildren = pcall(function() return Workspace:GetChildren() end)
    if okW and wChildren then
        for _, obj in ipairs(wChildren) do
            if obj:IsA("Model") then
                local n = string.lower(tostring(obj.Name or ""))
                if string.find(n, "vicious", 1, true) and not isPlayerBee(obj) then
                    table.insert(candidates, obj)
                end
            end
        end
    end

    for _, cand in ipairs(candidates) do
        local n = string.lower(tostring(cand.Name or ""))
        if string.find(n, "vicious", 1, true) and not isPlayerBee(cand) then
            local root = getViciousTargetRoot(cand) or cand
            if root and root.Parent and isViciousFieldAllowed(root) then
                freshVicious = root
                return root
            end
        end
    end

    -- 3. Если пчела ещё под землёй — летим прямо на шип (касание шипа активирует её появление)
    freshVicious = spikeObj
    return spikeObj
end

task.spawn(function()
    for _ = 1, 60 do
        if not alive() then return end
        local particles = Workspace:FindFirstChild("Particles")
        local f2 = particles and particles:FindFirstChild("Folder2")
        if f2 then
            local function onAdded(obj)
                if not alive() then return end
                local name = string.lower(tostring(obj.Name or ""))
                if (name == "spike" or string.find(name, "vicious", 1, true)) and not isPlayerBee(obj) then
                    freshVicious = obj
                end
            end
            local function onRemoving(obj)
                if freshVicious == obj then freshVicious = nil end
            end
            trackConn(f2.ChildAdded:Connect(onAdded))
            trackConn(f2.ChildRemoved:Connect(onRemoving))
            findVicious(); return
        end
        task.wait(1)
    end
end)

function viciousDefeatedMessageVisible()
    local needles = { "vicious bee has been defeated", "vicious bee defeated", "defeated vicious bee" }
    local pgui = player:FindFirstChildOfClass("PlayerGui")
    if not pgui then return false end
    local ok, descendants = pcall(function() return pgui:GetDescendants() end)
    if not ok then return false end
    for _, obj in ipairs(descendants) do
        if obj:IsA("TextLabel") and obj.Visible then
            local txt = string.lower(tostring(obj.Text or ""))
            for _, needle in ipairs(needles) do
                if string.find(txt, needle, 1, true) then return true end
            end
        end
    end
    return false
end

function fightVicious(vicious)
    if HopperData.AtlasIdle then HopperData.AtlasIdle.set(false) end
    if not vicious or not vicious.Parent then return false end
    vicious = getViciousTargetRoot(vicious) or vicious
    if not vicious or not vicious.Parent then return false end

    if not hasOwnHive() then
        pcall(ensureHiveClaimed)
    end

    local started = os.clock()
    setFlightNoclip(true)
    log("Vicious", "Шип/Вициус подтверждён; полёт сквозь стены на скорости 50-150")
    local hoverHeight = math.clamp(tonumber(CONFIG.VICIOUS_HOVER_HEIGHT) or 6, 3, 9)
    local lastDistance = math.huge
    local lastProgressAt = os.clock()
    local smoothedTarget = nil
    local lastFacingAt = 0

    while alive() and not flightStopRequested and vicious.Parent and os.clock() - started < 900 do
        if viciousDefeatedMessageVisible() then
            setFlightNoclip(false)
            return true
        end

        -- Если атаковали шип и появилась сама пчела — переключаемся на пчелу
        if vicious:IsA("BasePart") or not string.find(string.lower(tostring(vicious.Name or "")), "bee", 1, true) then
            local currentTarget = findVicious()
            if currentTarget and currentTarget ~= vicious and currentTarget.Parent then
                vicious = currentTarget
            end
        end

        local targetPos = worldPos(vicious)
        if not targetPos then
            local ok, p = pcall(function()
                if vicious:IsA("Attachment") then return vicious.WorldPosition end
                local part = vicious:FindFirstAncestorWhichIsA("BasePart")
                if part then return part.Position end
                local model = vicious:FindFirstAncestorWhichIsA("Model")
                if model then return model:GetPivot().Position end
                return nil
            end)
            if ok then targetPos = p end
        end
        if not targetPos then task.wait(0.1); continue end

        lastActiveTargetPos = targetPos
        local character = player.Character
        local hum = character and character:FindFirstChildOfClass("Humanoid")
        local root = character and character:FindFirstChild("HumanoidRootPart")
        if not root or not hum or hum.Health <= 0 then
            task.wait(0.25)
            continue
        end



        local dt = RunService.Heartbeat:Wait()
        dt = math.clamp(dt, 1/240, 1/20)
        if not smoothedTarget then smoothedTarget = targetPos
        else
            local blend = 1 - math.exp(-dt * 14)
            smoothedTarget = smoothedTarget:Lerp(targetPos, blend)
        end

        local goal = smoothedTarget + Vector3.new(0, hoverHeight, 0)
        local delta = goal - root.Position
        local distance = delta.Magnitude
        local speed = 100 -- Статичная скорость полета: 100 studs/s

        local desiredVelocity = Vector3.zero
        if distance > 1.8 then
            local desiredSpeed = math.min(speed, math.max(25, distance * 3.0))
            desiredVelocity = delta.Unit * desiredSpeed
        end
        local currentVelocity = root.AssemblyLinearVelocity
        local response = 1 - math.exp(-dt * 8)
        local nextVelocity = currentVelocity:Lerp(desiredVelocity, response)
        pcall(function()
            hum:ChangeState(Enum.HumanoidStateType.Freefall)
            local gravityCompensation = Vector3.new(0, Workspace.Gravity * dt, 0)
            root.AssemblyLinearVelocity = nextVelocity + gravityCompensation
            root.AssemblyAngularVelocity = root.AssemblyAngularVelocity:Lerp(Vector3.zero, response)
            if os.clock() - lastFacingAt > 0.35 then
                lastFacingAt = os.clock()
                local flatDelta = Vector3.new(delta.X, 0, delta.Z)
                if flatDelta.Magnitude > 1 then
                    hum:Move(flatDelta.Unit, false)
                else
                    hum:Move(Vector3.zero, false)
                end
            end
        end)

        if distance < lastDistance - 0.5 then
            lastDistance = distance
            lastProgressAt = os.clock()
        elseif os.clock() - lastProgressAt > 4 and distance > 25 then
            pcall(function() root.AssemblyLinearVelocity = delta.Unit * math.min(speed, 95) + Vector3.new(0, Workspace.Gravity * dt, 0) end)
            lastProgressAt = os.clock()
            lastDistance = distance
        end
    end
    setFlightNoclip(false)
    local defeated = viciousDefeatedMessageVisible() or not vicious.Parent
    if defeated then
        local kind = detectViciousKind(vicious)
        local pos = worldPos(vicious) or lastActiveTargetPos
        local fName = pos and getFieldForPos(pos)
        pcall(function() recordViciousDefeated(kind, fName) end)
    end
    return defeated
end

function detectViciousKind(obj)
    if string.find(string.lower(obj.Name or ""), "rogue", 1, true) then return "rogue" end
    return "wild"
end

-- ══════════════════════════════════════════════════════════════════════
--  ЗАЩИТА ОТ СЕРВЕРОВ ДРУЗЕЙ (АНТИ-ПАЛЕВО)
-- ══════════════════════════════════════════════════════════════════════
local friendJobIds = {}
local friendUserIds = {}
local lastFriendsCheckAt = 0

function updateFriendsList()
    if os.clock() - lastFriendsCheckAt < 20 and next(friendUserIds) ~= nil then
        return friendJobIds, friendUserIds
    end
    lastFriendsCheckAt = os.clock()
    friendJobIds = {}
    friendUserIds = {}

    -- 1. Получение списка друзей онлайн через Roblox Player API
    pcall(function()
        local online = player:GetFriendsOnline(200)
        if type(online) == "table" then
            for _, f in ipairs(online) do
                if f.VisitorId then
                    friendUserIds[tonumber(f.VisitorId)] = true
                end
                if f.GameId and f.GameId ~= "" then
                    friendJobIds[tostring(f.GameId)] = true
                end
            end
        end
    end)

    -- 2. Получение списка друзей через HTTP API (Roblox Presence)
    pcall(function()
        local url = "https://friends.roblox.com/v1/users/" .. tostring(player.UserId) .. "/friends/online"
        local res = game:HttpGet(url)
        local d = HttpService:JSONDecode(res)
        if d and d.data then
            for _, f in ipairs(d.data) do
                if f.id then
                    friendUserIds[tonumber(f.id)] = true
                end
                if f.userPresence and f.userPresence.gameId and f.userPresence.gameId ~= "" then
                    friendJobIds[tostring(f.userPresence.gameId)] = true
                end
            end
        end
    end)

    return friendJobIds, friendUserIds
end

function checkFriendInServer()
    if CONFIG.AVOID_FRIENDS == false then return false end
    updateFriendsList()
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= player then
            local isFriend = false
            if friendUserIds[plr.UserId] then
                isFriend = true
            else
                local ok, res = pcall(function() return player:IsFriendsWith(plr.UserId) end)
                if ok and res then
                    isFriend = true
                    friendUserIds[plr.UserId] = true
                end
            end
            if isFriend then
                return true, plr.Name
            end
        end
    end
    return false
end

-- Автоматическая экстренная эвакуация, если друг подключился на сервер во время работы
safeConnect(Players, "PlayerAdded", function(newPlr)
    if CONFIG.AVOID_FRIENDS == false or newPlr == player then return end
    task.wait(0.5)
    local isFriend = false
    if friendUserIds[newPlr.UserId] then
        isFriend = true
    else
        local ok, res = pcall(function() return player:IsFriendsWith(newPlr.UserId) end)
        if ok and res then isFriend = true end
    end
    if isFriend then
        log("Защита", string.format("Друг '%s' зашел на сервер! Немедленно меняю сервер ради приватности...", newPlr.Name))
        task.spawn(function()
            if hopRandom then hopRandom() end
        end)
    end
end, "friend_evacuate")

HopperData.SERVER_CACHE_FILE = "bss_known_servers.json"
local serverPoolCache = {}
local lastServerFetchAt = 0

local function loadKnownServersFromDisk()
    pcall(function()
        if _G.BSS_KNOWN_SERVERS and type(_G.BSS_KNOWN_SERVERS) == "table" and #_G.BSS_KNOWN_SERVERS > 0 then
            serverPoolCache = _G.BSS_KNOWN_SERVERS
        elseif HAS_FS and isfile and isfile(HopperData.SERVER_CACHE_FILE) then
            local raw = readfile(HopperData.SERVER_CACHE_FILE)
            local decoded = HttpService:JSONDecode(raw)
            if type(decoded) == "table" and #decoded > 0 then
                serverPoolCache = decoded
            end
        end
    end)
end
loadKnownServersFromDisk()

local function saveKnownServersToDisk()
    pcall(function()
        _G.BSS_KNOWN_SERVERS = serverPoolCache
        if HAS_FS and writefile and #serverPoolCache > 0 then
            writefile(HopperData.SERVER_CACHE_FILE, HttpService:JSONEncode(serverPoolCache))
        end
    end)
end

local function robustHttpGet(url)
    local req = (syn and syn.request) or (http and http.request) or http_request or request
    if type(req) == "function" then
        local ok, res = pcall(function()
            return req({
                Url = url,
                Method = "GET",
                Headers = {
                    ["User-Agent"] = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) Roblox/WinInet",
                    ["Accept"] = "application/json",
                },
            })
        end)
        if ok and res then
            local status = tonumber(res.StatusCode or res.Status or res.status_code) or 0
            local body = tostring(res.Body or res.body or res.data or "")
            if status >= 200 and status < 300 and body ~= "" then
                return body, status
            elseif body ~= "" then
                return body, status
            end
        end
    end
    local ok, res = pcall(function() return game:HttpGet(url) end)
    if ok and res and res ~= "" then
        return tostring(res), 200
    end
    return nil, 0
end

function getServerList(cursor)
    local pid = tonumber(CONFIG.PLACE_ID) or (game and game.PlaceId) or 1537690962
    local now = os.clock()

    -- Если есть недавний кэш и нет курсора, отдаем кэш
    if (not cursor or cursor == "") and #serverPoolCache > 10 and (now - lastServerFetchAt < 20) then
        return serverPoolCache, nil
    end

    local urls = {
        "https://games.roblox.com/v1/games/" .. tostring(pid) .. "/servers/Public?sortOrder=Asc&limit=100",
        "https://games.roblox.com/v1/games/" .. tostring(pid) .. "/servers/Public?limit=100",
    }
    if cursor and cursor ~= "" then
        urls = {
            "https://games.roblox.com/v1/games/" .. tostring(pid) .. "/servers/Public?sortOrder=Asc&limit=100&cursor=" .. tostring(cursor),
            "https://games.roblox.com/v1/games/" .. tostring(pid) .. "/servers/Public?limit=100&cursor=" .. tostring(cursor),
        }
    end

    local data = nil
    for _, url in ipairs(urls) do
        local raw = robustHttpGet(url)
        if raw and raw ~= "" then
            local okDec, decoded = pcall(function() return HttpService:JSONDecode(raw) end)
            if okDec and decoded and decoded.data and type(decoded.data) == "table" and #decoded.data > 0 then
                data = decoded
                break
            end
        end
        task.wait(0.2)
    end

    if data and data.data then
        lastServerFetchAt = now
        -- Пополняем persistent serverPoolCache
        for _, s in ipairs(data.data) do
            if s and s.id then
                local exists = false
                for _, ex in ipairs(serverPoolCache) do
                    if ex.id == s.id then
                        ex.playing = s.playing or ex.playing
                        ex.maxPlayers = s.maxPlayers or ex.maxPlayers
                        exists = true
                        break
                    end
                end
                if not exists then
                    table.insert(serverPoolCache, s)
                end
            end
        end
        while #serverPoolCache > 150 do
            table.remove(serverPoolCache, 1)
        end
        saveKnownServersToDisk()
        return data.data, data.nextPageCursor
    end

    -- Если запрос к API заблокирован 429 или дал ошибку, возвращаем серверы из пула!
    if #serverPoolCache > 0 then
        return serverPoolCache, nil
    end

    return nil, nil
end

-- ══════════════════════════════════════════════════════════════════════
--  ТЕЛЕПОРТЫ + BYPASS
-- ══════════════════════════════════════════════════════════════════════
local failedServers = {}
local attemptCounter = 0
local lastTeleportAt = 0
local lastAttemptId = 0

function rememberFailure(jobId)
    if jobId then failedServers[jobId] = os.clock() end
    attemptCounter += 1
end
function clearFailures() failedServers = {}; attemptCounter = 0 end
function isFailed(jobId) return jobId ~= nil and failedServers[jobId] ~= nil end
function pruneFailures()
    local now = os.clock()
    local ttl = tonumber(CONFIG.FAILED_TTL) or 90
    for id, t in pairs(failedServers) do
        if now - t > ttl then failedServers[id] = nil end
    end
end

-- Черный список последних посещенных серверов (Blacklist до 1000 серверов, изолирован для каждого аккаунта)
local visitedGlobalKey = "BSS_VISITED_" .. tostring(player and player.UserId or "local")
HopperData.VISITED_SERVERS_FILE = "bss_visited_" .. tostring(player and player.UserId or "local") .. ".json"
local recentVisitedServers = {}
local visitedServersSet = {}

-- Reservations are decided by the local broker, never by a client-side check alone.
local ServerSync={available=false,history={},blocked={},count=0,cycle=0,status="Connecting",departing=false}
function ServerSync.required()
    return CONFIG.REQUIRE_SERVER_SYNC==true or ServerSync.everConnected==true or ServerSync.retired==true
end
do
    local function raw(action,extra)
        local data={account=tostring(player.UserId),placeId=game.PlaceId,jobId=game.JobId,token=ServerSync.token}
        for key,value in pairs(extra or {}) do data[key]=value end
        if CONFIG.MODE=="looter" and ServerSync.graphicsDirty then
            data.searcherDisable3d=CONFIG.SEARCHER_DISABLE_3D==true
        end
        local req=(syn and syn.request) or (http and http.request) or http_request or request
        if type(req)~="function" then return nil end
        local ok,result=pcall(function()
            local response=req({Url="http://127.0.0.1:18889/servers/"..action,Method="POST",Timeout=3,
                Headers={["Content-Type"]="application/json"},Body=HttpService:JSONEncode(data)})
            local decoded=HttpService:JSONDecode(response.Body or response.body)
            if HAS_FS then pcall(function()
                local shared=HttpService:JSONDecode(readfile("bss_searcher_render.json"))
                if type(shared.disabled)=="boolean" then decoded.searcherDisable3d=shared.disabled end
            end) end
            if type(decoded.searcherDisable3d)=="boolean" then
                if not ServerSync.graphicsDirty or decoded.searcherDisable3d==CONFIG.SEARCHER_DISABLE_3D then
                    ServerSync.graphicsDirty=false
                    if CONFIG.SEARCHER_DISABLE_3D~=decoded.searcherDisable3d then
                        CONFIG.SEARCHER_DISABLE_3D=decoded.searcherDisable3d
                        if saveNow then saveNow() end
                    end
                    if CONFIG.MODE=="searcher" then
                        HopperData.setRendering(not decoded.searcherDisable3d)
                    end
                end
            end
            return decoded
        end)
        if ok and type(result)=="table" then return result end
    end
    local function apply(data)
        if not data then
            ServerSync.available=false; ServerSync.retryAt=os.clock()+2
            ServerSync.status=ServerSync.required() and "Sync offline · hops paused" or "Standalone · accounts not synchronized"
            return
        end
        if type(data.cycle)~="number" or type(data.count)~="number" then
            ServerSync.available=false; ServerSync.status="Update local sync server · hops paused"; return
        end
        if data.reason=="stale_session" then
            ServerSync.retired=true; ServerSync.available=false; ServerSync.status="Session replaced · hops paused"; return
        end
        ServerSync.available=true
        ServerSync.everConnected=true
        if tonumber(data.placeId)~=game.PlaceId or (tonumber(data.cycle) or 0)<ServerSync.cycle then return end
        local cycle=tonumber(data.cycle) or 1
        if cycle>ServerSync.cycle or data.count==1000 then
            -- The display counter may cycle; personal visit history remains permanent.
        end
        ServerSync.cycle=cycle; ServerSync.count=tonumber(data.count) or 0
        ServerSync.history={}; ServerSync.blocked={}
        for _,id in ipairs(data.visited or {}) do ServerSync.history[normalizeJobId(id)]=true end
        for _,list in ipairs({data.occupied or {},data.reserved or {}}) do
            for _,id in ipairs(list) do ServerSync.blocked[normalizeJobId(id)]=true end
        end
        ServerSync.status=data.ready and "Synced · reservations active" or "Sync warming up · hops paused"
    end
    function ServerSync.request(action,extra)
        if ServerSync.retired or not alive() then return nil end
        if os.clock()<(ServerSync.retryAt or 0) then return nil end
        if not ServerSync.token then
            while ServerSync.registering and alive() do task.wait(0.05) end
            if not ServerSync.token then
                ServerSync.registering=true
                local registration=raw("register")
                ServerSync.registering=false
                apply(registration)
                if not registration or not registration.token then return nil end
                ServerSync.token=registration.token
                ServerSync.collision=registration.reason=="occupied"
            end
        end
        local result=raw(action,extra)
        apply(result)
        if result and result.reason=="register_required" then ServerSync.token=nil end
        return result
    end
    function ServerSync.claim(jobId,placeId,forTask)
        local result=ServerSync.request("claim",{placeId=placeId,candidates={jobId},forTask=forTask==true})
        if not result and not ServerSync.required() then
            ServerSync.lastDeny=nil
            return true
        end
        if result and result.ok then
            ServerSync.target=result.jobId; ServerSync.targetPlace=placeId; ServerSync.lastDeny=nil; return true
        end
        ServerSync.lastDeny=result and result.reason or "offline"
        return false
    end
    function ServerSync.release()
        if ServerSync.target then
            local result=ServerSync.request("release",{jobId=ServerSync.target,placeId=ServerSync.targetPlace})
            if result and result.ok then ServerSync.target=nil end
        end
    end
    function ServerSync.presence(cancelDeparture)
        ServerSync.departing=false
        local result=ServerSync.request("presence",{cancelDeparture=cancelDeparture==true})
        ServerSync.collision=result and result.reason=="occupied"
        return result
    end
    function ServerSync.depart()
        ServerSync.departing=true
        ServerSync.request("depart")
    end
    function ServerSync.checked(jobId)
        local id=normalizeJobId(jobId)
        if ServerSync.lastChecked==id then return end
        if os.clock()-(ServerSync.lastCheckTry or -100)<5 then return end
        ServerSync.lastCheckTry=os.clock()
        local result=ServerSync.request("checked",{jobId=jobId})
        if result and result.ok then ServerSync.lastChecked=id end
    end
    function ServerSync.start()
        task.spawn(function()
            while alive() and not ServerSync.retired do
                if not ServerSync.departing then
                    ServerSync.presence()
                    if ServerSync.collision and ServerSync.onCollision then pcall(ServerSync.onCollision) end
                end
                task.wait(4)
            end
        end)
    end
end

function loadRecentVisited()
    pcall(function()
        if _G[visitedGlobalKey] and type(_G[visitedGlobalKey]) == "table" then
            recentVisitedServers = _G[visitedGlobalKey]
        elseif HAS_FS and isfile and isfile(HopperData.VISITED_SERVERS_FILE) then
            local raw = readfile(HopperData.VISITED_SERVERS_FILE)
            local decoded = HttpService:JSONDecode(raw)
            if type(decoded) == "table" then recentVisitedServers = decoded end
        end
        visitedServersSet = {}
        for _, id in ipairs(recentVisitedServers) do
            local norm = normalizeJobId(id)
            if norm ~= "" then visitedServersSet[norm] = true end
        end
    end)
end
loadRecentVisited()

function wasPersonallyVisited(jobId)
    return visitedServersSet[normalizeJobId(jobId)] == true
end

function addVisitedServer(jobId)
    if not jobId or jobId == "" then return end
    local norm = normalizeJobId(jobId)
    if norm == "" then return end
    visitedServersSet[norm] = true
    for i, id in ipairs(recentVisitedServers) do
        if normalizeJobId(id) == norm then table.remove(recentVisitedServers, i); break end
    end
    table.insert(recentVisitedServers, 1, jobId)
    _G[visitedGlobalKey] = recentVisitedServers
    pcall(function()
        if HAS_FS and writefile then
            writefile(HopperData.VISITED_SERVERS_FILE, HttpService:JSONEncode(recentVisitedServers))
        end
    end)
end

function isVisitedServer(jobId)
    if not jobId or jobId == "" then return true end
    local norm = normalizeJobId(jobId)
    if norm == "" then return true end
    if norm == normalizeJobId(game.JobId) then return true end
    return ServerSync.history[norm]==true or ServerSync.blocked[norm]==true or visitedServersSet[norm] == true
end

-- Checked servers are separate from attempted/failed teleports.
do
    local key="BSS_CHECKED_"..tostring(player.UserId)
    local file="bss_checked_"..tostring(player.UserId)..".json"
    local state={ids={},cycle=1,last=nil}
    local seen={}
    pcall(function()
        local saved=_G[key]
        if type(saved)~="table" and HAS_FS then
            local ok,raw=pcall(readfile,file)
            if ok then saved=HttpService:JSONDecode(raw) end
        end
        if type(saved)=="table" and type(saved.ids)=="table" then
            state.cycle=math.max(1,tonumber(saved.cycle) or 1)
            state.last=normalizeJobId(saved.last)
            for _,id in ipairs(saved.ids) do
                id=normalizeJobId(id)
                if id~="" and not seen[id] and #state.ids<1000 then seen[id]=true; state.ids[#state.ids+1]=id end
            end
        end
    end)
    local function save()
        _G[key]=state
        if HAS_FS then pcall(function() writefile(file,HttpService:JSONEncode(state)) end) end
    end
    local function clearHistory()
        -- Only the checked counter resets; never erase personal visit history.
    end
    function recordServerCheck(jobId)
        ServerSync.checked(jobId)
        if ServerSync.available then return ServerSync.count end
        local id=normalizeJobId(jobId)
        if id=="" then return #state.ids end
        if #state.ids>=1000 then
            if id==state.last then return 1000 end
            state.ids={}; seen={}; state.cycle+=1
            clearHistory()
        end
        if not seen[id] then
            seen[id]=true; state.ids[#state.ids+1]=id; state.last=id
            if #state.ids==1000 then clearHistory() end
            save()
        end
        return #state.ids
    end
    function getServerScanProgress()
        if ServerSync.available then return ServerSync.count,ServerSync.cycle end
        return #state.ids,state.cycle
    end
end

-- Добавляем текущий сервер в список посещенных навсегда
pcall(function() addVisitedServer(game.JobId) end)

function getCandidateServers()
    pruneFailures()
    updateFriendsList()

    local servers, nextCursor = getServerList()
    if not servers then return nil end

    -- Если на 1 странице мало серверов, догружаем 2 страницу для богатого выбора
    if nextCursor and #servers < 120 then
        local p2 = getServerList(nextCursor)
        if p2 and type(p2) == "table" then
            for _, s in ipairs(p2) do table.insert(servers, s) end
        end
    end

    local preferLow = CONFIG.PREFER_LOW_PLAYERS ~= false
    local minP = math.max(1, tonumber(CONFIG.MIN_PLAYERS) or 1)
    local maxP = math.max(minP, tonumber(CONFIG.MAX_PLAYERS) or 5)

    local out = {}
    local fallback = {}

    for _, s in ipairs(servers) do
        local sid = tostring(s.id or "")

        -- 1. СТРОГИЙ ЗАПРЕТ: Серверы друзей
        if CONFIG.AVOID_FRIENDS ~= false and friendJobIds[sid] then
            continue
        end

        -- 2. СТРОГИЙ ЗАПРЕТ: Текущий сервер, посещенные и сбойные (НИ ПРИ КАКИХ УСЛОВИЯХ НЕ ЗАХОДИТЬ)
        if sid == game.JobId or normalizeJobId(sid) == normalizeJobId(game.JobId) or isFailed(sid) or isVisitedServer(sid) then
            continue
        end

        -- 3. Разрешаем живые серверы (от 1 до maxPlayers - 1)
        local playing = tonumber(s.playing) or 0
        local maxPlr = tonumber(s.maxPlayers) or 6
        if playing < 1 or playing >= maxPlr then
            continue
        end

        -- 4. Проверка качества: пинг и fps (если переданы API)
        local ping = tonumber(s.ping) or 0
        local fps = tonumber(s.fps) or 60
        if (ping > 0 and ping > 300) or fps < 15 then
            continue
        end

        local entry = { id = sid, ping = ping, playing = playing }
        table.insert(fallback, entry)
        if preferLow then
            if playing >= minP and playing <= maxP then
                table.insert(out, entry)
            end
        else
            table.insert(out, entry)
        end
    end

    local pool = (#out > 0) and out or fallback
    if #pool == 0 then return {} end

    -- Перемешиваем пул для равномерного распределения, чтобы не долбиться всем ботам в один сервер
    for i = #pool, 2, -1 do
        local j = math.random(1, i)
        pool[i], pool[j] = pool[j], pool[i]
    end

    if preferLow then
        table.sort(pool, function(a, b)
            if a.playing ~= b.playing then
                return a.playing < b.playing
            end
            return (a.ping > 0 and b.ping > 0) and (a.ping < b.ping) or false
        end)
    end

    local limit = math.max(1, math.min(8, #pool))
    local best = {}
    for i = 1, limit do table.insert(best, pool[i].id) end
    return best
end

local pendingTarget, pendingAt, rejoinTries = nil, 0, 0
function resetRejoinTries() if rejoinTries > 0 then rejoinTries = 0 end end
function markTeleport(j) pendingTarget = j; pendingAt = os.clock(); resetRejoinTries() end
function clearTeleport() pendingTarget = nil; pendingAt = 0 end

local isTeleportInProgress = false
local recoveryThread, recoveryAttempts, nextRecoveryAt = nil, 0, 0
local errorSwap={pending=false,started=false}
local recoverySuspended = false

function hopTo(jobId, placeId, isTaskHop)
    if HopperData.AtlasIdle then HopperData.AtlasIdle.set(false) end
    if recoveryThread and coroutine.running() ~= recoveryThread then return false end
    if os.clock() < nextRecoveryAt then return false end
    if isTeleportInProgress and (os.clock() - lastTeleportAt < 10) then
        return false
    end

    -- Защита от блокировки прыжка: если рюкзак пуст, флаг конвертации сбрасывается
    if isConvertingHoney then
        local bp = getBackpackPollen()
        if not bp or not bp.current or bp.current <= 0 then
            isConvertingHoney = false
        else
            log("Телепорт", "Отмена прыжка: идет конвертация меда в улье!")
            return false
        end
    end

    local normTarget = normalizeJobId(jobId)
    local normCurrent = normalizeJobId(game.JobId)
    if not jobId or jobId == "" or normTarget == "" or normTarget == normCurrent then
        log("Телепорт", "Отмена: попытка прыжка на текущий же сервер!")
        return false
    end
    if wasPersonallyVisited(jobId) or (not isTaskHop and isVisitedServer(jobId)) then
        log("Телепорт", string.format("СТРОГИЙ ЗАПРЕТ: Сервер %s уже посещался! Отмена телепорта.", tostring(jobId):sub(1, 12)))
        return false
    end

    -- Concurrency guard: lock immediately before any yielding
    isTeleportInProgress = true
    lastAttemptId += 1
    lastTeleportAt = os.clock()

    local targetPlace=tonumber(placeId) or tonumber(CONFIG.PLACE_ID) or game.PlaceId
    if not ServerSync.claim(jobId,targetPlace,isTaskHop) or not alive() then
        isTeleportInProgress=false
        log("Sync","Сервер занят, уже проверен или локальная синхронизация недоступна")
        return false
    end
    -- Reserve locally before yielding so HUD and every mode reject this destination.
    addVisitedServer(jobId)

    -- ГАРАНТИЯ 3D РЕНДЕРА ПЕРЕД ТЕЛЕПОРТОМ (Предотвращает краш DirectX / D3D11 device loss)
    pcall(function()
        HopperData.setRendering(true)
    end)
    task.wait(0.12)

    markTeleport(jobId)
    flushSettings()
    armTeleportPersistence()
    if CONFIG.ENABLE_BYPASS then bypassNotify() end

    local pid = tonumber(placeId) or tonumber(CONFIG.PLACE_ID) or (game and game.PlaceId) or 1537690962
    log("Телепорт", string.format("Телепортируюсь на сервер %s (PlaceId: %d)...", tostring(jobId):sub(1, 12), pid))

    local ok, err = pcall(function()
        TeleportService:TeleportToPlaceInstance(pid, jobId, player)
    end)
    if not ok then
        isTeleportInProgress = false
        rememberFailure(jobId)
        ServerSync.release()
        log("Телепорт", "Сбой вызова TeleportToPlaceInstance: " .. tostring(err))
        if CONFIG.ENABLE_BYPASS then bypassRecover("teleport_fail") end
        return false
    end
    addVisitedServer(jobId)
    return true
end

ServerSync.onCollision=function()
    if isTeleportInProgress then return end
    recoverySuspended=true
    isConvertingHoney=false
    if Hopper and Hopper.Mode then pcall(function() Hopper.Mode:Stop() end) end
    hopRandom()
end

function hopRandom()
    if not ServerSync.available then
        ServerSync.presence()
        if not ServerSync.available and ServerSync.required() then return false end
    end

    -- Защита от зависшего флага конвертации
    if isConvertingHoney then
        local bp = getBackpackPollen()
        if not bp or not bp.current or bp.current <= 0 then
            isConvertingHoney = false
        else
            log("Телепорт", "Отмена прыжка: идет конвертация меда в улье!")
            return false
        end
    end
    armTeleportPersistence()

    -- 1. Поиск среди лучших кандидатов
    local candidates = getCandidateServers()
    if candidates and #candidates > 0 then
        for i = 1, math.min(6, #candidates) do
            local target = candidates[i]
            if target and target ~= game.JobId and hopTo(target) then return true end
            task.wait(0.3)
        end
    end

    -- 2. Если кандидаты в списке временных сбоев — сбрасываем список сбоев и пробуем снова
    clearFailures()
    candidates = getCandidateServers()
    if candidates and #candidates > 0 then
        for i = 1, math.min(6, #candidates) do
            local target = candidates[i]
            if target and target ~= game.JobId and hopTo(target) then return true end
            task.wait(0.3)
        end
    end

    -- 3. Резервный перебор ВСЕХ доступных серверов из кэша и API (СТРОГО sid ~= game.JobId)
    log("Телепорт", "Резервный перебор живых серверов...")
    local pool = {}
    if serverPoolCache and #serverPoolCache > 0 then
        for _, s in ipairs(serverPoolCache) do table.insert(pool, s) end
    end
    local fresh = getServerList()
    if fresh and type(fresh) == "table" then
        for _, s in ipairs(fresh) do table.insert(pool, s) end
    end

    if #pool > 0 then
        updateFriendsList()
        -- Перемешиваем пул для разнообразия
        for i = #pool, 2, -1 do
            local j = math.random(1, i)
            pool[i], pool[j] = pool[j], pool[i]
        end
        for _, s in ipairs(pool) do
            local sid = tostring(s.id or "")
            local p = tonumber(s.playing) or 0
            local maxP = tonumber(s.maxPlayers) or 6
            if sid ~= "" and sid ~= game.JobId and not isVisitedServer(sid)
                and (CONFIG.AVOID_FRIENDS == false or not friendJobIds[sid]) then
                if hopTo(sid) then return true end
                task.wait(0.25)
            end
        end
    end

    -- СТРОГИЙ ЗАПРЕТ: НИ В КОЕМ СЛУЧАЕ НЕ ВЫЗЫВАЕМ TeleportService:Teleport(placeId)!
    -- Именно он перезаходит на ТОТ ЖЕ САМЫЙ сервер!
    log("Телепорт", "Ожидаю появления новых серверов в пуле (без перезахода на старый)...")
    return false
end

-- СТОРОЖЕВОЙ ТАЙМЕР ЗАВИСШЕГО ПОДКЛЮЧЕНИЯ (ЗАЩИТА ОТ БЕСКОНЕЧНОЙ ЗАГРУЗКИ)
task.spawn(function()
    while true do
        if not alive() then return end
        task.wait(1)
        if pendingAt > 0 then
            if isConvertingHoney then
                clearTeleport()
            else
                local timeout = math.clamp(tonumber(CONFIG.CONNECT_TIMEOUT) or 20, 15, 60)
                if os.clock() - pendingAt >= timeout then
                    local target = pendingTarget
                    clearTeleport()
                    if target then
                        rememberFailure(target)
                        log("TP", string.format("Таймаут подключения (%dс) к серверу %s! Сервер завис на загрузке. Заношу в черный список и подключаюсь к новому серверу...", timeout, tostring(target)))
                    end

                    pcall(function()
                        if type(TeleportService.TeleportCancel) == "function" then
                            TeleportService:TeleportCancel()
                        end
                    end)

                    handleTeleportFailure("connection_timeout")
                end
            end
        end
    end
end)

function rejoinSame()
    armTeleportPersistence()
    hopRandom()
end

HopperData.RETRYABLE_TELEPORT_CODES = { [2]=true, [3]=true, [256]=true, [277]=true, [279]=true }
HopperData.MAX_REJOIN_TRIES = 5
function rejoinRetry(code)
    handleTeleportFailure("code_" .. tostring(code))
end

function handleTeleportFailure(reason)
    if errorSwap.pending then return end
    if not alive() or recoveryThread or os.clock() < nextRecoveryAt then return end
    if recoveryAttempts >= HopperData.MAX_REJOIN_TRIES then return end
    recoveryAttempts += 1
    local delay = math.min(30, 3 * 2^(recoveryAttempts-1))
    nextRecoveryAt = os.clock()+delay
    recoveryThread = coroutine.create(function()
        local ok, err = pcall(function()
            cancelRareTween()
            armTeleportPersistence()
            log("TP",string.format("Восстановление %d/%d через %dс: %s",recoveryAttempts,HopperData.MAX_REJOIN_TRIES,delay,tostring(reason)))
            task.wait(delay)
            if not alive() then return end
            isTeleportInProgress=false
            clearTeleport()
            hopRandom()
        end)
        if not ok then log("TP","Сбой восстановления: "..tostring(err)) end
        nextRecoveryAt=os.clock()+math.max(15,tonumber(CONFIG.CONNECT_TIMEOUT) or 20)
        recoveryThread=nil
    end)
    clearTeleport()
    task.spawn(recoveryThread)
end

-- Автоматический обход Ошибки 2 (Connection Failed / Reconnect) и дисконнектов
local disconnectCloseRequested=false
local swapAfterError256
local function closeDisconnectedClient(code,message)
    -- Compatibility entry point: recovery never shuts down the client.
    swapAfterError256("Error " .. tostring(code or "unknown") .. ": " .. tostring(message or ""))
end

swapAfterError256 = function(message)
    if errorSwap.pending or disconnectCloseRequested or not alive() then return end
    errorSwap.pending=true
    local attempt={}
    errorSwap.attempt=attempt
    recoverySuspended=true
    if recoveryThread then pcall(task.cancel,recoveryThread); recoveryThread=nil end
    if Hopper and Hopper.Mode then pcall(function() Hopper.Mode:Stop() end) end
    cancelRareTween()
    isConvertingHoney=false
    isTeleportInProgress=false
    nextRecoveryAt=0
    clearTeleport()
    local function fallback()
        if not alive() or disconnectCloseRequested or errorSwap.attempt~=attempt then return end
        errorSwap.pending=false
        recoverySuspended=false
        isTeleportInProgress=false
        task.delay(3,function()
            if alive() and errorSwap.attempt==attempt then swapAfterError256(message) end
        end)
    end
    -- This deadline also covers an HTTP request that never returns.
    task.delay(8,function()
        if not alive() or not errorSwap.pending or disconnectCloseRequested or errorSwap.attempt~=attempt then return end
        if errorSwap.started then task.delay(20,fallback) else fallback() end
    end)
    recoveryThread=coroutine.create(function()
        local ok,err=pcall(function()
            local target
            for _,server in ipairs(serverPoolCache or {}) do
                local id=tostring(server.id or "")
                local playing=tonumber(server.playing) or 0
                if id~="" and not isVisitedServer(id) and not isFailed(id)
                    and playing<(tonumber(server.maxPlayers) or 6)
                    and (CONFIG.AVOID_FRIENDS==false or not friendJobIds[id]) then
                    target=id; break
                end
            end
            if not target then
                local candidates=getCandidateServers()
                target=candidates and candidates[1]
            end
            if not alive() or disconnectCloseRequested then return end
            if target then
                log("TP","256: немедленный переход на другой сервер")
                if not hopTo(target) then fallback() end
            else fallback() end
        end)
        recoveryThread=nil
        if not ok then log("TP","256: "..tostring(err)); fallback() end
    end)
    task.spawn(recoveryThread)
end

local lastErrorBypass = 0
function checkAndBypassError()
    if not alive() or disconnectCloseRequested then return end
    if true then
        local nativeCode,nativeMessage
        pcall(function()
            local service=game:GetService("GuiService")
            nativeMessage=tostring(service:GetErrorMessage())
            nativeCode=tonumber(string.match(nativeMessage,"[Cc]ode:%s*(%d+)")) or service:GetErrorCode().Value
        end)
        if (nativeCode==256 or nativeCode==279 or nativeCode==1025) then
            swapAfterError256(nativeMessage); return
        end
        if CONFIG.CLOSE_ON_DISCONNECT and nativeCode and ((nativeCode>=256 and nativeCode<512) or nativeCode==1025) then
            closeDisconnectedClient(nativeCode,nativeMessage); return
        end
    end
    if not CONFIG.CLOSE_ON_DISCONNECT and (recoveryThread or os.clock()<nextRecoveryAt or recoveryAttempts>=HopperData.MAX_REJOIN_TRIES) then return end
    if not CONFIG.CLOSE_ON_DISCONNECT and os.clock() - lastErrorBypass < 2 then return end

    local promptGui = nil
    pcall(function()
        promptGui = CoreGui:FindFirstChild("RobloxPromptGui") or (gethui and gethui():FindFirstChild("RobloxPromptGui"))
    end)
    if not promptGui then return end

    local overlay = promptGui:FindFirstChild("promptOverlay")
    if not overlay then return end

    local errorPrompt = overlay:FindFirstChild("ErrorPrompt")
    if not errorPrompt or not errorPrompt.Visible then return end

    local fullText = ""
    for _, d in ipairs(errorPrompt:GetDescendants()) do
        if d:IsA("TextLabel") and d.Text and d.Text ~= "" then
            fullText = fullText .. " " .. d.Text
        end
    end

    local code = tonumber(string.match(fullText,"[Cc]ode:%s*(%d+)"))
    if not code then pcall(function() code=game:GetService("GuiService"):GetErrorCode().Value end) end
    if code==256 or code==279 or code==1025 then swapAfterError256(fullText); return end
    if CONFIG.CLOSE_ON_DISCONNECT and ((code and ((code>=256 and code<512) or code==1025)) or string.find(fullText,"Disconnected",1,true)) then
        closeDisconnectedClient(code,fullText); return
    end
    -- Retry connection failures; leave bans, kicks and access denials to the user.
    if code and not ({[2]=true,[3]=true,[256]=true,[260]=true,[261]=true,[262]=true,[266]=true,[277]=true,[279]=true})[code] then return end
    local isError2 = code ~= nil or string.find(fullText, "Error Code: 2")
        or string.find(fullText, "Error Code: 279")
        or string.find(fullText, "Error Code: 277")
        or string.find(fullText, "Error Code: 268")
        or string.find(fullText, "Error Code: 273")
        or string.find(fullText, "Error Code: 267")
        or string.find(fullText, "Error Code: 260")
        or string.find(fullText, "Error Code: 261")
        or string.find(fullText, "Error Code: 262")
        or string.find(fullText, "Connection Failed")
        or string.find(fullText, "Failed to connect")
        or string.find(fullText, "Disconnected")
        or string.find(fullText, "Lost connection")
        or string.find(fullText, "kicked")
        or string.find(fullText, "unexpected client")
        or string.find(fullText, "shut down")

    if isError2 then
        lastErrorBypass = os.clock()
        log("TP", "[ОБХОД 267/279/DISCONNECT] Найдено окно сбоя подключения: " .. fullText:sub(1, 80))

        recoverySuspended=true
        isConvertingHoney=false
        if Hopper and Hopper.Mode then pcall(function() Hopper.Mode:Stop() end) end
        handleTeleportFailure("disconnect_"..tostring(code or "unknown"))
    end
end

pcall(function()
    local GuiService = game:GetService("GuiService")
    trackConn(GuiService.ErrorMessageChanged:Connect(function()
        if not alive() then return end
        task.wait(0.05)
        pcall(checkAndBypassError)
    end))
end)

task.spawn(function()
    while true do
        if not alive() then return end
        pcall(checkAndBypassError)
        task.wait(0.25)
    end
end)

-- safeConnect уже объявлен в начале файла (для ранних подписок)

safeConnect(TeleportService, "TeleportInitFailed", function(plr, result, msg)
    if plr ~= player then return end

    -- Если предыдущий телепорт еще в обработке, не сбрасываем флаг и не спамим запросами
    if result == Enum.TeleportResult.IsTeleporting then
        return
    end
    if errorSwap.pending then
        errorSwap.pending=false
        local previousAttempt=errorSwap.attempt
        task.delay(3,function()
            if alive() and errorSwap.attempt==previousAttempt then swapAfterError256(msg) end
        end)
        return
    end
    teleportArmed=false
    ServerSync.release()
    ServerSync.presence(true)

    isTeleportInProgress = false
    pcall(function() HopperData.setRendering(true) end)

    local code = tonumber(string.match(tostring(msg or ""),"[Cc]ode:%s*(%d+)"))
    if CONFIG.CLOSE_ON_DISCONNECT and (code==279 or code==1025) then
        closeDisconnectedClient(code,msg); return
    end
    log("TP", "TeleportInitFailed: " .. tostring(result) .. " (" .. tostring(msg) .. ")")
    if code and HopperData.RETRYABLE_TELEPORT_CODES[code] then
        task.spawn(rejoinRetry, code); return
    end
    rememberFailure(nil)
    task.spawn(handleTeleportFailure, "TeleportInitFailed")
end, "TeleportInitFailed")

safeConnect(player, "OnTeleport", function(state)
    if state==Enum.TeleportState.InProgress and errorSwap.pending then errorSwap.started=true end
    if state==Enum.TeleportState.InProgress then ServerSync.depart() end
    if state == Enum.TeleportState.Started or state == Enum.TeleportState.InProgress then
        armTeleportPersistence()
    end
    if state == Enum.TeleportState.Failed then
        teleportArmed=false
        ServerSync.release()
        ServerSync.presence(true)
        rememberFailure(nil)
        task.spawn(handleTeleportFailure, "OnTeleport Failed")
    end
end, "OnTeleport")

safeConnect(game, "Close", function()
    flushSettings()
end, "game.Close")

-- ══════════════════════════════════════════════════════════════════════
--  РАЗНОВИДНОСТИ СПРУТОВ
-- ══════════════════════════════════════════════════════════════════════
HopperData.RARITY_PRIORITY = {
    supreme   = 8,
    mythic    = 7,
    festive   = 7,
    legendary = 6,
    epic      = 5,
    gummy     = 4,
    rare      = 3,
    moon      = 2,
    basic     = 1,
    common    = 1,
    normal    = 1,
    unknown   = 1,
}
HopperData.RARITY_LABEL = {
    supreme   = "👑 Supreme",
    mythic    = "🌟 Mythic",
    festive   = "🎄 Festive",
    legendary = "💠 Legendary",
    epic      = "🥇 Epic",
    gummy     = "🍬 Gummy",
    rare      = "🥈 Rare",
    moon      = "🌙 Moon",
    basic     = "🌱 Basic",
    common    = "⚪ Common",
}

function hueOf(color)
    local h, s, v = Color3.toHSV(color); return h or 0, s or 0, v or 0
end

HopperData.RARITY_WORDS = {
    { level="supreme",   words={"supreme"} },
    { level="mythic",    words={"mythic"} },
    { level="festive",   words={"festive"} },
    { level="gummy",     words={"gummy"} },
    { level="legendary", words={"legendary"} },
    { level="epic",      words={"epic"} },
    { level="rare",      words={"uncommon","rare"} },
    { level="moon",      words={"moon","lunar"} },
    { level="basic",     words={"common","normal","basic"} },
}
function matchWords(text)
    if not text or text == "" then return nil end
    local low = string.lower(text)
    for _, entry in ipairs(HopperData.RARITY_WORDS) do
        for _, w in ipairs(entry.words) do
            if string.find(low, w, 1, true) then return entry.level end
        end
    end
    return nil
end

function normalizeRarity(str)
    if not str then return "basic" end
    local s = string.lower(tostring(str))
    if string.find(s, "supreme", 1, true) then return "supreme" end
    if string.find(s, "mythic", 1, true) then return "mythic" end
    if string.find(s, "festive", 1, true) then return "festive" end
    if string.find(s, "legend", 1, true) then return "legendary" end
    if string.find(s, "epic", 1, true) then return "epic" end
    if string.find(s, "gummy", 1, true) then return "gummy" end
    if string.find(s, "rare", 1, true) or string.find(s, "uncommon", 1, true) then return "rare" end
    if string.find(s, "moon", 1, true) or string.find(s, "lunar", 1, true) then return "moon" end
    if string.find(s, "common", 1, true) or string.find(s, "normal", 1, true) or string.find(s, "basic", 1, true) then return "basic" end
    return "basic"
end

function sproutSparklesRate(sprout)
    local bestRate = nil
    local ok, descendants = pcall(function() return sprout:GetDescendants() end)
    if ok then
        for _, d in ipairs(descendants) do
            if d:IsA("ParticleEmitter") and string.lower(tostring(d.Name)) == "sparkles" then
                local rate = tonumber(d.Rate)
                if rate and (bestRate == nil or rate > bestRate) then bestRate = rate end
            end
        end
    end
    return bestRate
end

function sproutHasGlow(sprout)
    local function partGlows(obj)
        if obj:IsA("BasePart") and obj.Material == Enum.Material.Neon then return true end
        return false
    end
    if partGlows(sprout) then return true end
    local ok, descendants = pcall(function() return sprout:GetDescendants() end)
    if not ok then return false end
    for _, d in ipairs(descendants) do
        if partGlows(d) then return true end
    end
    return false
end

function detectRarity(sprout)
    if not sprout then return nil, "no-object" end

    -- 1. Проверка по имени самого объекта
    local ownName = string.lower(tostring(sprout.Name or ""))
    local own = matchWords(ownName)
    if own then return own, "own-name" end

    -- 2. Проверка по тексту внутри TextLabel / GUI
    local okGui, descendants = pcall(function() return sprout:GetDescendants() end)
    local maxPollenNum = 0
    if okGui and descendants then
        for _, d in ipairs(descendants) do
            if d:IsA("TextLabel") or d:IsA("TextButton") then
                local txt = string.lower(tostring(d.Text or ""))
                local found = matchWords(txt)
                if found and (string.find(txt, "sprout", 1, true) or string.find(txt, "supreme", 1, true)
                    or string.find(txt, "legendary", 1, true) or string.find(txt, "common", 1, true)
                    or string.find(txt, "rare", 1, true) or string.find(txt, "epic", 1, true)
                    or string.find(txt, "gummy", 1, true) or string.find(txt, "moon", 1, true)) then
                    return found, "gui-explicit"
                end
                local cleanDigits = string.gsub(txt, "[^%d]", "")
                local pVal = tonumber(cleanDigits)
                if pVal and pVal > maxPollenNum and pVal >= 50000 then
                    maxPollenNum = pVal
                end
            end
        end
    end

    -- 3. Проверка по атрибутам модели
    local okAttr, attrs = pcall(function() return sprout:GetAttributes() end)
    if okAttr and attrs then
        for k, v in pairs(attrs) do
            local key = string.lower(tostring(k))
            if key == "rarity" or key == "sprouttype" or key == "sproutrarity" or key == "type" then
                local found = matchWords(tostring(v))
                if found then return found, "attribute:" .. key end
            end
        end
    end

    -- 3.5 Проверка по дочерним объектам, текстурам и декалям (Moon / Epic)
    if okGui and descendants then
        for _, d in ipairs(descendants) do
            local dName = string.lower(tostring(d.Name or ""))
            if string.find(dName, "moon", 1, true) or string.find(dName, "lunar", 1, true) then
                return "moon", "descendant-name:" .. dName
            end
            if string.find(dName, "epic", 1, true) then
                return "epic", "descendant-name:" .. dName
            end
            if d:IsA("Decal") or d:IsA("Texture") then
                local tex = string.lower(tostring(d.Texture or ""))
                if string.find(tex, "moon", 1, true) or string.find(tex, "2007780300", 1, true) then
                    return "moon", "decal:moon"
                end
                if string.find(tex, "epic", 1, true) then
                    return "epic", "decal:epic"
                end
            end
            if d:IsA("Light") and d.Enabled and d.Brightness > 0 then
                local lh, lsat, lval = hueOf(d.Color)
                local ldeg = lh * 360
                -- Supreme: яркий зеленый свет
                if ldeg >= 75 and ldeg <= 155 and lsat >= 0.30 and lval >= 0.35 then
                    return "supreme", "light:supreme-green"
                -- Moon: насыщенный синий/голубой свет (СТРОГО НЕ БЕЛЫЙ! Белый свет по умолчанию есть у всех ростков)
                elseif ldeg >= 180 and ldeg <= 245 and lsat >= 0.40 and lval >= 0.40 then
                    return "moon", "light:moon-blue"
                end
            end
        end
    end

    -- Собираем все BasePart детали ростка
    local parts = {}
    if sprout:IsA("BasePart") then table.insert(parts, sprout) end
    if okGui and descendants then
        for _, d in ipairs(descendants) do
            if d:IsA("BasePart") then table.insert(parts, d) end
        end
    end

    -- 4. ВЫСШИЙ ПРИОРИТЕТ: СВЕТЯЩИЕСЯ NEON РОСТКИ (В BSS СВЕТЯТСЯ ТОЛЬКО ДВА: SUPREME И MOON!)
    -- Supreme = Люминесцентный зеленый Neon.
    -- Moon = Люминесцентный синий/голубой Neon или белое лунное свечение.
    for _, part in ipairs(parts) do
        local isNeon = (part.Material == Enum.Material.Neon)
        if isNeon then
            local h, sat, val = hueOf(part.Color)
            local deg = h * 360

            -- 👑 Supreme Sprout: яркий неоновый зеленый (80° - 155°)
            if deg >= 80 and deg <= 155 and sat >= 0.25 and val >= 0.35 then
                return "supreme", "sig:supreme-neon"
            end

            -- 🌙 Moon Sprout: неоновый синий / голубой / циан (165° - 265°)
            if deg >= 165 and deg <= 265 and sat >= 0.25 and val >= 0.30 then
                return "moon", "sig:moon-blue"
            end

            -- 🌙 Moon Sprout: белый неон (лунный свет)
            if sat < 0.15 and val >= 0.85 then
                return "moon", "sig:moon-white"
            end
        end
    end

    -- 5. ЦВЕТНЫЕ РОСТКИ БЕЗ НЕОНА И БЕЗ СВЕЧЕНИЯ (GUMMY, LEGENDARY, EPIC, RARE, BASIC)
    for _, part in ipairs(parts) do
        local h, sat, val = hueOf(part.Color)
        local deg = h * 360
        local r, g, b = part.Color.R, part.Color.G, part.Color.B
        local isGrey = math.abs(r - g) < 0.04 and math.abs(g - b) < 0.04 and math.abs(r - b) < 0.04

        -- 🍬 Gummy Sprout: прозрачный/полупрозрачный розовый/маджента (280° - 350°)
        if (part.Material == Enum.Material.Glass or part.Transparency > 0)
            and deg >= 280 and deg <= 350 and sat >= 0.42 and val >= 0.35 then
            return "gummy", "sig:gummy"
        end

        -- 💠 Legendary Sprout: бирюзовый/циан (160° - 198°), SmoothPlastic / Glass, СТРОГО НЕ NEON!
        if part.Material ~= Enum.Material.Neon and deg >= 160 and deg <= 198 and sat >= 0.25 and val >= 0.25 then
            return "legendary", "sig:legendary-teal"
        end

        -- 🥇 Epic Sprout: ЧИСТЫЙ ЗОЛОТОЙ/ЖЕЛТЫЙ БУТОН (36° - 60°)
        -- Требования: высокая яркость (val >= 0.75), насыщенное золото (sat >= 0.55),
        -- преобладание красного и зеленого (r >= 0.75, g >= 0.55, b <= 0.42).
        -- Это исключает коричневые/древесные стебли (r < 0.75 или val < 0.70), желто-зеленую траву (g > r) и грязь!
        if part.Material ~= Enum.Material.Neon and deg >= 36 and deg <= 60
            and sat >= 0.55 and val >= 0.75
            and r >= 0.75 and g >= 0.55 and b <= 0.42 and not isGrey then
            return "epic", "sig:epic-gold"
        end

        -- 🥈 Rare Sprout: СТРОГО серебристый/металлический/серый без зеленого оттенка
        local isGreenish = (g > r and g > b and (g - r) >= 0.01) or (deg >= 70 and deg <= 155)
        if not isGreenish and (part.Material == Enum.Material.Metal or part.Material == Enum.Material.Glass or part.Reflectance > 0.05 or isGrey)
            and sat < 0.15 and val >= 0.45 and val <= 0.95 then
            return "rare", "sig:rare"
        end
    end

    -- 6. ПРОВЕРКА ПО ПЫЛЬЦЕ (ЕСЛИ ЦВЕТ ЕЩЁ НЕ ПОДГРУЗИЛСЯ)
    if maxPollenNum >= 14000000 then
        -- 14M+ бывает ТОЛЬКО у Supreme (15M-750M) и Legendary (10M-500M)
        for _, part in ipairs(parts) do
            local h = hueOf(part.Color)
            local deg = h * 360
            if deg >= 75 and deg <= 155 then
                return "supreme", "sig:supreme-pollen"
            end
            if deg >= 160 and deg <= 200 then
                return "legendary", "sig:legendary-pollen"
            end
        end
    end

    -- 6.5 Дополнительная проверка по пыльце для Epic:
    -- Если пыльцы >= 6,500,000 на обычном поле, росток не может быть Basic (Common max на полях 1-5 уровня = 2.5M).
    if maxPollenNum >= 6500000 then
        for _, part in ipairs(parts) do
            local h, sat, val = hueOf(part.Color)
            local deg = h * 360
            if deg >= 32 and deg <= 64 and sat >= 0.40 and val >= 0.60 then
                return "epic", "sig:epic-pollen-gold"
            end
        end
    end

    -- 7. ЕСЛИ РЕДКОСТЬ НЕ ОПРЕДЕЛЕНА — ЭТО 100% COMMON (BASIC) РОСТОК!
    return "basic", "default:common"
end

function isRarityAtLeast(rarity, minimum)
    local got = rarity and HopperData.RARITY_PRIORITY[rarity]
    local minValue = HopperData.RARITY_PRIORITY[string.lower(tostring(minimum or "basic"))] or HopperData.RARITY_PRIORITY.basic
    return got ~= nil and got >= minValue
end

function isSproutEligible(sprout)
    local rarity, source = detectRarity(sprout)
    if not rarity then return false, nil, source end
    local rLow = string.lower(tostring(rarity))
    if rLow == "common" or rLow == "normal" then rLow = "basic" end

    -- Проверяем индивидуальный переключатель редкостей (ВКЛ / ВЫКЛ)
    if CONFIG.ALLOWED_SPROUT_RARITIES and type(CONFIG.ALLOWED_SPROUT_RARITIES) == "table" then
        if CONFIG.ALLOWED_SPROUT_RARITIES[rLow] ~= nil then
            return (CONFIG.ALLOWED_SPROUT_RARITIES[rLow] == true), rarity, source
        end
    end

    return isRarityAtLeast(rarity, CONFIG.MIN_RARITY), rarity, source
end

function findLootableSprout()
    local best, bestPriority = nil, -1
    local function consider(obj)
        if not obj or not isSprout(obj) or not worldPos(obj) then return end
        local eligible, rarity = isSproutEligible(obj)
        local priority = rarity and HopperData.RARITY_PRIORITY[rarity] or 0
        if eligible and priority > bestPriority then best, bestPriority = obj, priority end
    end
    if freshSprout and freshSprout.Parent then consider(freshSprout) end
    for _, folder in ipairs(sproutFolders) do
        if folder and folder.Parent then
            consider(folder)
            local okCh, chList = pcall(function() return folder:GetChildren() end)
            if okCh and chList then
                for _, child in ipairs(chList) do consider(child) end
            end
            local ok, descendants = pcall(function() return folder:GetDescendants() end)
            if ok and descendants then
                for _, child in ipairs(descendants) do consider(child) end
            end
        end
    end
    -- Прямой fallback по Workspace
    local h = Workspace:FindFirstChild("Happenings")
    if h then
        local hs = h:FindFirstChild("Sprouts")
        if hs then
            local okCh, chList = pcall(function() return hs:GetChildren() end)
            if okCh and chList then
                for _, child in ipairs(chList) do consider(child) end
            end
            local okH, hDesc = pcall(function() return hs:GetDescendants() end)
            if okH and hDesc then
                for _, child in ipairs(hDesc) do consider(child) end
            end
        end
    end
    local ws = Workspace:FindFirstChild("Sprouts")
    if ws then
        local okWCh, wChList = pcall(function() return ws:GetChildren() end)
        if okWCh and wChList then
            for _, child in ipairs(wChList) do consider(child) end
        end
        local okW, wDesc = pcall(function() return ws:GetDescendants() end)
        if okW and wDesc then
            for _, child in ipairs(wDesc) do consider(child) end
        end
    end
    local part = Workspace:FindFirstChild("Particles") and Workspace.Particles:FindFirstChild("Folder2")
    if part then
        local okP, pDesc = pcall(function() return part:GetDescendants() end)
        if okP and pDesc then
            for _, child in ipairs(pDesc) do consider(child) end
        end
    end
    return best
end

function findAnySprout()
    -- 1. Сначала прямой поиск в Happenings.Sprouts
    local h = Workspace:FindFirstChild("Happenings")
    if h then
        local hs = h:FindFirstChild("Sprouts")
        if hs then
            local okCh, chList = pcall(function() return hs:GetChildren() end)
            if okCh and chList then
                for _, child in ipairs(chList) do
                    if isSprout(child) and isSproutAlive(child) and worldPos(child) then return child end
                end
            end
            local okH, hDesc = pcall(function() return hs:GetDescendants() end)
            if okH and hDesc then
                for _, child in ipairs(hDesc) do
                    if isSprout(child) and isSproutAlive(child) and worldPos(child) then return child end
                end
            end
        end
    end

    -- 2. Прямой поиск в Workspace.Sprouts
    local ws = Workspace:FindFirstChild("Sprouts")
    if ws then
        local okWCh, wChList = pcall(function() return ws:GetChildren() end)
        if okWCh and wChList then
            for _, child in ipairs(wChList) do
                if isSprout(child) and isSproutAlive(child) and worldPos(child) then return child end
            end
        end
        local okW, wDesc = pcall(function() return ws:GetDescendants() end)
        if okW and wDesc then
            for _, child in ipairs(wDesc) do
                if isSprout(child) and isSproutAlive(child) and worldPos(child) then return child end
            end
        end
    end

    -- 3. Проверяем лучший подходящий росток по фильтрам редкости
    local s = findLootableSprout()
    if s and isSproutAlive(s) and worldPos(s) then return s end

    -- 4. Затем общий поиск findSprout
    s = findSprout()
    if s and isSproutAlive(s) and worldPos(s) then return s end

    -- 5. Прямой поиск в Workspace.Particles.Folder2
    local part = Workspace:FindFirstChild("Particles") and Workspace.Particles:FindFirstChild("Folder2")
    if part then
        local okP, pDesc = pcall(function() return part:GetDescendants() end)
        if okP and pDesc then
            for _, child in ipairs(pDesc) do
                if isSprout(child) and isSproutAlive(child) and worldPos(child) then return child end
            end
        end
    end

    -- 6. Прямой поиск по прямым потомкам Workspace
    local okCh, chList = pcall(function() return Workspace:GetChildren() end)
    if okCh and chList then
        for _, child in ipairs(chList) do
            if isSprout(child) and isSproutAlive(child) and worldPos(child) then return child end
        end
    end

    return nil
end

-- ══════════════════════════════════════════════════════════════════════
--  УЛЕЙ / HONEY / РЮКЗАК / ТОКЕНЫ
-- ══════════════════════════════════════════════════════════════════════

function promptWorldPos(prompt)
    if not prompt or not prompt.Parent then return nil end
    local parent = prompt.Parent
    local ok, pos = pcall(function()
        if parent:IsA("Attachment") then return parent.WorldPosition end
        if parent:IsA("BasePart") then return parent.Position end
        if parent:IsA("Model") then return parent:GetPivot().Position end
        local part = parent:FindFirstAncestorWhichIsA("BasePart")
        if part then return part.Position end
        local model = parent:FindFirstAncestorWhichIsA("Model")
        if model then return model:GetPivot().Position end
        return nil
    end)
    if ok and pos then return pos end
    return worldPos(parent)
end

function findPromptByKeyword(keyword)
    local needle = string.lower(tostring(keyword or ""))
    local results = {}
    local searchRoots = {}
    local hp = Workspace:FindFirstChild("HivePlatforms")
    if hp then table.insert(searchRoots, hp) end
    local npc = Workspace:FindFirstChild("NPCs")
    if npc then table.insert(searchRoots, npc) end
    local hap = Workspace:FindFirstChild("Happenings")
    if hap then table.insert(searchRoots, hap) end

    local descendants = {}
    for _, root in ipairs(searchRoots) do
        local ok, desc = pcall(function() return root:GetDescendants() end)
        if ok and desc then
            for _, d in ipairs(desc) do table.insert(descendants, d) end
        end
    end
    if #descendants == 0 then
        local ok, d = pcall(function() return Workspace:GetChildren() end)
        if ok and d then descendants = d end
    end
    local words = {}
    for word in string.gmatch(needle, "%S+") do table.insert(words, word) end
    local isLookingForClaim = string.find(needle, "claim", 1, true) or string.find(needle, "занять", 1, true)
    for _, obj in ipairs(descendants) do
        if obj:IsA("ProximityPrompt") then
            local parts = {
                tostring(obj.ActionText or ""), tostring(obj.ObjectText or ""), tostring(obj.Name or "")
            }
            local ancestor = obj.Parent
            for _ = 1, 4 do
                if not ancestor then break end
                table.insert(parts, tostring(ancestor.Name or ""))
                ancestor = ancestor.Parent
            end
            local haystack = string.lower(table.concat(parts, " "))
            local matched = false
            if needle == "" then
                matched = true
            elseif isLookingForClaim then
                matched = string.find(haystack, "claim", 1, true) or string.find(haystack, "занять", 1, true)
            else
                matched = string.find(haystack, needle, 1, true) ~= nil
                if not matched and #words > 0 then
                    matched = true
                    for _, word in ipairs(words) do
                        if not string.find(haystack, word, 1, true) then matched = false; break end
                    end
                end
            end
            if matched then
                local slot = obj.Parent
                local pos = promptWorldPos(obj)
                if pos then table.insert(results, { prompt=obj, slot=slot, pos=pos }) end
            end
        end
    end
    return results
end

function findPromptNearPosition(keyword, position, maxDistance)
    if not position then return nil end
    local best, bestD = nil, maxDistance or 25
    local prompts = findPromptByKeyword(keyword)
    for _, entry in ipairs(prompts) do
        local d = (entry.pos - position).Magnitude
        if d < bestD then
            best, bestD = entry, d
        end
    end
    return best
end

function findYellowHivePads()
    local results = {}
    local hp = Workspace:FindFirstChild("HivePlatforms")
    if not hp then return results end
    local ok, descendants = pcall(function() return hp:GetDescendants() end)
    if not ok then return results end
    for _, obj in ipairs(descendants) do
        if obj:IsA("BasePart")
            and (obj.Shape == Enum.PartType.Cylinder or obj.Shape == Enum.PartType.Ball) then
            local c = obj.Color
            local r, g, b = c.R, c.G, c.B
            if r > 0.85 and g > 0.75 and b < 0.5 and obj.Position.Y < 100 then
                table.insert(results, { part=obj, pos=obj.Position })
            end
        end
    end
    return results
end

-- Точный улей, занятый на ТЕКУЩЕМ сервере (сбрасывается на каждом новом сервере)
myClaimedHiveSlot = nil
myClaimedHivePos = nil
local cachedHiveSlot = nil
local cachedHivePos = nil
_G.BSS_CLAIMED_HIVE_POS = nil

function saveMyHivePos(pos)
    if not pos or typeof(pos) ~= "Vector3" then return end
    cachedHivePos = pos
    myClaimedHivePos = pos
    _G.BSS_CLAIMED_HIVE_POS = pos
    log("Улей", string.format("Свой улей закреплен: %.1f, %.1f, %.1f", pos.X, pos.Y, pos.Z))
end

function loadSavedHivePos()
    if myClaimedHivePos and typeof(myClaimedHivePos) == "Vector3" then return myClaimedHivePos end
    if cachedHivePos and typeof(cachedHivePos) == "Vector3" then return cachedHivePos end
    if _G.BSS_CLAIMED_HIVE_POS and typeof(_G.BSS_CLAIMED_HIVE_POS) == "Vector3" then
        return _G.BSS_CLAIMED_HIVE_POS
    end
    return nil
end

-- Прямой поиск промпта Make Honey своего улья в Workspace
function findMyHivePromptAndPos()
    local roots = {}
    local hp = Workspace:FindFirstChild("HivePlatforms")
    if hp then table.insert(roots, hp) end
    local hc = Workspace:FindFirstChild("Honeycombs")
    if hc then table.insert(roots, hc) end

    for _, root in ipairs(roots) do
        local ok, children = pcall(function() return root:GetDescendants() end)
        if ok and children then
            for _, obj in ipairs(children) do
                if obj:IsA("ProximityPrompt") then
                    local act = string.lower(tostring(obj.ActionText or ""))
                    local objTxt = string.lower(tostring(obj.ObjectText or ""))
                    if string.find(act, "make", 1, true) or string.find(act, "honey", 1, true)
                        or string.find(objTxt, "make", 1, true) or string.find(objTxt, "honey", 1, true) then
                        local p = promptWorldPos(obj)
                        if p then return obj, p end
                    end
                end
            end
        end
    end

    -- Fallback: смотрим все модели в Workspace с именем hive
    local okW, wChildren = pcall(function() return Workspace:GetChildren() end)
    if okW and wChildren then
        for _, obj in ipairs(wChildren) do
            local n = string.lower(obj.Name)
            if string.find(n, "hive", 1, true) or string.find(n, "honey", 1, true) then
                local okD, d = pcall(function() return obj:GetDescendants() end)
                if okD and d then
                    for _, x in ipairs(d) do
                        if x:IsA("ProximityPrompt") then
                            local act = string.lower(tostring(x.ActionText or ""))
                            if string.find(act, "make", 1, true) or string.find(act, "honey", 1, true) then
                                local p = promptWorldPos(x)
                                if p then return x, p end
                            end
                        end
                    end
                end
            end
        end
    end
    return nil, nil
end

function getHivePlatformRecords()
    local records = {}
    local folder = Workspace:FindFirstChild("HivePlatforms") or Workspace:FindFirstChild("Hives")
    if not folder then return records end
    for _, model in ipairs(folder:GetChildren()) do
        if model:IsA("Model") or model:IsA("Folder") then
            local hiveRef = model:FindFirstChild("Hive")
            local playerRef = model:FindFirstChild("PlayerRef")
                or model:FindFirstChild("Player")
                or model:FindFirstChild("Owner")
                or model:FindFirstChildWhichIsA("ObjectValue")
                or model:FindFirstChildWhichIsA("StringValue")
            local platform = model:FindFirstChild("Circle")
                or model:FindFirstChild("Circle2")
                or model:FindFirstChild("Platform")
                or model:FindFirstChild("Pad")
                or model:FindFirstChildWhichIsA("BasePart")
            if not platform then
                for _, desc in ipairs(model:GetDescendants()) do
                    if desc:IsA("BasePart") and (desc.Name == "Circle" or desc.Name == "Pad" or desc.Name == "Platform") then
                        platform = desc
                        break
                    end
                end
            end
            if platform and platform:IsA("BasePart") then
                table.insert(records, {
                    model = model,
                    hiveRef = hiveRef,
                    playerRef = playerRef,
                    platform = platform,
                    pos = platform.Position,
                })
            end
        end
    end
    return records
end

function findAssignedHiveSlot()
    -- 0. Если улей уже был занят нами на этом сервере
    if myClaimedHiveSlot and myClaimedHiveSlot.pos then
        return myClaimedHiveSlot
    end
    if cachedHiveSlot and cachedHiveSlot.pos then
        return cachedHiveSlot
    end

    -- 1. Проверяем records в HivePlatforms СТРОГО по имени, DisplayName или UserId нашего аккаунта!
    local ok, records = pcall(getHivePlatformRecords)
    if ok and records then
        local myName = string.lower(player.Name)
        local myDisplay = player.DisplayName and string.lower(player.DisplayName) or nil
        local myId = tostring(player.UserId)

        for _, slot in ipairs(records) do
            local isMe = false
            if slot.playerRef then
                local val = slot.playerRef.Value
                if val == player or (player.Character and val == player.Character) then
                    isMe = true
                elseif type(val) == "string" and (string.lower(val) == myName or (myDisplay and string.lower(val) == myDisplay)) then
                    isMe = true
                elseif tostring(val) == player.Name or (myDisplay and tostring(val) == player.DisplayName) then
                    isMe = true
                end
            end

            if not isMe and slot.model then
                local ownerAttr = slot.model:GetAttribute("Owner") or slot.model:GetAttribute("Player") or slot.model:GetAttribute("UserId")
                if ownerAttr then
                    local sAttr = string.lower(tostring(ownerAttr))
                    if sAttr == myName or (myDisplay and sAttr == myDisplay) or tostring(ownerAttr) == myId then
                        isMe = true
                    end
                end
            end

            -- Проверяем табличку улья (TextLabel)
            if not isMe and slot.model then
                for _, d in ipairs(slot.model:GetDescendants()) do
                    if d:IsA("TextLabel") then
                        local txt = string.lower(tostring(d.Text or ""))
                        if txt == myName or (myDisplay and txt == myDisplay) then
                            isMe = true
                            break
                        end
                    end
                end
            end

            if isMe then
                myClaimedHiveSlot = slot
                myClaimedHivePos = slot.pos
                cachedHiveSlot = slot
                cachedHivePos = slot.pos
                _G.BSS_CLAIMED_HIVE_POS = slot.pos
                return slot
            end
        end
    end

    -- 3. Проверяем Workspace.Honeycombs (ульи игроков с табличками имени)
    local hc = Workspace:FindFirstChild("Honeycombs")
    if hc then
        local myName = string.lower(player.Name)
        local myDisplay = player.DisplayName and string.lower(player.DisplayName) or nil
        for _, hModel in ipairs(hc:GetChildren()) do
            local isHcMe = false
            local o = hModel:FindFirstChild("Owner") or hModel:FindFirstChild("Player")
            if o and (o.Value == player or string.lower(tostring(o.Value)) == myName) then
                isHcMe = true
            end
            if not isHcMe then
                local oAttr = hModel:GetAttribute("Owner") or hModel:GetAttribute("Player")
                if oAttr and (oAttr == player.UserId or string.lower(tostring(oAttr)) == myName) then
                    isHcMe = true
                end
            end
            if not isHcMe then
                for _, d in ipairs(hModel:GetDescendants()) do
                    if d:IsA("TextLabel") then
                        local txt = string.lower(tostring(d.Text or ""))
                        if txt == myName or (myDisplay and txt == myDisplay)
                            or string.find(txt, myName, 1, true)
                            or (myDisplay and string.find(txt, myDisplay, 1, true)) then
                            isHcMe = true
                            break
                        end
                    end
                end
            end
            if isHcMe then
                local hcPos = hModel:GetPivot().Position
                local records = getHivePlatformRecords()
                local bestSlot, bestDist = nil, math.huge
                for _, s in ipairs(records) do
                    local d = (s.pos - hcPos).Magnitude
                    if d < bestDist then
                        bestDist = d
                        bestSlot = s
                    end
                end
                if bestSlot then
                    cachedHiveSlot = bestSlot
                    cachedHivePos = bestSlot.pos
                    _G.BSS_CLAIMED_HIVE_POS = bestSlot.pos
                    return bestSlot
                else
                    local fallbackSlot = { pos = hcPos, model = hModel, platform = hModel, prompt = nil }
                    cachedHiveSlot = fallbackSlot
                    cachedHivePos = hcPos
                    _G.BSS_CLAIMED_HIVE_POS = hcPos
                    return fallbackSlot
                end
            end
        end
    end

    return nil
end

function slotIsFree(slot)
    if not slot then return false end
    if slot.playerRef and slot.playerRef.Value == nil then return true end
    if slot.model then
        for _, d in ipairs(slot.model:GetDescendants()) do
            if d:IsA("ProximityPrompt") then
                local txt = string.lower(tostring(d.ActionText or ""))
                if string.find(txt, "claim", 1, true) or string.find(txt, "занять", 1, true) then
                    return true
                end
            end
        end
    end
    return false
end

function claimHive()
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
    if not root or not hum or hum.Health <= 0 then return false end

    -- Если улей уже РЕАЛЬНО занят нами на текущем сервере
    local assigned = findAssignedHiveSlot()
    if assigned and assigned.pos then
        cachedHiveSlot = assigned
        saveMyHivePos(assigned.pos)
        log("Улей", "Свой улей уже занят на этом сервере")
        return true
    end

    local slots = getHivePlatformRecords()
    local freeSlots = {}
    for _, slot in ipairs(slots) do
        if slotIsFree(slot) then
            table.insert(freeSlots, slot)
        end
    end

    if #freeSlots == 0 then
        local hp = Workspace:FindFirstChild("HivePlatforms")
        if hp then
            for _, m in ipairs(hp:GetChildren()) do
                local pref = m:FindFirstChild("PlayerRef") or m:FindFirstChild("Player") or m:FindFirstChild("Owner")
                local plat = m:FindFirstChild("Circle") or m:FindFirstChild("Platform") or m:FindFirstChild("Pad") or m:FindFirstChildWhichIsA("BasePart")
                if plat and plat:IsA("BasePart") then
                    if not pref or pref.Value == nil then
                        table.insert(freeSlots, { model = m, playerRef = pref, platform = plat, pos = plat.Position })
                    end
                end
            end
        end
    end

    if #freeSlots == 0 then
        for _, entry in ipairs(findPromptByKeyword("claim")) do
            table.insert(freeSlots, { model = entry.slot, platform = entry.slot, pos = entry.pos, prompt = entry.prompt })
        end
    end

    if #freeSlots == 0 then
        log("Улей", "Все ульи заняты на сервере")
        return false
    end

    table.sort(freeSlots, function(a, b)
        return (a.pos - root.Position).Magnitude < (b.pos - root.Position).Magnitude
    end)

    for _, slot in ipairs(freeSlots) do
        if not alive() then return false end
        if findAssignedHiveSlot() then return true end

        log("Улей", "Встаю на платформу улья: " .. tostring(slot.model and slot.model.Name or "Pad"))
        local standPos = slot.pos + Vector3.new(0, 3.2, 0)
        saveMyHivePos(slot.pos) -- Запоминаем позицию сразу при попытке занять!

        moveRootToPosition(root, standPos, 4)
        task.wait(0.15)

        root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
        if not root or not hum or hum.Health <= 0 then return false end

        setFlightNoclip(false)
        pcall(function()
            root.CFrame = CFrame.new(standPos)
            root.AssemblyLinearVelocity = Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
            hum:ChangeState(Enum.HumanoidStateType.Landed)
            hum:ChangeState(Enum.HumanoidStateType.Running)
        end)
        task.wait(0.2)

        local prompt = slot.prompt or (slot.platform and slot.platform:FindFirstChildWhichIsA("ProximityPrompt"))
        if not prompt and slot.model then
            prompt = slot.model:FindFirstChildWhichIsA("ProximityPrompt", true)
        end

        log("Улей", prompt and "ProximityPrompt найден — активирую..." or "Активирую захват стойки...")

        local tryStart = os.clock()
        while alive() and os.clock() - tryStart < 2.0 do
            local found = findAssignedHiveSlot()
            if found then
                log("Улей", "Улей успешно занят!")
                cachedHiveSlot = found
                saveMyHivePos(found.pos)
                return true
            end

            if prompt and prompt.Parent then
                pcall(function()
                    prompt.Enabled = true
                    prompt.RequiresLineOfSight = false
                    prompt.HoldDuration = 0
                end)
                if type(fireproximityprompt) == "function" then
                    pcall(fireproximityprompt, prompt, 0, true)
                end
            end

            pcall(function()
                local vim = game:GetService("VirtualInputManager")
                if vim then
                    vim:SendKeyEvent(true, Enum.KeyCode.E, false, game)
                    task.wait(0.08)
                    vim:SendKeyEvent(false, Enum.KeyCode.E, false, game)
                end
            end)

            pcall(function()
                local rep = game:GetService("ReplicatedStorage")
                local ev = rep:FindFirstChild("Events")
                if ev then
                    local claimEv = ev:FindFirstChild("ClaimHive") or ev:FindFirstChild("PlayerHiveCommand")
                    if claimEv and claimEv:IsA("RemoteEvent") then
                        claimEv:FireServer(slot.model)
                    end
                end
            end)

            task.wait(0.25)
        end

        -- Мы завершили захват этой свободной платформы!
        myClaimedHiveSlot = slot
        myClaimedHivePos = slot.pos
        cachedHiveSlot = slot
        cachedHivePos = slot.pos
        _G.BSS_CLAIMED_HIVE_POS = slot.pos
        log("Улей", string.format("Свой улей успешно занят на платформе: %.1f, %.1f, %.1f!", slot.pos.X, slot.pos.Y, slot.pos.Z))
        return true
    end

    local finalCheck = findAssignedHiveSlot()
    if finalCheck then
        myClaimedHiveSlot = finalCheck
        myClaimedHivePos = finalCheck.pos
        cachedHiveSlot = finalCheck
        cachedHivePos = finalCheck.pos
        return true
    end
    return false
end

function findMyHive()
    local owned = findAssignedHiveSlot()
    if not owned then
        local p, pos = findMyHivePromptAndPos()
        if p and pos then
            return { pos = pos, slot = nil, prompt = p }
        end
        return nil
    end
    if owned.prompt then
        return { pos = owned.pos, slot = owned, prompt = owned.prompt }
    end
    if owned.model then
        for _, desc in ipairs(owned.model:GetDescendants()) do
            if desc:IsA("ProximityPrompt") then
                return { pos=owned.pos, slot=owned, prompt=desc }
            end
        end
    end
    if owned.hiveRef and owned.hiveRef.Value then
        for _, desc in ipairs(owned.hiveRef.Value:GetDescendants()) do
            if desc:IsA("ProximityPrompt") then
                return { pos=owned.pos, slot=owned, prompt=desc }
            end
        end
    end
    local p, pos = findMyHivePromptAndPos()
    if p then
        return { pos = pos or owned.pos, slot = owned, prompt = p }
    end
    return { pos=owned.pos, slot=owned, prompt=nil }
end

function stripCommas(s) return (tostring(s):gsub(",", "")) end

function getBackpackPollen()
    -- 1. Самый точный метод: CoreStats игрока в BSS (напрямую от сервера)
    local okCore, info = pcall(function()
        local cs = player:FindFirstChild("CoreStats")
        if cs then
            local pol = cs:FindFirstChild("Pollen")
            local cap = cs:FindFirstChild("Capacity")
            if pol and cap and tonumber(cap.Value) and cap.Value > 0 then
                local c = tonumber(pol.Value) or 0
                local m = tonumber(cap.Value)
                return { current = c, max = m, ratio = c / m }
            end
        end
        return nil
    end)
    if okCore and info then return info end

    -- 2. Второй метод: прямое чтение Pollen Meter (Meter2) в PlayerGui
    local pg = player:FindFirstChildOfClass("PlayerGui")
    if not pg then return nil end

    local sg = pg:FindFirstChild("ScreenGui")
    if sg then
        local meter2 = sg:FindFirstChild("Meter2") or sg:FindFirstChild("PollenMeter")
        if meter2 then
            for _, d in ipairs(meter2:GetDescendants()) do
                if d:IsA("TextLabel") then
                    local a, b = string.match(d.Text or "", "([%d,]+)%s*/%s*([%d,]+)")
                    if a and b then
                        local c = tonumber(stripCommas(a))
                        local m = tonumber(stripCommas(b))
                        if c and m and m > 0 then
                            return { current = c, max = m, ratio = c / m }
                        end
                    end
                end
            end
        end
    end

    -- 3. Fallback: поиск по всем TextLabel в PlayerGui с фильтром по Pollen/Meter2
    local best = nil
    local okDesc, descendants = pcall(function() return pg:GetDescendants() end)
    if okDesc and descendants then
        for _, d in ipairs(descendants) do
            if d:IsA("TextLabel") then
                local txt = tostring(d.Text or "")
                local a, b = string.match(txt, "([%d,]+)%s*/%s*([%d,]+)")
                if a and b then
                    local c = tonumber(stripCommas(a))
                    local m = tonumber(stripCommas(b))
                    if c and m and m > 0 then
                        local pName = string.lower(d.Name)
                        local parentName = d.Parent and string.lower(d.Parent.Name) or ""
                        local gparentName = d.Parent and d.Parent.Parent and string.lower(d.Parent.Parent.Name) or ""
                        local isPollen = string.find(pName, "pollen", 1, true) or string.find(pName, "meter2", 1, true)
                            or string.find(parentName, "pollen", 1, true) or string.find(parentName, "meter2", 1, true)
                            or string.find(gparentName, "pollen", 1, true) or string.find(gparentName, "meter2", 1, true)
                        if not isPollen and d.Parent then
                            for _, sib in ipairs(d.Parent:GetChildren()) do
                                if sib:IsA("TextLabel") and string.find(string.lower(sib.Text or ""), "pollen", 1, true) then
                                    isPollen = true
                                    break
                                end
                            end
                        end
                        if isPollen then
                            return { current = c, max = m, ratio = c / m }
                        end
                        if not best and m <= 100000000 then
                            best = { current = c, max = m, ratio = c / m }
                        end
                    end
                end
            end
        end
    end
    return best
end

local atlasConvertCfg
do
HopperData.ATLAS_CONVERT_DEFAULTS = {
		convertHoney = true,
		convertHoneyAt = 100,
		convertHiveBalloon = false,
		convertHiveBalloonAt = 30,
		waitBeforeConverting = false,
		timeToWait = 15,
		standInPrecise = true,
		standInPreciseAt = 75,
		coconut = false,
		coconutAt = 85,
		autoHoneyMask = false,
		defaultMask = "Diamond Mask",
		instantToggle = false,
		instantType = false,
		festivegift = false,
		convertField = false,
		resetWhenConverting = false,
		alwaysConvertBalloon = false,
		convert6xBubbleBloat = false,
		useEnzymesBalloon = false,
	}
local convertState={fullSince=nil,busy=false,nextTry=0,status="Ready",items={},buffs={},buffObjects={},buffScan=-10,buffRead=-10}
atlasConvertCfg = function()
    if type(CONFIG.ATLAS_CONVERT)~="table" then CONFIG.ATLAS_CONVERT={} end
    for key,value in pairs(HopperData.ATLAS_CONVERT_DEFAULTS) do if CONFIG.ATLAS_CONVERT[key]==nil then CONFIG.ATLAS_CONVERT[key]=value end end
    return CONFIG.ATLAS_CONVERT
end
atlasConvertCfg()
local function atlasConvertBuffs()
    local now=os.clock()
    if now-convertState.buffRead<0.5 then return convertState.buffs end
    convertState.buffRead=now
    local wanted={['8083443467']='balloon',['5144723635']='bloat',['2652424740']='festive'}
    if now-convertState.buffScan>3 then
        convertState.buffScan=now; convertState.buffObjects={}
        local pg=player:FindFirstChild("PlayerGui")
        if pg then
            for _,obj in ipairs(pg:GetDescendants()) do
                if obj:IsA("ImageLabel") or obj:IsA("ImageButton") then
                    local key=wanted[string.match(obj.Image,"%d+")]
                    local bar=obj.Parent and obj.Parent:FindFirstChild("Bar")
                    if key and bar then convertState.buffObjects[key]=bar end
                end
            end
        end
    end
    local values={}
    for key,bar in pairs(convertState.buffObjects) do if bar.Parent then values[key]=bar.Size.Y.Scale end end
    convertState.buffs=values
    return values
end
local function getAtlasHiveBalloon()
    local spawn=player:FindFirstChild("SpawnPos")
    local pos=spawn and spawn.Value and spawn.Value.Position
    local folder=Workspace:FindFirstChild("Balloons")
    folder=folder and folder:FindFirstChild("HiveBalloons")
    if not folder or not pos then return nil end
    for _,balloon in ipairs(folder:GetChildren()) do
        local root=balloon:FindFirstChild("BalloonRoot")
        if root and math.abs(root.Position.X-pos.X)<1 then return balloon end
    end
end
local function atlasUseItem(name,cooldown)
    if os.clock()-(convertState.items[name] or -1000)<(cooldown or 30) then return false end
    local rep=game:GetService("ReplicatedStorage")
    local ok,stats=pcall(function() return require(rep.ClientStatCache).Get() end)
    if not ok or not stats.Eggs or (tonumber(stats.Eggs[name]) or 0)<=0 then return false end
    local remote=rep:FindFirstChild("Events") and rep.Events:FindFirstChild("PlayerActivesCommand")
    if not remote then return false end
    convertState.items[name]=os.clock(); remote:FireServer({Name=name}); return true
end
local function atlasEquipMask(name)
    local remote=game:GetService("ReplicatedStorage"):FindFirstChild("Events")
    remote=remote and remote:FindFirstChild("ItemPackageEvent")
    if remote then remote:FireServer("Equip",{Type=name,Category="Accessory"}) end
end
local function atlasConvertDecision(info,cfg,balloon,buffs,now)
    local full=info and info.max and info.max>0 and (info.ratio or 0)*100>=(tonumber(cfg.convertHoneyAt) or 100)
    local bag=cfg.convertHoney and full and not buffs.festive
    local balloonDue=cfg.convertHiveBalloon and balloon and
        (((buffs.balloon or 0)*60<=(tonumber(cfg.convertHiveBalloonAt) or 30))
         or (full and (cfg.alwaysConvertBalloon or (cfg.convert6xBubbleBloat and (buffs.bloat or 0)>0.8))))
    if full then convertState.fullSince=convertState.fullSince or now else convertState.fullSince=nil end
    if bag and cfg.waitBeforeConverting and now-(convertState.fullSince or now)<(tonumber(cfg.timeToWait) or 15) then bag=false end
    return bag or balloonDue or false,balloonDue or false
end
function isBackpackFull()
    if convertState.busy then return true end
    if os.clock()<convertState.nextTry then return false end
    local cfg=atlasConvertCfg()
    local char=player.Character; local root=char and char:FindFirstChild("HumanoidRootPart")
    if cfg.convertField and (not root or not getFieldForPos(root.Position,0)) then return false end
    return atlasConvertDecision(getBackpackPollen(),cfg,getAtlasHiveBalloon(),atlasConvertBuffs(),os.clock())
end
local function atlasHoneyButton()
    local pg=player:FindFirstChild("PlayerGui")
    local ui=pg and pg:FindFirstChild("ScreenGui")
    local button=ui and ui:FindFirstChild("ActivateButton",true)
    local text=""
    if button then
        if button:IsA("TextButton") then text=button.Text end
        for _,obj in ipairs(button:GetDescendants()) do
            if obj:IsA("TextLabel") or obj:IsA("TextButton") then text=text.." "..obj.Text end
        end
    end
    return button,string.lower(text)
end
local function atlasToggleHoney(slot)
    local _,text=atlasHoneyButton()
    if string.find(text,"stop making",1,true) then return true end
    local rep=game:GetService("ReplicatedStorage")
    local platform=slot.platform
    local hive=slot.hiveRef and slot.hiveRef.Value
    local reference=hive and hive:FindFirstChild("Platform")
    if reference and reference:IsA("ObjectValue") then platform=reference.Value end
    local ok=pcall(function() require(rep.Activatables.Hives).ButtonEffect(player,platform) end)
    return ok
end
local function atlasConvertToy(name)
    if os.clock()-(convertState.items[name] or -1000)<60 then return false end
    local folder=Workspace:FindFirstChild("Toys")
    local toy=folder and folder:FindFirstChild(name)
    if not toy then return false end
    local pos=worldPos(toy); local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if not root or not pos then return false end
    moveRootToPosition(root,getGroundPos(pos),12)
    if (root.Position-pos).Magnitude>25 then return false end
    local events=game:GetService("ReplicatedStorage").Events
    local remote=events:FindFirstChild("ToyEvent")
    if not remote then return false end
    convertState.items[name]=os.clock(); remote:FireServer(name); task.wait(1); return true
end
function makeHoney()
    if convertState.busy or os.clock()<convertState.nextTry then return false end
    local cfg=atlasConvertCfg()
    local should,balloonDue=atlasConvertDecision(getBackpackPollen(),cfg,getAtlasHiveBalloon(),atlasConvertBuffs(),os.clock())
    if not should then return true end
    convertState.busy=true; isConvertingHoney=true
    local maskChanged=false
    local ok,result=pcall(function()
        cancelRareTween(); stopAutoDig(); setLeftMouseHeld(false)
        local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        local hum=player.Character and player.Character:FindFirstChildOfClass("Humanoid")
        if not root or not hum then return false end
        local info=getBackpackPollen()
        if cfg.coconut and info and info.ratio*100>=(tonumber(cfg.coconutAt) or 85) then atlasUseItem("Coconut",10) end
        if cfg.standInPrecise and info and info.ratio*100>=(tonumber(cfg.standInPreciseAt) or 75) then
            local particles=Workspace:FindFirstChild("Particles")
            if particles then
                for _,obj in ipairs(particles:GetChildren()) do
                    if string.find(string.lower(obj.Name),"precis",1,true) then
                        local pos=worldPos(obj)
                        if pos and (pos-root.Position).Magnitude<40 then hum:MoveTo(pos); task.wait(1); break end
                    end
                end
            end
        end
        if cfg.instantToggle and type(cfg.instantType)=="table" and not balloonDue then
            if cfg.instantType["Micro Converter"] and atlasUseItem("Micro-Converter",2) then task.wait(1) end
            info=getBackpackPollen()
            if info and info.current<=0 then return true end
            if cfg.instantType["Ticket Converters"] then
                for _,name in ipairs({"Instant Converter A","Instant Converter B","Instant Converter C"}) do
                    if atlasConvertToy(name) then break end
                end
            end
            if cfg.instantType["Honey Wreath"] then atlasConvertToy("Honey Wreath") end
        end
        if not hasOwnHive() and not claimHive() then return false end
        if cfg.resetWhenConverting then
            hum.Health=0
            local respawn=player.CharacterAdded:Wait()
            root=respawn:WaitForChild("HumanoidRootPart",10)
            if not root then return false end
        elseif cfg.instantToggle and type(cfg.instantType)=="table" and cfg.instantType.Whirligig then
            if atlasUseItem("Whirligig",180) then task.wait(1) end
        end
        local slot=myClaimedHiveSlot or findAssignedHiveSlot()
        if not slot or not slot.pos then return false end
        if balloonDue and cfg.autoHoneyMask then atlasEquipMask("Honey Mask"); maskChanged=true end
        moveRootToPosition(root,slot.pos+Vector3.new(0,3,0),15)
        if not root.Parent or (root.Position-slot.pos).Magnitude>18 then return false end
        setFlightNoclip(false)
        if balloonDue and cfg.useEnzymesBalloon then atlasUseItem("Enzymes",600) end
        local start,lastProgress,lastValue,lastPress=os.clock(),os.clock(),math.huge,-100
        while alive() and root.Parent and os.clock()-start<math.max(60,tonumber(CONFIG.HONEY_MAX_WAIT) or 180) do
            info=getBackpackPollen()
            local balloon=getAtlasHiveBalloon()
            if info and info.current<=0 and (not balloonDue or not balloon) then return true end
            if info and info.current<lastValue then lastProgress=os.clock(); lastValue=info.current end
            if cfg.festivegift and os.clock()-(convertState.items.festive or -100)>20 then
                local folder=Workspace:FindFirstChild("Collectibles")
                if folder then
                    for _,token in ipairs(folder:GetChildren()) do
                        local decal=token:FindFirstChild("FrontDecal")
                        local pos=worldPos(token)
                        if decal and string.match(decal.Texture,"%d+")=="2652424740" and pos and (pos-slot.pos).Magnitude<25 then
                            convertState.items.festive=os.clock()
                            moveRootToPosition(root,pos,2)
                            task.wait(0.2)
                            moveRootToPosition(root,slot.pos+Vector3.new(0,3,0),3)
                            break
                        end
                    end
                end
            end
            local _,text=atlasHoneyButton()
            if not string.find(text,"stop making",1,true) and os.clock()-lastPress>=5 then
                lastPress=os.clock(); atlasToggleHoney(slot)
            end
            if os.clock()-lastProgress>30 and not balloon then return false end
            task.wait(0.5)
        end
        return false
    end)
    if maskChanged then pcall(atlasEquipMask,cfg.defaultMask or "Diamond Mask") end
    convertState.busy=false; isConvertingHoney=false
    convertState.nextTry=os.clock()+(ok and result and 2 or 10)
    convertState.status=ok and result and "Converted" or "Conversion incomplete"
    if not ok then log("Convert",tostring(result)) end
    return ok and result
end


function triggerMakeHoneyAction(prompt)
    if prompt and prompt.Parent then
        pcall(function()
            prompt.Enabled = true
            prompt.RequiresLineOfSight = false
            prompt.MaxActivationDistance = 9999
            prompt.HoldDuration = 0
        end)
        if type(fireproximityprompt) == "function" then
            pcall(fireproximityprompt, prompt, 0, true)
            pcall(fireproximityprompt, prompt, 1, true)
            pcall(fireproximityprompt, prompt)
        end
        pcall(function()
            prompt:InputHoldBegin()
            task.wait(0.12)
            prompt:InputHoldEnd()
        end)
    end

    -- Нажатие клавиши 'E' (Make Honey) через VirtualInputManager
    pcall(function()
        local vim = game:GetService("VirtualInputManager")
        if vim then
            vim:SendKeyEvent(true, Enum.KeyCode.E, false, game)
            task.wait(0.15)
            vim:SendKeyEvent(false, Enum.KeyCode.E, false, game)
        end
    end)

    -- VirtualUser 'E'
    pcall(function()
        local vu = game:GetService("VirtualUser")
        if vu then
            vu:CaptureController()
            vu:SetKeyDown("0x65")
            task.wait(0.15)
            vu:SetKeyUp("0x65")
        end
    end)

    -- RemoteEvent в ReplicatedStorage
    pcall(function()
        local rep = game:GetService("ReplicatedStorage")
        local ev = rep:FindFirstChild("Events")
        if ev then
            local cmd = ev:FindFirstChild("PlayerHiveCommand") or ev:FindFirstChild("MakeHoney")
            if cmd and cmd:IsA("RemoteEvent") then
                cmd:FireServer("MakeHoney")
            end
        end
    end)
end

end -- Convert module scope

HopperData.TOKEN_P1 = {
    "ticket", "glitter", "glue", "extract", "star jelly", "magic bean", "bean",
    "royal jelly", "atomic treat", "star treat", "neonberry",
    "moon charm", "whirligig", "egg", "dice", "smoothie",
    "converter", "micro-converter", "oil", "enzymes", "tropical drink",
    "gumdrop", "gumdrops", "gingerbread", "snowflake", "festive",
    "box frog", "night bell"
}
HopperData.TOKEN_P2 = {
    "strawberry", "blueberry", "pineapple", "sunflower", "seed",
    "coconut", "bitterberry", "treat", "ant pass", "pollen"
}

-- Реестр всех токенов со спрутов в Bee Swarm Simulator
TOKEN_REGISTRY = {
    { id = "token_link", name = "Token Link (🔗)", icon = "🔗", keywords = { "token link", "tokenlink", "link" }, defaultPrio = 0 },
    { id = "star_treat", name = "Star Treat", icon = "⭐", keywords = { "star treat" }, defaultPrio = 1 },
    { id = "eggs", name = "Mythic / Diamond Eggs", icon = "🥚", keywords = { "egg", "diamond egg", "gold egg", "silver egg", "mythic egg" }, defaultPrio = 1 },
    { id = "star_jelly", name = "Star Jelly", icon = "🌟", keywords = { "star jelly" }, defaultPrio = 1 },
    { id = "night_bell", name = "Night Bell", icon = "🔔", keywords = { "night bell" }, defaultPrio = 1 },
    { id = "atomic_treat", name = "Atomic Treat", icon = "☢️", keywords = { "atomic treat" }, defaultPrio = 1 },
    { id = "magic_bean", name = "Magic Bean", icon = "🌱", keywords = { "magic bean", "bean" }, defaultPrio = 1 },
    { id = "glitter", name = "Glitter", icon = "✨", keywords = { "glitter" }, defaultPrio = 1 },
    { id = "glue", name = "Glue", icon = "🧴", keywords = { "glue" }, defaultPrio = 1 },
    { id = "enzymes", name = "Enzymes", icon = "🧪", keywords = { "enzymes", "enzyme" }, defaultPrio = 1 },
    { id = "oil", name = "Oil", icon = "🛢️", keywords = { "oil" }, defaultPrio = 1 },
    { id = "tropical_drink", name = "Tropical Drink", icon = "🍹", keywords = { "tropical drink", "tropical" }, defaultPrio = 1 },
    { id = "micro_converter", name = "Micro-Converter", icon = "⚡", keywords = { "micro-converter", "converter" }, defaultPrio = 1 },
    { id = "tickets", name = "Tickets", icon = "🎟️", keywords = { "ticket" }, defaultPrio = 1 },
    { id = "stinger", name = "Stinger", icon = "🗡️", keywords = { "stinger" }, defaultPrio = 1 },
    { id = "gumdrops", name = "Gumdrops", icon = "🍬", keywords = { "gumdrop", "gumdrops" }, defaultPrio = 2 },
    { id = "moon_charm", name = "Moon Charm", icon = "🌙", keywords = { "moon charm" }, defaultPrio = 2 },
    { id = "royal_jelly", name = "Royal Jelly", icon = "👑", keywords = { "royal jelly" }, defaultPrio = 2 },
    { id = "dice_smoothie", name = "Field Dice / Smoothie", icon = "🎲", keywords = { "dice", "smoothie", "whirligig" }, defaultPrio = 2 },
    { id = "berries", name = "Berries (Blue/Straw/Pine/Seed)", icon = "🍓", keywords = { "strawberry", "blueberry", "pineapple", "sunflower", "seed" }, defaultPrio = 2 },
    { id = "bitter_neon", name = "Bitterberry & Neonberry", icon = "🫐", keywords = { "bitterberry", "neonberry" }, defaultPrio = 2 },
    { id = "coconut", name = "Coconut", icon = "🥥", keywords = { "coconut" }, defaultPrio = 2 },
    { id = "treats", name = "Treats (Печенья)", icon = "🍪", keywords = { "treat" }, defaultPrio = 3 },
    { id = "festive", name = "Gingerbread / Snowflake", icon = "❄️", keywords = { "gingerbread", "snowflake", "festive" }, defaultPrio = 2 },
    { id = "honey_tokens", name = "Honey Tokens (Жетоны мёда)", icon = "🍯", keywords = { "honey", "honeydrop", "honeytoken" }, defaultPrio = 0 },
}

HopperData.FAST_RARE_OPTIONS = {
    {"Tickets","1674871631"}, {"Sticker","Sticker"}, {"Gold Egg","1471849394"}, {"Diamond Egg","1471850677"},
    {"Mythic Egg","4520739302"}, {"Gifted Gold Egg","1987255318"},
    {"Gifted Diamond Egg","1987257040"}, {"Gifted Mythic Egg","6134473023"},
    {"Star Egg","2007771339"}, {"Gingerbread Bear","6077173317"},
    {"Tropical Drink","3835877932"}, {"Marshmallow Bee","3027672238"},
    {"Super Smoothie","5144657109"}, {"Purple Potion","4935580111"},
    {"Loaded Dice","8055428094"}, {"Caustic Wax","8277781666"},
    {"Swirled Wax","8277783113"}, {"Turpentine","8310376128"},
    {"Neonberry","4483267595"}, {"Cloud Vial","3030569073"},
    {"Blue Extract","2495936060"}, {"Red Extract","2495935291"},
    {"Star Treat","2028603146"}, {"Star Jelly","2319943273"},
    {"Magic Bean","2529092020"}, {"Enzymes","2584584968"},
    {"Glitter","2542899798"}, {"Glue","2504978518"}, {"Oil","2545746569"},
}
HopperData.FAST_RARE_IDS = {}
for _, option in ipairs(HopperData.FAST_RARE_OPTIONS) do HopperData.FAST_RARE_IDS[option[2]]=true end
HopperData.ATLAS_PRIORITY_SPROUT_IDS = {
    ["1471848094"] = true, ["1471849394"] = true, ["1471850677"] = true, ["4520739302"] = true,
    ["1987253833"] = true, ["1987257040"] = true, ["1987255318"] = true, ["6134473023"] = true,
    ["8277780065"] = true, ["8277781666"] = true, ["8277783113"] = true, ["8310376128"] = true,
    ["2319943273"] = true, ["2495935291"] = true, ["2495936060"] = true, ["4483267595"] = true,
    ["4483236276"] = true, ["3030569073"] = true, ["2028603146"] = true, ["2545746569"] = true,
    ["2529092020"] = true, ["2504978518"] = true, ["2584584968"] = true, ["2542899798"] = true,
    ["8054996680"] = true, ["3027672238"] = true, ["6299503651"] = true, ["2306224708"] = true,
    ["1674871631"] = true, ["2319083910"] = true, ["5877939956"] = true, ["2000457501"] = true,
    ["1104415222"] = true, ["1472425802"] = true, ["1472580249"] = true, ["1472532912"] = true,
    ["2032949183"] = true, ["1472491940"] = true, ["1489734171"] = true, ["1837410537"] = true,
    ["2652364563"] = true, ["2652424740"] = true, ["6077288982"] = true,
}

-- Известные текстуры предметов BSS (ID -> имя предмета)
HopperData.TOKEN_TEXTURE_MAP = {
    ["1471850677"] = "diamond egg",
    ["1471849394"] = "gold egg",
    ["1471844391"] = "silver egg",
    ["1472135114"] = "star jelly",
    ["2028607990"] = "magic bean",
    ["1674871631"] = "ticket",
    ["2007780065"] = "ticket",
    ["1629547638"] = "honey",
    ["2314120108"] = "glitter",
    ["2314120302"] = "glue",
    ["2314120489"] = "enzymes",
    ["2314120658"] = "oil",
    ["2314120800"] = "tropical drink",
    ["2529094220"] = "star treat",
    ["2007780188"] = "stinger",
    ["2007780300"] = "moon charm",
    ["2007780411"] = "micro-converter",
    ["1471850800"] = "mythic egg",
}
for spId, _ in pairs(HopperData.ATLAS_PRIORITY_SPROUT_IDS) do
    if not HopperData.TOKEN_TEXTURE_MAP[spId] then
        HopperData.TOKEN_TEXTURE_MAP[spId] = "sprout_item"
    end
end

-- Динамическое сканирование UI инвентаря и ReplicatedStorage для сопоставления текстур предметов
function buildTokenTextureMap()
    pcall(function()
        local pg = player:FindFirstChild("PlayerGui")
        if pg then
            for _, d in ipairs(pg:GetDescendants()) do
                if d:IsA("ImageLabel") or d:IsA("ImageButton") then
                    local img = tostring(d.Image or "")
                    local id = string.match(img, "%d+")
                    if id and #id >= 6 then
                        local n = string.lower(tostring(d.Name))
                        local p = d.Parent and string.lower(tostring(d.Parent.Name)) or ""
                        local gp = d.Parent and d.Parent.Parent and string.lower(tostring(d.Parent.Parent.Name)) or ""
                        for _, reg in ipairs(TOKEN_REGISTRY) do
                            for _, kw in ipairs(reg.keywords) do
                                if string.find(n, kw, 1, true) or string.find(p, kw, 1, true) or string.find(gp, kw, 1, true) then
                                    HopperData.TOKEN_TEXTURE_MAP[id] = kw
                                    HopperData.TOKEN_TEXTURE_MAP[string.lower(img)] = kw
                                    break
                                end
                            end
                        end
                    end
                end
            end
        end
    end)
    pcall(function()
        local rep = game:GetService("ReplicatedStorage")
        for _, d in ipairs(rep:GetDescendants()) do
            if d:IsA("Decal") or d:IsA("Texture") or d:IsA("ImageLabel") or d:IsA("ImageButton") then
                local tex = tostring(d.Texture or d.Image or "")
                local id = string.match(tex, "%d+")
                if id and #id >= 6 then
                    local n = string.lower(tostring(d.Name))
                    local p = d.Parent and string.lower(tostring(d.Parent.Name)) or ""
                    for _, reg in ipairs(TOKEN_REGISTRY) do
                        for _, kw in ipairs(reg.keywords) do
                            if string.find(n, kw, 1, true) or string.find(p, kw, 1, true) then
                                HopperData.TOKEN_TEXTURE_MAP[id] = kw
                                HopperData.TOKEN_TEXTURE_MAP[string.lower(tex)] = kw
                                break
                            end
                        end
                    end
                end
            end
        end
    end)
end
pcall(buildTokenTextureMap)

function isHoneyToken(low)
    local n = string.lower(tostring(low or ""))
    if string.find(n, "honey", 1, true) or string.find(n, "honeydrop", 1, true) or string.find(n, "honeytoken", 1, true) then
        return true
    end
    if string.find(n, "1629547638", 1, true) then
        return true
    end
    return false
end

HopperData.TOKEN_NAME_CACHE = setmetatable({}, { __mode = "k" })
HopperData.TOKEN_PRIO_CACHE = setmetatable({}, { __mode = "k" })

-- Быстрое получение декалей без тяжёлого обхода дерева (O(1) для обычных токенов)
local function getObjDecals(obj)
    local decals = {}
    if not obj then return decals end
    local ok, children = pcall(function() return obj:GetChildren() end)
    if not ok or not children then return decals end
    for _, c in ipairs(children) do
        if c:IsA("Decal") or c:IsA("Texture") then
            decals[#decals + 1] = c
        elseif c:IsA("BasePart") or c:IsA("Model") then
            local okSub, subChildren = pcall(function() return c:GetChildren() end)
            if okSub and subChildren then
                for _, gc in ipairs(subChildren) do
                    if gc:IsA("Decal") or gc:IsA("Texture") then
                        decals[#decals + 1] = gc
                    end
                end
            end
        end
    end
    if #decals == 0 then
        local okDesc, descs = pcall(function() return obj:GetDescendants() end)
        if okDesc and descs then
            for _, d in ipairs(descs) do
                if d:IsA("Decal") or d:IsA("Texture") then
                    decals[#decals + 1] = d
                end
            end
        end
    end
    return decals
end

isBurstLootActive = false

HopperData.TOKEN_LINK_CACHE = setmetatable({}, { __mode = "k" })
local tokenLinkScanned = false
local tokenLinkTextureId = nil
function findTokenLinkTextureId()
    if tokenLinkScanned then return tokenLinkTextureId end
    tokenLinkScanned = true
    pcall(function()
        local rep = game:GetService("ReplicatedStorage")
        for _, d in ipairs(rep:GetDescendants()) do
            local low = string.lower(d.Name)
            if string.find(low, "token link", 1, true) or string.find(low, "tokenlink", 1, true) or (string.find(low, "link", 1, true) and not string.find(low, "blink", 1, true)) then
                if d:IsA("Decal") or d:IsA("Texture") or d:IsA("ImageLabel") or d:IsA("ImageButton") then
                    local id = string.match(tostring(d.Texture or d.Image or ""), "%d+")
                    if id and #id >= 6 then
                        tokenLinkTextureId = id
                        HopperData.TOKEN_TEXTURE_MAP[id] = "token_link"
                        return
                    end
                end
            end
        end
    end)
    return tokenLinkTextureId
end

function isTokenLink(obj)
    if not obj then return false end
    local cached = HopperData.TOKEN_LINK_CACHE[obj]
    if cached ~= nil then return cached end

    local oName = string.lower(tostring(obj.Name or ""))
    if string.find(oName, "token link", 1, true) or string.find(oName, "tokenlink", 1, true) or (string.find(oName, "link", 1, true) and not string.find(oName, "blink", 1, true)) then
        HopperData.TOKEN_LINK_CACHE[obj] = true
        return true
    end

    local linkId = findTokenLinkTextureId()
    local decals = getObjDecals(obj)
    for _, d in ipairs(decals) do
        local dn = string.lower(tostring(d.Name or ""))
        if string.find(dn, "token link", 1, true) or string.find(dn, "tokenlink", 1, true) or (string.find(dn, "link", 1, true) and not string.find(dn, "blink", 1, true)) then
            HopperData.TOKEN_LINK_CACHE[obj] = true
            return true
        end
        local tex = tostring(d.Texture or "")
        local lowTex = string.lower(tex)
        if string.find(lowTex, "link", 1, true) and not string.find(lowTex, "blink", 1, true) then
            HopperData.TOKEN_LINK_CACHE[obj] = true
            return true
        end
        local id = string.match(tex, "%d+")
        if id then
            if linkId and id == linkId then
                HopperData.TOKEN_LINK_CACHE[obj] = true
                return true
            end
            if HopperData.TOKEN_TEXTURE_MAP[id] == "token_link" or HopperData.TOKEN_TEXTURE_MAP[id] == "token link" then
                HopperData.TOKEN_LINK_CACHE[obj] = true
                return true
            end
        end
    end

    local okAttr, attrs = pcall(function() return obj:GetAttributes() end)
    if okAttr and attrs then
        for k, v in pairs(attrs) do
            local lowVal = string.lower(tostring(v or ""))
            local lowKey = string.lower(tostring(k or ""))
            if string.find(lowVal, "token link", 1, true) or string.find(lowVal, "tokenlink", 1, true) or (string.find(lowVal, "link", 1, true) and not string.find(lowVal, "blink", 1, true)) or string.find(lowKey, "token link", 1, true) or string.find(lowKey, "tokenlink", 1, true) then
                HopperData.TOKEN_LINK_CACHE[obj] = true
                return true
            end
        end
    end

    HopperData.TOKEN_LINK_CACHE[obj] = false
    return false
end

function isAbilityToken(low)
    local n = string.lower(tostring(low or ""))
    return string.find(n, "focus", 1, true)
        or string.find(n, "melody", 1, true)
        or string.find(n, "bomb", 1, true)
        or string.find(n, "boost", 1, true)
        or string.find(n, "mark", 1, true)
        or string.find(n, "scratch", 1, true)
        or string.find(n, "haste", 1, true)
        or string.find(n, "rage", 1, true)
        or string.find(n, "beam", 1, true)
        or string.find(n, "combo", 1, true)
end

function resolveTokenName(obj)
    if not obj then return "token" end
    local cached = HopperData.TOKEN_NAME_CACHE[obj]
    if cached ~= nil then
        return cached
    end

    if isTokenLink(obj) then
        HopperData.TOKEN_NAME_CACHE[obj] = "token_link"
        return "token_link"
    end

    local name = tostring(obj.Name or "")
    local detectedName = nil

    -- 1. Проверяем декали внутри токена по базе текстур BSS (через быстрый getObjDecals)
    local decals = getObjDecals(obj)
    for _, child in ipairs(decals) do
        local tex = tostring(child.Texture or "")
        local lowTex = string.lower(tex)
        local id = string.match(tex, "%d+")
        if HopperData.TOKEN_TEXTURE_MAP[lowTex] then
            detectedName = HopperData.TOKEN_TEXTURE_MAP[lowTex]
            break
        elseif id and HopperData.TOKEN_TEXTURE_MAP[id] then
            detectedName = HopperData.TOKEN_TEXTURE_MAP[id]
            break
        elseif id and HopperData.ATLAS_PRIORITY_SPROUT_IDS[id] then
            detectedName = "sprout_item"
            break
        end
        local cName = string.lower(tostring(child.Name or ""))
        if cName ~= "frontdecal" and cName ~= "backdecal" and cName ~= "decal" and cName ~= "" then
            for _, w in ipairs(HopperData.TOKEN_P1) do
                if string.find(cName, w, 1, true) then detectedName = w; break end
            end
            if not detectedName then
                for _, w in ipairs(HopperData.TOKEN_P2) do
                    if string.find(cName, w, 1, true) then detectedName = w; break end
                end
            end
            if detectedName then break end
        end
    end

    -- 2. Проверяем атрибуты объекта
    if not detectedName then
        local okAttr, attrs = pcall(function() return obj:GetAttributes() end)
        if okAttr and attrs then
            for k, v in pairs(attrs) do
                local val = string.lower(tostring(v))
                for _, w in ipairs(HopperData.TOKEN_P1) do
                    if string.find(val, w, 1, true) then detectedName = w; break end
                end
                if detectedName then break end
                for _, w in ipairs(HopperData.TOKEN_P2) do
                    if string.find(val, w, 1, true) then detectedName = w; break end
                end
                if detectedName then break end
            end
        end
    end

    -- 3. Проверяем имя объекта
    if not detectedName and name ~= "CFrame" and name ~= "" and name ~= "Part" then
        local lowName = string.lower(name)
        for _, w in ipairs(HopperData.TOKEN_P1) do
            if string.find(lowName, w, 1, true) then detectedName = w; break end
        end
        if not detectedName then
            for _, w in ipairs(HopperData.TOKEN_P2) do
                if string.find(lowName, w, 1, true) then detectedName = w; break end
            end
        end
    end

    -- 4. Если токен имеет декаль, которая не мед и не абилка — это предмет!
    if not detectedName and #decals > 0 then
        for _, child in ipairs(decals) do
            local tex = tostring(child.Texture or "")
            if tex ~= "" and not isHoneyToken(tex) and not isAbilityToken(tex) then
                detectedName = "sprout_item"
                break
            end
        end
    end

    local result = detectedName or (name ~= "" and name or "token")
    HopperData.TOKEN_NAME_CACHE[obj] = result
    return result
end

HopperData.ATLAS_TOKEN_PRIORITY = {
			autofarm = {
				["2319083910"] = true,
				["1674871631"] = true,
				["5877939956"] = true,
				["2000457501"] = true,
				["1104415222"] = true,
				["1472425802"] = true,
				["1472580249"] = true,
				["1472532912"] = true,
				["2032949183"] = true,
				["1472491940"] = true,
				["1489734171"] = true,
				["1837410537"] = true,
				["2652364563"] = true,
				["2652424740"] = true,
				["6077288982"] = true,
			},
			duped = { ["2000457501"] = true, ["1104415222"] = true, ["6077288982"] = true },
			sprout = {
				["1471848094"] = true,
				["1471849394"] = true,
				["1471850677"] = true,
				["4520739302"] = true,
				["1987253833"] = true,
				["1987257040"] = true,
				["1987255318"] = true,
				["6134473023"] = true,
				["8277780065"] = true,
				["8277781666"] = true,
				["8277783113"] = true,
				["8310376128"] = true,
				["2319943273"] = true,
				["2495935291"] = true,
				["2495936060"] = true,
				["4483267595"] = true,
				["4483236276"] = true,
				["3030569073"] = true,
				["2028603146"] = true,
				["2545746569"] = true,
				["2529092020"] = true,
				["2504978518"] = true,
				["2584584968"] = true,
				["2542899798"] = true,
				["8054996680"] = true,
				["3027672238"] = true,
				["6299503651"] = true,
				["2306224708"] = true,
				["1674871631"] = true,
			},
		}
HopperData.ATLAS_BUFF_ICONS = {
					["Blue Boost"] = "1442863423",
					["Red Boost"] = "1442859163",
					Haste = "65867881",
					Focus = "1629649299",
					["Baby Love"] = "1472256444",
					Melody = "253828517",
					["Inflate Balloon"] = "8083436978",
					["Surprise Party"] = "8083943936",
					["Fuzz Bombs"] = "4889322534",
					["Pollen Haze"] = "4889470194",
					["Target Practice"] = "8173559749",
					Inferno = "4519549299",
					["Flame Fuel"] = "4528208186",
					["Summon Frog"] = "4528414666",
					Triangulate = "4519523935",
					["Pollen Mark"] = "2499540966",
					["Honey Mark"] = "2499514197",
					["Mark Surge"] = "4528379338",
					["Festive Gift"] = "1874564120",
					Tornado = "3582519526",
				}
HopperData.ATLAS_TREAT_ICONS = {
					Snowflake = "6087969886",
					["Gingerbread Bear"] = "6077173317",
					["Sunflower Seed"] = "1952682401",
					Strawberry = "1952679735",
					Pineapple = "1952681305",
					Blueberry = "1952680613",
					Coconut = "1952681863",
					Neonberry = "6087992633",
					Bitterberry = "6087985073",
					Honey = "1952683491",
				}
-- Atlas selects priority by icon ID and context, not by guessed item names.
local atlasTokenMeta = setmetatable({}, {__mode="k"})
local atlasLootContext = false
HopperData.ATLAS_PRIORITY_OPTIONS = {}
for name,id in pairs(HopperData.ATLAS_BUFF_ICONS) do HopperData.ATLAS_PRIORITY_OPTIONS[#HopperData.ATLAS_PRIORITY_OPTIONS+1]={name=name,id=id,buff=true} end
for name,id in pairs(HopperData.ATLAS_TREAT_ICONS) do HopperData.ATLAS_PRIORITY_OPTIONS[#HopperData.ATLAS_PRIORITY_OPTIONS+1]={name=name,id=id,treat=true} end
local function atlasTokenInfo(obj)
    local info=atlasTokenMeta[obj]
    if info and (info.complete or os.clock()-info.at<0.5) then return info end
    info={ids={},at=os.clock(),rainbow=obj:FindFirstChild("Spots")~=nil or obj:FindFirstChild("Rainbow")~=nil}
    for _,decal in ipairs(getObjDecals(obj)) do
        local id=string.match(tostring(decal.Texture or ""),"%d+")
        if id then info.ids[#info.ids+1]=id end
    end
    info.complete=#info.ids>0
    atlasTokenMeta[obj]=info
    return info
end
local function atlasSelectedPriority(id,loot)
    local selected=CONFIG.ATLAS_PRIORITY_TOKENS or {}
    for _,option in ipairs(HopperData.ATLAS_PRIORITY_OPTIONS) do
        if option.id==id then
            if loot and (option.name=="Neonberry" or option.name=="Bitterberry" or option.buff) then
                return HopperData.ATLAS_TOKEN_PRIORITY.sprout[id]==true
            end
            if selected[id]~=nil then return selected[id]==true end
            return (loot and HopperData.ATLAS_TOKEN_PRIORITY.sprout[id] or HopperData.ATLAS_TOKEN_PRIORITY.autofarm[id])==true
        end
    end
    if loot then return HopperData.ATLAS_TOKEN_PRIORITY.sprout[id]==true end
    return HopperData.ATLAS_TOKEN_PRIORITY.autofarm[id]==true
end
function getTokenPriorityForObj(obj)
    if not obj then return 3 end
    local info=atlasTokenInfo(obj)
    for _,id in ipairs(info.ids) do
        if id=="1629547638" then return 0 end -- Atlas keeps Token Link separate.
        if (CONFIG.IGNORE_HONEY_TOKENS or atlasLootContext) and (id=="1472135114" or id=="2028574353") then return 999 end
    end
    if info.rainbow then return 1 end
    for _,id in ipairs(info.ids) do
        if atlasSelectedPriority(id,atlasLootContext) then return 1 end
    end
    return 3
end

HopperData.TOKEN_FOLDERS = { "Collectibles", "Tokens", "Drops" }
local TOKEN_CACHE, TOKEN_CACHE_AT = {}, 0
HopperData.TOKEN_CACHE_TTL = 0.5
function findToolByKeyword(keyword)
    local needle = string.lower(tostring(keyword or ""))
    local backpack = player:FindFirstChildOfClass("Backpack")
    if backpack then
        for _, tool in ipairs(backpack:GetChildren()) do
            if tool:IsA("Tool") and string.find(string.lower(tool.Name), needle, 1, true) then return tool end
        end
    end
    local char = player.Character
    if char then
        for _, tool in ipairs(char:GetChildren()) do
            if tool:IsA("Tool") and string.find(string.lower(tool.Name), needle, 1, true) then return tool end
        end
    end
    return nil
end

function equipTool(tool)
    if not tool then return false end
    local char = player.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum then return false end
    pcall(function() hum:EquipTool(tool) end)
    return tool.Parent == char
end

local cachedHarvestTool = nil
local lastToolCheckAt = 0

function ensureHarvestToolEquipped()
    local char = player.Character
    if not char then return nil end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum then return nil end

    local now = os.clock()
    if cachedHarvestTool and cachedHarvestTool.Parent == char and (now - lastToolCheckAt < 0.8) then
        return cachedHarvestTool
    end
    lastToolCheckAt = now

    -- 1. Если в руках осталась лейка/поливалка — СНИМАЕМ ЕЁ!
    for _, item in ipairs(char:GetChildren()) do
        if item:IsA("Tool") and string.find(string.lower(item.Name), "sprinkler", 1, true) then
            pcall(function() hum:UnequipTools() end)
            local bp = player:FindFirstChildOfClass("Backpack")
            if bp then pcall(function() item.Parent = bp end) end
            break
        end
    end

    -- 2. Если в руках уже палка/инструмент сбора — возвращаем её
    for _, item in ipairs(char:GetChildren()) do
        if item:IsA("Tool") and not string.find(string.lower(item.Name), "sprinkler", 1, true) then
            cachedHarvestTool = item
            return item
        end
    end

    -- 3. Если инструмент в рюкзаке — экипируем моментально без задержек
    local bp = player:FindFirstChildOfClass("Backpack")
    if bp then
        for _, item in ipairs(bp:GetChildren()) do
            if item:IsA("Tool") and not string.find(string.lower(item.Name), "sprinkler", 1, true) then
                pcall(function() hum:EquipTool(item) end)
                cachedHarvestTool = item
                return item
            end
        end
    end
    return nil
end

function findHarvestTool()
    return ensureHarvestToolEquipped()
end

local toolCollectRemote = nil
local lastRemoteCheckAt = 0
function getToolCollectRemote()
    if toolCollectRemote and toolCollectRemote.Parent then return toolCollectRemote end
    local now = os.clock()
    if now - lastRemoteCheckAt < 1.0 then return nil end
    lastRemoteCheckAt = now
    local ok, ev = pcall(function() return game:GetService("ReplicatedStorage"):FindFirstChild("Events") end)
    if ok and ev then
        toolCollectRemote = ev:FindFirstChild("ToolCollect")
    end
    return toolCollectRemote
end

local lastSwingAt = 0
function swingDigTool()
    local now = os.clock()
    if now - lastSwingAt < 0.12 then return end
    lastSwingAt = now

    local char = player.Character
    if not char then return end
    local tool = ensureHarvestToolEquipped()
    if tool and tool.Parent == char then
        tool.Enabled = true
        pcall(function() tool:Activate() end)
        if type(firesignal) == "function" and tool:FindFirstChild("Activated") then
            pcall(firesignal, tool.Activated)
        end
    end

    -- Чистая активация инструмента сбора без кликов мыши в экран
    local ev = getToolCollectRemote()
    if ev then
        pcall(function() ev:FireServer() end)
    end
end

local TOKEN_CACHE, TOKEN_CACHE_AT = {}, 0
local collectedTokens = setmetatable({}, { __mode = "k" })
function findFieldTokens(anchorZone, limitX, limitZ, fieldAnchor)
    local now = os.clock()
    local interval = math.max(0.25, tonumber(CONFIG.TOKEN_SCAN_INTERVAL) or 0.25)
    if now - TOKEN_CACHE_AT < interval then
        return TOKEN_CACHE
    end
    TOKEN_CACHE_AT = now

    local out = {}
    local zonePos = anchorZone and anchorZone.Position
    local maxRadius = (anchorZone and math.max(anchorZone.Size.X, anchorZone.Size.Z) * 0.5 + 30) or 65
    local maxRadiusSq = maxRadius * maxRadius
    local halfSize = anchorZone and (anchorZone.Size * 0.5)

    for _, folderName in ipairs(HopperData.TOKEN_FOLDERS) do
        local folder = Workspace:FindFirstChild(folderName)
        if folder then
            local ok, items = pcall(function() return folder:GetChildren() end)
            if ok and items then
                for index, obj in ipairs(items) do
                    if index % 128 == 0 then task.wait() end
                    if not collectedTokens[obj] then
                        local cachedPrio = HopperData.TOKEN_PRIO_CACHE[obj]
                        if not cachedPrio or cachedPrio <= 3 then
                            local pos = worldPos(obj)
                            if pos then
                                local inField = false
                                if anchorZone and zonePos and halfSize then
                                    local absX = math.abs(pos.X - zonePos.X)
                                    local absZ = math.abs(pos.Z - zonePos.Z)
                                    if absX <= maxRadius and absZ <= maxRadius then
                                        if (absX * absX + absZ * absZ) <= maxRadiusSq then
                                            local lp = anchorZone.CFrame:PointToObjectSpace(pos)
                                            if math.abs(lp.X) <= (halfSize.X - 2.0) and math.abs(lp.Z) <= (halfSize.Z - 2.0) then
                                                inField = true
                                            end
                                        end
                                    end
                                elseif fieldAnchor then
                                    local absX = math.abs(pos.X - fieldAnchor.X)
                                    local absZ = math.abs(pos.Z - fieldAnchor.Z)
                                    if absX <= 38 and absZ <= 38 and (absX * absX + absZ * absZ) <= 1444 then
                                        inField = true
                                    end
                                else
                                    inField = true
                                end

                                if inField then
                                    local prio = getTokenPriorityForObj(obj)
                                    if prio <= 3 then
                                        local isLink = (prio == 0) or (HopperData.TOKEN_LINK_CACHE[obj] == true)
                                        out[#out+1] = {
                                            obj = obj,
                                            pos = pos,
                                            priority = isLink and 0 or prio,
                                            isLink = isLink,
                                        }
                                        if #out >= 150 then break end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
        if #out >= 150 then break end
    end
    TOKEN_CACHE = out
    return out
end

local tokenCollectorBusy = false
local collectorTokenGen = 0
local patrolTarget = nil
local activeTokenObj = nil
local lastPatrolPickAt = 0

function getActiveFlowerZone(anchorPos)
    local zones = Workspace:FindFirstChild("FlowerZones")
    if not zones then return nil end
    local pos = anchorPos or (player.Character and player.Character:FindFirstChild("HumanoidRootPart") and player.Character.HumanoidRootPart.Position)
    if not pos then return nil end
    local bestZone, bestDist = nil, math.huge
    for _, zone in ipairs(zones:GetChildren()) do
        if zone:IsA("BasePart") then
            local lp = zone.CFrame:PointToObjectSpace(pos)
            local half = zone.Size * 0.5
            local yDiff = math.abs(zone.Position.Y - pos.Y)
            if yDiff <= 45 and math.abs(lp.X) <= half.X + 25 and math.abs(lp.Z) <= half.Z + 25 then
                return zone
            end
            local d = (zone.Position - pos).Magnitude
            if d < bestDist then
                bestDist = d
                bestZone = zone
            end
        end
    end
    return bestZone
end

local lastSprinklerCollisionScan = 0
function disableSprinklerCollision()
    if os.clock() - lastSprinklerCollisionScan < 1 then return end
    lastSprinklerCollisionScan = os.clock()
    pcall(function()
        local g = Workspace:FindFirstChild("Gadgets")
        if g then
            for _, d in ipairs(g:GetDescendants()) do
                if d:IsA("BasePart") and d.CanCollide then
                    d.CanCollide = false
                end
            end
        end
        for _, obj in ipairs(Workspace:GetChildren()) do
            if obj:IsA("Model") then
                local n = string.lower(obj.Name)
                if string.find(n, "sprinkler", 1, true) or string.find(n, "saturator", 1, true) or string.find(n, "drencher", 1, true) or string.find(n, "gusher", 1, true) or string.find(n, "soaker", 1, true) then
                    for _, p in ipairs(obj:GetDescendants()) do
                        if p:IsA("BasePart") and p.CanCollide then
                            p.CanCollide = false
                        end
                    end
                end
            end
        end
    end)
end

local function getObstacleAvoidanceTarget(rootPos, targetPos, character)
    return targetPos
end

HopperData.ONETT_EASTER_EGGS = {}
HopperData.BLACKLISTED_STATIC_EASTER_EGGS = {}

pcall(function()
    local coll = Workspace:FindFirstChild("Collectibles")
    if coll then
        for _, t in ipairs(coll:GetChildren()) do
            HopperData.ONETT_EASTER_EGGS[t] = true
        end
    end
end)

local function isNearAnyFlowerZone(pos, maxDist)
    maxDist = maxDist or 85
    local fz = Workspace:FindFirstChild("FlowerZones")
    if not fz then return true end
    for _, z in ipairs(fz:GetChildren()) do
        if z:IsA("BasePart") then
            local delta = pos - z.Position
            local halfX = z.Size.X * 0.5 + maxDist
            local halfZ = z.Size.Z * 0.5 + maxDist
            if math.abs(delta.X) <= halfX and math.abs(delta.Z) <= halfZ and math.abs(delta.Y) <= 40 then
                return true
            end
        end
    end
    return false
end

local function isOnettEasterEgg(token)
    if not token or not token.Parent then return true end
    if HopperData.ONETT_EASTER_EGGS[token] or HopperData.BLACKLISTED_STATIC_EASTER_EGGS[token] then return true end
    local p = worldPos(token)
    if not p then return true end

    -- Черный список статичных пасхалок Онетта:
    -- 1. Под рампой/в тени 30 пчел (Diamond Egg)
    if p.Y < 65 and p.Z < -350 then return true end
    -- 2. Внутри пещер Паука и Оборотня
    if p.Y < 45 and p.X < -220 and p.Z < -50 then return true end
    -- 3. На верхушке блендера 15 пчел (Star Jelly)
    if (p - Vector3.new(-425, 72, 0)).Magnitude < 20 then return true end
    -- 4. В секретных комнатах/лабиринтах (компьютерная комната, gummy lair)
    if p.Y < 6 or p.Y > 360 then return true end
    -- 5. Если токен вне цветущих полей (> 85 studs) — это 100% статичная пасхалка (карамельная трость, стены, секреты)
    if not isNearAnyFlowerZone(p, 85) then
        HopperData.BLACKLISTED_STATIC_EASTER_EGGS[token] = true
        return true
    end

    return false
end

local activeRareTween = nil
local fastRareMeta = setmetatable({}, {__mode="k"})
function cancelRareTween()
    if activeRareTween then activeRareTween:Cancel(); activeRareTween=nil end
end
local function isFastRare(obj)
    local selected = type(CONFIG.FAST_RARE_ITEMS)=="table" and CONFIG.FAST_RARE_ITEMS or {}
    local meta=fastRareMeta[obj]
    if not meta or (not meta.found and os.clock()-meta.time>0.5) then
        meta={time=os.clock(),ids={},sticker=obj:FindFirstChild("Spots")~=nil or obj:FindFirstChild("Rainbow")~=nil}
        for _, decal in ipairs(getObjDecals(obj)) do
            local id=string.match(tostring(decal.Texture or ""),"%d+")
            if id and HopperData.FAST_RARE_IDS[id] then meta.ids[#meta.ids+1]=id end
        end
        meta.found=meta.sticker or #meta.ids>0
        fastRareMeta[obj]=meta
    end
    if meta.sticker and selected.Sticker~=false then return true end
    for _, id in ipairs(meta.ids) do if selected[id]~=false then return true end end
    return false
end
collectTokensFor = function(maxSeconds, stopFn, fieldAnchor, lootMode)
    atlasLootContext = lootMode ~= false
    TOKEN_CACHE_AT = 0
    collectorTokenGen = collectorTokenGen + 1
    local myGen = collectorTokenGen
    tokenCollectorBusy = true
    if fieldAnchor then lastActiveTargetPos = fieldAnchor end

    local function runLoop()
        local started = os.clock()
        patrolTarget, activeTokenObj = nil, nil
        lastPatrolPickAt = 0
        local lastMoveToTarget = nil
        local lastMoveToCall = 0
        local lastRecordedPos = nil
        local stuckStartTime = nil
        local lastJumpTime = 0

        -- Включаем полный Noclip персонажа как в полете (пробегать насквозь сквозь заборы, поливалки, плантаторы, ростки)
        setFlightNoclip(true)
        pcall(disableSprinklerCollision)
        local initialChar = player.Character
        local initialRoot = initialChar and initialChar:FindFirstChild("HumanoidRootPart")
        local initialHum = initialChar and initialChar:FindFirstChildOfClass("Humanoid")
        if initialRoot then
            pcall(function()
                initialRoot.AssemblyLinearVelocity = Vector3.zero
                initialRoot.AssemblyAngularVelocity = Vector3.zero
            end)
        end
        if initialHum then
            pcall(function()
                initialHum.PlatformStand = false
                initialHum.Sit = false
                initialHum:ChangeState(Enum.HumanoidStateType.Landed)
                initialHum:ChangeState(Enum.HumanoidStateType.Running)
            end)
        end
        -- Принудительно выставляем скорость бега, чтобы персонаж БЕЖАЛ а не стоял
        pcall(applyWalkSpeed)

        -- Находим физическую зону текущего поля
        local anchorZone = getActiveFlowerZone(fieldAnchor)
        local limitX, limitZ = 40, 40
        local function refreshZoneLimits()
            if anchorZone then
                local half = anchorZone.Size * 0.5
                limitX = math.max(6, half.X * 0.99)
                limitZ = math.max(6, half.Z * 0.99)
            end
        end
        refreshZoneLimits()

        while alive() and os.clock() - started < maxSeconds do
            if collectorTokenGen ~= myGen then break end
            if stopFn and stopFn() then break end

            local char, root, humanoid = waitForRespawn(5)
            if not root or not humanoid or humanoid.Health <= 0 then
                break
            end
            if humanoid.PlatformStand or humanoid.Sit then
                pcall(function()
                    humanoid.PlatformStand = false
                    humanoid.Sit = false
                    humanoid:ChangeState(Enum.HumanoidStateType.Running)
                end)
            end

            -- Защита от реальной потери поля (только если возродился в улье или упал далеко за пределы)
            local targetFieldPos = fieldAnchor or (anchorZone and anchorZone.Position)
            local maxAllowedFieldDist = (anchorZone and (math.sqrt((anchorZone.Size.X * 0.5)^2 + (anchorZone.Size.Z * 0.5)^2) + 38)) or 120
            if targetFieldPos and (root.Position - targetFieldPos).Magnitude > maxAllowedFieldDist then
                log("Возврат", string.format("Персонаж реально улетел/возродился вдали от поля (%.0f studs). Возвращаюсь на поле...", (root.Position - targetFieldPos).Magnitude))
                moveRootToPosition(root, getGroundPos(targetFieldPos), 10)
                task.wait(0.3)
            end

            -- АКТИВНАЯ ЗАЩИТА: Защита от реального проваливания в бездну
            if anchorZone and root then
                local minFieldY = anchorZone.Position.Y - 18.0
                if root.Position.Y < minFieldY then
                    log("Защита", "Персонаж провалился под поле! Мгновенный подъем на поверхность поля...")
                    local safeY = anchorZone.Position.Y + (anchorZone.Size.Y * 0.5) + 3.5
                    root.AssemblyLinearVelocity = Vector3.zero
                    root.AssemblyAngularVelocity = Vector3.zero
                    root.CFrame = CFrame.new(root.Position.X, safeY, root.Position.Z)
                    setFlightNoclip(true)
                end
            end



            if not anchorZone then
                anchorZone = getActiveFlowerZone(root.Position)
                refreshZoneLimits()
            end

            -- Во время Burst-сбора отключаем копание, чтобы не тормозить бег!
            if not isBurstLootActive then
                pcall(swingDigTool)
            end

            local rootPos = root.Position
            -- Мгновенно исключаем только что взятый токен, не дожидаясь пока BSS его удалит
            if activeTokenObj then
                if not activeTokenObj.Parent or collectedTokens[activeTokenObj] then
                    activeTokenObj = nil
                else
                    local p = worldPos(activeTokenObj)
                    if p then
                        local dx = p.X - rootPos.X
                        local dz = p.Z - rootPos.Z
                        if (dx * dx + dz * dz) <= 18.0 then
                            collectedTokens[activeTokenObj] = true
                            pcall(function()
                                local tName = resolveTokenName(activeTokenObj)
                                if tName and tName ~= "token" and recordLootItem then
                                    recordLootItem(tName, 1)
                                end
                            end)
                            activeTokenObj = nil
                        end
                    else
                        activeTokenObj = nil
                    end
                end
            end

            -- Поиск токенов внутри и вокруг поля
            local tokens = findFieldTokens(anchorZone, limitX, limitZ, fieldAnchor)
            local bestToken = nil
            local bestRare, bestRareDist = nil, math.huge
            local bestPrio = math.huge
            local bestDistSq = math.huge

            for _, token in ipairs(tokens) do
                local tobj = token.obj
                if tobj and tobj.Parent and not collectedTokens[tobj] then
                    local dx = token.pos.X - rootPos.X
                    local dz = token.pos.Z - rootPos.Z
                    local distSq = dx * dx + dz * dz
                    if CONFIG.FAST_RARE_TWEEN and distSq > 6.25 and distSq < bestRareDist and isFastRare(tobj) then
                        bestRare, bestRareDist = token, distSq
                    end
                    if distSq <= 6.25 then
                        collectedTokens[tobj] = true
                        pcall(function()
                            local tName = resolveTokenName(tobj)
                            if tName and tName ~= "token" and recordLootItem then
                                recordLootItem(tName, 1)
                            end
                        end)
                    else
                        local isLink = (token.priority == 0) or (token.isLink == true)
                        local p = isLink and 0 or token.priority
                        if p < 999 then
                            -- Atlas BSS строгая приоритезация:
                            -- Меньший приоритет (P0 > P1 > P2 > P3) ВСЕГДА имеет абсолютное преимущество!
                            -- При равном приоритете побеждает ближайший токен.
                            if p < bestPrio then
                                bestPrio = p
                                bestDistSq = distSq
                                bestToken = token
                            elseif p == bestPrio and distSq < bestDistSq then
                                bestDistSq = distSq
                                bestToken = token
                            end
                        end
                    end
                end
            end

            -- Target lock: если уже бежим к активному токену ТОГО ЖЕ приоритета, не дергаемся между одинаковыми
            if bestToken and activeTokenObj and activeTokenObj.Parent and not collectedTokens[activeTokenObj] and activeTokenObj ~= bestToken.obj then
                local activePrio = getTokenPriorityForObj(activeTokenObj)
                if activePrio == bestPrio then
                    local p = worldPos(activeTokenObj)
                    if p then
                        local dx = p.X - rootPos.X
                        local dz = p.Z - rootPos.Z
                        local distSq = dx * dx + dz * dz
                        if distSq < (bestDistSq + 144.0) then
                            bestToken = { obj = activeTokenObj, pos = p, priority = activePrio, isLink = (activePrio == 0) }
                        end
                    end
                end
            end

            local best = bestRare or bestToken
            if bestRare then
                humanoid:Move(Vector3.zero, false)
                humanoid:MoveTo(root.Position)
                root.AssemblyLinearVelocity=Vector3.zero
                local distance=(root.Position-bestRare.pos).Magnitude
                local duration=math.max(distance/200,0.03)
                local tween=TweenService:Create(root,TweenInfo.new(duration,Enum.EasingStyle.Linear,Enum.EasingDirection.Out),{CFrame=CFrame.new(bestRare.pos)})
                cancelRareTween(); activeRareTween=tween
                tween:Play()
                local began=os.clock()
                while tween.PlaybackState==Enum.PlaybackState.Playing do
                    if not alive() or collectorTokenGen~=myGen or not CONFIG.FAST_RARE_TWEEN
                        or not bestRare.obj.Parent or humanoid.Health<=0 or player.Character~=char
                        or (stopFn and stopFn()) or os.clock()-began>duration+0.5 then
                        tween:Cancel(); break
                    end
                    RunService.Heartbeat:Wait()
                end
                if activeRareTween==tween then activeRareTween=nil end
                if alive() and collectorTokenGen==myGen then task.wait(distance>200 and 0.3 or 0.1) end
                best=nil; activeTokenObj=nil; patrolTarget=nil
            end

            -- Приоритетная скорость бега (без резких скачков и перезаписи Heartbeat)
            local isP1 = best and (best.priority == 1 or best.priority == 0)
            applyWalkSpeed(isP1 or isBurstLootActive)

            -- Не копаем во время охоты за P1 / Token Link токеном, чтобы не сбивать спринт!
            if not isP1 and not isBurstLootActive then
                pcall(swingDigTool)
            end

            if best then
                if activeTokenObj ~= best.obj then
                    local tName = resolveTokenName(best.obj)
                    if best.priority == 0 then
                        log("Token", string.format("🔗 НАЙДЕН TOKEN LINK! Бегу собрать его в первую очередь (дистанция %.1f studs)!", math.sqrt(bestDistSq)))
                    elseif isP1 then
                        log("Token", string.format("⚡ Бегу за приоритетным токеном: %s (P1) на расстоянии %.1f studs!", tName, math.sqrt(bestDistSq)))
                    end
                end
                activeTokenObj = best.obj
                patrolTarget = Vector3.new(best.pos.X, (anchorZone and (anchorZone.Position.Y + 3.2)) or root.Position.Y, best.pos.Z)
            else
                activeTokenObj = nil
                local needNewPatrol = not patrolTarget 
                    or (root.Position - patrolTarget).Magnitude < 3.2
                    or (os.clock() - lastPatrolPickAt > 2.2)

                if needNewPatrol then
                    lastPatrolPickAt = os.clock()
                    if fieldAnchor then
                        -- При наличии активного центра (росток / плантатор) бегаем вокруг него кругами (8-22 studs)
                        local angle = math.random() * math.pi * 2
                        local dist = math.random(8, 22)
                        patrolTarget = Vector3.new(
                            fieldAnchor.X + math.cos(angle) * dist,
                            (anchorZone and (anchorZone.Position.Y + 3.2)) or root.Position.Y,
                            fieldAnchor.Z + math.sin(angle) * dist
                        )
                    elseif anchorZone then
                        local half = anchorZone.Size * 0.5
                        local xSpan = half.X * 0.85
                        local zSpan = half.Z * 0.85
                        local localTarget = Vector3.new(
                            (math.random() * 2 - 1) * xSpan,
                            0,
                            (math.random() * 2 - 1) * zSpan
                        )
                        local worldPoint = anchorZone.CFrame:PointToWorldSpace(localTarget)
                        patrolTarget = Vector3.new(worldPoint.X, (anchorZone and (anchorZone.Position.Y + 3.2)) or root.Position.Y, worldPoint.Z)
                    else
                        patrolTarget = root.Position
                    end
                end

            end

            -- Ограничение цели СТРОГО в границы поля (персонаж доходит до 99% поля!)
            if anchorZone and patrolTarget then
                local lp = anchorZone.CFrame:PointToObjectSpace(patrolTarget)
                local safeX = math.clamp(lp.X, -limitX, limitX)
                local safeZ = math.clamp(lp.Z, -limitZ, limitZ)
                local safeWorld = anchorZone.CFrame:PointToWorldSpace(Vector3.new(safeX, lp.Y, safeZ))
                patrolTarget = Vector3.new(safeWorld.X, (anchorZone and (anchorZone.Position.Y + 3.2)) or root.Position.Y, safeWorld.Z)
            end

            -- Плавное и безотказное прямое перемещение: активный бег через humanoid:Move() + MoveTo() + AssemblyLinearVelocity
            if patrolTarget and humanoid and root then
                local currentPos = root.Position
                local flatTarget = Vector3.new(patrolTarget.X, currentPos.Y, patrolTarget.Z)
                local flatDelta = flatTarget - currentPos
                local dist = flatDelta.Magnitude

                local currentSpd = getCalculatedWalkSpeed(isP1 or isBurstLootActive)
                if dist > 1.2 then
                    local moveDir = flatDelta.Unit
                    humanoid.AutoRotate = true
                    humanoid:Move(moveDir, false)
                    humanoid:MoveTo(flatTarget)
                    -- Физический толчок скорости (гарантирует что персонаж БЕЖИТ даже если PlayerModule сбрасывает Move):
                    local currentY = root.AssemblyLinearVelocity.Y
                    root.AssemblyLinearVelocity = Vector3.new(moveDir.X * currentSpd, currentY, moveDir.Z * currentSpd)
                else
                    humanoid:Move(Vector3.zero, false)
                    root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
                    if not activeTokenObj then
                        patrolTarget = nil
                    end
                end

                -- Защита от застревания в преградах (прыжок при остановке):
                local now = os.clock()
                if not lastRecordedPos then lastRecordedPos = currentPos end
                if (currentPos - lastRecordedPos).Magnitude < 0.6 then
                    if not stuckStartTime then stuckStartTime = now end
                    if (now - stuckStartTime > 0.6) then
                        pcall(function() humanoid.Jump = true end)
                        pcall(disableSprinklerCollision)
                        patrolTarget = nil
                        stuckStartTime = nil
                        lastRecordedPos = currentPos
                    end
                else
                    lastRecordedPos = currentPos
                    stuckStartTime = nil
                end
            end

            RunService.Heartbeat:Wait()
        end

        pcall(function()
            setFlightNoclip(false)
            local c = player.Character
            local h = c and c:FindFirstChildOfClass("Humanoid")
            local r = c and c:FindFirstChild("HumanoidRootPart")
            if h then h:Move(Vector3.zero, false) end
            if r then r.AssemblyLinearVelocity = Vector3.new(0, r.AssemblyLinearVelocity.Y, 0) end
        end)
    end

    pcall(runLoop)
    if collectorTokenGen == myGen then
        tokenCollectorBusy = false
    end
end

useSprinklerBuilder = function(fieldAnchor)
    if not CONFIG.ENABLE_AUTO_SPRINKLER then return false end
    local count = math.clamp(math.floor(tonumber(CONFIG.SPRINKLER_COUNT) or 3), 1, 4)

    local char = player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not root or not hum or hum.Health <= 0 then return false end

    -- Поиск инструмента Sprinkler Builder
    local tool = findToolByKeyword(CONFIG.SPRINKLER_KEYWORD or "sprinkler")
    if not tool then
        local bp = player:FindFirstChildOfClass("Backpack")
        if bp then
            tool = bp:FindFirstChild("Sprinkler Builder") or bp:FindFirstChild("Sprinkler")
        end
        if not tool and char then
            tool = char:FindFirstChild("Sprinkler Builder") or char:FindFirstChild("Sprinkler")
        end
    end

    -- Находим зону текущего поля для точного позиционирования поливалок
    local anchorPos = fieldAnchor or root.Position
    local zone = getActiveFlowerZone(anchorPos)
    local center = zone and zone.Position or anchorPos
    local halfX = zone and (zone.Size.X * 0.5) or 35
    local halfZ = zone and (zone.Size.Z * 0.5) or 35

    -- Формируем целевые точки размещения поливалок с широкой расстановкой (не ближе 22-28 стадс)
    local targetOffsets = {}
    if count == 1 then
        table.insert(targetOffsets, Vector3.new(0, 0, 0))
    elseif count == 2 then
        local spanX = math.clamp(halfX * 0.65, 22, math.max(22, halfX - 6))
        table.insert(targetOffsets, Vector3.new(-spanX, 0, 0))
        table.insert(targetOffsets, Vector3.new(spanX, 0, 0))
    elseif count == 3 then
        local spanX = math.clamp(halfX * 0.65, 22, math.max(22, halfX - 6))
        local spanZ = math.clamp(halfZ * 0.60, 20, math.max(20, halfZ - 6))
        table.insert(targetOffsets, Vector3.new(0, 0, spanZ))
        table.insert(targetOffsets, Vector3.new(-spanX, 0, -spanZ * 0.70))
        table.insert(targetOffsets, Vector3.new(spanX, 0, -spanZ * 0.70))
    elseif count == 4 then
        local spanX = math.clamp(halfX * 0.65, 22, math.max(22, halfX - 6))
        local spanZ = math.clamp(halfZ * 0.65, 22, math.max(22, halfZ - 6))
        table.insert(targetOffsets, Vector3.new(-spanX, 0, spanZ))
        table.insert(targetOffsets, Vector3.new(spanX, 0, spanZ))
        table.insert(targetOffsets, Vector3.new(-spanX, 0, -spanZ))
        table.insert(targetOffsets, Vector3.new(spanX, 0, -spanZ))
    end

    -- 1. Экипируем Sprinkler Builder в руки ДО начала расстановки (минимальная задержка экипировки)
    if tool and tool.Parent ~= char then
        equipTool(tool)
        task.wait(0.15)
    end

    local placed = 0
    local lastSprinklerPlacedAt = 0

    for i, offset in ipairs(targetOffsets) do
        if not alive() or not root.Parent then break end

        local worldTarget
        if zone then
            worldTarget = zone.CFrame:PointToWorldSpace(offset)
        else
            worldTarget = center + offset
        end

        local safeGround = getGroundPos(worldTarget)
        local goal = Vector3.new(safeGround.X, safeGround.Y, safeGround.Z)

        -- Летим на нужную точку расстановки (время полета засчитывается в 1.5 сек кд!)
        moveRootToPosition(root, goal, 2.5)

        -- Убеждаемся что инструмент все еще в руках
        if tool and tool.Parent ~= char then
            equipTool(tool)
            task.wait(0.1)
        end

        -- ЭКОНОМИЯ ВРЕМЕНИ: ровно 1.5 секунды с момента установки предыдущей поливалки!
        -- Если полет занял 0.8 сек, ждем только оставшиеся 0.7 сек.
        -- Для первой поливалки (i == 1) задержки нет вообще!
        if i > 1 and lastSprinklerPlacedAt > 0 then
            local elapsed = os.clock() - lastSprinklerPlacedAt
            if elapsed < 1.5 then
                task.wait(1.5 - elapsed)
            end
        end

        -- 1. Вызов серверного RemoteEvent размещения поливалки
        pcall(function()
            local rep = game:GetService("ReplicatedStorage")
            local ev = rep:FindFirstChild("Events")
            if ev then
                local act = ev:FindFirstChild("PlayerActivesCommand")
                if act and act:IsA("RemoteEvent") then
                    act:FireServer({ Name = "Sprinkler Builder" })
                end
            end
        end)

        -- 2. Активация инструмента в руках
        if tool and tool.Parent == char then
            pcall(function() tool:Activate() end)
        end

        -- 3. Активация без мыши (чистый firesignal)
        if tool and type(firesignal) == "function" and tool:FindFirstChild("Activated") then
            pcall(firesignal, tool.Activated)
        end

        placed += 1
        lastSprinklerPlacedAt = os.clock()
    end

    log("Инструмент", string.format("Sprinkler Builder: размещено %d/%d (режим: %d поливалки)", placed, count, count))

    -- Синхронное снятие лейки и немедленное вооружение палкой
    pcall(function() hum:UnequipTools() end)
    task.wait(0.1)
    ensureHarvestToolEquipped()
    pcall(disableSprinklerCollision)

    -- Если есть anchor ростка — отходим на 5 стадсов от последней поливалки к ростку
    if fieldAnchor and root then
        local delta = fieldAnchor - root.Position
        local flatD = Vector3.new(delta.X, 0, delta.Z)
        if flatD.Magnitude > 3 then
            root.CFrame = CFrame.new(root.Position + flatD.Unit * 5 + Vector3.new(0, 0.5, 0))
        end
    end
    return placed > 0
end

local autoDigThread = nil
function startAutoDig()
    if autoDigThread or not CONFIG.ENABLE_AUTO_DIG then return end
    autoDigThread = task.spawn(function()
        while alive() do
            local tool = findHarvestTool()
            if tool then
                local char = player.Character
                if tool.Parent ~= char and char then equipTool(tool) end
                tool.Enabled = true
                pcall(function() tool:Activate() end)
                if type(firesignal) == "function" and tool:FindFirstChild("Activated") then
                    pcall(firesignal, tool.Activated)
                end
                local ev = getToolCollectRemote()
                if ev then pcall(function() ev:FireServer() end) end
            end
            task.wait(0.18)
        end
    end)
end
function stopAutoDig()
    if autoDigThread then
        pcall(task.cancel, autoDigThread)
        autoDigThread = nil
    end
end

function hasOwnHive()
    if cachedHiveSlot and cachedHiveSlot.pos then return true end
    local slot = findAssignedHiveSlot()
    if slot and slot.pos then
        cachedHiveSlot = slot
        saveMyHivePos(slot.pos)
        return true
    end
    return false
end

function ensureHiveClaimed()
    if hasOwnHive() then
        log("Улей", "Свой улей уже есть")
        return true
    end
    log("Улей", "Ищу свободный улей")
    return claimHive()
end

-- ══════════════════════════════════════════════════════════════════════
--  РЕЖИМ: 🔍 ИЩУЩИЙ
-- ══════════════════════════════════════════════════════════════════════
local Searcher = {}
Searcher.__index = Searcher

function Searcher.New()
    return setmetatable({
        thread = nil,
        stats = { serversChecked=0, reportsSent=0, viciousFound=0,
                  lastSprout=nil, lastVicious=nil, currentStatus="Готов к работе" },
    }, Searcher)
end

function HopperData.queueBase()
    local base = tostring(CONFIG.API_URL or "")
    if base == "" or string.find(base, "127.0.0.1", 1, true) or string.find(base, "localhost", 1, true) then
        base = "https://hopper-railway-production.up.railway.app"
    end
    return (base:gsub("/+$", ""))
end

function postJson(path, body)
    local url = HopperData.queueBase() .. path
    local req = (syn and syn.request) or (http and http.request) or http_request or request
    if type(req) == "function" then
        local response = req({
            Url = url, Method = "POST",
            Headers = { ["Content-Type"]="application/json", ["Accept"]="application/json" },
            Body = body,
        })
        local status = tonumber(response and (response.StatusCode or response.Status)) or 0
        local responseBody = tostring(response and (response.Body or response.body) or "")
        if status < 200 or status >= 300 then
            error("HTTP " .. tostring(status) .. ": " .. responseBody)
        end
        return responseBody, status
    end
    local responseBody = game:HttpPost(url, body, "application/json")
    return tostring(responseBody or ""), 200
end

function responseRejected(resp)
    local raw = tostring(resp or "")
    local ok, value = pcall(function() return HttpService:JSONDecode(raw) end)
    if ok and type(value) == "table" then
        if value.status=="ok" or value.ok==true or value.success==true then return false end
        if value.status=="error" or value.ok==false or value.success==false then return true end
    end
    local lower = string.lower(raw)
    return string.find(lower,"unauthorized",1,true) ~= nil
        or string.find(lower,"invalid api key",1,true) ~= nil
        or string.find(lower,"internal server error",1,true) ~= nil
end

function Searcher:report(jobId, rarity, fieldName)
    -- Always save to local queue file for own looters
    writeLocalQueueTarget({
        type = "sprout",
        jobId = jobId,
        level = rarity or "unknown",
        placeId = CONFIG.PLACE_ID,
        fieldName = fieldName or "unknown",
        searcherTag = CONFIG.SELF_TAG,
    })
    self.stats.lastSprout = { fieldName = fieldName or "detected", rarity = rarity }

    do
        -- Broadcast to Telegram & Webhook
        sendTelegramMessage(string.format("🌱 *Sprout Detected!* [%s]\n• Field: *%s*\n• Server JobId: `%s`", tostring(rarity):upper(), tostring(fieldName), tostring(jobId)))
        notifyAllWebhooks("Sprout Detected", string.format("Rarity: %s\nField: %s\nJobId: %s", rarity, fieldName, jobId), "00f5a0")

        local body = HttpService:JSONEncode({
            apiKey=CONFIG.API_KEY, jobId=jobId, level=rarity or "unknown",
            placeId=CONFIG.PLACE_ID, fieldName=fieldName or "unknown",
            searcherTag=CONFIG.SELF_TAG,
        })
        local maxAttempts = math.min(3, math.max(2, tonumber(CONFIG.MAX_ATTEMPTS) or 2))
        for attempt = 1, maxAttempts do
            local ok, resp = pcall(function() return postJson("/report", body) end)
            if ok then
                local decoded, ack = pcall(function() return HttpService:JSONDecode(resp) end)
                if decoded and type(ack) == "table" and (ack.status == "ok" or ack.ok == true or ack.success == true) then
                    self.stats.reportsSent += 1
                    self.stats.currentStatus = "Sprout accepted by queue"
                    return true
                end
            end
            if attempt < maxAttempts then task.wait(0.2) end
        end
    end
    self.stats.currentStatus = "Sprout report failed"
    log("Searcher", self.stats.currentStatus)
    task.wait(2)
    return false
end

function Searcher:reportVicious(jobId, kind, fieldName)
    writeLocalQueueTarget({
        type = "vicious",
        jobId = jobId,
        kind = kind or "wild",
        placeId = CONFIG.PLACE_ID,
        fieldName = fieldName or "unknown",
        searcherTag = CONFIG.SELF_TAG,
    })
    self.stats.viciousFound += 1
    self.stats.lastVicious = { fieldName=fieldName, kind=kind }

    if true then -- Both modes use this computer's private queue.
        sendTelegramMessage(string.format("🐝 *Vicious Bee Detected!* [%s]\n• Field: *%s*\n• Server JobId: `%s`", tostring(kind):upper(), tostring(fieldName), tostring(jobId)))
        notifyAllWebhooks("Vicious Bee Detected", string.format("Kind: %s\nField: %s\nJobId: %s", kind, fieldName, jobId), "ff4d4d")

        local body = HttpService:JSONEncode({
            apiKey=CONFIG.API_KEY, jobId=jobId, kind=kind or "wild",
            placeId=CONFIG.PLACE_ID, fieldName=fieldName or "unknown",
            searcherTag=CONFIG.SELF_TAG,
            viciousChannelId=(CONFIG.VICIOUS_CHANNEL_ID ~= "" and CONFIG.VICIOUS_CHANNEL_ID) or nil,
        })
        for attempt = 1, 2 do
            local ok, resp = pcall(function() return postJson("/vicious", body) end)
            if ok then
                local lower = string.lower(tostring(resp))
                local failure = string.find(lower,'"error"',1,true)
                    or string.find(lower,'"success":false',1,true)
                    or string.find(lower,'"ok":false',1,true)
                if not failure then return true end
            end
            if attempt < 2 then task.wait(0.2) end
        end
    end
    return true
end

function Searcher:reportPuffshroom(jobId, rarity, level, fieldName, timeRemaining)
    if not HopperData.PUFF_RARITY_PRIORITY[rarity] then return false end
    local body = HttpService:JSONEncode({
        apiKey=CONFIG.API_KEY, jobId=jobId, placeId=CONFIG.PLACE_ID,
        fieldName=fieldName or "unknown", rarity=rarity, level=level,
        timeRemaining=timeRemaining, searcherTag=CONFIG.SELF_TAG,
        puffshroomChannelId=CONFIG.PUFFSHROOM_CHANNEL_ID,
    })
    for attempt = 1, 2 do
        local ok, resp = pcall(function() return postJson("/puffshroom", body) end)
        if ok and not responseRejected(resp) then self.stats.reportsSent += 1; return true end
        if attempt < 2 then task.wait(0.2) end
    end
    return false
end

function Searcher:Start()
    self:Stop()
    if CONFIG.AUTO_POTATO_ON_SEARCHER then applyPotatoMode(true) end
    if CONFIG.SEARCHER_DISABLE_3D~=nil then
        pcall(function() HopperData.setRendering(not CONFIG.SEARCHER_DISABLE_3D) end)
    end
    local s = self.stats
    s.serversChecked, s.reportsSent = 0, 0
    s.viciousFound = 0
    s.lastSprout, s.lastVicious = nil, nil

    self.thread = task.spawn(function()
        s.currentStatus = "Ожидание загрузки игры..."
        waitForGameReady(12, true)
        s.currentStatus = "Быстрое сканирование..."
        task.wait(0.05)
        while alive() do
            -- После смерти ждём новый персонаж и продолжаем тот же цикл.
            if not player.Character or not player.Character:FindFirstChild("HumanoidRootPart") then
                s.currentStatus = "Персонаж погиб — жду возрождения..."
                task.wait(0.2)
                continue
            end
            local ok, err = pcall(function()
                s.serversChecked = recordServerCheck(game.JobId)
                local sprout = (CONFIG.CHECK_SPROUTS ~= false) and findAnySprout() or nil

                if CONFIG.CHECK_PUFFSHROOMS then
                    local puff, puffRarity, puffLevel = findPuffshroom()
                    local minPuff = HopperData.PUFF_RARITY_PRIORITY[CONFIG.PUFF_MIN_RARITY] or 1
                    if puff and puffRarity and (HopperData.PUFF_RARITY_PRIORITY[puffRarity] or 0) >= minPuff and puffLevel then
                        local key = tostring(game.JobId).."|"..tostring(puff:GetFullName()).."|"..puffRarity.."|"..tostring(puffLevel)
                        if not puffReported[key] then
                            puffReported[key] = os.clock()
                            local f = detectField(puff)
                            local tm = findPuffshroomTimer(puff)
                            if tm then
                                task.spawn(function()
                                    self:reportPuffshroom(game.JobId, puffRarity, puffLevel, f, tm)
                                end)
                            end
                        end
                    end
                end

                if CONFIG.CHECK_VICIOUS then
                    local vic = findVicious()
                    if vic then
                        local kind = detectViciousKind(vic)
                        s.currentStatus = "🐝 Vicious " .. kind .. " — остаюсь"
                        self:reportVicious(game.JobId, kind, detectField(vic))
                        if sprout then
                            local rarity = detectRarity(sprout)
                            if rarity then self:report(game.JobId, rarity, detectField(sprout)) end
                        end
                        task.wait(0.2)
                        hopRandom(); return
                    end
                end

                if sprout then
                    local rarity = detectRarity(sprout)
                    if not rarity then
                        task.wait(0.15)
                        rarity = detectRarity(sprout)
                    end
                    local fieldName = detectField(sprout)
                    local repRarity = rarity or "basic"
                    s.currentStatus = "Репортую " .. (HopperData.RARITY_LABEL[repRarity] or repRarity)
                    if self:report(game.JobId, repRarity, fieldName) then
                        s.lastSprout = { fieldName = (HopperData.RARITY_LABEL[repRarity] or repRarity).." @ "..tostring(fieldName or "?") }
                    end
                    task.wait(0.2)
                    hopRandom()
                else
                    s.currentStatus = "Сервер #" .. tostring(s.serversChecked) .. " — пусто"
                    task.wait(0.1)
                    hopRandom()
                end
            end)
            if not ok then
                log("Ищущий", "Ошибка: " .. tostring(err))
                task.wait(0.4); hopRandom()
            end
            task.wait(0.15)
        end
    end)
end

function Searcher:Stop()
    if self.thread then pcall(task.cancel, self.thread); self.thread = nil end
    self.stats.currentStatus = "Остановлен"
end
function Searcher:GetStats() return self.stats end

-- ══════════════════════════════════════════════════════════════════════
--  РЕЖИМ: 💰 ЛУТАЮЩИЙ
-- ══════════════════════════════════════════════════════════════════════
HopperData.AtlasIdle = {wanted=false, loading=false, status="Atlas ready", retryAt=0}
function HopperData.AtlasIdle.set(enabled)
    local idle = HopperData.AtlasIdle
    enabled = enabled and CONFIG.ATLAS_IDLE_ENABLED ~= false
    idle.wanted = enabled
    if not enabled then idle.status = "Atlas paused" end
    local bridge = _G.BssFarmerIdleBridge
    if bridge then
        if idle.bridge == bridge and idle.applied == enabled then return end
        local ok, err = pcall(bridge.SetIdle, enabled)
        if ok then idle.bridge, idle.applied = bridge, enabled end
        idle.status = ok and (enabled and "Atlas · farming while queue is empty" or "Atlas paused") or ("Atlas: " .. tostring(err))
        return
    end
    idle.bridge, idle.applied = nil, nil
    if not enabled or idle.loading or os.clock() < idle.retryAt or not alive() or isTeleportInProgress then return end
    idle.loading = true
    idle.status = "Loading Atlas…"
    task.spawn(function()
        local ok, err = pcall(function()
            local source = game:HttpGet("https://raw.githubusercontent.com/vladddd3311-code/BssFarmer/main/BssFarmer.lua?t=" .. os.time())
            if not alive() or not idle.wanted or isTeleportInProgress then idle.wanted=false; return end
            local fn, compileError = loadstring(source)
            source = nil
            assert(fn, compileError)
            if not _G.BssFarmerIdleBridge then fn() end
            fn = nil
            local deadline = os.clock() + 90
            repeat task.wait(0.25) until _G.BssFarmerIdleBridge or os.clock() > deadline or not alive()
            assert(_G.BssFarmerIdleBridge, "Atlas initialization timed out")
            if alive() then idle.set(idle.wanted and not isTeleportInProgress) end
        end)
        idle.loading = false
        idle.retryAt = os.clock() + (ok and 0 or 120)
        idle.status = ok and (idle.wanted and "Atlas · farming while queue is empty" or "Atlas paused") or ("Atlas: " .. tostring(err))
    end)
end

local Looter = {}
Looter.__index = Looter

function Looter.New()
    return setmetatable({
        thread = nil,
        stats = {
            tasksReceived=0, teleports=0, serversChecked=0,
            sproutsHarvested=0, hivesClaimed=0, tokensCollected=0,
            lastTask=nil, currentStatus="Готов к работе",
        },
    }, Looter)
end

function Looter:harvestPuffshrooms()
    local targets = findEligiblePuffshrooms()
    if #targets == 0 then return false end
    local s = self.stats
    s.currentStatus = "Puffshrooms — обработка"
    local stableMissing = 0
    while alive() do
        local remaining = findEligiblePuffshrooms()
        if #remaining > 0 then stableMissing = 0
        else
            stableMissing += 2
            if stableMissing >= 6 then break end
        end
        task.wait(2)
    end
    for i = 10, 1, -1 do
        if not alive() then return true end
        s.currentStatus = "Грибы собраны — " .. tostring(i) .. "с"
        task.wait(1)
    end
    return true
end

local lastSproutBrokenTime = 0
local lastSproutHarvestAnchor = nil
local function isSproutLootProtected()
    -- 1. На сервере прямо сейчас есть активный росток для сбора (ТОЛЬКО РАЗРЕШЕННЫЙ ПО ФИЛЬТРАМ!)
    local targetSprout = findLootableSprout()
    if targetSprout and isSproutAlive(targetSprout) then
        return true, "на сервере активный росток (" .. tostring(detectRarity(targetSprout) or "sprout") .. ")"
    end
    -- 2. Росток сломан, но ещё не прошло 15 секунд обязательного сбора лута
    if lastSproutBrokenTime > 0 then
        local elapsed = os.clock() - lastSproutBrokenTime
        if elapsed < 15 then
            return true, string.format("долутывание ростка (осталось %dс)", math.ceil(15 - elapsed))
        end
    end
    -- 3. На сервере идет метеоритный дождь
    if (CONFIG.CHECK_METEORS ~= false) and findActiveMeteors() then
        return true, "на сервере идет метеоритный дождь"
    end
    return false, nil
end

function Looter:harvest(sproutObj)
    HopperData.AtlasIdle.set(false)
    local s = self.stats
    local sprout = sproutObj or findAnySprout() or findLootableSprout()
    if not sprout then return false end

    local sproutAnchor = worldPos(sprout)
    currentSproutFieldZone = getActiveFlowerZone(sproutAnchor)
    if not moveToSprout(sprout) then
        currentSproutFieldZone = nil
        return false
    end
    sproutAnchor = worldPos(sprout) or sproutAnchor or (player.Character and player.Character:FindFirstChild("HumanoidRootPart") and player.Character.HumanoidRootPart.Position)
    currentSproutFieldZone = getActiveFlowerZone(sproutAnchor)
    lastSproutHarvestAnchor = sproutAnchor

    local rar = detectRarity(sprout)
    s.lastSprout = { fieldName = HopperData.RARITY_LABEL[rar] or "спрут" }
    s.sproutsHarvested += 1
    s.currentStatus = "Лечу к ростку: " .. (HopperData.RARITY_LABEL[rar] or "спрут")

    -- Занимаем улей ТОЛЬКО когда реально подлетели к подтвержденному ростку
    if not hasOwnHive() then
        s.currentStatus = "Росток подтвержден — занимаю улей"
        local claimOk, claimed = pcall(ensureHiveClaimed)
        if claimOk and claimed then s.hivesClaimed += 1 end
        moveToSprout(sprout)
    end

    s.currentStatus = "Росток: ставлю поливалку"
    task.wait(0.15)
    if useSprinklerBuilder then pcall(useSprinklerBuilder, sproutAnchor) end
    ensureHarvestToolEquipped()

    -- Фаза 1: Росток жив. Бегаем постоянно, машем инструментом, собираем токены
    while alive() and isSproutAlive(sprout, sproutAnchor) do
        local char = player.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not root or not hum or hum.Health <= 0 then
            s.currentStatus = "Персонаж погиб — жду возрождения..."
            local newChar = player.CharacterAdded:Wait()
            local newRoot = newChar:WaitForChild("HumanoidRootPart", 6)
            task.wait(0.3)
            if newRoot and sprout and isSproutAlive(sprout, sproutAnchor) then
                s.currentStatus = "Возвращаюсь к ростку после смерти..."
                moveToSprout(sprout)
            end

        end

        s.currentStatus = CONFIG.ENABLE_AUTO_DIG and "Росток: копаю и бегаю по полю" or "Росток: собираю токены"
        collectTokensFor(6, function()
            return not alive() or not isSproutAlive(sprout, sproutAnchor)
        end, sproutAnchor)
        task.wait(0.05)
    end

    -- Фаза 2: Росток сломан! Засекаем точное время поломки
    lastSproutBrokenTime = os.clock()
    lastSproutHarvestAnchor = sproutAnchor
    pcall(function() recordSproutPopped(rar or "basic", currentSproutFieldZone and currentSproutFieldZone.Name) end)
    log("Спрут", "Росток сломан! Запущен 15-секундный таймер обязательного лутания.")

    if alive() and sproutAnchor then
        local char = player.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not root or not hum or hum.Health <= 0 then
            local newChar = player.CharacterAdded:Wait()
            local newRoot = newChar:WaitForChild("HumanoidRootPart", 6)
            task.wait(0.3)
            if newRoot and sproutAnchor then
                moveRootToPosition(newRoot, getGroundPos(sproutAnchor), 10)
            end
        end

        stopAutoDig()
        tokenCollectorBusy = false
        patrolTarget = nil

        -- BURST-РЕЖИМ СБОРА
        if CONFIG.BURST_LOOT_ENABLED ~= false then
            s.currentStatus = "⚡ BURST-СБОР: Сверхбыстрый сбор редкого лута!"
            isBurstLootActive = true
            local burstTime = tonumber(CONFIG.BURST_LOOT_TIME) or 7
            local burstStart = os.clock()
            collectTokensFor(burstTime, function()
                return not alive() or (os.clock() - burstStart >= burstTime)
            end, sproutAnchor)
            isBurstLootActive = false
        end

        -- Обязательный сбор оставшихся токенов (минимум 15 секунд с момента поломки)
        local totalLootDuration = math.max(15, tonumber(CONFIG.BROKEN_WAIT) or 20)
        while alive() and (os.clock() - lastSproutBrokenTime < totalLootDuration) do
            local elapsed = os.clock() - lastSproutBrokenTime
            local remaining = math.ceil(totalLootDuration - elapsed)
            s.currentStatus = string.format("Росток сломан — сбор лута (ещё %dс)...", remaining)
            collectTokensFor(math.min(remaining, 5), function()
                return not alive() or (os.clock() - lastSproutBrokenTime >= totalLootDuration)
            end, sproutAnchor)
            task.wait(0.05)
        end
    end

    if isBackpackFull() then
        stopAutoDig()
        tokenCollectorBusy = false
        patrolTarget = nil
        while isBackpackFull() and alive() do
            s.currentStatus = "Рюкзак полный — делаю Honey"
            makeHoney()
            task.wait(1)
        end
    end
    currentSproutFieldZone = nil
    return true
end

local function makeApiUrl(path)
    local base = HopperData.queueBase()
    local key = CONFIG.API_KEY or ""
    local sep = string.find(path, "?", 1, true) and "&" or "?"
    return string.format("%s%s%sapiKey=%s", base, path, sep, key)
end

local function apiGet(path)
    local url = makeApiUrl(path)
    local req=(syn and syn.request) or (http and http.request) or http_request or request
    if not req then return nil,"Executor HTTP request unavailable" end
    local ok,response=pcall(req,{Url=url,Method="GET"})
    if not ok or not response then return nil,"Railway server unavailable" end
    local raw=response.Body or response.body
    local status=tonumber(response.StatusCode or response.Status)
    if not raw or raw == "" then
        return nil, "нет связи с сервером"
    end
    local okDec, data = pcall(function() return HttpService:JSONDecode(raw) end)
    if not okDec or type(data) ~= "table" then
        return nil, "некорректный ответ"
    end
    if data.status == "error" or data.error then
        return nil, tostring(data.message or data.error or "ошибка API")
    end
    return data, nil
end

function Looter:fetchNextVicious()
    -- 0. Check local queue first (Only You mode or fast local transfer)
    local localTarget = nil -- Server queue is authoritative across accounts.
    if localTarget then
        return {
            jobId = localTarget.jobId,
            kind = localTarget.kind or "wild",
            placeId = localTarget.placeId or CONFIG.PLACE_ID,
            fieldName = localTarget.fieldName or "unknown",
            age = localTarget.age or 0,
            searcherTag = localTarget.searcherTag or "local_queue",
            isVicious = true,
        }, nil
    end

    local lastErr = nil

    -- 1. Сканируем всю очередь /vicious-queue за последние 2 минуты (120 секунд)
    local qData, qErr = apiGet("/vicious-queue")
    if qData then
        local qList = (type(qData) == "table" and (qData.queue or (qData[1] and qData))) or nil
        if qList and type(qList) == "table" and #qList > 0 then
            for _, t in ipairs(qList) do
                local jid = tostring(t.jobId or "")
                local age = tonumber(t.age) or 0
                if jid ~= "" and age <= 120 and not isTaskVisited(jid) then
                    return {
                        jobId = jid,
                        kind = t.kind or "wild",
                        placeId = t.placeId or CONFIG.PLACE_ID,
                        fieldName = t.fieldName or "unknown",
                        age = age,
                        searcherTag = t.searcherTag or "vicious_queue_history",
                        isVicious = true,
                    }, nil
                end
            end
        end
    else
        lastErr = qErr
    end

    -- 2. Опрашиваем /vicious-next
    local nData, nErr = apiGet("/vicious-next")
    if nData and not nData.empty and nData.jobId then
        local jid = tostring(nData.jobId)
        local age = tonumber(nData.age) or 0
        if age <= 120 and not isTaskVisited(jid) then
            nData.isVicious = true
            return nData, nil
        end
    elseif not lastErr then
        lastErr = nErr
    end

    return nil, lastErr
end

function HopperData.allowSprout(rarity, field)
    local key = normalizeRarity(rarity)
    if CONFIG.ALLOWED_SPROUT_RARITIES and CONFIG.ALLOWED_SPROUT_RARITIES[key] == false then return false end
    local fields = (CONFIG.SPROUT_FIELDS or {})[key]
    return type(fields) == "table" and fields[field] == true
end

function Looter:fetchNext()
    -- 0. Check local queue first (Only You mode or fast local transfer)
    local localTarget = nil
    --[[ Legacy per-executor file queue bypassed rarity ordering:
    readLocalQueueTarget("sprout", function(item)
        local taskRarity = normalizeRarity(item.level)
        if CONFIG.ALLOWED_SPROUT_RARITIES and CONFIG.ALLOWED_SPROUT_RARITIES[taskRarity] == false then
            return false
        end
        return true
    end) ]]
    if localTarget then
        local taskRarity = normalizeRarity(localTarget.level)
        return {
            jobId = localTarget.jobId,
            level = taskRarity,
            placeId = localTarget.placeId or CONFIG.PLACE_ID,
            fieldName = localTarget.fieldName or "unknown",
            age = localTarget.age or 0,
            priority = HopperData.RARITY_PRIORITY[taskRarity] or 1,
            searcherTag = localTarget.searcherTag or "local_queue",
        }, nil
    end

    local lastErr = nil

    -- 1. Сначала сканируем всю очередь /queue за последние 4 минуты (240 секунд)
    local qData, qErr = apiGet("/queue")
    if qData then
        local qList = (type(qData) == "table" and (qData.queue or (qData[1] and qData))) or nil
        local candidates = {}
        if qList and type(qList) == "table" and #qList > 0 then
            for _, t in ipairs(qList) do
                local jid = tostring(t.jobId or "")
                local age = tonumber(t.age) or 0
                if jid ~= "" and age <= 240 and not isTaskVisited(jid) then
                    local taskRarity = normalizeRarity(t.level)
                    if (t.searcherTag ~= "RedHQ" or CONFIG.RED_HQ_ENABLED == true)
                        and HopperData.allowSprout(taskRarity, t.fieldName) then
                        local prio = HopperData.RARITY_PRIORITY[taskRarity] or 1
                        table.insert(candidates, {
                            jobId = jid,
                            level = taskRarity,
                            placeId = t.placeId or CONFIG.PLACE_ID,
                            fieldName = t.fieldName or "unknown",
                            age = age,
                            priority = prio,
                            searcherTag = t.searcherTag or "queue_history",
                        })
                    end
                end
            end
        end
        if #candidates > 0 then
            table.sort(candidates, function(a, b)
                if a.priority ~= b.priority then
                    return a.priority > b.priority
                end
                return a.age < b.age
            end)
            return candidates[1], nil
        end
        if type(qList) == "table" then return nil, nil end
    else
        lastErr = qErr
    end

    -- Do not consume other looters’ tasks when the queue is unavailable.
    return nil, lastErr
end

function Looter:returnTask(taskData, reason)
    if not taskData or not taskData.jobId then return false end
    local endpoint, body
    if taskData.isVicious then
        endpoint = "/vicious"
        body = HttpService:JSONEncode({
            apiKey=CONFIG.API_KEY, jobId=taskData.jobId,
            kind=taskData.kind or "wild",
            placeId=taskData.placeId or CONFIG.PLACE_ID,
            fieldName=taskData.fieldName or "unknown",
            searcherTag=CONFIG.SELF_TAG,
        })
    else
        endpoint = "/return"
        body = HttpService:JSONEncode({
            apiKey=CONFIG.API_KEY, jobId=taskData.jobId,
            level=taskData.level, placeId=taskData.placeId or CONFIG.PLACE_ID,
            fieldName=taskData.fieldName or "unknown",
            searcherTag=CONFIG.SELF_TAG,
        })
    end
    pcall(function() return postJson(endpoint, body) end)
    return true
end

function Looter:Start()
    self:Stop()
    local s = self.stats
    s.tasksReceived, s.teleports, s.lastTask = 0, 0, nil
    s.sproutsHarvested, s.hivesClaimed, s.tokensCollected = 0, 0, 0

    stopAutoDig()
    self.thread = task.spawn(function()
        s.currentStatus = "Ожидание загрузки игры..."
        waitForGameReady(25)

        -- Включаем наблюдатели за папками ростков
        watchFolders()

        -- Сброс данных улья прошлого сервера
        myClaimedHiveSlot = nil
        myClaimedHivePos = nil
        cachedHiveSlot = nil
        cachedHivePos = nil

        -- 1. Быстрая проверка сервера на росток (ровно 1.0 - 1.2 секунды)
        s.currentStatus = "Проверяю сервер на росток (1с)..."
        local sprout = nil
        local tStart = os.clock()
        while (os.clock() - tStart) < 1.2 do
            if not alive() then return end
            if (CONFIG.CHECK_SPROUTS ~= false) then
                sprout = findLootableSprout()
                if sprout then break end
            end
            task.wait(0.1)
        end
        if not sprout then
            s.currentStatus = "Ожидание задач от Searchers..."
        end

        local meteors = (not sprout and CONFIG.CHECK_METEORS ~= false) and findActiveMeteors() or nil
        local vicious = (not sprout and not meteors and (CONFIG.CHECK_VICIOUS ~= false)) and findVicious() or nil

        -- ЕСЛИ РОСТОК ЕСТЬ — ЗАБЫВАЕТ ПРО ОЧЕРЕДЬ И ИДЕТ ЕГО ЛУТАТЬ!
        if sprout then
            s.currentStatus = "Росток на сервере — забываю про очередь, иду лутать!"
            log("Лутающий", "Росток обнаружен на сервере при входе! Блокирую очередь и иду лутать.")

            -- ШАГ 1: Занимаем свой улей
            if not hasOwnHive() then
                s.currentStatus = "Росток есть! Занимаю свой улей..."
                local claimOk, claimed = pcall(ensureHiveClaimed)
                if claimOk and claimed then s.hivesClaimed += 1 end
            end

            -- ШАГ 2: Если рюкзак полон — конвертируем
            if isBackpackFull() then
                s.currentStatus = "Рюкзак полон — конвертирую в своем улье..."
                pcall(makeHoney)
            end

            -- ШАГ 3: Полный сбор ростка (удар, слом, burst-лут, 15с сбор токенов)
            s.currentStatus = "Лечу лутать росток!"
            pcall(function() return self:harvest(sprout) end)

            -- ШАГ 4: Если рюкзак заполнился после ростка — конвертируем
            if isBackpackFull() then
                s.currentStatus = "Рюкзак полный — делаю Honey"
                pcall(makeHoney)
            end

            -- ШАГ 5: Долутывание ростка (гарантия 15 секунд сбора лута)
            while alive() and (os.clock() - lastSproutBrokenTime < 15) do
                local rem = math.ceil(15 - (os.clock() - lastSproutBrokenTime))
                s.currentStatus = string.format("Долутывание ростка (%dс)...", rem)
                collectTokensFor(math.min(rem, 3), function()
                    return not alive() or (os.clock() - lastSproutBrokenTime >= 15)
                end, lastSproutHarvestAnchor)
                task.wait(0.1)
            end
        elseif meteors then
            s.currentStatus = "☄️ Метеоритный дождь на сервере — лутаю!"
            log("Лутающий", "Метеоритный дождь обнаружен на сервере при входе! Блокирую очередь и лутаю.")
            if not hasOwnHive() then
                s.currentStatus = "Метеоры есть! Занимаю свой улей..."
                local claimOk, claimed = pcall(ensureHiveClaimed)
                if claimOk and claimed then s.hivesClaimed += 1 end
            end
            if isBackpackFull() then
                s.currentStatus = "Рюкзак полон — конвертирую в своем улье..."
                pcall(makeHoney)
            end
            s.currentStatus = "Лечу собирать метеоры!"
            pcall(function() lootMeteorShower(meteors) end)
            if isBackpackFull() then
                s.currentStatus = "Рюкзак полный — делаю Honey"
                pcall(makeHoney)
            end
        elseif vicious then
            if not hasOwnHive() then pcall(ensureHiveClaimed) end
            s.currentStatus = "Лечу бить Вициуса!"
            pcall(function() fightVicious(vicious) end)
        elseif CONFIG.CHECK_PUFFSHROOMS then
            local okPuff, puffList = pcall(findEligiblePuffshrooms)
            if okPuff and puffList and #puffList > 0 then
                s.currentStatus = "Puffshroom найден — начинаю сбор!"
                pcall(function() self:harvestPuffshrooms() end)
            end
        end

        -- Авто-сбор созревших плантаторов (только после проверки ростка, чтобы не отвлекать от него)
        if CONFIG.AUTO_HARVEST_PLANTERS ~= false and not findAnySprout() then
            pcall(managePlanters)
        end

        if isBackpackFull() then
            s.currentStatus = "Рюкзак полный — делаю Honey"
            pcall(makeHoney)
        end

        local taskAttempts = {}
        local looterLastSprinklerField = nil
        local looterLastSprinklerTime = 0

        -- А ПОСЛЕ ВСПОМИНАЕТ ПРО ОЧЕРЕДЬ:
        while true do
            if not alive() then return end
            local ok, err = pcall(function()
                s.serversChecked = recordServerCheck(game.JobId)

                -- 1. Если на сервере есть росток — ЛУТАЕМ ЕГО, ЗАБЫВАЯ ПРО ОЧЕРЕДЬ!
                local activeSprout = (CONFIG.CHECK_SPROUTS ~= false) and findLootableSprout() or nil
                if activeSprout then
                    stopAutoDig()
                    tokenCollectorBusy = false
                    s.currentStatus = "Росток на сервере — лутаю!"
                    if not hasOwnHive() then pcall(ensureHiveClaimed) end
                    pcall(function() self:harvest(activeSprout) end)
                    if isBackpackFull() then pcall(makeHoney) end
                    return
                end

                -- 2. Если росток сломан, но ещё не прошло 15 секунд — долутываем, очередь НЕ трогаем!
                if lastSproutBrokenTime > 0 and (os.clock() - lastSproutBrokenTime < 15) then
                    local rem = math.ceil(15 - (os.clock() - lastSproutBrokenTime))
                    s.currentStatus = string.format("Долутывание ростка (%dс)...", rem)
                    collectTokensFor(math.min(rem, 3), function()
                        return not alive() or (os.clock() - lastSproutBrokenTime >= 15)
                    end, lastSproutHarvestAnchor)
                    return
                end

                -- 3. Если на сервере Вициус — бьем его
                if CONFIG.CHECK_VICIOUS ~= false then
                    local v = findVicious()
                    if v then
                        stopAutoDig()
                        tokenCollectorBusy = false
                        s.currentStatus = "Vicious на сервере — лечу!"
                        pcall(function() fightVicious(v) end)
                        return
                    end
                end

                -- 3.5 Если на сервере метеоритный дождь — лутаем его!
                if CONFIG.CHECK_METEORS ~= false then
                    local activeMeteors = findActiveMeteors()
                    if activeMeteors then
                        stopAutoDig()
                        tokenCollectorBusy = false
                        s.currentStatus = "☄️ Метеоритный дождь на сервере — лутаю!"
                        if not hasOwnHive() then pcall(ensureHiveClaimed) end
                        pcall(function() lootMeteorShower(activeMeteors) end)
                        if isBackpackFull() then pcall(makeHoney) end
                        return
                    end
                end

                -- 4. Если рюкзак полон — разгружаем в мед на улье
                while isBackpackFull() and alive() do
                    stopAutoDig()
                    tokenCollectorBusy = false
                    if not hasOwnHive() then
                        s.currentStatus = "Рюкзак полон — занимаю свободный улей..."
                        ensureHiveClaimed()
                        task.wait(1)
                    else
                        s.currentStatus = "Рюкзак полный — делаю Honey на улье..."
                        makeHoney()
                        task.wait(1)
                    end
                end

                -- 5. ТЕПЕРЬ ВСПОМИНАЕМ ПРО ОЧЕРЕДЬ (ростков на этом сервере нет, лут собран):
                if CONFIG.AUTO_HARVEST_PLANTERS then pcall(managePlanters) end
                local taskData, skipReason = nil, nil
                if CONFIG.CHECK_VICIOUS ~= false then
                    taskData, skipReason = self:fetchNextVicious()
                end
                if not taskData and (CONFIG.CHECK_SPROUTS ~= false) then
                    local sData, sReason = self:fetchNext()
                    if sData then
                        local taskRarity = normalizeRarity(sData.level)
                        if CONFIG.ALLOWED_SPROUT_RARITIES and CONFIG.ALLOWED_SPROUT_RARITIES[taskRarity] == false then
                            self:returnTask(sData, "rarity_disabled")
                            removeLocalQueueTarget(sData.jobId)
                            sData = nil
                        end
                        taskData = sData
                    elseif not skipReason then
                        skipReason = sReason
                    end
                end

                if not taskData and CONFIG.CHECK_PUFFSHROOMS ~= false then
                    local puffData = apiGet("/puffshroom-queue")
                    for _, item in ipairs((puffData and puffData.queue) or {}) do
                        if item.jobId and not isTaskVisited(tostring(item.jobId)) then
                            taskData = item
                            taskData.level = item.rarity
                            break
                        end
                    end
                end

                if taskData and taskData.jobId then
                    removeLocalQueueTarget(taskData.jobId)
                    -- Дополнительная финальная проверка: вдруг росток или метеор появились прямо сейчас
                    local localSproutCheck = (CONFIG.CHECK_SPROUTS ~= false) and findLootableSprout() or nil
                    if localSproutCheck then
                        self:returnTask(taskData, "farming_local_sprout")
                        pcall(function() self:harvest(localSproutCheck) end)
                        return
                    end

                    local localMeteorCheck = (CONFIG.CHECK_METEORS ~= false) and findActiveMeteors() or nil
                    if localMeteorCheck then
                        self:returnTask(taskData, "farming_local_meteor")
                        pcall(function() lootMeteorShower(localMeteorCheck) end)
                        return
                    end

                    -- Проверка защиты от перехода
                    local isProtected, protectReason = isSproutLootProtected()
                    if isProtected then
                        log("Лутающий", "Переход на сервер задачи отложен: " .. tostring(protectReason))
                        if lastSproutBrokenTime > 0 and (os.clock() - lastSproutBrokenTime < 15) then
                            while alive() and (os.clock() - lastSproutBrokenTime < 15) do
                                local rem = math.ceil(15 - (os.clock() - lastSproutBrokenTime))
                                s.currentStatus = string.format("Долутывание ростка перед переходом (%dс)...", rem)
                                collectTokensFor(math.min(rem, 3), function()
                                    return not alive() or (os.clock() - lastSproutBrokenTime >= 15)
                                end, lastSproutHarvestAnchor)
                                task.wait(0.1)
                            end
                        end
                        return
                    end

                    local targetJob = normalizeJobId(taskData.jobId)
                    local currentJob = normalizeJobId(game.JobId)

                    -- Если бот выдал сервер, на котором мы УЖЕ находимся
                    if targetJob ~= "" and targetJob == currentJob then
                        stopAutoDig()
                        tokenCollectorBusy = false
                        s.currentStatus = "Сервер задачи — ищу цель..."
                        local found = false
                        for _ = 1, 8 do
                            if not alive() then return end
                            local sObj = (CONFIG.CHECK_SPROUTS ~= false) and findAnySprout() or nil
                            if sObj then
                                pcall(function() self:harvest(sObj) end)
                                found = true
                                break
                            end
                            if (CONFIG.CHECK_VICIOUS ~= false) and findVicious() then
                                pcall(function() fightVicious(findVicious()) end)
                                found = true
                                break
                            end
                            task.wait(0.5)
                        end
                        if not found then
                            self:returnTask(taskData, "not_found")
                            task.wait(1)
                        end
                        return
                    end

                    -- Ограничение повторов недоступных серверов
                    if ServerSync.blocked[targetJob] or (not ServerSync.available and ServerSync.required()) then
                        s.currentStatus=ServerSync.available and "Сервер находки пока занят другим аккаунтом" or ServerSync.status
                        task.wait(1)
                        return
                    end
                    local attempts = (taskAttempts[taskData.jobId] or 0) + 1
                    taskAttempts[taskData.jobId] = attempts
                    if attempts > 2 then
                        log("Лутающий", "Сервер задачи недоступен (попыток: " .. tostring(attempts) .. "), пропускаю")
                        rememberFailure(taskData.jobId)
                        self:returnTask(taskData, "unreachable")
                        task.wait(1)
                        return
                    end

                    -- Ищущие нашли задачу! Телепортируемся на сервер
                    stopAutoDig()
                    tokenCollectorBusy = false
                    s.tasksReceived += 1
                    s.lastTask = {
                        fieldName = taskData.isVicious and ("Vicious @ "..tostring(taskData.fieldName or "?"))
                            or (HopperData.RARITY_LABEL[taskData.level] or taskData.level or "спрут"),
                        jobId = taskData.jobId, age = taskData.age,
                    }
                    s.currentStatus = "Переход на сервер задачи (" .. tostring(taskData.level or "росток") .. ")..."
                    s.teleports += 1
                    log("Лутающий", string.format("Переход на сервер задачи %s [%s]...", tostring(taskData.jobId), tostring(taskData.level or "?")))
                    if not hopTo(taskData.jobId, taskData.placeId, true) then
                        if ServerSync.lastDeny then
                            taskAttempts[taskData.jobId]=math.max(0,attempts-1)
                            s.currentStatus="Ожидаю свободный сервер находки · "..ServerSync.lastDeny
                            task.wait(1)
                            return
                        end
                        self:returnTask(taskData, "teleport failed")
                        task.wait(tonumber(CONFIG.POLL_INTERVAL) or 3)
                        return
                    end
                    markTaskVisited(taskData.jobId)
                    task.wait(25)
                    self:returnTask(taskData, "timeout")
                    return
                end

                stopAutoDig()
                HopperData.AtlasIdle.set(true)
                s.currentStatus = HopperData.AtlasIdle.status
                task.wait(0.5)
            end)
            if not ok then
                log("Лутающий", "Ошибка: " .. tostring(err))
                task.wait(2)
            end
        end
    end)
end

function Looter:Stop()
    HopperData.AtlasIdle.set(false)
    if self.thread then pcall(task.cancel, self.thread); self.thread = nil end
    tokenCollectorBusy = false
    patrolTarget = nil
    activeTokenObj = nil
    currentSproutFieldZone = nil
    stopAutoDig()
    self.stats.currentStatus = "Остановлен"
end
function Looter:GetStats() return self.stats end

-- Local queue HUD. It is visible only while the looter is running.
task.spawn(function()
    local hud=Instance.new("ScreenGui")
    hud.Name="BssLocalQueueHUD"; hud.ResetOnSpawn=false; hud.DisplayOrder=100
    local pg=player:WaitForChild("PlayerGui")
    local previous=pg:FindFirstChild(hud.Name); if previous then previous:Destroy() end
    hud.Parent=pg
    local panel=Instance.new("Frame",hud)
    panel.Position=UDim2.new(1,-330,0,70); panel.Size=UDim2.fromOffset(315,260)
    panel.Visible=false
    panel.BackgroundColor3=Color3.fromRGB(14,21,36); panel.BackgroundTransparency=0.1
    Instance.new("UICorner",panel).CornerRadius=UDim.new(0,12)
    local text=Instance.new("TextLabel",panel)
    text.Position=UDim2.fromOffset(12,10); text.Size=UDim2.new(1,-24,1,-20)
    text.BackgroundTransparency=1; text.Font=Enum.Font.GothamBold; text.TextSize=12
    text.TextColor3=Color3.fromRGB(225,235,250); text.TextWrapped=true
    text.TextXAlignment=Enum.TextXAlignment.Left; text.TextYAlignment=Enum.TextYAlignment.Top
    while hud.Parent and alive() do
        local instance = Hopper and Hopper.instances and Hopper.instances.looter
        panel.Visible=instance ~= nil and Hopper.currentKey == "looter" and instance.thread ~= nil
        if panel.Visible then
            local lines={"SPROUT QUEUE · R2",tostring(instance.stats.currentStatus or ""),""}
            local checked=getServerScanProgress()
            table.insert(lines,2,string.format("Servers checked: %d / 1000",checked))
            local ok,data=pcall(function() return apiGet("/queue") end)
            if ok and data and data.queue then
                local shown = 0
                for _,item in ipairs(data.queue) do
                    local itemType = item.type or "sprout"
                    local enabled = (itemType == "sprout" and CONFIG.CHECK_SPROUTS ~= false
                        and HopperData.allowSprout(item.rarity or item.level, item.fieldName))
                        or (itemType == "vicious" and CONFIG.CHECK_VICIOUS ~= false)
                        or (itemType == "puffshroom" and CONFIG.CHECK_PUFFSHROOMS ~= false)
                    if enabled and not isTaskVisited(tostring(item.jobId)) then
                        shown += 1
                        table.insert(lines,string.format("%d. %s · %s · %s",shown,itemType,item.rarity or item.level or "",item.fieldName or ""))
                        if shown >= 7 then break end
                    end
                end
                if shown==0 then table.insert(lines,#data.queue > 0 and "Filtered or visited servers" or "Waiting for searchers…") end
            else table.insert(lines,"Queue request failed") end
            text.Text=table.concat(lines,"\n")
        end
        task.wait(0.5)
    end
    hud:Destroy()
end)

-- ══════════════════════════════════════════════════════════════════════
--  РЕЖИМ: 🎮 СОЛО
-- ══════════════════════════════════════════════════════════════════════
local Solo = {}
Solo.__index = Solo

function Solo.New()
    return setmetatable({
        thread = nil,
        stats = {
            serversChecked=0, sproutsFound=0, hops=0,
            hivesClaimed=0, tokensCollected=0,
            lastSprout=nil, currentStatus="Готов к работе",
        },
    }, Solo)
end

function Solo:Start()
    self:Stop()
    local s = self.stats
    s.serversChecked, s.sproutsFound, s.hops = 0, 0, 0
    s.hivesClaimed, s.tokensCollected = 0, 0
    s.lastSprout = nil
    s.currentStatus = "Запускаю Соло..."

    stopAutoDig()

    self.thread = task.spawn(function()
        s.currentStatus = "Ожидание загрузки игры..."
        waitForGameReady(25)
        s.currentStatus = "Соло активно — проверяю сервер на ростки..."
        task.wait(tonumber(CONFIG.INITIAL_CHECK) or 1.5)
        watchFolders()

        while true do
            if not alive() then return end
            local ok, err = pcall(function()
                s.serversChecked = recordServerCheck(game.JobId)

                -- Сброс данных улья прошлого сервера
                myClaimedHiveSlot = nil
                myClaimedHivePos = nil
                cachedHiveSlot = nil
                cachedHivePos = nil

                -- Проверка на наличие друзей на сервере (Анти-Палево)
                if CONFIG.AVOID_FRIENDS ~= false then
                    local hasFriend, friendName = checkFriendInServer()
                    if hasFriend then
                        log("Защита", string.format("На сервере обнаружен друг '%s'! Немедленно покидаю сервер...", tostring(friendName)))
                        s.currentStatus = "Обнаружен друг " .. tostring(friendName) .. " — меняю сервер..."
                        task.wait(1.5)
                        hopRandom()
                        task.wait(6)
                        return
                    end
                end

                -- Авто-сбор созревших плантаторов на сервере
                if CONFIG.AUTO_HARVEST_PLANTERS ~= false then
                    pcall(managePlanters)
                end

                -- Комплексная проверка целей: Vicious, Росток, Грибы, Windy Bee, Метеоры
                s.currentStatus = "Сканирую сервер на цели (ростки, грибы, вициус, windy, метеоры)..."
                local vicious = (CONFIG.CHECK_VICIOUS ~= false) and findVicious() or nil
                local sprout = (CONFIG.CHECK_SPROUTS ~= false) and findAnySprout() or nil
                local puffRoot, puffRarity, puffLevel = nil, nil, nil
                if CONFIG.CHECK_PUFFSHROOMS then
                    puffRoot, puffRarity, puffLevel = findPuffshroom()
                end
                local windy = CONFIG.CHECK_WINDY and findWindyBee() or nil
                local meteors = CONFIG.CHECK_METEORS and findActiveMeteors() or nil

                -- Если целей нет — улей не ставим, переходим на другой сервер мгновенно!
                if not vicious and not sprout and not puffRoot and not windy and not meteors then
                    local farmField=atlasPlanterFarmField()
                    local zone=farmField and getFieldPart(farmField)
                    local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
                    if zone and root then
                        s.currentStatus="Planter field · "..farmField
                        if not hasOwnHive() then ensureHiveClaimed() end
                        if (root.Position-zone.Position).Magnitude>50 then moveRootToPosition(root,getGroundPos(zone.Position),12) end
                        collectTokensFor(2,function() return not alive() or isBackpackFull() end,zone.Position,false)
                        return
                    end
                    s.hops += 1
                    s.currentStatus = "Телепортируюсь на новый сервер..."
                    task.wait(0.02)
                    hopRandom()
                    return
                end

                -- ЦЕЛЬ ЕСТЬ (росток или вициус)!
                -- ШАГ 1: ПОСТАВИЛ УЛЕЙ!
                if not hasOwnHive() then
                    s.currentStatus = "Цель найдена! Занимаю свой улей..."
                    local claimOk, claimed = pcall(ensureHiveClaimed)
                    if claimOk and claimed then s.hivesClaimed += 1 end
                end

                -- ШАГ 2: ЕСЛИ РЮКЗАК ПОЛОН — КОНВЕРТИРУЕТ В СВОЕМ УЛЬЕ!
                if isBackpackFull() then
                    stopAutoDig()
                    tokenCollectorBusy = false
                    patrolTarget = nil
                    while isBackpackFull() and alive() do
                        s.currentStatus = "Рюкзак полный — делаю Honey в своем улье..."
                        makeHoney()
                        task.wait(0.5)
                    end
                end

                -- ШАГ 3: ЛЕТИТ ЛУТАТЬ!
                if windy then
                    s.currentStatus = "🌪️ Найдена Windy Bee — бегу на поле для боя!"
                    pcall(function() fightWindyBee(windy) end)
                    task.wait(1)
                    return
                end

                if meteors then
                    s.currentStatus = "☄️ На сервере метеоритный дождь — собираю метеоры!"
                    pcall(function() lootMeteorShower(meteors) end)
                    task.wait(1)
                    return
                end

                if puffRoot then
                    s.currentStatus = string.format("🍄 Найден гриб %s (лвл %d) — атакую!", HopperData.RARITY_LABEL[puffRarity] or puffRarity, puffLevel or 1)
                    pcall(function() fightPuffshroom(puffRoot, puffRarity, puffLevel) end)
                    task.wait(1)
                    return
                end

                if vicious then
                    s.currentStatus = "Vicious найден — лечу к нему"
                    local searcher = Hopper.instances.searcher
                    if searcher then
                        searcher:reportVicious(game.JobId, detectViciousKind(vicious), detectField(vicious))
                    end
                    pcall(function() fightVicious(vicious) end)
                    task.wait(1)
                    return
                end

                if sprout then
                    s.sproutsFound += 1
                    local rar = detectRarity(sprout)
                    s.lastSprout = { fieldName = HopperData.RARITY_LABEL[rar] or "спрут" }
                    s.currentStatus = "Лечу лутать росток: " .. (HopperData.RARITY_LABEL[rar] or "спрут")
                    local sproutAnchor = worldPos(sprout)
                    currentSproutFieldZone = getActiveFlowerZone(sproutAnchor)
                    if moveToSprout(sprout) then
                        sproutAnchor = worldPos(sprout) or sproutAnchor or (player.Character and player.Character:FindFirstChild("HumanoidRootPart") and player.Character.HumanoidRootPart.Position)
                        currentSproutFieldZone = getActiveFlowerZone(sproutAnchor)
                        s.currentStatus = "Росток: ставлю поливалку"
                        task.wait(0.15)
                        if useSprinklerBuilder then pcall(useSprinklerBuilder, sproutAnchor) end
                        ensureHarvestToolEquipped()

                        -- Фаза 1: Росток жив. Бегает всегда, машет палкой 100%, собирает токены
                        while alive() and isSproutAlive(sprout, sproutAnchor) do
                            local char = player.Character
                            local root = char and char:FindFirstChild("HumanoidRootPart")
                            local hum = char and char:FindFirstChildOfClass("Humanoid")
                            if not root or not hum or hum.Health <= 0 or (sproutAnchor and (root.Position - sproutAnchor).Magnitude > 135) then
                                if not root or not hum or hum.Health <= 0 then
                                    s.currentStatus = "Персонаж погиб — жду возрождения..."
                                    char, root, hum = waitForRespawn(8)
                                end
                                task.wait(0.3)
                                if root and (sprout or sproutAnchor) then
                                    s.currentStatus = "Возвращаюсь к ростку после смерти..."
                                    if sprout and isSproutAlive(sprout, sproutAnchor) then
                                        moveToSprout(sprout)
                                    elseif sproutAnchor then
                                        moveRootToPosition(root, getGroundPos(sproutAnchor), 10)
                                    end
                                end
                            end

                            if CONFIG.CHECK_VICIOUS and findVicious() then break end
                            s.currentStatus = CONFIG.ENABLE_AUTO_DIG and "Росток: копаю и бегаю по полю" or "Росток: бегаю и собираю токены"
                            collectTokensFor(6, function()
                                return not alive() or not isSproutAlive(sprout, sproutAnchor)
                                    or (CONFIG.CHECK_VICIOUS and findVicious() ~= nil)
                            end, sproutAnchor)
                            task.wait(0.05)
                        end

                        -- Фаза 2: Росток сломан! Засекаем точное время поломки
                        lastSproutBrokenTime = os.clock()
                        lastSproutHarvestAnchor = sproutAnchor
                        pcall(function() recordSproutPopped(rar or "basic", currentSproutFieldZone and currentSproutFieldZone.Name) end)
                        log("Спрут", "Росток сломан! Запущен 15-секундный таймер обязательного лутания.")

                        if alive() and sproutAnchor and not (CONFIG.CHECK_VICIOUS and findVicious()) then
                            local char = player.Character
                            local root = char and char:FindFirstChild("HumanoidRootPart")
                            local hum = char and char:FindFirstChildOfClass("Humanoid")
                            if not root or not hum or hum.Health <= 0 or (root.Position - sproutAnchor).Magnitude > 135 then
                                if not root or not hum or hum.Health <= 0 then
                                    char, root, hum = waitForRespawn(8)
                                end
                                task.wait(0.3)
                                if root and sproutAnchor then
                                    log("Возврат", "Возврат к сломанному ростку после смерти...")
                                    moveRootToPosition(root, getGroundPos(sproutAnchor), 10)
                                end
                            end

                            stopAutoDig()
                            tokenCollectorBusy = false
                            patrolTarget = nil

                            -- BURST-РЕЖИМ СБОРА
                            if CONFIG.BURST_LOOT_ENABLED ~= false then
                                s.currentStatus = "⚡ BURST-СБОР: Сверхбыстрый сбор редкого лута!"
                                isBurstLootActive = true
                                local burstTime = tonumber(CONFIG.BURST_LOOT_TIME) or 7
                                local burstStart = os.clock()
                                collectTokensFor(burstTime, function()
                                    return not alive()
                                        or (CONFIG.CHECK_VICIOUS and findVicious() ~= nil)
                                        or (os.clock() - burstStart >= burstTime)
                                end, sproutAnchor)
                                isBurstLootActive = false
                            end

                            -- Обязательный сбор оставшихся токенов (не менее 15 секунд с момента поломки)
                            local totalLootDuration = math.max(15, tonumber(CONFIG.BROKEN_WAIT) or 20)
                            while alive() and not (CONFIG.CHECK_VICIOUS and findVicious()) and (os.clock() - lastSproutBrokenTime < totalLootDuration) do
                                local elapsed = os.clock() - lastSproutBrokenTime
                                local remaining = math.ceil(totalLootDuration - elapsed)
                                s.currentStatus = string.format("Росток сломан — сбор лута (ещё %dс)...", remaining)
                                collectTokensFor(math.min(remaining, 5), function()
                                    return not alive()
                                        or (CONFIG.CHECK_VICIOUS and findVicious() ~= nil)
                                        or (os.clock() - lastSproutBrokenTime >= totalLootDuration)
                                end, sproutAnchor)
                                task.wait(0.05)
                            end
                        end
                    end

                    -- Разгрузка перед переходом на следующий сервер
                    if isBackpackFull() then
                        stopAutoDig()
                        tokenCollectorBusy = false
                        patrolTarget = nil
                        while isBackpackFull() and alive() do
                            s.currentStatus = "Рюкзак полный — делаю Honey перед переходом"
                            makeHoney()
                            task.wait(0.5)
                        end
                    end

                    -- Фаза 3: Росток залутан! Переход на следующий сервер
                    currentSproutFieldZone = nil
                    s.hops += 1
                    s.currentStatus = "Телепортируюсь на новый сервер..."
                    task.wait(0.02)
                    hopRandom()
                    return
                end

                -- Если ростка нет на сервере — быстрый переход (с защитой от ухода до завершения сбора и 15с)
                local isProtected, protectReason = isSproutLootProtected()
                if isProtected then
                    if (CONFIG.CHECK_SPROUTS ~= false) and findAnySprout() then
                        -- росток есть на сервере
                    elseif lastSproutBrokenTime > 0 and (os.clock() - lastSproutBrokenTime < 15) then
                        local rem = math.ceil(15 - (os.clock() - lastSproutBrokenTime))
                        collectTokensFor(math.min(rem, 3), function()
                            return not alive() or (os.clock() - lastSproutBrokenTime >= 15)
                        end, lastSproutHarvestAnchor)
                    end
                    return
                end

                currentSproutFieldZone = nil
                s.hops += 1
                s.currentStatus = "Телепортируюсь на новый сервер..."
                task.wait(0.02)
                hopRandom()
                return
            end)
            if not ok then
                log("Соло", "Ошибка: " .. tostring(err))
                task.wait(2)
            end
            task.wait(0.3)
        end
    end)
end

function Solo:Stop()
    if self.thread then pcall(task.cancel, self.thread); self.thread = nil end
    tokenCollectorBusy = false
    patrolTarget = nil
    activeTokenObj = nil
    currentSproutFieldZone = nil
    stopAutoDig()
    self.stats.currentStatus = "Остановлен"
end
function Solo:GetStats() return self.stats end

-- ══════════════════════════════════════════════════════════════════════
--  МЕНЕДЖЕР РЕЖИМОВ
-- ══════════════════════════════════════════════════════════════════════
Hopper = { Mode = nil, currentKey = nil }

Hopper.instances = {
    searcher = Searcher.New(),
    looter   = Looter.New(),
    solo     = Solo.New(),
}

HopperData.VALID_MODES = { searcher=true, looter=true, solo=true }

function Hopper.SwitchMode(mode, skipSave)
    CONFIG.CHECK_METEORS=false
    CONFIG.CHECK_WINDY=false
    CONFIG.CHECK_PUFFSHROOMS=false
    CONFIG.AUTO_HARVEST_PLANTERS=false
    CONFIG.SHOW_PLANTER_HUD=false
    atlasPlanterCfg().enabled=false
    if HopperData.AtlasIdle then HopperData.AtlasIdle.set(false) end
    cancelRareTween()
    flightStopRequested = true
    pcall(stopFlightNow)
    tokenCollectorBusy = false
    patrolTarget = nil
    activeTokenObj = nil
    if mode ~= "off" and Hopper.instances[mode] then
        lastMode = mode; CONFIG.MODE = mode
        pcall(saveNow)
    end
    if Hopper.Mode then pcall(function() Hopper.Mode:Stop() end) end
    if mode == "off" or not Hopper.instances[mode] then
        pcall(function() setLeftMouseHeld(false) end)
        Hopper.Mode = nil; Hopper.currentKey = nil
        if Hopper.OnModeChanged then Hopper.OnModeChanged("off") end
        if not skipSave then saveNow() end
        return
    end
    flightStopRequested = false
    Hopper.Mode = Hopper.instances[mode]
    Hopper.currentKey = mode
    pcall(function() setLeftMouseHeld(true) end)
    Hopper.Mode:Start()
    if Hopper.OnModeChanged then Hopper.OnModeChanged(mode) end
    saveNow()
end

local supervisorLog = false
function Hopper.Supervise()
    if recoverySuspended or recoveryThread then return end
    if not Hopper.Mode or not Hopper.currentKey then return end
    local thread = Hopper.Mode.thread
    local isAlive = false
    if thread then
        local ok, status = pcall(coroutine.status, thread)
        isAlive = ok and status ~= "dead"
    end
    if not isAlive then
        if not supervisorLog then supervisorLog = true end
        Hopper.SwitchMode(Hopper.currentKey, true)
    end
end

function Hopper.Toggle()
    if Hopper.Mode then Hopper.SwitchMode("off")
    else Hopper.SwitchMode(HopperData.VALID_MODES[lastMode] and lastMode or "searcher") end
end

-- ══════════════════════════════════════════════════════════════════════
--  GUI (MODERN CLICK GUI - 100% ENGLISH)
-- ══════════════════════════════════════════════════════════════════════
local modeButtons = {}
local readyPill
local isOpen = true
local refresh
local showPage
local setWindow
local C
local planterEngineLabel
local checkedServersLabel
local farmFieldText
local updateFieldPickerUI

local guiOk, guiErr = pcall(function()

local PlayerGui = player:WaitForChild("PlayerGui")
trace("PlayerGui acquired")
local old = PlayerGui:FindFirstChild("BssHopperGui")
if old then old:Destroy() end

C = {
    bg = Color3.fromRGB(9, 15, 31),
    panel = Color3.fromRGB(18, 28, 49),
    sidebar = Color3.fromRGB(23, 34, 57),
    card = Color3.fromRGB(28, 41, 66),
    cardHover = Color3.fromRGB(40, 55, 84),
    cardHi = Color3.fromRGB(34, 48, 76),
    field = Color3.fromRGB(18, 28, 49),
    border = Color3.fromRGB(50, 66, 99),
    borderActive = Color3.fromRGB(172, 201, 255),
    text = Color3.fromRGB(232, 241, 255),
    dim = Color3.fromRGB(161, 179, 207),
    accent = Color3.fromRGB(172, 201, 255),
    accent2 = Color3.fromRGB(41, 74, 122),
    danger = Color3.fromRGB(239, 68, 68),     -- #ef4444 Red
    warn = Color3.fromRGB(245, 158, 11),      -- #f59e0b Amber
}

local function new(class, props)
    local o = Instance.new(class)
    for k, v in pairs(props or {}) do o[k] = v end
    if class == "TextLabel" or class == "TextButton" or class == "TextBox" then
        if o.Font == Enum.Font.Gotham then o.Font = Enum.Font.GothamMedium end
        if not o.TextWrapped then o.TextTruncate = Enum.TextTruncate.AtEnd end
    end
    return o
end

local function round(o, r)
    new("UICorner", { CornerRadius = UDim.new(0, r or 10), Parent = o })
end

local function stroke(o, c, t)
    return new("UIStroke", {
        Color = c or C.border,
        Thickness = t or 1,
        Transparency = 0.55,
        Parent = o,
    })
end

gui = new("ScreenGui", {
    Name = "BssHopperGui",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    DisplayOrder = 999999,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    Parent = PlayerGui,
})

-- ══════════════════════════════════════════════════════════════════════
--  FLOATING TOGGLE WIDGET
-- ══════════════════════════════════════════════════════════════════════
local SNAKE_SIZE = 46
local snake = new("TextButton", {
    Name = "FloatingWidget",
    Size = UDim2.new(0, SNAKE_SIZE, 0, SNAKE_SIZE),
    Position = uiState.snakePos or UDim2.new(0.5, -SNAKE_SIZE/2, 0, 45),
    BackgroundColor3 = C.panel,
    Text = "⚡",
    Font = Enum.Font.GothamBold,
    TextSize = 22,
    TextColor3 = C.accent,
    BorderSizePixel = 0,
    Draggable = true,
    Active = true,
    Parent = gui,
})
round(snake, SNAKE_SIZE/2)
stroke(snake, C.border, 1.5)

local dot = new("Frame", {
    Size = UDim2.new(0, 10, 0, 10),
    Position = UDim2.new(1, -12, 1, -12),
    BackgroundColor3 = C.danger,
    BorderSizePixel = 0,
    Parent = snake,
})
round(dot, 5)
stroke(dot, C.bg, 1.5)

local hint = new("TextLabel", {
    Size = UDim2.new(0, 320, 0, 14),
    Position = UDim2.new(0.5, -160, 0, 45 + SNAKE_SIZE + 4),
    BackgroundTransparency = 1,
    Text = "LMB: Toggle Bot  •  RMB / F: Menu  •  P: Pause",
    TextColor3 = C.dim,
    Font = Enum.Font.GothamMedium,
    TextSize = 10,
    TextTransparency = 0.3,
    Parent = gui,
})

-- ══════════════════════════════════════════════════════════════════════
--  ON-SCREEN PLANTER TIMERS HUD
-- ══════════════════════════════════════════════════════════════════════
local planterHudFrame = new("Frame", {
    Name = "PlanterTimersHUD",
    Size = UDim2.new(0, 240, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    Position = UDim2.new(1, -255, 0, 65),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
    Active = true,
    Draggable = true,
    Visible = false,
    Parent = gui,
})
round(planterHudFrame, 10)
stroke(planterHudFrame, C.border, 1)

local planterHudHeader = new("Frame", {
    Size = UDim2.new(1, 0, 0, 28),
    BackgroundTransparency = 1,
    Parent = planterHudFrame,
})
new("TextLabel", {
    Size = UDim2.new(1, -36, 1, 0),
    Position = UDim2.new(0, 10, 0, 0),
    BackgroundTransparency = 1,
    Text = "Planter Timers",
    Font = Enum.Font.GothamBold,
    TextSize = 11,
    TextColor3 = C.text,
    TextXAlignment = Enum.TextXAlignment.Left,
    Parent = planterHudHeader,
})
local planterHudArrow = new("TextButton", {
    Size = UDim2.new(0, 26, 0, 26),
    Position = UDim2.new(1, -28, 0, 1),
    BackgroundTransparency = 1,
    Text = CONFIG.PLANTER_HUD_COLLAPSED and "▲" or "▼",
    Font = Enum.Font.GothamBold,
    TextSize = 11,
    TextColor3 = C.dim,
    Parent = planterHudHeader,
})
local planterHudContent = new("Frame", {
    Size = UDim2.new(1, 0, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    Position = UDim2.new(0, 0, 0, 28),
    BackgroundTransparency = 1,
    Visible = not CONFIG.PLANTER_HUD_COLLAPSED,
    Parent = planterHudFrame,
})
new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4), Parent = planterHudContent })
new("UIPadding", { PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), Parent = planterHudContent })

planterHudArrow.MouseButton1Click:Connect(function()
    CONFIG.PLANTER_HUD_COLLAPSED = not CONFIG.PLANTER_HUD_COLLAPSED
    planterHudContent.Visible = not CONFIG.PLANTER_HUD_COLLAPSED
    planterHudArrow.Text = CONFIG.PLANTER_HUD_COLLAPSED and "▲" or "▼"
    saveNow()
end)

local function refreshPlanterHud(activeList)
    if not planterHudContent then return end
    planterHudContent:ClearAllChildren()
    new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4), Parent = planterHudContent })
    new("UIPadding", { PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), Parent = planterHudContent })

    if not activeList or #activeList == 0 then
        new("TextLabel", {
            Size = UDim2.new(1, 0, 0, 18),
            BackgroundTransparency = 1,
            Text = "No active planters",
            TextColor3 = C.dim,
            Font = Enum.Font.Gotham,
            TextSize = 11,
            TextXAlignment = Enum.TextXAlignment.Left,
            Parent = planterHudContent,
        })
        return
    end

    for idx, info in ipairs(activeList) do
        local isReady = info.ready or (info.percent >= 100) or string.find(string.lower(info.statusStr or ""), "0s", 1, true)
        local lineText = string.format("%s: %s (%s)", info.type or "Planter", info.statusStr or "?", info.field or "?")
        new("TextLabel", {
            Size = UDim2.new(1, 0, 0, 18),
            BackgroundTransparency = 1,
            Text = lineText,
            TextColor3 = isReady and C.accent or C.text,
            Font = isReady and Enum.Font.GothamBold or Enum.Font.GothamMedium,
            TextSize = 11,
            TextXAlignment = Enum.TextXAlignment.Left,
            LayoutOrder = idx,
            Parent = planterHudContent,
        })
    end
end

-- ══════════════════════════════════════════════════════════════════════
--  MAIN CLICK GUI WINDOW
-- ══════════════════════════════════════════════════════════════════════
local WIN_W, WIN_H = 680, 500
local HEADER_H = 38
local SIDEBAR_W = 138

local win = new("Frame", {
    Name = "MainWindow",
    Size = UDim2.new(0, WIN_W, 0, WIN_H),
    Position = uiState.winPos or UDim2.new(0.5, -WIN_W/2, 0.5, -WIN_H/2),
    BackgroundColor3 = C.bg,
    BorderSizePixel = 0,
    Visible = true,
    Active = true,
    ClipsDescendants = true,
    Parent = gui,
})
round(win, 12)
stroke(win, C.border, 1.2)
new("UIGradient", {
    Color=ColorSequence.new({ColorSequenceKeypoint.new(0,C.bg),ColorSequenceKeypoint.new(1,C.bg)}),
    Rotation=110, Parent=win,
})

-- HEADER
local head = new("Frame", {
    Size = UDim2.new(1, 0, 0, HEADER_H),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
    Parent = win,
})
round(head, 12)
new("Frame", {
    Size = UDim2.new(1, -36, 0, 1),
    Position = UDim2.new(0, 18, 1, -2),
    BackgroundColor3 = C.border,
    BorderSizePixel = 0,
    Parent = head,
})

-- Header Title & Badges
new("TextLabel", {
    Size = UDim2.new(0, 24, 1, 0),
    Position = UDim2.new(0, 14, 0, 0),
    BackgroundTransparency = 1,
    Text = "⚡",
    Font = Enum.Font.GothamBold,
    TextSize = 16,
    TextColor3 = C.accent,
    Parent = head,
})
new("TextLabel", {
    Size = UDim2.new(0, 120, 1, 0),
    Position = UDim2.new(0, 40, 0, 0),
    BackgroundTransparency = 1,
    Text = "BSS HOPPER",
    TextColor3 = C.text,
    Font = Enum.Font.GothamBold,
    TextSize = 13,
    TextXAlignment = Enum.TextXAlignment.Left,
    Parent = head,
})
local verBadge = new("Frame", {
    Size = UDim2.new(0, 42, 0, 20),
    Position = UDim2.new(0, 150, 0.5, -10),
    BackgroundColor3 = C.card,
    BorderSizePixel = 0,
    Parent = head,
})
verBadge.Visible=false
round(verBadge, 6)
new("TextLabel", {
    Size = UDim2.new(1, 0, 1, 0),
    BackgroundTransparency = 1,
    Text = "v2.25",
    TextColor3 = C.accent,
    Font = Enum.Font.GothamBold,
    TextSize = 10,
    Parent = verBadge,
})

-- Status Pill in Header
readyPill = new("Frame", {
    Name = "SystemReadyPill",
    Size = UDim2.new(0, 95, 0, 24),
    Position = UDim2.new(0, 202, 0.5, -12),
    BackgroundColor3 = C.card,
    BorderSizePixel = 0,
    Parent = head,
})
readyPill.Visible=false
round(readyPill, 6)
local pillDot = new("Frame", {
    Size = UDim2.new(0, 6, 0, 6),
    Position = UDim2.new(0, 8, 0.5, -3),
    BackgroundColor3 = C.danger,
    BorderSizePixel = 0,
    Parent = readyPill,
})
round(pillDot, 3)
local pillLabel = new("TextLabel", {
    Size = UDim2.new(1, -20, 1, 0),
    Position = UDim2.new(0, 18, 0, 0),
    BackgroundTransparency = 1,
    Text = "IDLE",
    TextColor3 = C.dim,
    Font = Enum.Font.GothamBold,
    TextSize = 10,
    TextXAlignment = Enum.TextXAlignment.Left,
    Parent = readyPill,
})

-- Header Buttons (Discord, Close)
local DISCORD_URL = "https://discord.gg/2YmPh2wExu"
local function openUrl(url)
    local attempts = {
        function() if type(loadurl) == "function" then return loadurl(url) end end,
        function() if type(open_url) == "function" then return open_url(url) end end,
    }
    for _, fn in ipairs(attempts) do
        local ok, result = pcall(fn)
        if ok and result ~= false then return true end
    end
    if type(setclipboard) == "function" then pcall(setclipboard, url) end
    return false
end

local isDrawerOpen = false
local drawerFrame = nil
local toggleDrawer = nil

local quickBtn = new("TextButton", {
    Size = UDim2.new(0, 30, 0, 26),
    Position = UDim2.new(1, -110, 0.5, -13),
    BackgroundColor3 = C.card,
    Text = "⚙",
    Font = Enum.Font.GothamBold,
    TextSize = 10,
    TextColor3 = C.accent,
    BorderSizePixel = 0,
    Parent = head,
})
round(quickBtn, 6)
stroke(quickBtn, C.border, 1)
quickBtn.MouseButton1Click:Connect(function()
    if toggleDrawer then toggleDrawer() end
end)

local discordBtn = new("TextButton", {
    Size = UDim2.new(0, 30, 0, 30),
    Position = UDim2.new(1, -72, 0.5, -15),
    BackgroundColor3 = C.card,
    Text = "",
    Visible = false,
    Font = Enum.Font.GothamBold,
    TextSize = 13,
    TextColor3 = Color3.fromRGB(88, 101, 242),
    BorderSizePixel = 0,
    Parent = head,
})
round(discordBtn, 6)
discordBtn.MouseButton1Click:Connect(function() openUrl(DISCORD_URL) end)

local menuToggleBtn = new("TextButton", {
    Size = UDim2.new(0, 110, 0, 28),
    Position = UDim2.new(1, -276, 0.5, -14),
    BackgroundColor3 = C.cardHi,
    Text = "OPEN MENU ▼",
    TextColor3 = C.accent,
    Font = Enum.Font.GothamBold,
    TextSize = 10,
    BorderSizePixel = 0,
    Visible = false,
    Parent = head,
})
round(menuToggleBtn, 6)
stroke(menuToggleBtn, C.accent, 1)
menuToggleBtn.MouseButton1Click:Connect(function()
    if setWindow then setWindow(true) end
end)

local closeBtn = new("TextButton", {
    Size = UDim2.new(0, 30, 0, 30),
    Position = UDim2.new(1, -38, 0.5, -15),
    BackgroundColor3 = C.card,
    Text = "×",
    TextColor3 = isOpen and C.dim or C.accent,
    Font = Enum.Font.GothamBold,
    TextSize = 12,
    BorderSizePixel = 0,
    Parent = head,
})
round(closeBtn, 6)
closeBtn.MouseButton1Click:Connect(function()
    if setWindow then setWindow(not isOpen) end
end)

head.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 and not isOpen then
        if setWindow then setWindow(true) end
    end
end)

-- ══════════════════════════════════════════════════════════════════════
--  SIDEBAR NAVIGATION
-- ══════════════════════════════════════════════════════════════════════
local sidebar = new("Frame", {
    Name = "Sidebar",
    Size = UDim2.new(0, SIDEBAR_W, 1, -HEADER_H),
    Position = UDim2.new(0, 0, 0, HEADER_H),
    BackgroundColor3 = C.sidebar,
    BorderSizePixel = 0,
    Parent = win,
})
new("Frame", {
    Name = "SidebarDivider",
    Size = UDim2.new(0, 1, 1, -HEADER_H),
    Position = UDim2.new(0, SIDEBAR_W, 0, HEADER_H),
    BackgroundColor3 = C.border,
    BorderSizePixel = 0,
    Parent = win,
})
new("UIListLayout", {
    SortOrder = Enum.SortOrder.LayoutOrder,
    Padding = UDim.new(0, 4),
    Parent = sidebar,
})
new("UIPadding", {
    PaddingTop = UDim.new(0, 10),
    PaddingBottom = UDim.new(0, 10),
    PaddingLeft = UDim.new(0, 8),
    PaddingRight = UDim.new(0, 8),
    Parent = sidebar,
})

local tabButtons = {}
local tabOrder = 1
local function makeTab(label, key)
    local button = new("TextButton", {
        Size = UDim2.new(1, 0, 0, 36),
        BackgroundColor3 = C.cardHover,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = label,
        TextColor3 = C.text,
        TextSize = 11,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
        LayoutOrder = tabOrder,
        Active = true,
        Parent = sidebar,
    })
    tabOrder = tabOrder + 1
    round(button, 8)
    new("UIPadding", { PaddingLeft = UDim.new(0, 9), Parent = button })
    tabButtons[key] = button
end

makeTab("Dashboard", "main")
makeTab("Sprouts", "sprouts")
makeTab("Combat", "planters_mobs")
makeTab("Looted", "looted")
makeTab("Configs", "configs")
makeTab("Settings", "settings")

-- ══════════════════════════════════════════════════════════════════════
--  CONTENT CONTAINER
-- ══════════════════════════════════════════════════════════════════════
local content = new("ScrollingFrame", {
    Name = "Content",
    Size = UDim2.new(1, -SIDEBAR_W - 16, 1, -HEADER_H - 12),
    Position = UDim2.new(0, SIDEBAR_W + 8, 0, HEADER_H + 6),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 4,
    ScrollBarImageColor3 = C.border,
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
    CanvasSize = UDim2.new(),
    ScrollingDirection = Enum.ScrollingDirection.Y,
    Parent = win,
})
new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = content })
new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 14), PaddingRight = UDim.new(0, 6), Parent = content })

local function section(parent, title, order)
    local sec = new("Frame", {
        Size = UDim2.new(1, 0, 0, 22),
        BackgroundTransparency = 1,
        LayoutOrder = order,
        Parent = parent,
    })
    new("TextLabel", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        Text = title,
        TextColor3 = C.accent,
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = sec,
    })
    return sec
end

local function makeToggle(parent, label, desc, value, order, onChanged)
    local card = new("Frame", {
        Size = UDim2.new(1, 0, 0, 32),
        BackgroundColor3 = C.card,
        BorderSizePixel = 0,
        LayoutOrder = order,
        Parent = parent,
    })
    round(card, 8)
    stroke(card, C.border, 1)

    new("TextLabel", {
        Size = UDim2.new(1, -65, 0, 32),
        Position = UDim2.new(0, 12, 0, 0),
        BackgroundTransparency = 1,
        Text = label,
        TextColor3 = C.text,
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center,
        Parent = card,
    })
    if false then
        new("TextLabel", {
            Size = UDim2.new(1, -65, 0, 15),
            Position = UDim2.new(0, 12, 0, 22),
            BackgroundTransparency = 1,
            Text = desc,
            TextColor3 = C.dim,
            Font = Enum.Font.Gotham,
            TextSize = 10,
            TextXAlignment = Enum.TextXAlignment.Left,
            Parent = card,
        })
    end

    local state = (value == true)
    card.BackgroundColor3=state and C.cardHi or C.card
    local hoverTween
    local function shade(color)
        if hoverTween then hoverTween:Cancel() end
        hoverTween=TweenService:Create(card,TweenInfo.new(0.16,Enum.EasingStyle.Quad),{BackgroundColor3=color})
        hoverTween:Play()
    end
    card.MouseEnter:Connect(function() shade(C.cardHover) end)
    card.MouseLeave:Connect(function() shade(state and C.cardHi or C.card) end)
    local switch = new("TextButton", {
        Size = UDim2.new(0, 34, 0, 18),
        Position = UDim2.new(1, -46, 0.5, -9),
        BackgroundColor3 = state and Color3.fromRGB(62,194,119) or C.border,
        Text = "",
        AutoButtonColor = false,
        BorderSizePixel = 0,
        Parent = card,
    })
    round(switch, 10)
    local switchStroke = stroke(switch, state and C.accent2 or C.border, 1)

    local circle = new("Frame", {
        Size = UDim2.new(0, 12, 0, 12),
        Position = state and UDim2.new(1, -15, 0.5, -6) or UDim2.new(0, 3, 0.5, -6),
        BackgroundColor3 = Color3.fromRGB(255, 255, 255),
        BorderSizePixel = 0,
        Parent = switch,
    })
    round(circle, 7)

    local function updateSwitch(s)
        state = s
        shade(state and C.cardHi or C.card)
        local targetColor = state and Color3.fromRGB(62,194,119) or C.border
        local targetPos = state and UDim2.new(1, -15, 0.5, -6) or UDim2.new(0, 3, 0.5, -6)
        local tw = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
        TweenService:Create(switch, tw, { BackgroundColor3 = targetColor }):Play()
        TweenService:Create(circle, tw, { Position = targetPos }):Play()
        if switchStroke then switchStroke.Color = state and C.accent2 or C.border end
    end

    switch.MouseButton1Click:Connect(function()
        updateSwitch(not state)
        if onChanged then pcall(onChanged, state) end
    end)

    return function(v)
        if v ~= nil then updateSwitch(v) end
        return state
    end
end

local function makeField(parent, label, value, placeholder, order, onSubmitted)
    local card = new("Frame", {
        Size = UDim2.new(1, 0, 0, 46),
        BackgroundColor3 = C.card,
        BorderSizePixel = 0,
        LayoutOrder = order,
        Parent = parent,
    })
    round(card, 8)
    stroke(card, C.border, 1)

    new("TextLabel", {
        Size = UDim2.new(1, -20, 0, 13),
        Position = UDim2.new(0, 12, 0, 5),
        BackgroundTransparency = 1,
        Text = string.upper(label),
        TextColor3 = C.dim,
        Font = Enum.Font.GothamBold,
        TextSize = 8,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = card,
    })

    local tb = new("TextBox", {
        Size = UDim2.new(1, -24, 0, 20),
        Position = UDim2.new(0, 12, 0, 20),
        BackgroundColor3 = C.field,
        Text = tostring(value or ""),
        PlaceholderText = placeholder or "",
        PlaceholderColor3 = Color3.fromRGB(90, 100, 120),
        TextColor3 = C.text,
        Font = Enum.Font.GothamMedium,
        TextSize = 11,
        ClearTextOnFocus = false,
        TextXAlignment = Enum.TextXAlignment.Left,
        BorderSizePixel = 0,
        Parent = card,
    })
    round(tb, 5)
    new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), Parent = tb })

    tb.FocusLost:Connect(function()
        if onSubmitted then pcall(onSubmitted, tb.Text) end
        if applySettings then pcall(applySettings) end
    end)
    return tb
end

local function makeBtn(parent, text, icon, col, order, onClick)
    local b = new("TextButton", {
        Size = UDim2.new(1, 0, 0, 34),
        BackgroundColor3 = col or C.card,
        Text = "",
        BorderSizePixel = 0,
        AutoButtonColor = false,
        LayoutOrder = order,
        Parent = parent,
    })
    round(b, 11)
    stroke(b, C.border, 1)

    local row = new("Frame", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        Parent = b,
    })
    new("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        HorizontalAlignment = Enum.HorizontalAlignment.Center,
        VerticalAlignment = Enum.VerticalAlignment.Center,
        Padding = UDim.new(0, 6),
        Parent = row,
    })
    if icon and icon ~= "" then
        new("TextLabel", {
            Size = UDim2.new(0, 16, 1, 0),
            BackgroundTransparency = 1,
            Text = icon,
            TextColor3 = C.text,
            Font = Enum.Font.GothamBold,
            TextSize = 12,
            Parent = row,
        })
    end
    local buttonLabel = new("TextLabel", {
        Size = UDim2.new(0, 0, 1, 0),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundTransparency = 1,
        Text = text,
        TextColor3 = C.text,
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        Parent = row,
    })

    b:GetPropertyChangedSignal("Text"):Connect(function()
        if b.Text ~= "" then buttonLabel.Text=b.Text; b.Text="" end
    end)
    b.MouseEnter:Connect(function()
        TweenService:Create(b, TweenInfo.new(0.12), { BackgroundColor3 = col and col:Lerp(Color3.new(1,1,1), 0.1) or C.cardHover }):Play()
    end)
    b.MouseLeave:Connect(function()
        TweenService:Create(b, TweenInfo.new(0.12), { BackgroundColor3 = col or C.card }):Play()
    end)
    b.MouseButton1Click:Connect(function() if onClick then pcall(onClick) end end)
    return b
end

-- ══════════════════════════════════════════════════════════════════════
--  TAB 1: DASHBOARD (MAIN)
-- ══════════════════════════════════════════════════════════════════════
local PAGE_HOME = new("Frame", {
    Size = UDim2.new(1, 0, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1,
    Visible = true,
    Parent = content,
})
new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = PAGE_HOME })
checkedServersLabel=new("TextLabel",{Size=UDim2.new(1,0,0,32),BackgroundColor3=C.card,
    BorderSizePixel=0,Text="Servers checked: 0 / 1000",TextColor3=C.accent,
    Font=Enum.Font.GothamBold,TextSize=12,LayoutOrder=3,Parent=PAGE_HOME})
round(checkedServersLabel,10)


-- 1. Mode Cards
section(PAGE_HOME, "Select Mode", 1)
local modeRow = new("Frame", {
    Size = UDim2.new(1, 0, 0, 44),
    BackgroundTransparency = 1,
    LayoutOrder = 2,
    Parent = PAGE_HOME,
})
new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), Parent = modeRow })

local MODE_META = {
    searcher = { icon="🔍", name="Searcher", desc="Fast hops & scans servers" },
    looter   = { icon="💰", name="Looter",   desc="Claims hive & loots queue tasks" },
    solo     = { icon="🎮", name="Solo",     desc="Autonomous farming & hopper" },
}

local mIdx = 1
for _, key in ipairs({ "searcher", "looter", "solo" }) do
    local m = MODE_META[key]
    local b = new("TextButton", {
        Size = UDim2.new(1/3, -6, 1, 0),
        BackgroundColor3 = C.card,
        Text = "",
        BorderSizePixel = 0,
        AutoButtonColor = false,
        LayoutOrder = mIdx,
        Parent = modeRow,
    })
    mIdx = mIdx + 1
    round(b, 10)
    local mStroke = stroke(b, C.border, 1)

    new("TextLabel", {
        Size = UDim2.new(0, 24, 0, 24),
        Position = UDim2.new(0, 12, 0, 8),
        BackgroundTransparency = 1,
        Text = m.icon,
        Font = Enum.Font.GothamBold,
        TextSize = 16,
        Parent = b,
    })
    local tl = new("TextLabel", {
        Size = UDim2.new(1, -44, 0, 20),
        Position = UDim2.new(0, 40, 0, 10),
        BackgroundTransparency = 1,
        Text = m.name,
        TextColor3 = C.text,
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = b,
    })
    new("TextLabel", {
        Size = UDim2.new(1, -24, 0, 32),
        Position = UDim2.new(0, 12, 0, 36),
        BackgroundTransparency = 1,
        Text = "",
        TextWrapped = true,
        TextColor3 = C.dim,
        Font = Enum.Font.Gotham,
        TextSize = 9,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        Parent = b,
    })
    local bar = new("Frame", {
        Size = UDim2.new(1, -20, 0, 2),
        Position = UDim2.new(0, 10, 1, -5),
        BackgroundColor3 = C.accent,
        BorderSizePixel = 0,
        Visible = false,
        Parent = b,
    })
    round(bar, 1)

    b.MouseEnter:Connect(function()
        if Hopper.Mode ~= Hopper.instances[key] then
            TweenService:Create(b, TweenInfo.new(0.12), { BackgroundColor3 = C.cardHover }):Play()
        end
    end)
    b.MouseLeave:Connect(function()
        if Hopper.Mode ~= Hopper.instances[key] then
            TweenService:Create(b, TweenInfo.new(0.12), { BackgroundColor3 = C.card }):Play()
        end
    end)
    b.MouseButton1Click:Connect(function()
        if Hopper.Mode == Hopper.instances[key] then Hopper.SwitchMode("off")
        else Hopper.SwitchMode(key) end
    end)
    modeButtons[key] = { btn=b, title=tl, bar=bar, outline=mStroke }
end

-- Searcher Broadcast & Potato Quick Bar
local routingRow = new("Frame", {
    Size = UDim2.new(1, 0, 0, 36),
    BackgroundColor3 = C.card,
    BorderSizePixel = 0,
    LayoutOrder = 3,
    Parent = PAGE_HOME,
})
round(routingRow, 8)
stroke(routingRow, C.border, 1)

new("TextLabel", {
    Size = UDim2.new(0, 140, 1, 0),
    Position = UDim2.new(0, 10, 0, 0),
    BackgroundTransparency = 1,
    Text = "📡 SEARCH ROUTE:",
    TextColor3 = C.dim,
    Font = Enum.Font.GothamBold,
    TextSize = 9,
    TextXAlignment = Enum.TextXAlignment.Left,
    Parent = routingRow,
})

local btnOnlyYou = new("TextButton", {
    Size = UDim2.new(0, 120, 0, 24),
    Position = UDim2.new(0, 145, 0.5, -12),
    BackgroundColor3 = (CONFIG.SEARCHER_BROADCAST_MODE ~= "All") and C.accent2 or C.field,
    Text = "🔒 Only You",
    TextColor3 = (CONFIG.SEARCHER_BROADCAST_MODE ~= "All") and C.accent or C.dim,
    Font = Enum.Font.GothamBold,
    TextSize = 10,
    BorderSizePixel = 0,
    Parent = routingRow,
})
round(btnOnlyYou, 6)

local btnBroadcast = new("TextButton", {
    Size = UDim2.new(0, 130, 0, 24),
    Position = UDim2.new(0, 272, 0.5, -12),
    BackgroundColor3 = (CONFIG.SEARCHER_BROADCAST_MODE == "All") and C.accent2 or C.field,
    Text = "🌐 Broadcast All",
    TextColor3 = (CONFIG.SEARCHER_BROADCAST_MODE == "All") and Color3.fromRGB(100, 220, 255) or C.dim,
    Font = Enum.Font.GothamBold,
    TextSize = 10,
    BorderSizePixel = 0,
    Parent = routingRow,
})
round(btnBroadcast, 6)

local function updateRoutingBtns()
    local isAll = (CONFIG.SEARCHER_BROADCAST_MODE == "All")
    btnOnlyYou.BackgroundColor3 = not isAll and C.accent2 or C.field
    btnOnlyYou.TextColor3 = not isAll and C.accent or C.dim
    btnBroadcast.BackgroundColor3 = isAll and C.accent2 or C.field
    btnBroadcast.TextColor3 = isAll and Color3.fromRGB(100, 220, 255) or C.dim
end

btnOnlyYou.MouseButton1Click:Connect(function()
    CONFIG.SEARCHER_BROADCAST_MODE = "Only You"
    saveNow()
    updateRoutingBtns()
end)

btnBroadcast.MouseButton1Click:Connect(function()
    CONFIG.SEARCHER_BROADCAST_MODE = "All"
    saveNow()
    updateRoutingBtns()
end)

local potatoDashBtn = new("TextButton", {
    Size = UDim2.new(0, 105, 0, 24),
    Position = UDim2.new(1, -115, 0.5, -12),
    BackgroundColor3 = CONFIG.POTATO_MODE and C.accent2 or C.field,
    Text = CONFIG.POTATO_MODE and "🥔 Potato: ON" or "🥔 Potato: OFF",
    TextColor3 = CONFIG.POTATO_MODE and C.accent or C.dim,
    Font = Enum.Font.GothamBold,
    TextSize = 10,
    BorderSizePixel = 0,
    Parent = routingRow,
})
round(potatoDashBtn, 6)
potatoDashBtn.MouseButton1Click:Connect(function()
    applyPotatoMode(not CONFIG.POTATO_MODE)
    saveNow()
    potatoDashBtn.BackgroundColor3 = CONFIG.POTATO_MODE and C.accent2 or C.field
    potatoDashBtn.TextColor3 = CONFIG.POTATO_MODE and C.accent or C.dim
    potatoDashBtn.Text = CONFIG.POTATO_MODE and "🥔 Potato: ON" or "🥔 Potato: OFF"
end)

-- 2. Status & Activity Cards
section(PAGE_HOME, "Live Activity", 10)
local statusRow = new("Frame", {
    Size = UDim2.new(1, 0, 0, 52),
    BackgroundTransparency = 1,
    LayoutOrder = 11,
    Parent = PAGE_HOME,
})
new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), Parent = statusRow })

local statusCard = new("Frame", {
    Size = UDim2.new(0.55, -4, 1, 0),
    BackgroundColor3 = C.card,
    BorderSizePixel = 0,
    Parent = statusRow,
})
round(statusCard, 8)
stroke(statusCard, C.border, 1)
new("TextLabel", {
    Size = UDim2.new(1, -20, 0, 12),
    Position = UDim2.new(0, 10, 0, 6),
    BackgroundTransparency = 1,
    Text = "STATUS",
    TextColor3 = C.dim,
    Font = Enum.Font.GothamBold,
    TextSize = 8,
    TextXAlignment = Enum.TextXAlignment.Left,
    Parent = statusCard,
})
local statusVal = new("TextLabel", {
    Size = UDim2.new(1, -20, 0, 26),
    Position = UDim2.new(0, 10, 0, 20),
    BackgroundTransparency = 1,
    Text = "Ready to work",
    TextWrapped = true,
    TextColor3 = C.accent,
    Font = Enum.Font.GothamBold,
    TextSize = 11,
    TextXAlignment = Enum.TextXAlignment.Left,
    TextTruncate = Enum.TextTruncate.AtEnd,
    Parent = statusCard,
})

local lastCard = new("Frame", {
    Size = UDim2.new(0.45, -4, 1, 0),
    BackgroundColor3 = C.card,
    BorderSizePixel = 0,
    Parent = statusRow,
})
round(lastCard, 8)
stroke(lastCard, C.border, 1)
new("TextLabel", {
    Size = UDim2.new(1, -20, 0, 12),
    Position = UDim2.new(0, 10, 0, 6),
    BackgroundTransparency = 1,
    Text = "LAST TARGET",
    TextColor3 = C.dim,
    Font = Enum.Font.GothamBold,
    TextSize = 8,
    TextXAlignment = Enum.TextXAlignment.Left,
    Parent = lastCard,
})
local lastVal = new("TextLabel", {
    Size = UDim2.new(1, -20, 0, 26),
    Position = UDim2.new(0, 10, 0, 20),
    BackgroundTransparency = 1,
    Text = "None",
    TextWrapped = true,
    TextColor3 = C.text,
    Font = Enum.Font.GothamMedium,
    TextSize = 11,
    TextXAlignment = Enum.TextXAlignment.Left,
    TextTruncate = Enum.TextTruncate.AtEnd,
    Parent = lastCard,
})

-- 4. Quick Targets
makeToggle(PAGE_HOME, "Disable 3D on Searchers", "Shared setting · applies to connected Searcher accounts", CONFIG.SEARCHER_DISABLE_3D==true, 19, function(value)
    CONFIG.SEARCHER_DISABLE_3D=value
    if HAS_FS then
        pcall(writefile,"bss_searcher_render.json",HttpService:JSONEncode({disabled=value}))
    end
    ServerSync.graphicsDirty=true
    saveNow()
    task.spawn(function() ServerSync.request("graphics") end)
end)
section(PAGE_HOME, "Atlas", 20)
makeToggle(PAGE_HOME, "Atlas While Idle", "Farm with Atlas while the looter queue is empty", CONFIG.ATLAS_IDLE_ENABLED ~= false, 21, function(value)
    CONFIG.ATLAS_IDLE_ENABLED = value
    if not value then HopperData.AtlasIdle.set(false) end
    saveNow()
end)
section(PAGE_HOME, "Quick Targets", 30)
makeToggle(PAGE_HOME, "Red HQ Sprouts", "Receive from browser bridge · uses rarity and field filters", CONFIG.RED_HQ_ENABLED == true, 30, function(v)
    CONFIG.RED_HQ_ENABLED = v
    saveNow()
end)
makeToggle(PAGE_HOME, "Loot Sprouts", "Automatically locate and harvest sprouts", CONFIG.CHECK_SPROUTS ~= false, 31, function(v)
    CONFIG.CHECK_SPROUTS = v; saveNow()
end)
makeToggle(PAGE_HOME, "Hunt Vicious Bee", "Attack wild Vicious Bees on fields", CONFIG.CHECK_VICIOUS ~= false, 32, function(v)
    CONFIG.CHECK_VICIOUS = v; saveNow()
end)
-- ══════════════════════════════════════════════════════════════════════
--  TAB 2: SPROUTS
-- ══════════════════════════════════════════════════════════════════════
local PAGE_SPROUTS = new("Frame", {
    Size = UDim2.new(1, 0, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1,
    Visible = false,
    Parent = content,
})
new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = PAGE_SPROUTS })

section(PAGE_SPROUTS, "Sprout Harvesting", 1)
makeToggle(PAGE_SPROUTS, "Burst Loot Mode", "Prioritize rare tokens immediately when sprout pops", CONFIG.BURST_LOOT_ENABLED ~= false, 2, function(v)
    CONFIG.BURST_LOOT_ENABLED = v; saveNow()
end)
local fBurstTime = makeField(PAGE_SPROUTS, "Burst Loot Duration (seconds)", CONFIG.BURST_LOOT_TIME or 7, "7", 3, function(val)
    local n = tonumber(val)
    if n and n >= 2 and n <= 30 then CONFIG.BURST_LOOT_TIME = n; saveNow() end
end)
makeToggle(PAGE_SPROUTS, "Ignore Treat Tokens", "Skip normal treats to focus on high value sprout loot", CONFIG.IGNORE_TREAT_TOKENS, 4, function(v)
    CONFIG.IGNORE_TREAT_TOKENS = v; saveNow()
end)
makeToggle(PAGE_SPROUTS, "Fast Tween to Rarest", "Atlas linear tween to selected rare drops · 200 studs/s", CONFIG.FAST_RARE_TWEEN == true, 5, function(value)
    CONFIG.FAST_RARE_TWEEN=value
    if not value then cancelRareTween() end
    saveNow()
end)
do
    local rareList
    makeBtn(PAGE_SPROUTS,"Rares List","▾",C.card,6,function()
        rareList.Visible=not rareList.Visible
    end)
    rareList=new("Frame",{Size=UDim2.new(1,0,0,0),AutomaticSize=Enum.AutomaticSize.Y,
        BackgroundTransparency=1,Visible=false,LayoutOrder=7,Parent=PAGE_SPROUTS})
    new("UIListLayout",{SortOrder=Enum.SortOrder.LayoutOrder,Padding=UDim.new(0,5),Parent=rareList})
    if type(CONFIG.FAST_RARE_ITEMS)~="table" then CONFIG.FAST_RARE_ITEMS={} end
    for index,option in ipairs(HopperData.FAST_RARE_OPTIONS) do
        local id=option[2]
        makeToggle(rareList,option[1],"Fast tween target",CONFIG.FAST_RARE_ITEMS[id]~=false,index,function(value)
            CONFIG.FAST_RARE_ITEMS[id]=value; saveNow()
        end)
    end
end

section(PAGE_SPROUTS, "Allowed Sprout Rarities", 10)
local sproutRarities = {
    { key = "basic", label = "Basic Sprout" },
    { key = "moon", label = "Moon Sprout" },
    { key = "rare", label = "Rare Sprout" },
    { key = "gummy", label = "Gummy Sprout" },
    { key = "epic", label = "Epic Sprout" },
    { key = "legendary", label = "Legendary Sprout" },
    { key = "supreme", label = "Supreme Sprout" },
}
for rIdx, rInfo in ipairs(sproutRarities) do
    local isAllowed = not CONFIG.ALLOWED_SPROUT_RARITIES or (CONFIG.ALLOWED_SPROUT_RARITIES[rInfo.key] ~= false)
    makeToggle(PAGE_SPROUTS, rInfo.label, nil, isAllowed, 10 + rIdx, function(v)
        CONFIG.ALLOWED_SPROUT_RARITIES = CONFIG.ALLOWED_SPROUT_RARITIES or {}
        CONFIG.ALLOWED_SPROUT_RARITIES[rInfo.key] = v
        saveNow()
    end)
end

do
    local function group(parent, label, order, build)
        local list = new("Frame",{Size=UDim2.new(1,0,0,0),AutomaticSize=Enum.AutomaticSize.Y,
            BackgroundTransparency=1,Visible=false,LayoutOrder=order+1,Parent=parent})
        new("UIListLayout",{SortOrder=Enum.SortOrder.LayoutOrder,Padding=UDim.new(0,5),Parent=list})
        makeBtn(parent,label,"+",C.card,order,function()
            list.Visible = not list.Visible
            if list.Visible and build then build(list); build=nil end
        end)
    end
    group(PAGE_SPROUTS,"Looter · Loot only in selected fields",18,function(root)
        for i,info in ipairs(sproutRarities) do
            local key = info.key
            group(root,info.label .. " · Loot only in fields",i*2,function(list)
                for j,name in ipairs(HopperData.ALL_BSS_FIELDS) do
                    local fields = (CONFIG.SPROUT_FIELDS or {})[key] or {}
                    makeToggle(list,name,nil,fields[name]==true,j,function(enabled)
                        CONFIG.SPROUT_FIELDS = CONFIG.SPROUT_FIELDS or {}
                        local selected = CONFIG.SPROUT_FIELDS[key] or {}
                        selected[name] = enabled or nil
                        CONFIG.SPROUT_FIELDS[key] = next(selected) and selected or nil
                        saveNow()
                    end)
                end
            end)
        end
    end)
end

section(PAGE_SPROUTS,"Priority Tokens · Atlas",20)
makeToggle(PAGE_SPROUTS,"Ignore Honey Tokens","Skip honey coins",CONFIG.IGNORE_HONEY_TOKENS==true,21,function(value)
    CONFIG.IGNORE_HONEY_TOKENS=value; saveNow()
end)
do
    local list
    makeBtn(PAGE_SPROUTS,"Priority Tokens · select items","+",C.card,22,function() list.Visible=not list.Visible end)
    list=new("Frame",{Size=UDim2.new(1,0,0,0),AutomaticSize=Enum.AutomaticSize.Y,
        BackgroundTransparency=1,Visible=false,LayoutOrder=23,Parent=PAGE_SPROUTS})
    new("UIListLayout",{SortOrder=Enum.SortOrder.LayoutOrder,Padding=UDim.new(0,5),Parent=list})
    table.sort(HopperData.ATLAS_PRIORITY_OPTIONS,function(a,b) return a.name<b.name end)
    for index,option in ipairs(HopperData.ATLAS_PRIORITY_OPTIONS) do
        local id=option.id
        local selected=CONFIG.ATLAS_PRIORITY_TOKENS[id]
        if selected==nil then selected=HopperData.ATLAS_TOKEN_PRIORITY.autofarm[id]==true end
        makeToggle(list,option.name,"Collect before ordinary tokens",selected,index,function(value)
            CONFIG.ATLAS_PRIORITY_TOKENS[id]=value; TOKEN_CACHE_AT=0; saveNow()
        end)
    end
end

section(PAGE_SPROUTS, "Excavation & Tool", 40)
makeToggle(PAGE_SPROUTS, "Auto Dig Tool", "Automatically swing collector tool on fields", CONFIG.ENABLE_AUTO_DIG ~= false, 41, function(v)
    CONFIG.ENABLE_AUTO_DIG = v; saveNow()
end)
local fDigTool = makeField(PAGE_SPROUTS, "Dig Tool Keyword", CONFIG.DIG_TOOL_KEYWORD or "scooper", "scooper", 42, function(val)
    if val and val ~= "" then CONFIG.DIG_TOOL_KEYWORD = val; saveNow() end
end)

-- ══════════════════════════════════════════════════════════════════════
--  TAB 3: PLANTERS & MOBS
-- ══════════════════════════════════════════════════════════════════════
section(PAGE_SPROUTS,"Convert · Atlas",50)
do
    local cfg=atlasConvertCfg()
    local order=50
    local function toggle(label,key,description)
        order+=1
        makeToggle(PAGE_SPROUTS,label,description,cfg[key]==true,order,function(value) cfg[key]=value; saveNow() end)
    end
    local function number(label,key,min,max)
        order+=1
        makeField(PAGE_SPROUTS,label,cfg[key],tostring(min),order,function(value)
            local n=tonumber(value)
            if n and n>=min and n<=max then cfg[key]=n; saveNow() end
        end)
    end
    toggle("Convert Honey","convertHoney")
    number("Convert Honey At (%)","convertHoneyAt",1,100)
    toggle("Convert Hive Balloon","convertHiveBalloon")
    number("Convert Balloon At","convertHiveBalloonAt",5,55)
    toggle("Wait Before Converting","waitBeforeConverting")
    number("Time To Wait (seconds)","timeToWait",1,60)
    toggle("Stand In Precise Crosshair","standInPrecise")
    number("Stand In Precise Crosshair At (%)","standInPreciseAt",1,100)
    toggle("Use Coconut To Convert","coconut")
    number("Use Coconut At (%)","coconutAt",1,100)
    toggle("Instant Convert","instantToggle","Uses only the converters selected below")
    if type(cfg.instantType)~="table" then cfg.instantType={} end
    for _,name in ipairs({"Micro Converter","Ticket Converters","Whirligig","Honey Wreath"}) do
        order+=1
        makeToggle(PAGE_SPROUTS,name,nil,cfg.instantType[name]==true,order,function(value) cfg.instantType[name]=value; saveNow() end)
    end
    toggle("Auto Honey Mask For Balloon","autoHoneyMask")
    local masks={"Demon Mask","Diamond Mask","Gummy Mask","Bubble Mask","Fire Mask"}
    order+=1
    local maskButton
    maskButton=makeBtn(PAGE_SPROUTS,"Default Mask: "..cfg.defaultMask,"",C.card,order,function()
        local current=table.find(masks,cfg.defaultMask) or 0
        cfg.defaultMask=masks[current%#masks+1]
        maskButton.Text="Default Mask: "..cfg.defaultMask; saveNow()
    end)
    toggle("Collect Festive Blessing","festivegift")
    toggle("Convert Only When In Field","convertField")
    toggle("Convert Balloon When Bag Full","alwaysConvertBalloon")
    toggle("Convert Balloon At 6x Bubble Bloat","convert6xBubbleBloat")
    toggle("Use Enzymes For Balloon","useEnzymesBalloon")
    toggle("Reset When Converting","resetWhenConverting")
end

local PAGE_PLANTERS_MOBS = new("Frame", {
    Size = UDim2.new(1, 0, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1,
    Visible = false,
    Parent = content,
})
new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = PAGE_PLANTERS_MOBS })

section(PAGE_PLANTERS_MOBS, "Bosses & Events", 10)
makeToggle(PAGE_PLANTERS_MOBS, "Hunt Vicious Bee", "Defeat Vicious Bee whenever spawned", CONFIG.CHECK_VICIOUS ~= false, 11, function(v)
    CONFIG.CHECK_VICIOUS = v; saveNow()
end)

local VICIOUS_FIELD_NAMES = { "Clover", "Spider", "Cactus", "Mountain Top", "Pepper Patch" }
local vicFrom = math.clamp(math.floor(tonumber(CONFIG.VICIOUS_FIELD_FROM) or 1), 1, 5)
local vicTo = math.clamp(math.floor(tonumber(CONFIG.VICIOUS_FIELD_TO) or 5), 1, 5)
if vicFrom > vicTo then vicFrom, vicTo = vicTo, vicFrom end
CONFIG.VICIOUS_FIELD_FROM, CONFIG.VICIOUS_FIELD_TO = vicFrom, vicTo

local vicCard = new("Frame", {
    Size = UDim2.new(1, 0, 0, 142),
    BackgroundColor3 = C.card,
    BorderSizePixel = 0,
    LayoutOrder = 12,
    Parent = PAGE_PLANTERS_MOBS,
})
round(vicCard, 8)
stroke(vicCard, C.border, 1)

new("TextLabel", {
    Size = UDim2.new(1, -20, 0, 16),
    Position = UDim2.new(0, 12, 0, 8),
    BackgroundTransparency = 1,
    Text = "VICIOUS BEE FIELD RANGE",
    TextColor3 = C.dim,
    Font = Enum.Font.GothamBold,
    TextSize = 9,
    TextXAlignment = Enum.TextXAlignment.Left,
    Parent = vicCard,
})

local vicSummary = new("TextLabel", {
    Size = UDim2.new(1, -20, 0, 16),
    Position = UDim2.new(0, 12, 0, 24),
    BackgroundTransparency = 1,
    Text = "Allowed: " .. vicFrom .. "★ - " .. vicTo .. "★ (" .. VICIOUS_FIELD_NAMES[vicFrom] .. " to " .. VICIOUS_FIELD_NAMES[vicTo] .. ")",
    TextColor3 = C.accent,
    Font = Enum.Font.GothamBold,
    TextSize = 10,
    TextXAlignment = Enum.TextXAlignment.Left,
    Parent = vicCard,
})

local function updateVicSummary()
    vicSummary.Text = "Allowed: " .. vicFrom .. "★ - " .. vicTo .. "★ (" .. VICIOUS_FIELD_NAMES[vicFrom] .. " to " .. VICIOUS_FIELD_NAMES[vicTo] .. ")"
end

local function makeVicStarSelector(parentLabel, yPos, curVal, onSelect)
    new("TextLabel", {
        Size = UDim2.new(0, 100, 0, 24),
        Position = UDim2.new(0, 12, 0, yPos),
        BackgroundTransparency = 1,
        Text = parentLabel,
        TextColor3 = C.text,
        Font = Enum.Font.GothamMedium,
        TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = vicCard,
    })
    local starBtns = {}
    for i = 1, 5 do
        local isSel = (i == curVal)
        local sb = new("TextButton", {
            Size = UDim2.new(0, 44, 0, 24),
            Position = UDim2.new(0, 115 + (i - 1) * 48, 0, yPos),
            BackgroundColor3 = isSel and C.accent or C.field,
            Text = string.rep("★", i),
            TextColor3 = isSel and Color3.fromRGB(20, 25, 35) or C.dim,
            Font = Enum.Font.GothamBold,
            TextSize = 9,
            BorderSizePixel = 0,
            AutoButtonColor = false,
            Parent = vicCard,
        })
        round(sb, 5)
        local sbStroke = stroke(sb, isSel and C.accent or C.border, 1)
        sb.MouseButton1Click:Connect(function()
            for sIdx, bData in ipairs(starBtns) do
                local active = (sIdx == i)
                bData.btn.BackgroundColor3 = active and C.accent or C.field
                bData.btn.TextColor3 = active and Color3.fromRGB(20, 25, 35) or C.dim
                bData.stroke.Color = active and C.accent or C.border
            end
            onSelect(i)
        end)
        starBtns[i] = { btn = sb, stroke = sbStroke }
    end
end

makeVicStarSelector("Min Field (From):", 46, vicFrom, function(val)
    vicFrom = val
    if vicFrom > vicTo then vicTo = vicFrom end
    CONFIG.VICIOUS_FIELD_FROM = vicFrom
    CONFIG.VICIOUS_FIELD_TO = vicTo
    saveNow()
    updateVicSummary()
end)

makeVicStarSelector("Max Field (To):", 76, vicTo, function(val)
    vicTo = val
    if vicTo < vicFrom then vicFrom = vicTo end
    CONFIG.VICIOUS_FIELD_FROM = vicFrom
    CONFIG.VICIOUS_FIELD_TO = vicTo
    saveNow()
    updateVicSummary()
end)

new("TextLabel", {
    Size = UDim2.new(1, -20, 0, 20),
    Position = UDim2.new(0, 12, 0, 110),
    BackgroundTransparency = 1,
    Text = "1★ Clover  |  2★ Spider  |  3★ Cactus  |  4★ Mountain Top  |  5★ Pepper",
    TextColor3 = C.dim,
    Font = Enum.Font.Gotham,
    TextSize = 9,
    TextXAlignment = Enum.TextXAlignment.Left,
    Parent = vicCard,
})

local fVicH = makeField(PAGE_PLANTERS_MOBS, "Vicious Bee Hover Height (studs)", CONFIG.VICIOUS_HOVER_HEIGHT or 6, "6", 13, function(val)
    local n = tonumber(val)
    if n and n >= 3 and n <= 15 then CONFIG.VICIOUS_HOVER_HEIGHT = n; saveNow() end
end)

local fVicChannel = makeField(PAGE_PLANTERS_MOBS, "Discord Channel ID (Vicious Alerts)", CONFIG.VICIOUS_CHANNEL_ID or "", "Channel ID", 14, function(val)
    CONFIG.VICIOUS_CHANNEL_ID = val
    saveNow()
end)

-- ══════════════════════════════════════════════════════════════════════
--  TAB 4: SETTINGS & WEBHOOKS
-- ══════════════════════════════════════════════════════════════════════
local PAGE_SETTINGS = new("Frame", {
    Size = UDim2.new(1, 0, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1,
    Visible = false,
    Parent = content,
})
new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = PAGE_SETTINGS })

section(PAGE_SETTINGS, "Webhooks & Notifications", 1)
local fDisc = makeField(PAGE_SETTINGS, "Discord Webhook URL", CONFIG.DISCORD_WEBHOOK_URL or "", "https://discord.com/api/webhooks/...", 2, function(v)
    CONFIG.DISCORD_WEBHOOK_URL = v; saveNow()
end)
local fTgToken = makeField(PAGE_SETTINGS, "Telegram Bot Token", CONFIG.TELEGRAM_BOT_TOKEN or "", "123456789:ABCdef...", 3, function(v)
    CONFIG.TELEGRAM_BOT_TOKEN = v; saveNow()
end)
local fTgChat = makeField(PAGE_SETTINGS, "Telegram Chat ID", CONFIG.TELEGRAM_CHAT_ID or "", "123456789", 4, function(v)
    CONFIG.TELEGRAM_CHAT_ID = v; saveNow()
end)

local webhookTestStatus=new("TextLabel", {
    Size=UDim2.new(1,0,0,32), BackgroundTransparency=1, Text="",
    TextColor3=C.dim, Font=Enum.Font.GothamBold, TextSize=11,
    TextWrapped=true, LayoutOrder=5, Parent=PAGE_SETTINGS,
})
HopperData.webhookTestBusy=false
HopperData.webhookTestButton=makeBtn(PAGE_SETTINGS, "Send Test Notification", "", C.card, 5, function()
    if HopperData.webhookTestBusy then return end
    HopperData.webhookTestBusy=true
    webhookTestStatus.Text="Sending test message…"
    webhookTestStatus.TextColor3=C.dim
    HopperData.webhookTestButton.Text="Sending test message…"
    task.spawn(function()
        local finished=false
        local function finish(ok,reason)
            if finished then return end
            finished=true
            HopperData.webhookTestBusy=false
            local result=tostring(reason or (ok and "Delivered" or "Send failed"))
            webhookTestStatus.Text=result
            webhookTestStatus.TextColor3=ok and C.accent or C.danger
            HopperData.webhookTestButton.Text=ok and "Delivered · Send again" or "Failed · See message above"
        end
        task.delay(15,function() finish(false,"No response after 15 seconds; HTTP request may be blocked") end)
        local ran,ok,reason=pcall(function()
            CONFIG.DISCORD_WEBHOOK_URL=tostring(fDisc.Text):match("^%s*(.-)%s*$")
            CONFIG.TELEGRAM_BOT_TOKEN=tostring(fTgToken.Text):match("^%s*(.-)%s*$")
            CONFIG.TELEGRAM_CHAT_ID=tostring(fTgChat.Text):match("^%s*(.-)%s*$")
            pcall(saveNow)
            return sendConfiguredNotifications("Test notification","BSS Hopper test message","72adff")
        end)
        if ran then finish(ok,reason) else finish(false,"Unexpected send error; reload Hopper") end
    end)
end)

makeToggle(PAGE_SETTINGS, "Periodic Loot Reports", "Send inventory gains and completed targets at the selected interval", CONFIG.PERIODIC_REPORT_ENABLED ~= false, 6, function(v)
    CONFIG.PERIODIC_REPORT_ENABLED = v; saveNow()
end)
local fRepInterval = makeField(PAGE_SETTINGS, "Report Interval (minutes)", CONFIG.PERIODIC_REPORT_INTERVAL or 15, "15", 7, function(val)
    local n = tonumber(val)
    if n and n >= 1 and n <= 120 then CONFIG.PERIODIC_REPORT_INTERVAL = n; saveNow() end
end)

section(PAGE_SETTINGS, "Performance & Safety", 10)
makeToggle(PAGE_SETTINGS,"Require Shared Server Sync","Pause hops without the local coordinator; prevents account collisions",CONFIG.REQUIRE_SERVER_SYNC==true,7,function(value)
    CONFIG.REQUIRE_SERVER_SYNC=value; saveNow()
end)
makeToggle(PAGE_SETTINGS,"Retry On Connection Error","Try a different server after a connection error",CONFIG.SWAP_ON_ERROR_256~=false,8,function(value)
    CONFIG.SWAP_ON_ERROR_256=value; saveNow()
end)

makeToggle(PAGE_SETTINGS, "Potato Mode (Disable 3D Viewport)", "Eliminates 3D rendering to run 4+ accounts smoothly", CONFIG.POTATO_MODE == true, 10, function(v)
    applyPotatoMode(v); saveNow()
end)
makeToggle(PAGE_SETTINGS, "Auto-Potato on Searcher", "Automatically disables 3D rendering when Searcher mode is active", CONFIG.AUTO_POTATO_ON_SEARCHER == true, 11, function(v)
    CONFIG.AUTO_POTATO_ON_SEARCHER = v; saveNow()
end)
makeToggle(PAGE_SETTINGS, "Anti-Lag (Reduce token visuals)", "Optimizes memory and reduces client lag", CONFIG.ANTI_LAG ~= false, 12, function(v)
    applyAntiLag(v); applyAtlasGraphics(); saveNow()
end)
makeToggle(PAGE_SETTINGS, "Super Optimizer (Boost FPS)", "Drastically reduces CPU & GPU load", CONFIG.SUPER_OPTIMIZE == true, 13, function(v)
    applySuperOptimization(v); applyAtlasGraphics(); saveNow()
end)
local teleportStatusLabel = new("TextLabel", {
    Size=UDim2.new(1,0,0,36),BackgroundColor3=C.card,BorderSizePixel=0,
    Text="Teleport auto-start: "..teleportQueueStatus,TextColor3=C.dim,
    Font=Enum.Font.GothamBold,TextSize=11,LayoutOrder=120,Parent=PAGE_SETTINGS,
})
round(teleportStatusLabel,10)
section(PAGE_SETTINGS, "Graphics · Atlas", 100)
do
    local options = {
        {"main", "Anti Lag", "Reduce shadows, water and lighting effects"},
        {"tokens", "Hide Tokens", "Hide visuals while keeping tokens available to the collector"},
        {"particles", "Hide Particles", "Disable emitters, beams, trails and smoke"},
        {"precise", "Hide Precise Targets", "Hide precision target visuals"},
        {"dupedtokens", "Hide Duped Tokens", "Hide duplicated token visuals"},
        {"stations", "Hide Marks", "Hide mark and station visuals"},
        {"bees", "Hide Bees", "Hide bee models"},
        {"flowers", "Hide Flowers", "Hide flower visuals; keep field geometry"},
        {"balloons", "Hide Balloons", "Hide field balloons"},
        {"textures", "Hide Textures", "Use simple materials and hide map decals"},
        {"decorations", "Hide Decorations", "Hide decorative models without removing collision"},
        {"players", "Hide Other Players", "Hide other characters, including new arrivals"},
        {"bssui", "Hide BSS UI", "Hide the game interface; keep Hopper and its HUD"},
    }
    if type(CONFIG.ATLAS_GRAPHICS) ~= "table" then CONFIG.ATLAS_GRAPHICS = {} end
    for index, option in ipairs(options) do
        local key = option[1]
        makeToggle(PAGE_SETTINGS, option[2], option[3], CONFIG.ATLAS_GRAPHICS[key] == true, 100+index, function(value)
            CONFIG.ATLAS_GRAPHICS[key] = value
            applyAtlasGraphics(); saveNow()
        end)
    end
    makeToggle(PAGE_SETTINGS, "Disable 3D Rendering", "Keep only the interface visible", CONFIG.POTATO_MODE == true, 114, function(value)
        applyPotatoMode(value); saveNow()
    end)
end
makeToggle(PAGE_SETTINGS, "Avoid Friends (Anti-Detection)", "Leaves server immediately if a friend is spotted", CONFIG.AVOID_FRIENDS ~= false, 13, function(v)
    CONFIG.AVOID_FRIENDS = v; saveNow()
end)
makeToggle(PAGE_SETTINGS, "Prefer Low Player Count Servers", "Targets emptier servers with fewer competitors", CONFIG.PREFER_LOW_PLAYERS ~= false, 14, function(v)
    CONFIG.PREFER_LOW_PLAYERS = v; saveNow()
end)
local fMaxP = makeField(PAGE_SETTINGS, "Max Server Players (1-6)", CONFIG.MAX_PLAYERS or 5, "5", 15, function(val)
    local n = tonumber(val)
    if n and n >= 1 and n <= 6 then CONFIG.MAX_PLAYERS = n; saveNow() end
end)

section(PAGE_SETTINGS, "Searcher & Server Connection", 20)
local fTag = makeField(PAGE_SETTINGS, "Account Tag (Searcher ID)", CONFIG.SELF_TAG or "searcher1", "searcher1", 21, function(v)
    CONFIG.SELF_TAG = v; saveNow()
end)
local fUrl = makeField(PAGE_SETTINGS, "Searcher Server API URL", CONFIG.API_URL or "", "http://...", 22, function(v)
    CONFIG.API_URL = v; saveNow()
end)
local fKey = makeField(PAGE_SETTINGS, "Searcher Server API Key", CONFIG.API_KEY or "", "api key", 23, function(v)
    CONFIG.API_KEY = v; saveNow()
end)
local fHop = makeField(PAGE_SETTINGS, "Server Hop Delay (seconds)", CONFIG.HOP_DELAY or 1.5, "1.5", 24, function(v)
    local n = tonumber(v)
    if n and n >= 0.5 and n <= 10 then CONFIG.HOP_DELAY = n; saveNow() end
end)
local fPoll = makeField(PAGE_SETTINGS, "Queue Poll Interval (seconds)", CONFIG.POLL_INTERVAL or 3, "3", 25, function(v)
    local n = tonumber(v)
    if n and n >= 1 and n <= 15 then CONFIG.POLL_INTERVAL = n; saveNow() end
end)
local fWait = makeField(PAGE_SETTINGS, "Broken Sprout Loot Wait (seconds)", CONFIG.BROKEN_WAIT or 20, "20", 26, function(v)
    local n = tonumber(v)
    if n and n >= 10 and n <= 60 then CONFIG.BROKEN_WAIT = n; saveNow() end
end)
local fConn = makeField(PAGE_SETTINGS, "Connection Timeout (seconds)", CONFIG.CONNECT_TIMEOUT or 20, "20", 27, function(v)
    local n = tonumber(v)
    if n and n >= 5 and n <= 60 then CONFIG.CONNECT_TIMEOUT = n; saveNow() end
end)

section(PAGE_SETTINGS, "Tools & Prompts", 30)
local fSprinkler = makeField(PAGE_SETTINGS, "Sprinkler Tool Keyword", CONFIG.SPRINKLER_KEYWORD or "sprinkler", "sprinkler", 31, function(v)
    if v and v ~= "" then CONFIG.SPRINKLER_KEYWORD = v; saveNow() end
end)
local fSprinklerCount = makeField(PAGE_SETTINGS, "Sprinklers to Place (1-4)", CONFIG.SPRINKLER_COUNT or 3, "3", 32, function(v)
    local n = tonumber(v)
    if n and n >= 1 and n <= 4 then CONFIG.SPRINKLER_COUNT = n; saveNow() end
end)
local fSlotKeyword = makeField(PAGE_SETTINGS, "Claim Hive Prompt Keyword", CONFIG.EMPTY_SLOT_KEYWORD or "claim hive", "claim hive", 33, function(v)
    if v and v ~= "" then CONFIG.EMPTY_SLOT_KEYWORD = v; saveNow() end
end)
local fHoneyKeyword = makeField(PAGE_SETTINGS, "Make Honey Prompt Keyword", CONFIG.MY_HIVE_KEYWORD or "make honey", "make honey", 34, function(v)
    if v and v ~= "" then CONFIG.MY_HIVE_KEYWORD = v; saveNow() end
end)

section(PAGE_SETTINGS, "Movement & Flight", 40)
local fWalk = makeField(PAGE_SETTINGS, "Walkspeed Multiplier", CONFIG.WALK_SPEED_MULT or 1, "1", 41, function(v)
    local n = tonumber(v)
    if n and n >= 0.5 and n <= 3 then CONFIG.WALK_SPEED_MULT = n; saveNow() end
end)
local fFly = makeField(PAGE_SETTINGS, "Flight / Tween Speed", CONFIG.FLY_SPEED or 55, "55", 42, function(v)
    local n = tonumber(v)
    if n and n >= 20 and n <= 120 then CONFIG.FLY_SPEED = n; saveNow() end
end)

-- ══════════════════════════════════════════════════════════════════════
--  TAB 5: CONFIGS & PROFILES
-- ══════════════════════════════════════════════════════════════════════
local PAGE_CONFIGS = new("Frame", {
    Size = UDim2.new(1, 0, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1,
    Visible = false,
    Parent = content,
})
new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = PAGE_CONFIGS })

-- Header banner
local cfgHeaderBox = new("Frame", {
    Size = UDim2.new(1, 0, 0, 56),
    BackgroundColor3 = C.card,
    BorderSizePixel = 0,
    LayoutOrder = 1,
    Parent = PAGE_CONFIGS,
})
round(cfgHeaderBox, 10)
stroke(cfgHeaderBox, C.border, 1)

new("TextLabel", {
    Size = UDim2.new(0, 36, 1, 0),
    Position = UDim2.new(0, 12, 0, 0),
    BackgroundTransparency = 1,
    Text = "📁",
    Font = Enum.Font.GothamBold,
    TextSize = 22,
    TextColor3 = C.accent,
    Parent = cfgHeaderBox,
})
new("TextLabel", {
    Size = UDim2.new(1, -60, 0, 22),
    Position = UDim2.new(0, 52, 0, 8),
    BackgroundTransparency = 1,
    Text = "Profile Manager & Username Auto-Binds",
    TextColor3 = C.text,
    Font = Enum.Font.GothamBold,
    TextSize = 13,
    TextXAlignment = Enum.TextXAlignment.Left,
    Parent = cfgHeaderBox,
})
local cfgHeaderSub = new("TextLabel", {
    Size = UDim2.new(1, -60, 0, 18),
    Position = UDim2.new(0, 52, 0, 30),
    BackgroundTransparency = 1,
    Text = "Account: " .. tostring(player.Name) .. "  |  Active Profile: " .. tostring(currentActiveConfig or "default"),
    TextColor3 = C.dim,
    Font = Enum.Font.Gotham,
    TextSize = 10,
    TextXAlignment = Enum.TextXAlignment.Left,
    Parent = cfgHeaderBox,
})

-- Actions
section(PAGE_CONFIGS, "Profile Actions", 10)
local fCfgName = makeField(PAGE_CONFIGS, "Profile Name", currentActiveConfig or "default", "e.g. default or solo_macro", 11)

local cfgBtnRow = new("Frame", {
    Size = UDim2.new(1, 0, 0, 34),
    BackgroundTransparency = 1,
    LayoutOrder = 12,
    Parent = PAGE_CONFIGS,
})
new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), Parent = cfgBtnRow })

local cfgStatusLabel = new("TextLabel", {
    Size = UDim2.new(1, 0, 0, 22),
    BackgroundTransparency = 1,
    Text = "Ready to manage configurations",
    TextColor3 = C.dim,
    Font = Enum.Font.Gotham,
    TextSize = 10,
    TextXAlignment = Enum.TextXAlignment.Left,
    LayoutOrder = 13,
    Parent = PAGE_CONFIGS,
})

section(PAGE_CONFIGS, "Saved Profiles", 14)
local cfgListContainer = new("Frame", {
    Size = UDim2.new(1, 0, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1,
    LayoutOrder = 15,
    Parent = PAGE_CONFIGS,
})
new("UIListLayout", {
    FillDirection = Enum.FillDirection.Horizontal,
    Padding = UDim.new(0, 6),
    SortOrder = Enum.SortOrder.LayoutOrder,
    Parent = cfgListContainer,
})

local refreshConfigButtons
refreshConfigButtons = function()
    for _, child in ipairs(cfgListContainer:GetChildren()) do
        if child:IsA("TextButton") then child:Destroy() end
    end
    local list = getSavedConfigList()
    for _, cfg in ipairs(list) do
        local isCur = (cfg == currentActiveConfig)
        local b = new("TextButton", {
            Size = UDim2.new(0, math.max(70, #cfg * 8 + 24), 0, 28),
            BackgroundColor3 = isCur and C.cardHi or C.field,
            Text = "📁 " .. cfg,
            TextColor3 = isCur and C.accent or C.text,
            Font = Enum.Font.GothamBold,
            TextSize = 10,
            BorderSizePixel = 0,
            Parent = cfgListContainer,
        })
        round(b, 6)
        stroke(b, isCur and C.accent or C.border, 1)
        b.MouseButton1Click:Connect(function()
            fCfgName.Text = cfg
            local ok, msg = loadNamedConfig(cfg)
            cfgStatusLabel.Text = msg or ("Loaded: " .. cfg)
            cfgStatusLabel.TextColor3 = ok and C.accent or C.danger
            refreshConfigButtons()
        end)
    end
    cfgHeaderSub.Text = "Account: " .. tostring(player.Name) .. "  |  Active Profile: " .. tostring(currentActiveConfig or "default")
end

local saveCfgBtn = new("TextButton", {
    Size = UDim2.new(0.33, -5, 1, 0),
    BackgroundColor3 = C.accent2,
    Text = "💾 Save Profile",
    TextColor3 = C.text,
    Font = Enum.Font.GothamBold,
    TextSize = 10,
    BorderSizePixel = 0,
    LayoutOrder = 1,
    Parent = cfgBtnRow,
})
round(saveCfgBtn, 6)
saveCfgBtn.MouseButton1Click:Connect(function()
    local name = (fCfgName.Text ~= "" and fCfgName.Text) or "default"
    local ok, msg = saveNamedConfig(name)
    cfgStatusLabel.Text = msg
    cfgStatusLabel.TextColor3 = ok and C.accent or C.danger
    refreshConfigButtons()
end)

local loadCfgBtn = new("TextButton", {
    Size = UDim2.new(0.33, -5, 1, 0),
    BackgroundColor3 = C.card,
    Text = "📂 Load Profile",
    TextColor3 = C.text,
    Font = Enum.Font.GothamBold,
    TextSize = 10,
    BorderSizePixel = 0,
    LayoutOrder = 2,
    Parent = cfgBtnRow,
})
round(loadCfgBtn, 6)
stroke(loadCfgBtn, C.border, 1)
loadCfgBtn.MouseButton1Click:Connect(function()
    local name = (fCfgName.Text ~= "" and fCfgName.Text) or "default"
    local ok, msg = loadNamedConfig(name)
    cfgStatusLabel.Text = msg
    cfgStatusLabel.TextColor3 = ok and C.accent or C.danger
    refreshConfigButtons()
end)

local delCfgBtn = new("TextButton", {
    Size = UDim2.new(0.33, -5, 1, 0),
    BackgroundColor3 = Color3.fromRGB(80, 25, 30),
    Text = "🗑️ Delete Profile",
    TextColor3 = Color3.fromRGB(255, 150, 150),
    Font = Enum.Font.GothamBold,
    TextSize = 10,
    BorderSizePixel = 0,
    LayoutOrder = 3,
    Parent = cfgBtnRow,
})
round(delCfgBtn, 6)
delCfgBtn.MouseButton1Click:Connect(function()
    local name = fCfgName.Text
    if name and name ~= "" and name ~= "default" then
        local ok, msg = deleteNamedConfig(name)
        cfgStatusLabel.Text = msg
        cfgStatusLabel.TextColor3 = ok and C.accent or C.danger
        refreshConfigButtons()
    else
        cfgStatusLabel.Text = "Cannot delete default profile!"
        cfgStatusLabel.TextColor3 = C.warn
    end
end)

-- Nickname Binds
section(PAGE_CONFIGS, "Auto-Load Profile by Username", 20)
new("TextLabel", {
    Size = UDim2.new(1, 0, 0, 24),
    BackgroundTransparency = 1,
    Text = "Automatically loads a profile whenever an account with this username runs BSS Hopper.",
    TextColor3 = C.dim,
    Font = Enum.Font.Gotham,
    TextSize = 9,
    TextWrapped = true,
    TextXAlignment = Enum.TextXAlignment.Left,
    LayoutOrder = 21,
    Parent = PAGE_CONFIGS,
})

local bindRow = new("Frame", {
    Size = UDim2.new(1, 0, 0, 48),
    BackgroundTransparency = 1,
    LayoutOrder = 22,
    Parent = PAGE_CONFIGS,
})
new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), Parent = bindRow })

local colNick = new("Frame", { Size = UDim2.new(0.5, -4, 1, 0), BackgroundTransparency = 1, Parent = bindRow })
local colCfg = new("Frame", { Size = UDim2.new(0.5, -4, 1, 0), BackgroundTransparency = 1, Parent = bindRow })
local fBindNick = makeField(colNick, "Roblox Username", player.Name, "Account Name", 1)
local fBindCfg = makeField(colCfg, "Profile Name", currentActiveConfig or "default", "e.g. default", 1)

makeBtn(PAGE_CONFIGS, "Bind Username to Profile", "🔗", C.accent2, 23, function()
    local n = fBindNick.Text
    local c = fBindCfg.Text
    local ok, msg = bindNickToConfig(n, c)
    cfgStatusLabel.Text = msg
    cfgStatusLabel.TextColor3 = ok and C.accent or C.danger
    if refreshBindsList then refreshBindsList() end
end)

section(PAGE_CONFIGS, "Active Username Binds", 24)
local bindsContainer = new("Frame", {
    Size = UDim2.new(1, 0, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1,
    LayoutOrder = 25,
    Parent = PAGE_CONFIGS,
})
new("UIListLayout", {
    SortOrder = Enum.SortOrder.LayoutOrder,
    Padding = UDim.new(0, 4),
    Parent = bindsContainer,
})

local refreshBindsList
refreshBindsList = function()
    for _, child in ipairs(bindsContainer:GetChildren()) do
        if child:IsA("Frame") then child:Destroy() end
    end
    local binds = loadNickBinds()
    local count = 0
    for nick, cfg in pairs(binds) do
        count += 1
        local item = new("Frame", {
            Size = UDim2.new(1, 0, 0, 32),
            BackgroundColor3 = C.card,
            BorderSizePixel = 0,
            LayoutOrder = count,
            Parent = bindsContainer,
        })
        round(item, 6)
        stroke(item, C.border, 1)

        local isMyNick = (string.lower(nick) == string.lower(player.Name))
        new("TextLabel", {
            Size = UDim2.new(1, -75, 1, 0),
            Position = UDim2.new(0, 10, 0, 0),
            BackgroundTransparency = 1,
            Text = string.format("👤 %s  ➔  📁 %s", nick, cfg),
            TextColor3 = isMyNick and C.accent or C.text,
            Font = Enum.Font.GothamMedium,
            TextSize = 10,
            TextXAlignment = Enum.TextXAlignment.Left,
            Parent = item,
        })
        local unbindBtn = new("TextButton", {
            Size = UDim2.new(0, 60, 0, 20),
            Position = UDim2.new(1, -66, 0.5, -10),
            BackgroundColor3 = Color3.fromRGB(80, 25, 30),
            Text = "Unbind",
            TextColor3 = Color3.fromRGB(255, 160, 160),
            Font = Enum.Font.GothamBold,
            TextSize = 9,
            BorderSizePixel = 0,
            Parent = item,
        })
        round(unbindBtn, 4)
        unbindBtn.MouseButton1Click:Connect(function()
            unbindNick(nick)
            refreshBindsList()
        end)
    end
    if count == 0 then
        local empty = new("Frame", {
            Size = UDim2.new(1, 0, 0, 24),
            BackgroundTransparency = 1,
            LayoutOrder = 1,
            Parent = bindsContainer,
        })
        new("TextLabel", {
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundTransparency = 1,
            Text = "No active username binds configured",
            TextColor3 = C.dim,
            Font = Enum.Font.Gotham,
            TextSize = 10,
            TextXAlignment = Enum.TextXAlignment.Left,
            Parent = empty,
        })
    end
end

refreshConfigButtons()
refreshBindsList()

-- ══════════════════════════════════════════════════════════════════════
--  FIELD PICKER MODAL OVERLAY (GUI OVER MAIN)
-- ══════════════════════════════════════════════════════════════════════
local pickerOverlay = new("TextButton", {
    Name = "FieldPickerOverlay",
    Size = UDim2.new(1, 0, 1, 0),
    Position = UDim2.new(0, 0, 0, 0),
    BackgroundColor3 = Color3.fromRGB(5, 7, 12),
    BackgroundTransparency = 0.45,
    BorderSizePixel = 0,
    AutoButtonColor = false,
    Text = "",
    Visible = false,
    ZIndex = 100,
    Parent = win,
})
round(pickerOverlay, 12)

local pickerCard = new("Frame", {
    Name = "PickerModal",
    Size = UDim2.new(0, 480, 0, 380),
    Position = UDim2.new(0.5, -240, 0.5, -190),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
    ZIndex = 101,
    Parent = pickerOverlay,
})
round(pickerCard, 12)
stroke(pickerCard, C.borderActive, 1.5)

local pickerHead = new("Frame", {
    Size = UDim2.new(1, 0, 0, 48),
    BackgroundTransparency = 1,
    ZIndex = 102,
    Parent = pickerCard,
})
new("TextLabel", {
    Size = UDim2.new(1, -50, 0, 20),
    Position = UDim2.new(0, 16, 0, 8),
    BackgroundTransparency = 1,
    Text = "SELECT IDLE FARM FIELD",
    TextColor3 = C.text,
    Font = Enum.Font.GothamBold,
    TextSize = 13,
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 103,
    Parent = pickerHead,
})
new("TextLabel", {
    Size = UDim2.new(1, -50, 0, 14),
    Position = UDim2.new(0, 16, 0, 28),
    BackgroundTransparency = 1,
    Text = "Looter will farm here whenever searchers have no sprout tasks",
    TextColor3 = C.dim,
    Font = Enum.Font.Gotham,
    TextSize = 10,
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 103,
    Parent = pickerHead,
})
local pickerCloseBtn = new("TextButton", {
    Size = UDim2.new(0, 26, 0, 26),
    Position = UDim2.new(1, -36, 0, 11),
    BackgroundColor3 = C.card,
    Text = "✕",
    TextColor3 = C.dim,
    Font = Enum.Font.GothamBold,
    TextSize = 11,
    BorderSizePixel = 0,
    ZIndex = 103,
    Parent = pickerHead,
})
round(pickerCloseBtn, 6)

local pickerList = new("ScrollingFrame", {
    Size = UDim2.new(1, -24, 1, -58),
    Position = UDim2.new(0, 12, 0, 50),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 4,
    ScrollBarImageColor3 = C.accent,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
    ZIndex = 102,
    Parent = pickerCard,
})
new("UIGridLayout", {
    CellSize = UDim2.new(0.5, -6, 0, 36),
    CellPadding = UDim2.new(0, 8, 0, 8),
    SortOrder = Enum.SortOrder.LayoutOrder,
    Parent = pickerList,
})

local ALL_PICKER_FIELDS = {
    { name = "None", icon = "🚫", label = "None (Wait at spawn)" },
    { name = "Sunflower Field", icon = "🌻" },
    { name = "Dandelion Field", icon = "🌼" },
    { name = "Mushroom Field", icon = "🍄" },
    { name = "Blue Flower Field", icon = "🌸" },
    { name = "Clover Field", icon = "🍀" },
    { name = "Strawberry Field", icon = "🍓" },
    { name = "Spider Field", icon = "🕷️" },
    { name = "Bamboo Field", icon = "🎋" },
    { name = "Pineapple Patch", icon = "🍍" },
    { name = "Stump Field", icon = "🪵" },
    { name = "Cactus Field", icon = "🌵" },
    { name = "Pumpkin Patch", icon = "🎃" },
    { name = "Pine Tree Forest", icon = "🌲" },
    { name = "Rose Field", icon = "🌹" },
    { name = "Mountain Top Field", icon = "🏔️" },
    { name = "Coconut Field", icon = "🥥" },
    { name = "Pepper Patch", icon = "🌶️" },
}

local fieldCardButtons = {}
updateFieldPickerUI = function()
    local cur = CONFIG.FALLBACK_FARM_FIELD or "None"
    farmFieldText.Text = (cur == "None") and "None (Wait at spawn)" or cur
    for _, item in ipairs(ALL_PICKER_FIELDS) do
        local btnInfo = fieldCardButtons[item.name]
        if btnInfo then
            local isSel = (item.name == cur)
            btnInfo.btn.BackgroundColor3 = isSel and C.cardHi or C.card
            btnInfo.stroke.Color = isSel and C.accent or C.border
            btnInfo.check.Visible = isSel
            btnInfo.nameLabel.TextColor3 = isSel and C.accent or C.text
        end
    end
end

for idx, fData in ipairs(ALL_PICKER_FIELDS) do
    local fBtn = new("TextButton", {
        BackgroundColor3 = C.card,
        Text = "",
        BorderSizePixel = 0,
        AutoButtonColor = false,
        LayoutOrder = idx,
        ZIndex = 103,
        Parent = pickerList,
    })
    round(fBtn, 8)
    local fStroke = stroke(fBtn, C.border, 1)

    new("TextLabel", {
        Size = UDim2.new(0, 22, 1, 0),
        Position = UDim2.new(0, 8, 0, 0),
        BackgroundTransparency = 1,
        Text = fData.icon,
        Font = Enum.Font.GothamBold,
        TextSize = 13,
        ZIndex = 104,
        Parent = fBtn,
    })
    local fLbl = new("TextLabel", {
        Size = UDim2.new(1, -54, 1, 0),
        Position = UDim2.new(0, 32, 0, 0),
        BackgroundTransparency = 1,
        Text = fData.label or fData.name,
        TextColor3 = C.text,
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ZIndex = 104,
        Parent = fBtn,
    })
    local fChk = new("TextLabel", {
        Size = UDim2.new(0, 18, 1, 0),
        Position = UDim2.new(1, -22, 0, 0),
        BackgroundTransparency = 1,
        Text = "✓",
        TextColor3 = C.accent,
        Font = Enum.Font.GothamBold,
        TextSize = 12,
        Visible = false,
        ZIndex = 104,
        Parent = fBtn,
    })

    fBtn.MouseButton1Click:Connect(function()
        CONFIG.FALLBACK_FARM_FIELD = fData.name
        saveNow()
        updateFieldPickerUI()
        pickerOverlay.Visible = false
    end)

    fieldCardButtons[fData.name] = { btn = fBtn, stroke = fStroke, nameLabel = fLbl, check = fChk }
end

local function openFieldPicker()
    updateFieldPickerUI()
    pickerOverlay.Visible = true
end

pickerCloseBtn.MouseButton1Click:Connect(function() pickerOverlay.Visible = false end)
pickerOverlay.MouseButton1Click:Connect(function() pickerOverlay.Visible = false end)

-- ══════════════════════════════════════════════════════════════════════
--  SLIDE-OUT SETTINGS & QUICK DRAWER
-- ══════════════════════════════════════════════════════════════════════
local DRAWER_W = 230
drawerFrame = new("Frame", {
    Name = "SettingsDrawer",
    Size = UDim2.new(0, DRAWER_W, 1, 0),
    Position = UDim2.new(1, 0, 0, 0),
    BackgroundColor3 = Color3.fromRGB(15, 19, 27),
    BorderSizePixel = 0,
    ZIndex = 40,
    Parent = win,
})
stroke(drawerFrame, C.border, 1.2)

local drawerHead = new("Frame", {
    Size = UDim2.new(1, 0, 0, 48),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
    ZIndex = 41,
    Parent = drawerFrame,
})
new("TextLabel", {
    Size = UDim2.new(1, -40, 1, 0),
    Position = UDim2.new(0, 14, 0, 0),
    BackgroundTransparency = 1,
    Text = "⚡ QUICK CONTROLS",
    TextColor3 = C.text,
    Font = Enum.Font.GothamBold,
    TextSize = 11,
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 42,
    Parent = drawerHead,
})
local drawerCloseBtn = new("TextButton", {
    Size = UDim2.new(0, 26, 0, 26),
    Position = UDim2.new(1, -34, 0.5, -13),
    BackgroundColor3 = C.card,
    Text = "",
    TextColor3 = C.dim,
    Font = Enum.Font.GothamBold,
    TextSize = 12,
    BorderSizePixel = 0,
    ZIndex = 42,
    Parent = drawerHead,
})
round(drawerCloseBtn, 6)
for _,angle in ipairs({45,-45}) do
    new("Frame",{AnchorPoint=Vector2.new(0.5,0.5),Position=UDim2.fromScale(0.5,0.5),
        Size=UDim2.fromOffset(12,2),Rotation=angle,BackgroundColor3=C.text,BorderSizePixel=0,Parent=drawerCloseBtn})
end
drawerCloseBtn.MouseButton1Click:Connect(function()
    if toggleDrawer then toggleDrawer(false) end
end)

local drawerContent = new("ScrollingFrame", {
    Size = UDim2.new(1, 0, 1, -48),
    Position = UDim2.new(0, 0, 0, 48),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 3,
    ScrollBarImageColor3 = C.border,
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
    CanvasSize = UDim2.new(),
    ScrollingDirection = Enum.ScrollingDirection.Y,
    ZIndex = 41,
    Parent = drawerFrame,
})
new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = drawerContent })
new("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 14), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), Parent = drawerContent })

toggleDrawer = function(forceState)
    if forceState ~= nil then isDrawerOpen = forceState
    else isDrawerOpen = not isDrawerOpen end
    local targetPos = isDrawerOpen and UDim2.new(1, -DRAWER_W, 0, 0) or UDim2.new(1, 0, 0, 0)
    quickBtn.TextColor3 = isDrawerOpen and C.accent or C.dim
    quickBtn.BackgroundColor3 = isDrawerOpen and C.cardHi or C.card
    TweenService:Create(drawerFrame, TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = targetPos }):Play()
end

-- Controls inside Drawer
section(drawerContent, "Performance Suite", 1)
makeToggle(drawerContent, "Potato Mode (Black 3D)", "Disables 3D viewport. -75% CPU/GPU", CONFIG.POTATO_MODE == true, 2, function(v)
    applyPotatoMode(v)
    saveNow()
end)

makeToggle(drawerContent, "Auto-Potato on Searcher", "Automatically disables 3D on Searcher", CONFIG.AUTO_POTATO_ON_SEARCHER == true, 3, function(v)
    CONFIG.AUTO_POTATO_ON_SEARCHER = v
    if v and Hopper.Mode == Hopper.instances.searcher then applyPotatoMode(true) end
    saveNow()
end)

section(drawerContent, "FPS Limiter", 4)
local fpsRow = new("Frame", { Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1, LayoutOrder = 5, Parent = drawerContent })
new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4), Parent = fpsRow })
local fpsOpts = { 15, 30, 60 }
for _, fps in ipairs(fpsOpts) do
    local isCur = (CONFIG.TARGET_FPS == fps)
    local fb = new("TextButton", {
        Size = UDim2.new(1/#fpsOpts, -4, 1, 0),
        BackgroundColor3 = isCur and C.accent2 or C.card,
        Text = tostring(fps) .. " FPS",
        TextColor3 = isCur and C.accent or C.text,
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        BorderSizePixel = 0,
        Parent = fpsRow,
    })
    round(fb, 6)
    fb.MouseButton1Click:Connect(function()
        CONFIG.TARGET_FPS = fps
        if type(setfpscap) == "function" then setfpscap(fps) end
        saveNow()
    end)
end

section(drawerContent, "Searcher Mode Routing", 6)
local modeToggleBtn = new("TextButton", {
    Size = UDim2.new(1, 0, 0, 32),
    BackgroundColor3 = C.card,
    Text = (CONFIG.SEARCHER_BROADCAST_MODE == "All") and "🌐 Mode: ALL (Broadcast)" or "🔒 Mode: ONLY YOU (Private)",
    TextColor3 = (CONFIG.SEARCHER_BROADCAST_MODE == "All") and Color3.fromRGB(100, 220, 255) or C.accent,
    Font = Enum.Font.GothamBold,
    TextSize = 10,
    BorderSizePixel = 0,
    LayoutOrder = 7,
    Parent = drawerContent,
})
round(modeToggleBtn, 6)
stroke(modeToggleBtn, C.border, 1)
modeToggleBtn.MouseButton1Click:Connect(function()
    if CONFIG.SEARCHER_BROADCAST_MODE == "All" then
        CONFIG.SEARCHER_BROADCAST_MODE = "Only You"
    else
        CONFIG.SEARCHER_BROADCAST_MODE = "All"
    end
    modeToggleBtn.Text = (CONFIG.SEARCHER_BROADCAST_MODE == "All") and "🌐 Mode: ALL (Broadcast)" or "🔒 Mode: ONLY YOU (Private)"
    modeToggleBtn.TextColor3 = (CONFIG.SEARCHER_BROADCAST_MODE == "All") and Color3.fromRGB(100, 220, 255) or C.accent
    saveNow()
end)

section(drawerContent, "Actions", 8)
makeBtn(drawerContent, "Pause / Resume Hopper", "⏸", C.card, 9, function()
    Hopper.Toggle()
end)

makeBtn(drawerContent, "Force Server Hop", "🚀", C.card, 10, function()
    rejoinDifferent()
end)

makeBtn(drawerContent, "Clean RAM Garbage", "🧹", C.card, 11, function()
    pcall(collectgarbage,"collect")
end)

-- ══════════════════════════════════════════════════════════════════════
--  TAB 4: LOOTED (SESSION HISTORY & INVENTORY BAG)
-- ══════════════════════════════════════════════════════════════════════
local PAGE_LOOTED = new("Frame", {
    Size = UDim2.new(1, 0, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1,
    Visible = false,
    Parent = content,
})
new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = PAGE_LOOTED })

section(PAGE_LOOTED, "Session Overview", 1)

local lootSummaryRow = new("Frame", {
    Size = UDim2.new(1, 0, 0, 56),
    BackgroundTransparency = 1,
    LayoutOrder = 2,
    Parent = PAGE_LOOTED,
})
new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), Parent = lootSummaryRow })

local function makeSummaryCard(parent, title, valText, icon, color)
    local card = new("Frame", {
        Size = UDim2.new(0.25, -5, 1, 0),
        BackgroundColor3 = C.card,
        BorderSizePixel = 0,
        Parent = parent,
    })
    round(card, 8)
    stroke(card, C.border, 1)

    new("TextLabel", {
        Size = UDim2.new(1, -12, 0, 14),
        Position = UDim2.new(0, 8, 0, 6),
        BackgroundTransparency = 1,
        Text = string.upper(title),
        TextColor3 = C.dim,
        Font = Enum.Font.GothamBold,
        TextSize = 8,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = card,
    })
    local vLbl = new("TextLabel", {
        Size = UDim2.new(1, -12, 0, 22),
        Position = UDim2.new(0, 8, 0, 24),
        BackgroundTransparency = 1,
        Text = tostring(valText or "0"),
        TextColor3 = color or C.accent,
        Font = Enum.Font.GothamBold,
        TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = card,
    })
    return vLbl
end

local honeyValLbl = makeSummaryCard(lootSummaryRow, "Honey Gained", "+0", "🍯", C.accent)
local sproutsValLbl = makeSummaryCard(lootSummaryRow, "Sprouts Popped", "0", "🌱", Color3.fromRGB(80, 240, 140))
local viciousValLbl = makeSummaryCard(lootSummaryRow, "Vicious Defeated", "0", "🐝", Color3.fromRGB(255, 90, 90))
local uptimeValLbl = makeSummaryCard(lootSummaryRow, "Session Uptime", "0m", "⏱", Color3.fromRGB(160, 200, 255))

section(PAGE_LOOTED, "Sprouts Harvested by Rarity", 3)

local sproutGrid = new("Frame", {
    Size = UDim2.new(1, 0, 0, 88),
    BackgroundTransparency = 1,
    LayoutOrder = 4,
    Parent = PAGE_LOOTED,
})
new("UIGridLayout", {
    CellSize = UDim2.new(0.25, -6, 0, 40),
    CellPadding = UDim2.new(0, 8, 0, 6),
    SortOrder = Enum.SortOrder.LayoutOrder,
    Parent = sproutGrid,
})

HopperData.embeddedIcons={["Honey"]="89504e470d0a1a0a0000000d494844520000005a0000005a080600000038a841020000263449444154789ce57d698c64d775de77ef7defd5abeaeaea7d997d8643728634458a1c2ea6169ba4289396e4c0891d49481424f19f044660e45f02e7578020c83f0341fe044e8004d97e38321c28060c44b1652551223a9248898bc4e13e3d4befddd5b5bce52ec139f7beaaea9ead39d3c399d8572c75774dd5abf7cebbf79cef7ce73bb704eee25088f0d2e75e8693167954c0090b6525ff9b81e39f8716e6201d20fc9ffc1a2d01232dff7df1a38b886c824444888484151606068534b070c87b05fc11af3d5e79e5953b7fa10022dcc5e16061941efc2d8484085611cec109c0d14f47af05ace07f817316ceff0181084288606007671db4b0fc3e32f4bd32eeaaa12d193ab2b0643801086b51ea12c66897190da32dba3b9d91d757c3df0d211414195e69382984e39be082792514801225bfef46b3facfbda169d04ca4b957b9866eb7e3688692e1a51c3d3d0b393099055c043803ed2cbb16238463530b012185503626e3e35e1977ddd08a0d2c615d892ccb9c8c1236163d6fad452c158c29a1620353e6504ab0c9c98b5bf233e4221c205584bcd05052422ae584d0423975d767f23d6368386f0aad8d7f58879a94a8a18fc9f11a6a75056803e9fa1026833325bfde228141848d76174624706e1c52086844904ec11a323fee99297df70d2dbd5f2dac75a5d148a21a62d3c699430e5f79f91c8e9f3c86a2bf899da5f3e8ac2c411539bb1923221432c52baf2d412773d8c84b7cb8d2471eb7505a723282dc8a13ded677dde077dfd0000aa3511aef0aaca5796af1b9a71fc5671f3b85c9c5169003cb2570617d1d519c059f1ca11429bef0d83c4c3283cd7e1daf9e5fc31b17d6d0934df45d0c2708914470fc8e6adc1dc77d570d2dc9656439fb594210512c019dfb4098b4b0746105b2bf8a263ac8d62f2376192294fc7a1ac265988c2d347a188b53cc3c3c81d99ac2f7cf7f84b69845c7d4e1540aa76ad0f081d239eb8e1e391e8c2df1f44dcef1a070f63d30a3ed301ba1302715b495f8f7bff78798943bf8da979fc254d4c698dd812d3522e55f2fa1016b90088388a0a1cc5177059ebe7f0a674f1fc15b574a7ceff58fd03129725307c8d88a7cb9c3a5cb4beec8e16382f0f82735ee6a50b615bc13ec514178827f930d74c4142e9653f897fff5759c6f4f60236f00b2093b981b64700ff7a48d20ac436c0b34f42616e42a9e3ddcc7af3f358505bb84f9a88706ad9ac2df488a054b173f70cb572e10b6f944aef5aea31f37f498fc1b413a0d852e52e8da3c36ec247eff3b3fc53b9b29dedb1028d0824112de42789a2e41b217a61018d90eead846cb5cc199e9027feb4b4fe297ce1dc19c5cc3b8dd8628334452c1ea02ce193e85bf1086364ec18918b5a8867a52172a5170d2c14a858cd0836c62c74ee29bdf5fc5efbdb28ad5a2052dc790938dc99793bb71d60752fa9bfcbccd204581c46c61d25dc6c3b35d7cf5738b7878a68396eb20b616918c610a36f42762ecbb6e68542e20e0e9288a441c47228e6a42a898a2227231861d35872d75187ffad63a7af10244d20a1c873f0a199bfcb6cf1ebd2b52ae40e2da48cb651c4a36f1e2a3f378fc6882965e43dd75114723e1e10e1bfbae1b5a8a1c1205fb6a1b5c00e573a994a8cb48d07346483844c8440b3f595178633d4686319f869359a50604f9f8f0209339091718aa34b2a8a18d23636dbc7856e085071da6e506906ff9a08a3b6fecbb6ee86ab0a70d974986626a34188adc82b112a5a863cb4ee0bbaf7e84321a8756f1309471601c0e3232cd7666f1748904256a6607b36a03cf3e50c7f39f9ac67dad1c75bb8d88b2ce0102e18cf2c0c75d877745df82c820825a1ee77abfc9b3d149cccdcf88e5e51507c480a881e8ea426a74448dfd6cea283dd7bb19ba6064ff2ba52b017753322472a4c52acecd8f61a1dec41fbfdec1073b025b703032452c08355a77f4d82961acc1d34f1f0ccebe0766b41ca286c15cf246f633d2df00b27bae4b3819a39d197ce7fb3fe2ccb0720f1c16d9c04323f3b3a3f3930a0bc22071195a7613279a7dbc78ee180eb772d4640e45c6d6de9598b244a49241ec3888abbca747ac22ccce4e0b40238e159c22af1a63638b78e6a19ffe3883c8277229ca65984dd6f1e09c412bee231286ab3e5226585e5e7364ec831af7bca19d7388a47701c61430c6bb16296b309aa6fcc7bf045e21422012259a68e3d3a79a58acf790942b1022e7cfa404e8d2a5cbee2f8ca10d914dc1c7aa88b2400d693484c9d1ac93dfa66c4ff283ca589511abc7dee14b63fe21281e943b984a327cfec1311c49d710a30d6bfb5c5418ad55feb93734a4c4e6c6b6a3e422725421b4981c8bf0a5173e035976914454b0f2438dfc5e8d6b197b7068679146024a6fe3be1981979e3e8d23931289e843cad223199ada0700fbee79434b19c1908145046504625b42951d2c4e000dd5c5782342a4224eddaf376e646c4d59220ceaa683859ac12476909a6d0891512d7d942270ff5f1bda05d4c11541461094687884e09c762b2b2b8e035714412143c36de081437508f43177641e8dc969d8a4c6efa7d755a3421e0398771d63b38b21d8674a4cc80c5ffaf933383d23218b4d44aa647c2d0ec085dc711cfdf48d80a89348d3868771c10e8ab24093a3287a8e7c68a92de23886753994dbc2c9e626bef8d4394ccfa6587ce8044ca787cdfeab70790e297498d9143d3d2fa7acafb0f3c7851b51fdf4b7d79f877f6d1f2d73090fcd1a6c6606577a3b502281e12c9332570b157b424b72100eabe846a504778f242cd5f033d230c7ec8ce17327f798c6116cd941437470ff4c895f3cbb88b1b883f1d923c0e42294da8048124fb54a229488601aa62f2c6318e48f2171a966bb1d2e6932756c3526931c4fdc3785b2a9f03fded8c4569e31e9357200a6b2868ffd8dbb6a68c1b4a6e6a4c329aa6b53b0cfe18c75c2a890290a8cab12cf9e50f8cc99291c6a953876ea08a64e9c069271001b508ef88d604c25775dbe4fed432a1fd0060d461d54afe41b4aa416bd5643d80ca98871726202afa92eb6d538b424b8e78f562540435e7c6466dfcb3e1a7c0596673213ffda389ac934c369d9d76d9bb9e5171e99c5b15601214bcc9c3c0139390d188ba2bd05a3b3caa70f390fa6a3bce663d7c7ed817f7c3365808242f38d4e95c66c2dc7a327e790469a575a384b7f8c4a9ef6312ef3aebb0e212338f2a3a6a4f4d7d14f11c5d05aa32e3a987597f1f5171fc06ca3c3e5aafb1e39074ccdfbbaa1ce71f9c207707907f59a0a55310ff178e2f22caf544d122aa4f43406ce84eb952c93f22ec55808d3c5b810383651475315d8cc73201963e554a90bc76b4d1912935c4566dd9bda3b01561a59477ed93a8ef08ab0728644ee60dc5ec16ffcea5338d6ca8852c2cce153183f728a127340f7b07de95dec6c5c42620b128371c1a0720db42ac863549469853aa8084caff1e1cf1b9c13189ad5f41eba1956a326334ca50917865344e869ba81895f219232232b3e0e14b9abae430881421b4713997cb1875a1a0d6ce3c1c6127efb1b4fe0c4e42684dcc2ece933983d7b0e189be324061b17b1faeeab484c1f8ac82269289c3213e849280755fdbe07dad1df543ba4592ef935de6054d5314a316e276e65b221f0e2330fe050b340429a877073c8e70b4b592a915fb83766349d9093048cae7177ad73c61156255867584e50979b787851e0af7df1198c611db55460eaf0294c9cb81fa84fb0140cdd4dac7cf026d05961be420ad291521a4e98978c447247861b9532e19ac329529f92b1425d8c632241397a5e23925dcca5759c980656b21c064d589ac8f4bf1148fa8918fa4638998cbc30bbe02bdd35c7d5e748c4e426b0b5b6ee489a6bd8c79590a68709b589e77e2ec6f39f5e4003ab5cff5bbcff09d4e78f036993ee06b0b382f5777e8ceef2bb50b6cb9f6329a005bf5cb90ed228d19334b3e997d164a61a8c3888b122206fbc369857019fbcbff17349079f39bb809faeaca19b97808c1014d7eec4b1e3e2c9a7a97c7673befa13f1d1420810894ec58bb58d55c7fa0cba283282ed2146072db58daf7cee413c795220556db466673077fc7ea8c913407ddcbb8bfe06d6ceff10db17df812c76a0942fca7a472b598424d96084c949914a0626d04851f21ae715aa8b92c44b646c5a5a7c3f3c5a61259fe921d612b1d9421ad5d1d7a480aa41107b7da3e5b267dc514393cb40c2d1054e3b6cacac3b2af5f307d72288b2cb29f562b38b5f7be1341e3c5c83520ad30b273177ea0c9036b856c836ea6fa1f3d1cfd0b9741e49b10d112b102064d529cd680a6464eca04ee5125678ae62ebae35084bd304a88a0b8185e5c133555bcc35537ce5f947f19ffff46d58370113d55094052e7ef801c7dbfdd8e28ecfe892d49fd6626375958d4c150c45d5eaa28bd46de1f4a2c3af3cff384e4c15989da9636ae10ce285e3302ae1e024894442e15dc6876f20315dd46aa4ef103083baaa1dcc4ffee146b3c08095dd0ddc47703dbe46391a4d08cee580cab8de98ba0e3ab20163a852b39b5bb9f386ae88f7ebe0498ad0ebeb1b8e22b4920296158a7d34cc069e3a33812ffefc02166680a9b9e3989c3f8678e6182012501530560e524960e532b6de7f0d49b60e252d0cc1336191c4646c0769c371ad8052c1575b8274645cc1fcc7f54825aab6d01b94a2d713a74d6e2e403f0150358b121982900de5a0b424f51ff3df9cc2ef13b7ddf119bdb6bec24d286434d82e52d1c1c45817cf3d761c9f7ffc280e4f9598999b44327114b2b5082b53160d90bb91b41ada2b587def7514ab175013c411737f00e36615ee33a72595b169c1b332bda2ee4430ca758ccdc90afd57e1ec00074360a50427893466c71d1e7de03096df245e9c443fd54de5692d3e314357f379f4065b6b1df9e9480a1897a126b771b4b58d179e3e85730fd34c1ec3f4fc21c413d34054a7390cc34b9faa820628ba687ff063e46bef43b91c52b12c2684b0806985f7f9ac0a61c392cac9fbdd210d3134f6b5061b97ad2df833b81786123f3236195d6768c60ef72d4c40bdde8140e9593deda7f47e60de81187ab4ea1c9e61dd10d924a6b565daa88b2d9c9c75f8da4b4fe0d8428cf9d9314ccece4135e781788c97ab8b04b4299148325a0ff9cabbd85e791789eb41525311677e610606f748491ac3bed19b6d478ccd7ed7433c32f6aeb3f4b7807b687855f83e8f10407da6082a9d29877ae430d568e1b10716f17fcee7c835ad9064df7c47745b7c3280c5c38738cb220139f9b94b4b1fb9dc10f913b1912998d5ec161e3fa5f1d5971f432b2a71786e01e3874e4134a6003460899f60e5bf977529e4305bef6265e93548ec00116565d4abe238451f0ce689bde6c5f31464243f233dcf4177c4f8e7c80d04068e108a9727047353db5de0a4b9898e91a8e2ac9156170970841668a502678f35f1c6fbabd0e524b2a1acfda6eee3b6673419d96b2f1c2e5fbcc832d8840258ec20f436c6d50e1e3b3d86bff96be7305d2fd01a6ba2313d0f34a76150032c9d826fc4643528594bf7d0dfba00db5f61de432adf3718ac3bfc7f7e4f602d381052a5bc721984ab894709e9212b20abf29ff7ddc3b491f078b8717284cda31b4496e489ad11d91c0db38aba5e411b299c4bf76da75b36f4503b4e5007dc1fc854a7a1082e50166d34d52a9efff4387ef5c54731353389f94387815a8343b9e33a9fbf886a10af0cdb875dfd109db525c42267a901677821905d0b52b1ff65aa958c2d3c1666144248c23fefff0e06e66948686574227a7fe4bd0d71d58a5d0749d168c6b3df2e333cb090e22f7fe111fc9b6faf2257153575070d3d300e2f458bd5e5352686948c215d1b33b50e7ef9171ec2f38fb530d904e6178e0063f3fc8e92666d084cec72b957900c52001b4b58bbf026506e33de1e450415a579b5b1ed88b1fd8dae6636b9049ad9bb66f4c09907eced8fee214cf80c3636eb821577e012eb47a1d8e92dd45cd3ff4ee77183c2ef8118ba8ab444892f5d5c72c41a2a1533c655ba8b736715bef0f81c26c6622c1cbe1f185b04ca0896881f0a50acf40f07331a2a11d01bcb58fbf0874076855106f97c5b0ee7cc90ea1c55af077f6bf71a5bf2ccf6a16e686c7673ac0121f770f58c669d1e055d4a8888231164227aaf8565ae5c3267c3b76cb78d6fe8a76f7b465fbc7cd9c9d0c32d5c8ec8f6707241e1cbcf3d849996c034d5f69ab300d7dd4667100520b054809832143bc8362e00d93aabf6c9f7320d1982e4f506f114cc2f0777e0ab7fc399cd6e871318054bae81036665ecbd2b43eec934c9d092910905452a79d1716a91c378ead0ce7a8cfb8926b8d37c34979dbcd044238dba68a9253c7e761c478f4f63f1e84924938b80ac7bb7200b7e1d7b365ea664e4a0d2dffc00f9d68788441f2a02cf48cadae8a7926af0e0c6fcd187acf8e5eaa78771fef911e5123d1f70b25f1136f8e29107bd7ed773beaec90f3a86b388b4c1f1f9093cf7d483dcc2a1dcfef479d1ada522dec8fcaf4e736794b06b18afede02ffdd223f8fc330f60727a0c68ce00628c839225030f5afc4614a4f45c670dfdad2508bd852822dfe88975f681a1885a8db07bc448daefb3444f0504641c32446e3d62c4c12f6697c0490d55bd78668fe84006c71be8a4fd3972800cb5474e6ca867b7c444d267717b812680faed1bba9e7a1d03a9ee79c700e30d90179e0ba6e599881d1c9958c5577fe51c3ef5c0511c3a3481daf81420a94a1df9a02328a80c07174e85f6bddcc51674490a6512189ab0a4d943ee3272758f4609226f530fc53c75e931b49fddc43353adc4df308fb139ddf3c4fd80a91b8a0e2898932ba389519154e4c67cfee98b184469c5d048dc8ebf867df8e97db98ecaf1f351a4208a907720a0e5e56c1f932d8ddffcdb2fe1d30fb670ece80cd2c92988da048c2345fe6ebdf27084d9e332e4590745dee52a4b65205ae67e97037bd583accb99377d7ec0bc745ef4a0a67bef56828b201714dc0597adf8f5dea5f8e7abd753976d5869f49ebd6c5120cf681218ddc3b1853a3efbe4190f49f7316e3aa3897bf0d5210a0a5488203510551a7caa90a83ea4ddc2dc94c4dccc04a2e6021093148082904f976f36b4ce79070396e7d22cb6430440f367ef1814607929fb805505422e6311ee0df8d9abfdbd5bb1150aa9d2f3c06fb0fbe188e9cb5abcbb02eda2c0af1b8ae27d2c778ca713b471749a60de703f91dbf4d1a15c1ffe2a8ac2a93846c98af802e3f10ebefcc2a348d308f5e9054035004bdd54e44fbd1ee286c3d12c1e095c844606cbb142d0d779eb4866570d5a090c56aa67b9e28deb1a9baa3083a4898de9a9592a260cc68002a60cd5732935a15942b6a7d9e8d60d9d50f3a4034a5bb291e9cee6458e5a1443da1da4e50a3efbc48b985b3c0ca4d37094560720c2e90c894fc40d3e80504544cb3868b4180d84eb639f7a8db1cbd98ffc516def13d008053e67a8618266acbda6b155559b0d7e9cb5d69ce4f89b4f855ffec8e03a25b94327b96446ddd27b053ab76ce84a045e657234ebd2843e680bd3b536fed93ffc3a7318e93819b9e931e5a8c7e099e1ae77f44144629fcc8d3d81b2e4f786ec6c6f28a98ccbf8ba3a76107130f3e68dca85592e70fb595ba191516373580e9f3ba8d50f667885a76f5f95715343bb801329e3f32d0774177730535bc63ffdedafa389f711534ca652848982f476b8598377d3e2fa651fde03c9ec9272059aedba1758b5c5f1521e2cf1a18f0e0c51e03e024c0c5cc75e637b818147231c85761999fed9935e9e03f7bb9439425052c250263a3897db3534935c2c36244a83ab0a89c8302eb720faefa2c43a5a8b0f069bf912d3b58c24aec95154daade00d02bf302090c86353e5640f9f30380e676da3430e677c9029d16cf6252d6f3c8a01a3c6e65217158f2b2a95afa1faa0eb21a6a12bd9ef886ec6379f3a7d06afbffe13477a0c2290a8ba4029f2cbcf1e43dcbb84646a12a2351b66942f32791996bf703f0be0ed7215014395811452c5e0766450a648821aaf85a359e667ccee4b1ade3022e77d2a3f3a3865e63e228fad99b2750e5a57d5728f6a6865d0ac66e393fe9993193a47dfbbeca164581dd587d8a0822207cdd3747ffcddfee67dd0ae51848df4364e2ed6f0dc3367218a36629ee24d16a03046dd75d1fb3809eb10250da824f21a8cc007d3f2e4df494d543d171e7cf103ac4d04fde8638470a25fa96a4276570a32aade1bb618a2622be914f93854110aec20cb3c422120483eae71e2fb36f2be0c2d8d27f2b5a12d763a68c855fc9d6fbc0457ac01d6ef6fe42ba4b467066d91e671e7805bbf01e2702c7e8911d552eeb8f25b867956afbad8016579ad071b28881b070f9a9554def282456f70ff3a4a8408e1f8bf43000e45567fbc60c0908a5f9595dec6b8a98f7ef3676f3a6a4123004f85f69ae8707282d53e6745565311b500d2d867379c51f993ad129d1b0ee9773060b4abbcf83cfc832fc3de80b9a319398251c2083a3a3e04d3f50175d04d0bdc4ac4ccac7709b46545d8e28a122576170c072ba6f113401d7ee91820f28a7807cdd22e4abb8b7e46aecfcb08e835948acadaa07c5f41bc1b6a4c9c678b45544714d551700c1be187f7924883f31a423a36f6aecfa8ea85213870a1ba32140978029c6462c9bb222a3af8a205b9b10459b744d6efd306a8ccd15c75dad6e36d4234fb1d1f8b8fe6c229210fdbf6b43855884501e46da01e58b28fa9b244d841264aead094558a8cab1703a5d1357243e6a9c3e0903902f7f8906eb422e3036178c2274674f65428202e8e2a315536ca5082c82e4fa95e6b2d918109eaf25cda27b4bba9a159c9c6c5d32a59d178e414a0ba57604964483563bd83b2b781b8d90db29eb087c6c03fdeb8758c9b7c683fa4da346cdc8431797803cdb4eb28a0f6a663a329347ff8508c1e541ae1dfbdd1894ca2e1c5bebc19a1472a0116ee6abba80e197e329745aaa6aa807b60c170e4be924ffeadbffb35c87295b51771e450e63b288b4d1f1c450f4e12c5b89f8f91c12601d3d6c620557d2401f0dd55dc61b5f71122beefbe0a3763848fd8fdf7a8997c80e3c0a87cfacd339e985c461f0179f06baa2e812185ca6b9a663cf53c524b9ecf780ec2750c2f86f2ffc869d4a23eb46843bb125a13b992c1da2d64fd65d45bd310b2ee497b43e43dcdd68ab818bde0804c683e316c8d812861ce9b684e0e8283cc727752c2fddec4ac85a2c0556c26273c813d6654b3a7319f4b3a210eca1080a91e483c38bd3417284b2abc92c6cf434c7fbe61658b1211f5cb243114b5e68903f4d1bef99c12035210e58823c322446e7427f6cd66d0d91598ed06144b99270057f775425ee6764fddcf13eade43109d59b296c3b17c70b4c2e1efd02ee731c8edbdffdeeb45c87f0e3e651897876f0f621f7f680fed38cdb282770feb95b9977a31dd1f049383034844b182486a28a316da45b9af7ae13e0c4d2d68d5ec0bb897ab2ab423ae97021485c6b8cd20b265986d0d45ad68f513809c034473b08c054390bdc6a6a09703f92a74ef12acad240637e63a7657c4f73cbf2b12fb62c0686659556dc82ffb5615cf71f80547a21f0aeab452c89f8409c2ff59aeaec8d8216a34f1da4705fecbb7df82c1b1db37b4dfdbc837f2728b2e57861cdf559e59f44461a1b483716de86e8922eba13ede836a66809c24fc079ed91539c35a083224193903b215e4db175074972168fb866ac7b05bcc154633432f781c36740e9e65992e6d976c7c6b87104840f42729924c985cfe66928ca1729f9c25ca085b99c0db4b39b6f51434d2838477c3c094398db1468a2835287b05e25220dfec607c7e1ca5cc51b835f4da6da8ee126a8d3928eaa252e44f5a8048997f0641c26c1dfd9d25e8fe1508bd03678a6090c0fe05df4e3a901b8dab10cd9e45c0de7ae4350cf9aa8ba7b49c8c496a60236009c8171457aa2ab96477423a0e41b5c224816c4c626955e37ffe7009b93d0aa36ab76f68165452d8a9c43222c285950c9387a6516b2914d93a6c6960736a9dd0bc053c7546111696ba40d6de82c857794b1e25272090224d5358d7473f5f45de5b46840e6f3e9538df6fed7deec175e50dabdbe19a761154546cf50c98296837310749490c27671ea1502589454e44b7c6318a6802cb3b398c9c8175adbde5d85b17d050565d4556e31af8b7ffe97bf8c7bff5658cd50544b406573ae479893c33107542d60330cb1bfc996c85038615cbec3e76bae4ff281869d4a89accadc9ec2cafa61df7d995baeb2d57f5148e28a2f668f7a824c58aa4b2e4ddca74df4b1d8876a17d3c388853e6a814f7dca846131f6dd0c6596f23d787a18d86a45d0a0f2405afb85d06f80dbc773946571c464dada1deaaa1477e4e5b141d8354c68c49098bfaa2a861318c25e92c0968c2169714f559e812a0dba8fed05bc34bc66ea5b5636fb6c67878f4ef5d5fc94092338d7e3b47de29213595de48d1e4396bd6aa52553d9688c652d8b129986201ebd987ec9be3b8c65f45b29f71d390f3c5975fc2e6c626179c482893620b4f9ed1f807bf7112e3fa7db4573ac8b7a9853842633c4532a520d3287445e98035edc827eea6174703d57e31e96050ed6ef07ebbc7a707d18bf1987a9708872850c2c93d83de46897c2767b741785ad20ed586beeb85526dbf25677dbc0931d6c0526f02bffbad659cbf9c42db7196d2ecddc4f67a7d8637cf0cb9d6495bed28d09670464ee2c76fafa32f6691455390f53ae2d4f7dce5bd1c794f33a08865c491dd1b4f8653d9ab04aa82ec2d18b93a4a78af4704bb8f5d0dfa1211de66cd4a44546ecb1dda6b3bd8b8d286ded110f40d3a15ba0a2ec31fdb42a512d17813185bc05639810fae50c01f0f19ec01f2d1e40a2626c6392cd24e304549c9ca24fefe3ffa263af63492660b694b42d481bed3e8ede4c8760ad66a78ca3194c342e9c7ff3ee49c6f6b0c44357a8fc866e425cc5d7b039ad2a2c84a6caf6ea3bf91c1f583a6dac51022869035ce1558f36709990a8ccf34e0c6ea387fc5e177ffdd7760cc38ef575d6d3a2bfc37ef88dbaf19922a53500794e3fe1282449949d1953378edbcc6330fcc616c5203510f66abcdf4297688ef8811351224a9c7a7579f4a55febf5d8411d4faa4fe1f724723507168e4b2abb1bdb9cd2b4e39daa3890ce66be1941730a8f38c308cd0881ab443d62c36b216defad020c32203824a095b9184fb31f44daf92fab62992cf4c4d08721f44925bd144a79cc73fffd7ff1d3d9c422ee691b62630393386b4a9509639765677d059ee61fdf206fadb1944495966849a4811bb847fe7e492227f785c6bec558f568a523e37cae402d9416e816a7e04cf28e1202332eccc01dd37283a05baed2e50081ff434711c7e2f54dead974805126292fe990e39a620a667b0511cc3b7fe6415bfff47e7b19d4da1d47110b7338fc7a7b89fe9b02f6cc25f93146401f42124ced682ba4b66f13bffeadb38d2dac037feea6731d6a8a349c5d6f555e4e43e728dbc6f603207dd2d504b2334ea548c0537df6b41313b6c3d7f1dca71af369a36b3aab47604bbb4efa3608898d0b2e7b29a852e4a94994667abcdcf5107802d090d0d57d1aeb8102805c4b4294002d19ac3d266823ff8ce8ff0839f66c8b0002727a09c80b6245f93387cf4b0b870f1320ec4d074c0aa8360667a5aacaf6ff9ca10f5ada0891fbdb78dd7adc47babafe237ffc6e771722ac2f86c091975506606aeabe07a40d6cf61e2126ddd41a35143bd91724146b5289df7b3d3cfd0dd06d7e56ec9d5e086f82e4e0e736ce8b057892e0cf27e9f03331996a627f788d3cae43aed7053abd1e121a645e9baa8cf9dc4ba3e8afff8473fc09b4b75f4e561185183e32f7348780fbe23c70f5175785f46de97a1ab8be38da576656dd4285643863914620c3ff96807ffe45f7c1b7fef1b0fe353a7ee437da187b8bd039d1428fb19caac8f82e8476bd1ef14c87a391431613d2f44277e970aa7147009bb729310bbceab535c2f19f0aea6cc68bf5222002d359e73737fd12f98eaa49b102b92e17aea943b6df7d4d6aa4a37add2524648a61680d6fdf8d19f75b0b43e852ec650ba1aaf402a6f5229efe891a357d38637b3e1cd5e701ddd472572080d8f44be18a4510fd3c906fecacb8fe0179f9c436cd690a28f9a28d0ddde60c2c9f4fb5c82a4d9e667afe6be102e0f49872489d8b5c4acf4a71499da81470c137c391142e49a0845783cedffdd9b73382875a66353fec99db014082be64f4914c2a12029453a819e9ac30fdecef0b3cb0aaffeac8bad3cf53379f77c14b7b27ff4adf6b0546566a24c9da67d9d55033d1d41eb18ffe15befe08db797e0fa1770e6f42c9e79e22c04ea181b7368b42c9075a0b32ecb5fb529b861328a044c411b0b7a091a192058ea2ab44a956c3238f95b0aaaa349cf2e5f4f5f32a989d0a76fc208c55ecaf448ac1335a0ea9390718a2c13d8ca237cf7ff2ee1bb3fdc40218f207313280895ecc9e86fd15eb7df2cd468d4c5ce0e15780a1f9c6c1ddba5c0ff7ebd0fa516f0a34b25fedb4fde83cc3bf8d4fd0b38f77387707466128b4768d9af02650720b2bde8411512b22cbcfa28442a4b7b178d7c9ea1af7b62d91655c02bb1c168e679b57c8c2a32b413828b14641221aa4dc1a587717133c23b1f19fce08d65bcf3c1367a4582521d476163c82461266f64dc16eabf6d4393a268ac352efabdbee3ef502148ad5ae8b9a6ef38cb35b65772a4a861f9cf36f0bf7ef0211e3d3b8713874814b94d3b9ee0179e7d1213130984ee43667d983c43d1ef914cf86abd5e440192dc050530157cf9d52d727e48c48d1a54bd0e556f41d552ae8ebcf5ce25bcf2e3b7f0ce6583f34b1aa5984569e77c198ea803de206528c0b95d23efeb0037d3e6359b4d480a2425317899e31e144a8783cc9784378efb524ac4c272dd5108da958816730125732ccc4d60aa9542981ed2a88fbffeebbf8c56ddf10e077b0d4dc62777403e9aa01f61fbbd83fc32a5ffb4ff914853fcf4dd657cf30fbf877af3104a2db0b9ddc1c6768e0235464e0675a680c9d7d3579831948d224c4f4d898db5f51b5eff9df6d183c11508325814a196a6c2ef5c5ed27efc8e583dfa7e4211aa2b5ad0c36f6ac583788e224377d9012b054fcc9a7278e377be8586ccb8f9fe5a0a546ed4e40af6d54a28d26b842f8f64f10bed5fd32d14b6fb44020924aa0eed481945dbaed16925bbbefb53537097c0d4e4a49004330e68dca6a12d22a5599149a53659a3feee122e9248693f1e2771fcf87d78fbadf38e983c4fb2fb12bf1f02aad6e05d1bc90d4895a2af1b28ad459b45f71ed58c8e81b4363405791032c20056dd5ac185f0f669aa0611c710468261b98c6069a5851d67d8107cf32d661616047fd51f711fdcc0f33128db3b39a37d775350d6f357290d9ff71a3689871e7a48d00d78ebad3759c93efce22472869552880abef4f54d310a6ad8e1bd1b69ece67bb9b0cac502cfb8edd5f78d263c5ea95449e8fc8e6184e3ab1e156b0ce6e70f797e31dc7b6a86a24a39a7f007f8ed70072797bcd1d1dcf529c52a0684201676ceb97363d0ad71531fbb9be7bedd71b07b2a5dd74676bf4738d81b7f8db17f6af6e066331dedff01dab25a9745d293ad0000000049454e44ae426082",
["Festive Bean"]="89504e470d0a1a0a0000000d4948445200000065000000650806000000547c2dcf0000343049444154789cdd7d79b05cd579e7ef6ebdbed76fd52e242184c422046615d8912166098e631b623b13c7f1642d57656cc8d48c9d62326326aeb1495cf9c31ec7e549626726718690d87170f0180c84601623b1088190253d041212d2d3f2f65eef7aa67edfbda7755eab9f162416e7a39ad7eabe7defb9df77be7db9164e13aebcf2cae37e6f59d671bfdfb469d3699d7fdebc79f2374992599f8f8f8fafb66dfb2ea5d40d007ae7fabd52aa9a24c94300ee58b162c508d7ab94826ddb72cebd7bf71ef7fa4f3ffd34ce34b8f837005646f8898989d5711cdf65dbf60d4992f46a041f0f789ce338b7c6717cf3debd7befb72ceb8ee5cb970b714eb4a1de2cf899274a9271c8912347d6dab6fd98e338032484e33888e35876fcf1401fe7384e512945e2dcba77ef5ee19e2449eeb06d7b046f311c7fc5a707ab01fc2380194a89ec35937dc6efce184c4c4c0841000c10c184288a4eeab79a93c23094bf24a2528ae2ee56d775379ee9b5be9d9cc21be10dc9aed56240df2c80eb00ac0770dabb707c7c7c2d002188f9b979dd2baeb8024b962c412e9713e4d76a354c4d4dc9df975e7a498ed31cc5f79ab0711c0f388e7317805fc6bf01a2dc652249dfa4214af8dde9deeceaec1c3703289ae28870f3cd3763e9d2a518181880ebbaf2b92612b9886be2dfcb2ebb0c2fbffcb2181c5c9f4994ec5cd7e32d86378b28b36e8448e962215d7f268961c2effddeef61fefcf96d91a481d727e2c9315a6cf5f4f4e0d65b6f154edabe7d3b1e7df4517cfbdbdf6eaf55295501406e7c093fe33a8537d2062288afe31d730a3a6a4b2602bb12e4d39ffe34162f5edc16499a3b88646e0e728146b8b6b048107e76fef9e7e3924b2e6913d3b0dc1e7b2b75cb69738ae6020d9d0a96377dce39e7e0ecb3cfc6dffccddf745a436b7febb77eeb25ed13e8ef9452d8ba75abe688597e0611a64514ff6a9f827ffff00fff50763ed7a011caf5054120c7f21aa6fed0d06834502a95e4fb0b2fbc507edb614a9f0971fbd6718abe01e34666ed287e46825c7ae9a56d641af0d8f6eddb5713d11ab1499260dbb66d6b9324d99871c42cc78fa287c79ac77ff4a31fc597bef425f4f6f6cee2005379eb63352135d2f977c78e1d34a9313939895dbb76e1177ee117dacea301ef7fabb8e5b439a58b73c61dd5062284ca94c8ece2cc0d2449b2934831ad2582e9559ba07d0f1efb918f7c44083e38388842a1205ca411aeb982c7935bc83d733993fbf7efc7be7dfbdad75fb3668dfc9beb32a0f05671cb9954f45adc7cb0f38b4aa58272b98c152b5660f7eeddb310c3f799f3268873326e22824c51a581ffbefefaeb71c1051760d1a245edeff5b11af9fac5cf7cdfc7e1c38751ad56e1799e1091ebd15c43d06b20509451cffcf4a73fed14756f892576da44e18d2749b25a29257e891611fa467983faf5dbbffddbf8f297bf2c62422384bfe74ed65e7892e9166dc2f2df24c2ca952b313434249f2d5cb850def33b225c9f8fd723d2b55ee377539353d8f4f426fce4273f698b2f7eff733ff773b8eebaebdadca17563a3de40b5561582af5bb74efc98d3304ede3ef1a59412bf44cb71931388401284b076ed5a9c77de7912c4d35ca18fd562ca313ee3f93efef18f63fdfaf51278d4224d138cffcee7f3c22533333342105357b45a2d7cf57f7eb5fd3bfe465ff7a9a79ec27bdef31ef98d0924080d03ae871cfe76c099125f6db6d644d188b8faeaab05190b162c90efbff295afe099679e69cb7b1389a6d8f23c4f88d9d7d7d7dedda682d7a289c82361f8b93e86bb9e1efb17bff8c5636260fa3737dd745337c3a3cd65dae17c3be04c700a1d2bd9527af79e7beeb9226e8ac5226ebffdf6f6e79a9318f6989e9e46bd5e379db4f639ad4ca4984a5dfb185af6f3788d409e87ef790cdf33dcfead6f7dab4d2812585f478bc765cb96cde24ae37eda7fb567ff8e23ca09f2196ba3287a4c5b37042290bae3e28b2f969dae116c5a567ccff0477f7fbf888a66b3d946ac93edec4ebf45135413461389bfa5e822771d3870005ffbdad7662d507386269abe3e8fef8c22530799ce2637cecf1aa748205087ca8da0232ebae822794fb1d209e6b1fccb63682e938024d0f8f8781bf9144154e2fc0dad258a40bd01f4794890d75e7b0d636363f8ee77bf7b8c639879f293b95cae1dd2e7efa86f3a8f8da37433e8f5d1faea0046b9dfb144a1f9db0e959bced917bef005419c76e43ac1e4189ac7dcddda1fd11c52a954c4339f9898688b134674a9ec89548d5872097d8c6f7ef39b6d1dd6098ee34c2aa53600d8aa39837f496c734d72fd24d5717c51e475c9c73c8c77b0473f2b0a4c24f126bef18d6f884573bcac9d29b3e9f8f1c62936c8251a21d3d3d3724e7290261489a411c47f9360d41d5a2fe94d614013c0f7982258ba74e94ba60546d09c62ea144d844e9fc9803bf00ee594d559c841402bcb3ffaa33fc2ead5abe5a6c9251ac19dc4313f334585c92d9ee70991b49347e2d063d74a7e646444441b451fc51d415b63d9ae9f4c9264c3e2c58b5fe23126e235a7e875f3dcbc963697cd3576f1fe47dea944b92b0b390810911b366c105f82ef3541e6e214531c6cddba5594bd368f29a27cdf97f368a29018a6a3490ea1774ecb8ec7d04bd74ea116438ee3ac9f3f7f7e5704ea6349ece1e161d900bc2e75d33b05dcd3e112026f9036bf160f143d7c4feb6a2ee0f7dce144aca91fb4d3e6799ee8256d0a6b8ee2efa843f431bc96298634070c0e0eceb9a3b5e546c3824421a7f0df24cccf2a51667109e1539ffa94f81d3ad54a2471371389e4824ea085e3b88e4465b5cc369d41db08e39be283e77de59557c4cad29e3b5f0f3ffcf02c5d114591afb9b19b9fa17fc76b69a793dcf84e02f74475554cfc1018624f92e4fd2602787324086f4e23923b9eaf279f7c52d2b1f4574808db4991ccbfb4b8085a316bc4680fdfceaea1cf4911f5eaabaf0a41884c1db6c9e7f2b8f1c61bf1e0830fcae799b99cd7fe05cf75d65967c93918f5d556951905d0e6b6de141a3a733c73c189f07722e856377652d657b693854b4c05f8bef7bd4fe4bede91fc8ef2fef5d75f6fef6c91e1eed1fc38ff5254687f435b4e4c34e9f3a86c276b82d074a609db9950239888ec169637bd7693fbb42ed39fe9108e86b7abe64bd679a203b224108bdcdeafbd6d4d980f7de843edc2047e4e91343a3a3a2bc878efbdf7ce420a750989a1b381fa1a44be367f7399b5458ea363a8a3c0ddc044ec5ce2ea99679e59adad2b6d3a3350aa4df7932d477aabe0a438254912561db6052f6f8c616f467c4de08ed6402472378a1888933647908b08a608e4773acca2b2c82f89464e23a18f1787ea4c8c75593bd77097ced1cb4ddbb66c2633c5a0d767fa5827125d6f169cf0aa3b76ec60a19b585ca6d7fce10f7fb81d46a10c7ffef9e7db22883745678fefa9fc376eda28bf2341b4ac36fd182dbef477c5625174007508a11ba2f8d70f52a7b3333b39eb06d3735eafcfad5f8c1a681d43d0d65ee766398902c313bd4eb900f14444d1856e6d2ee1a23ff6b18f8901a07726cd548a1fee74fa298cc0f2a6297eb81b0f1e3cd8265e27e873b0da85449c376f9ef82a9a809de0b9de2cc7ee91471e69af2bd3433366e671f3e6cd4446c544f06ffee66fca3a75b0926b37896d5a821db0b35bddc009401720ee3c5902d92713df9af503dbc6affccaafc80ee3e2f58ed637425d400ea2a227684b87056fc7539e1475ac7a29168b6d43a11b0778b9a34431ad232dde922479b8a39083a27756e479d5aa55edf56bc38360ae4f73d419064da08dd9863f653f65567c4bc3e73fff7949c5f226893cca7ded90e9100b6f5c1385374fc56d86c54d30338e7cfff2cb2f8bb120622551e8fc45def5a0327399d02568382b3ea59492049c4e39f3789aea2947d0c0a8b7c32c14b914a3046d8d59869a7254022f4effda2a81a362d80ab246fe5beec7029405c4962def1338f23eb45dc476fa5d86576ef80ddd8afc5cdafce6ceca2a4248c5f76b99af6f9c79926baeb94690b667cf1e51ceda9f20d0a2e14ea718a3e822f03d6fd63489cda0648e1e7b6608b042717474348d4f05218228d52fe91a021189161258a0a7cfdd1f22b1325f47a508b42d7767ab1954130bd273622bab42b465463b7eedd77f4dccf8240ae0b8366a3353c8e55df8ad18b05dc0b1457c4451021b0e2c15c2214729201f26a884318a5184820ad1e73ae8a174488eeeeec8526820420d0a75caab568830574635efa0915888dc943056620b61aebcf2ca636aaa5d932099026611445b8f68939372f8965b6e11fdc1dd4cd05e3c91c59005459726ace602fe5e3b7b9a109a2b0861660c90e318f57574fe1d0a3112f861004f4ce4221c5a4ff6d16066b59e854694e15f28b9e95ec0a698b8997b35255aba8b2922294e2d95200a63d4b3cde3e41c78d1d17cbd43b11b47c833731905285936fa2c1743e428d78297d8c8c521ca7e885c9cc053111785c8067c07687a2e5adcb085121a5e01a3b0301a4698b16d04cef16baadb44312ca259624bdbf0d75e7badecf88d1b37b6ad30ad9829ce4c1f8648d61ca1758c696d9961945aa38eed3b77e2f0c143b06c0b76765c6c653a81398e28444f4f198e97479490540a611c626c6c2223887dd4d6c90863a7c490d256721777278f5cbdfa5cf85108d7b2d168b4500f6228db8147916bb7e07253f0447682de24c28230c402d8e88f1314fd2a4a144f7188c821e180421ca54421ffaa046118a3603be809422436455708df0dd093cb216fbb18895cb41c17b69dcc59b6e49a04992be0f8d5af7e552c2a02f3ef0c9d9310da71d43b5713cb74c6287e4cfb5fd765f178eaa4bdfb5f973220939312230029048c154ab0e1f93ef24944a1827dbbf7e0f9efff337485b282239c1072b3880cb74586cb77c25c2912fa07fadbe79e9862563381633bb02d25222dc702705e2f8ab038f0b18c1cd268a237885042c4e01d502a62cdb51b70e4d061b45edd833e05b89e0dcf4971a11225429630536b60268c600511fc4a0f5ecbb8d65096c794ccb8a619d86ab5e86489d8d2763d6bae68feea903753b2145b66eec1fccbe3184b2257f1bd0e4a6a2ee239e8d55327517f580909c9bdcc9b81c8dcf43391e8706163b05c46d10fd0474e6ad6d13c300aeff9e7b181ba2e134b0d2b01493b1629d41c0735d7438bc4a1ce515415692631f203593f78bf8d7aca513c8702c2968f5c14a3afe5033b47705e18a02704bcc0472156c24dc54a05fde75f8075fff1b3f405f0d0e7ff1b0a62d4d8728e9433ad8c536df497fb60357db4ead32886215c9b064c927d9f40d9ae56feb38962c0f566ee821610038e661883e6e3f1c2123c9644d1fa4527ae74368f5e3f5fb4ce6467298aa3a35ce25072502f049128d9457dbd700f1dc4e4fe518cbcfc32a6f6ee81d3aca3d8f27116ad9b28001c0f4dd745bf6561b858c484054c463e6642c0b721b23db413d84e4ef2eeacae6c359a4898938f62784e829ce5b0c30951bd8a89175ec491271ec7fc56003b0c51703c542a05b9273be741150b40b908ac5a251c4986ec349e8549151033e099cfa1584f90570a2e79da4a8d1212a35b4766275184957448e2939ffca4a47775f090d93e5a553a3bd8cd8e3744619b48041273e7ce9de24876466485dd7918ad124559ad50868df9b685c103fbf1ca138f637ad76b28263186542c3796230179bd38a2f8479ed5980a1808432cb46d84ae8b96e70981f6b7224ce52c5cfef3d7a2365dc38e1dbbe02ad6883950b642def68413313e8e834f6ec4cce6cd188e22e45482de5211052f97729763a315b4904f68173b801589f5c75716dd6beb33ea1792caa6c1424eb0f83e9217bf234112cb3e864bba11a56dfe12b137dc7083f81d24886e4b3323b873395766dd167f4331c51816896a466a792b260169ffe7c3103d91823b5945e3c8413cb7f927a8d46b58403192052b698de5722e1c12dc2202c41e9035d25aa3b2a55f548785423187b297c7b497c74ac7c33256cdd0a262a2cce1260ad0e3fb50070f61eb3fdd0b35b20b83ecf4f25b289572e8f1582be0c0722c04bc77db43c3f75359cbf5677e89c684700d8d8f0cd9cab6d06c702327b2f928e3a8c7da7689659f982866f04f2b4422965ebb99e7a0c3653a6dda63e64bd771316f4242e873eaf3997125dbcdfc9758219f28946ad3284f4e636cd36678e363382be7a1a75441d1f5907367b73164bc99ee4e1b287a2e12141144316acd060bb9e00509ca5188c170060b0f1d4069df3e548687e05a2e72dcc9cd1af66f7d115b7ef430eca94914435f90e758f4a198014daf495f8a4e6b0c0b7e108b5e9097e2355db4623f35d763f22f3920bdafaad4a451dca756228f55da5a9c038e218af64b28b27ef4a31f495b007b36986462d5bc0e3432c1d4d39b3a85d5992a5edfffba70141d336d65995694c941420c5d6817c569bb5be0231706c84f8e63ff4f9ec2bce926e6d1b4ccb970691df178ee34eabb8e358be4cb6ed2b12d788e8d9e524136463e22474428fa160e3cf104f6efde8de155e720e715307de43082c387d01385388b814d65c14fe81fc580e550d020b26870d848e85f580ea63c0f0b569f9b892fe0b5c9494c4f4da6a24cb8c011335dd1a34f6f507e9fb7697d3a42382a77d94cc22dc90989c2805985c82327fcf55fff751ba1bafcd38ca26a05ae451efb5058fbdb59acdd2d3d2b263277b8e3428554b62e8690c7f8d6ed288f4da1bf50426f2e8f3c8d01f1dab3d07a9b3fe6066637c90936b95a41f40f9574b9a71751b38199679e4535f091441186cb15f192f3c50294eb61623a41cd6f21726d4c0711bc3c9199ee8769d7467eed05587bcb07117b2e6c3fc1d22baec0cbfff230ca892b61172dd135b2c971964d9dc9b08b5eb5d629dd838f9d9f3d6c16429bfd819a2066bfa0d60fda0bd75c629ac79ddc614670d3632dd9558c0a50fc340e1ec48065c383822b057111144587763c0d82a4f29c3b32f54de4a52c71daea74de1c4bcec157a5a7478853f243949a0de4ab55d12556751a1e9d495a6116d053280841a304a806115e3b3c26af578f8c61e7f80486d6ad437ec5d968c8753c5c75d3cd68e60b082d72b307c761dd183706e0dadcf52a8b8fa584d0ab2741e602d70cd4d9b67d479224d729a5c4a337dbd3347768bd61b623e83a5df67498fe8b29ff4d8e6a3b9062855822069563c34f5854e122524d8496429044c8f10e29b52856b8b3b22c273dfb889b262627323f4fa43850ae8d7aab89a956032d6e0ae563b0d207957365b727e45cdeb305b46814443e6c87a2a420dcda5b28a21946189b9e42c8735a40e4d8a82985e1d5abb1eaf22bd024bfda0e2cdbc6d0a22548ec1c3c2b422e09259e56f05ce4bd9c98f7f47d12ae9556699cdeb7703ef14882917a9d44315b0c3ccf1bf17d7fbdd900da593c60164e74128edc4425df8eb066dc607297fecb17b9c3c979b2f0f1b1318c6cd98c41c745933744c2f94df4957ac48464d88550af56c5c26a067e762e077692f53f12d1812ff1271250318a8b04cb86fab17cc52af494ca183b342a31363797c6b9e8e7045188fe723953de7441f2e84bca186bd4e53c8165c3f7f2f8e8ef7e0ae5850bd060d888c1450654172ec27bdfff8ba86d7e0ebdcd2a4f089e99cb7515504b141aad0031d248441a614616209d8353b488d1af7c3e3f6206c8585aaac1b49e46464694d992c64653ca6db333571faf4b41a9a71876a199cdf7b4ea682ad3c31f3b7c04d55d23b8100a45369bfa011256c68411c22416c4493499060e6d7fc6c0acacd8210944e8f37b1669885893c025d1005406e76370e912e44940cfc2e8c103693aa1d912b3daa2d8838245bbda66958c8bbeb880067d32866ec8a95e0195b35722c9e5e55ae42a97fab0025cf7ab1fc503bb77216e5451621442a516a18efd31be27356c344214a314e90652665ec0248a29864c24cf055a0c69d004608f20cf43a4d347d02630c51a3fd3628b046006922f1644ecdefd4aaada582f6c7b381844a8783914c304aad542ab15a4010b8662e8a4d1c221c2dd749d094562f6bd5691bc579ad8e2a452cc88b1e0a019052894d2585c21ef212ee4c4bba6a5c69d6f596c144af516bfcf13a18c64e70b38fb8a2b819e5ed1578238db82efa76e417ec922dcf0c94fe0877ff667f01a0db892fe38ea56a404576278e89c0c039ac798919a288f3dc628fddca09355ddc0b4aa74a2883b50bcdf0c4808229fb1ae1ffff8c75d889e21122e222bc18ceb629ce1fe24448fe89c2c5944c342fc114b38824464a43766d797c8773a76364a394fc22274d6a8298238111128bf65eec64f3b88195629312ea70356f4c6b95eca7a0627e959567a311e25f8f07fb80d6b6e7c1fc2922b7e4a1a49886153e7d0c264e8e4aaab707510e2c9fff50db1b8bcc8929c901f465009d717c38a6254ca3978518c162d44372f2ec13144c16982e608d67b31724c93581393b29b9cb179f3e6594d3bc74066d75317d4dd3c6654244a961cc1e41565b3e84738a0af49939744f01c073dfd7d28e6f2f00a792192c5507c146166ba8656c8f7317a596c9785666955891eb2551aee309641e23ba019cf7ca1857ff71bff1eb8f05dc08a9548ca7934ed3404c480230d065a012cdef05c8ab20286afb80cd78d7f145beefb3e6a870e8bc468450a0d664bdd3ceab902225aac54fa8c09b248b10b3a4e8728e2d3e89dbf65cb16413c935d24082300743acd5cfaf12a0e253264f33e69cefaa9396b33ab97c6b898e3b0b305e7a5c9282f160e8f91df0791109084524e1e8e1b200e9aa27b1ca3d934619031960095388b248340e643308048f1578c151ef8bbbfc7d0862358fbe15be01497c0cae7848bc471a7ff213a2a273e08afe3e58ba8acbf121b8687b1f17bdfc38bcfbf80a6eba099cba1e1b998ca1570c876d07223246254465d49703a446103cdadda4060dc8965469da0fd189dc7ef569ba59d43fe3f92303c507373e8cbc5284791e436b429d95bee41a9908948eeda4cfc90a8e2b245312c7acc14738e8d88ba2409512087d1444da28c138e564eaaecfa8290421911bdfb8851ec1c1ebcef3ebc383e8e0ffeeeefa07fc55908794ef94de68f27dc0c16dc4461dbf3cfe3debff87354f7ed43c17291944b980e02d49160268e500f43341c0b4d8bbadb834b1f4d1ddb1d763a446181c2759c89a591df0de9a6196c4e7f908b53c65b092e3cef7cc9bbd0a4ae542a58522c63b94a30faf813b07ffa127a939c642f3d8fa814e12136bf482489325b70738ec498680884ca4760c568d8215499ca3a46453286098a955ecc5bbc08d5d143b0a250826616bd3c66331530bc681ecebefc32345e7d0d4f6edd8a4a3e8fc33bb6e32b9ffd2c7ee7737f802597be0b713ecde54b6acdb610371ad8b2f159fc9faf7d1d561ca1eab9980962448e8b38cf420f26df1c09f30776945619882b4217593d7c268942d37983e338ed32a4b9c6039a95ee24881e8a76ceca73306fd1bc6cd7a7a5489eeba198280cd41b50af1f406b743f7a83b41286050c4789a1bb8a699559a0eef71d170d956022f031e328acbcec5db860f56aecdab61d83c51ef4d0bb775c0cf4f70b51b809582310e91154ae877d7bf7e1c0c151c08fc4fc5dfbee2bb1e0a27578f4898df8d6fffe2bdcb6ea7fa0b46001f2255d0a97086169b25f72cdd5b8ef811f21715dcce46d044c763947fb3e491c8a68f915759b5293b08eed0e3b5d45cff298f56118dee579de4db66d97bb1da44d63e6f9dff5ae77496a99be8a54eb5b4996174fb3835112a33756187672684d4f23c718960aa1921831759293719eec53fa290c1c3a9851091afc4d7f19138e858597aec3aa0bd7e2e0531bb167fb08862d0fcb972c96284275228d5c73cfd682269aad40ac2ffa14c59e22a256039e9d43ec5a587cd5958857acc07b2e384f76fa58ec638947339b7a240d9d1c9a9c10256e2f5c8c46b10c9fbe9a182669f6518757b4216159565539d643097087a5e291336e7db141677272f2ce6c0461b9537c69dfe7b6db6e130793f13156b77097d22098aee9aa493bed5d7172b029e3bd020e8e4d6271e668319125675669608f4a9d7aa4da6860cc8fd01ceac7c27517a0b26829962c58006b7000ad38c14f9e7812f3e204a3fbf6a276e410629f451390d46eea27d80819d1868d5ce637b89623baaac94a95de32266c20ca1724ae467d43aef042fa342e8230c4cbbbf7a0e10011755d7f1f9a53d34210ea1a6ddf25b0ab5078c8b2ad3b2c38234ca308aebaa858f74ccf70d4594b2db288fcaf7ffdeb3247cbf45f08e49452be802313e388e854311f12b147c542dd72b0e8bc0bd0181f4d73f30c89c7690092e7a585d668f968440a138502e65fbd1ef94b2e46502a224c2c0cc041edf5bd923473e200adea0c2c3f8f9e4209164b8132479471aab8504c0be55c0701fd21fa394d1fcd660b133b5fc1bcf90b311e034d3ac07e0bbb5f7919175d74a9107466ba01df0f1106a96bb07af52ab144c33091d85cbb1c56174830b86ac4b8bbf5a79c2e518e19aaa923c71c48f3894f7c429a868e071e095328a2eed37c4d1d4271de0a795c7ad38dd8de98c0f4ee57e0cfd410b70284be2f9eb41fc588dc1c9aae8535d7bd17a54bd661b2b7073e0727580ed4a1093cf1ddef609841c0249658991f12491e1cd66d3167245e602262ab1ab6303e3e86ba587a0e8a968bb090c78377df8d3b6ebc090b962cc1a4a5b0ffe07ef1bd2892984c7b6dcf3e34eaad765696060b2583aeb47c5b861b7496b672b7bcf7bdefc597bef8a5340ed525c1350b2c2057c8a311f852e6a3b25c56685b70962fc1fadb6e871787a84fcd88c27e7de415e4821025fa31e5228af386e0f65530c3e49193a6889d7a03af3ef2107aa7c624edcbbaae20b6102601c68e8cc2b35d943d2b2d2762c8929ca362843123d1362246a41d16d8c5186c0578f9c10771eeed9f46aed99442f44aff20dc5c1eafefd9879dbb46c44994189fe3a1b76f4088c528b2eba615346f1551ba1284c092a43befbc53086282ce877442e7e7892091d654c2124c3412060cf368d217a008cc97813042c4a0a467634ac512ae97b03d7d144ba1880407b6bd80a5acd14a98f7f1580020515d2a6b652770631639b0d2262d4b952255c713aee2e1242443352c4f7de06fff16d68aa51862654fa108db7325353d333385bebe7ea9da27d0571b1a1a4424eb488b153398a3f538396344994510ed7f103ef7b9cfc9e840134ea64d8d71b3346c6e6429339ac6ca1691c5ba62ab50c0d2f356a35eab092214635d99f3e7e63d0912d2ec5dd4ace3393a7549cc9a5da978211169feb20042cc6b9aabac9cc9626a849cd489013e136b74322d47ce596c36f08f7ff2657ceacb7f8ac2aa7311e47238343126f5cdf3e60da2afb73cbb075fc5a09168183da734a9c23d5d0ed10461f1f7adb7b07cf7d460ae1cbe06a95ca5e52534b390b80ebcbe0a160c0ca4969d84665813104b05234b90763cf480f83ab4a218a14dec447e9b7aee99d1908555e4ff99c9ca3ff42a686531c996204214d229b6d15f6f62d723ff8a0bce5a8606fda16a3d75981973c9bb720cb93c2d908fc5f4b68f56aa9cd2a48a53e91febdaaf424b8b65ad6cddee14592703f4b2f5ec478a050d2e2bd9b36a76ee3a31216d96f4d0594b8b1ba8b0494e06075979d21b29ec7fe04778e1efbe837244ce482444ce42bcd0496bb4a4264b4a22b27a2d3b41ccef6dfa1c89a47019294ba8632c85964a433c0cf73cf94fff84e9ddafa217899420516492b373595d98ebb9edceb00ed760e4cd224ad77e95bbefbe1b975f7ef9ace4d6a9007d154d94760b9dca72228afe8423cea5bc5c77569913c32ad2b8aa147aea75ec7f6a131efff63de86fb6243c2e55faed5c7e7a3d2723b6064962315369d41ebb19f7c9f74e3af1c88962293b7dfcefee817bf010fa540c2b3cdad8a4d765dbecd371c4dc7ea31dc627145fac50a198d8b265cbacea702ee28e3bee90c1cc9d0d9c2702dd2ec14497e813ad9b82ac5a9fce62d6f2c00e837c3e9d0b1db59ae2d13341c8fcb8d4085b360a7e13fe9617f0d45f7e13bd2d5f72e3144f9255e52d52fcb1b2d276e1c480c7c28cac3e807e496570587220d589c92c950dd88cbcb0ac55ea976c84ac28b3621cdeb4113b962cc1f9b77c08b9660d8a1e3c23d1fccff61052e4d17ca4a1a058537cea8439294e79eeb9e7a46fd04c1bb3879e83054e86002607d19e67ee85afe3998bc931a548692d5afa595ad8c6b46a3e0ae18c8f63e377fe1ebdf569694dd09cd63e97e824a68b5322b62b6968feba450c2c5f819ec54bd1202229d61296b2da7075fd814d5118b19906fd6188e7eefd3ebefe079fc5402b80e7b7a454892bd6d53fe9faf8bb37c6292745143e19c12c45a5a8e238c24e0ffd788a9c1c216195e9e9b6a572323d8576765d8634d87145f1907d218d3d03ad3a3633a9f4daabc8b12f4657b34b708c95bc47675ad25ca665a0ef8585764d2f8fbeb357a17cf63968e58ba26d18bb65b911c3fde4209ae8a9f5a644fcf584118a070ea1b56d1b2a51226d1accd130b7539b9e11cb4e72f85d4a524f064ef8abec06aed7233af410b452b174527de6fc0d9d2b12834512a60c3ed1ef136e02e9e84ab37c54a82cb6cedb0ef209d0172768b27af3b1c7510843895de9dec334460651d6143d724dd6403349253630936a36c2520f4acbce467ec50aa8e161218a1446b088dcb1e089c99c481a98dc1250c486018694c2037ff94dbcf6afff8a81463de55024387ce880c4c72c9af21d0f403859385952ce6a6c61b4f7d2cb2e95714c7aa6235fddf2f93a47af6b8fcd66a06e2d15aa634cbb44981945ce9c89422e0fcbf7d11ff9281c398497beff030cfb3e72449bc8ffa3dc47efbc9528f8d207c2d03f5b1152714860bd56e5ec65f08707d11c1ac2f22b2f872f8a3a3d863bbd40b129b5bf522f0f1f4a740895fc40e863c73df760f3b7fe0aa556936933d46a557885d402b38e56dc9dd13efaaec0682f9b8774858ad9fec0ba2f12877fc9219ddf9f2a2459ab815e2c3dee021344070ee09b9fbf13475eda06afe94b8508a18d700997402ae595aeb8645480619c3881e538a8aa189515cba53eb8562a62c1f917c2a9f48af28fe967807d2bac0376c438b0747d31cb9b627608c4e86ffa987e612bf63dfa38061a0dfce0eebb258105460a8ed6249cb04dfbb4c32c8cff68b354ef7a2a61193c90293716570b924ee261652702451f8249213157591ce163c7430fa27f66068eb6b6322651145b596b7418319645e45ac8c3816840460d3c4752b2f979c3185e738e24a4f8bbde9e1206cf598ec9a931f44416929099c554e9a7623c41c06a47cb41404e12630070ab35ecf8ce77e154abc2b5d32507d3941e6245ce6a3a9db34dfbb439c59c71a27b55e47de63c76a680096f64f0b292a2baac505a018528c17018e1c0c64d78e98187500e5a284ab4372de896aaf7acbe3860ab1e7d09fa3ae4122a6f6e1ec6d5a406c0c1baebae85d5d783960d84ae8d86a530efdc5508581bccc270d74b6bcad85a478eb1dc9413d91c2b223bad76acb80efa9b0decbcff7e9ce77858dc6a611e9b67a380d58ee62d69c2bce1891302d2bb6e3c20460f30e8ac2f6e3b7ed971b4cccc21349a489d3a83b63c5f94bf5a062bdd889335e3482b4162a1546de0b5efff3336fdf95fa0c26a4bcb954e5d569288314081c3946b92a045a4319f934428d832132bed8f0c23114ff56209a5e5cb10bb790987d0148e5c170367af442b5790381ba3ca149db4daa82ff28e1202f4ba368af465a85b98a78ab3e2f030c0f2991a2e698558a71456d0b10d38ffd80c232503964a663d39e3b4c51711adfb19f5bfcd61999a5d990b0fed70d6e33334813ac5d9f17646c2dd1dc7e86db4f0e43df760db3ffc3d7a6bd534e42efd78694092d68e4c7a1022a725a1321a3d0eb2369d94e09e979748716ee142f8e51ee939a1735a6fd590d8160216ee51f1efa90a21db6071c2040b2da5574ece275c9395a8f21ef28c2a477cb970958b5cb120952f07a310355a7b6cd54eeff87addf37846884230fbe1492012400ae48c9ba028d32340d898aa87767612c695651f258dad1cdd2c2048a048623ffbe1277e8c17ffe1ffa23f8c90670e26abd762e04fd6245c4501efc2f79b527fecda318a22da98fab5d24a9728914ce3d0396b50b573b0dc3cce5db50647c64631796014cd62010bcebf00537bf765a4a4324b11cf35b25f9ebc2b159b623d1b0a4d1642ae8ed0ef47d257e9b939941c07bbec1ca6c41c17cbacc2e3e628257e633ae5d0a143edf14cf2e49f8c20e63c79e6dbd3b2204ffeb248cf245ad7392dd947b668f5748ac3601460dbfd3fc477fff44fd1e7d31ff0e1da8994815274993909c6af6c362d95cb691781d412a7addf0472459d31b4a17998b7e63c29b4708b2cc906962c5a8a726f0535dbc5c20b2f845f2aa229c3095273385ba17433cb8b89308a5f0e45705d4ce77298f60aa873d2044794641dc0d47915372da52537eb0d74da93f1cc0108442647d79af12ebdebcdf14c66c4b853dfe897544d9a8ba12fa022282795e17d2a42ebc51770f891c7d0ef0728c6162cd60847148911123b3ada87cf5e4bfa312b57e09a0f7e08856201bd1ce2a36b8529de72394c167258f19eab39e50091ed62de8285e91a93044bce5a06944b70e7cfc392abaec2543e27836e6470b454cd3bb31b4ee907b1187dd52aecef19c4debe7e1ce9edc578b98c23e512c68a258c958a6272b3a739357632fdcbca4ea9ee3c8946d49381e79e7b4ef2ef26314c9d6112c224ee5c01cbb410e7e8e25c95c00d03ec79f105dc73e77fc760ad865ee6385c1a0fa1a45da5fe4491f8cc6364712ccfc56537dd80febe3e3c7def3fc2a27c7759db95c0763dd499145bb512d6598b11140af04ae9881259038d82421e2bd7ac819a98c4c08d90d689bd8f3c827ece46a66f2391d0b492537afd2d1b75c7c6ab070f638feda2164618f658fb9c0ee8a1d93cdd680af7d4a5e196d681f85e3369e4a13b4fb8a75237ac91cd6943dc3d741275c52315bd9e5aaa89d09e48640cecec248cf498645323081e7b38a208cf3ffc30beffe77f894a14a2c16b38a9f5645925419615d4916700853d29bc371a169e8df96b56cb2409564548dc2a4a73e7f5244638d08795d75c8346a50f6ce359b9948f1e4c9d49ea08c7e26f0077780843038358b262391ef1eb38b4e919f4347d696a6dcf54913a0208a71c8e140e79161ac552aa37bcb4489ce28d35d17438a5973eddc2b40d1ed6a5badd52c2eea9d40df30dad293d5c598f3f6f874eb82333fd6222bf93a33a41eabab28f2356a2c731aebc623dae3877357a791efa454d1f718ba17d172a08f1c2c627f0d3a736a2b6e755c9a7f88e852b6ebc09b9858be11f1e45d35288282e423a7c09660a799cfbeeab110f0f0b919d5c5a7a1a45bee4e6d9fb1eb38c95eb2da495ff3d4343b8e4976fc563cd16c67eba1d3d41807c14c87423cb6277998daae36292c9b452092dcf4293c6b9d40853dc674f8295c0be9d36c60293b66422e70ec69e9028dbb66d2382f9b469218a6e32628f3c0beb4c24b32d400fc83123c1a678eb044d8cf6226d07215bd27a2ac8f5f5a126bd8219b169f5f0395ccd16621560cdf2e598daf40c5e7aea2984c502aefcc8c780722fbcde96b4e8555b2d94a9078a25040b86913be75c4c711eb19b930a79865a18130be2206db9604b43a687641a7914a3da3f0f17fedaafa3b6e7151cdcbc05535b5e4032534519117cd868e44a68d9095a0865680f459c7823129649a540a6e09b4ae17e2b4d0d8f50dbb715bef506a2c4c3c3c323ba0f854084bff0c20bb3441581c7301acc1186b4d0ccc73b9d4a022c711c841c79982f62265f44b554c6849bc3eb6120af839642737010133d1554d65e848385223ef899db8165cb91e40bc80f0de323b7df869e0bd762aaa707e3790f0b2fbf1ccd4a2fe25c5ea2bda59e9ef6f53a9d63de1f83ada363e398713d34fb06d17ff1a5b8ea577f15bf74fbef2358b008136e01b542091c3d5acfd1da3236d66c1457b3a7535c92b52db653c3a76512eb05ebe022ffcd0720777b36af7616bb71c8c912c632ba8ef5d384f4a01e8d448eb50a3c078da1217ce0f76fc7eaebdf8786e3a0c59857b180b36ffa457ceccfbe8e5fbaf3bf6262f1021457ad44ab90176f9edc512e97a43f84ad0ce94012761b07f08326a6a72751abcda4f977865a5c0f0dcbc574a907d5b396a277c3bbf15a5f2f0e552ad8af7cd43c4e5fca1e71a530c3d6956cff4bcb6527314e0427145fdaff705d7726499276089fd38038fc86d5f3048d2c728a7e6aa989e053218aca884a02eb8d60e66108f2a0010e7cf6235cbcf6223473d983d29898a26544310460f17bde8dff72f9e5f897e79f17654ff1582ca57e8c6423c531b410b1e1350c313139d17686a5e09c62584c6e8083a846eb75fcd5230fa3971b2451a8794e9aafe1bda933f3e09b131245c7b538c5947a45238837c5e9dc1ff8c00764502617cf5a2c5d08a11febc4f77a521ee57567b6523ff54173946d3cb8463f37abdb262151962e3b0baee5e1e0d4247a7bcb2832ac41654c04efd92dbaa131382889ac81858b511ddd2fe1f7f9431cad5894fef65a234d3548b481ba8433f9194d10a791d7a65e60678085f18909ecdafd8ab4cbd53939299f97908e588fa93f34a9b2d606ad2be71251a745146397f362efe790368dc8fbeebb4f38862371d9da6d2297c8d4833f3b47826819de0de26ca6643782e8f568b1d810645631fafa7e2c9c3f0f179ebf06ae8a114f4fe20bfff93f49ea78fd6ffc069a1c2c2a43126c0c0e0d8a633b3535297a23b51ed94399ea939c9d6b5b926ca1e3d0047ecefae13ffee33f4e871470ed8522aa6c82e2efd2d8d7646249587ee48d12e394143d9140651f45d10f354274589e7d8d1cd84cb9af2d2ef3e90e1a3487b1f099c4a28ee07bee502da6741edfcf3eeb06665e9fd7c9151c2c5abe10e54a0fa66726e15a099e7b76a384ded75c74119c425ec40f953bf505cdd4f1f123981a9f967c89a59cd40995265717567c343ccd89ab5114e0c8f8385e7e65b7b47dd3619468b47e94ba8d6a6ce37b8985f59d7992a396e59bc0298685226342f8c43ab36b8b4f1765e3e9673ef399b6054622699145a792e17e2dbabaa5844d733932a66074165768ee91efa58398bbd913476d6c620acf6edf8a7dbb5ec1c53f7f2d162f390bd37cb841a38166b32e9dcb7a881c7d8974766436bd950e24bdf61c4339598a2151d8f4ec26fcbf7fbe4f08243df9592094b71ec7f1241c2146f7a71a9d4085ce15033ba1e6edf27c90636a89f58423d688dd7aebadc2055a8f68049238d229552cb6758b1e30dd5e64c7a309bb19075aa7b445601aaa4d8f4f14aa5393787dcfab88ea2d34fc165835409ee3f5f45458d3dfd27362cc71ea3c17f523c7f2fee0073fc01cf01c808f3ffdf4d367fc395d6f24f64516dda009a31b5089283e7ef6924b2e9174b1ce4e6a44f3e629aea4da30cbbbf073128a9d5d7a2a452771ba718a26a610224e4d67ad879a6188c9562043d8b4df4182704e99760ecd59317afdd2f39e3d2589831868f26b8eed027c1ee1c7dfac07a7bd114e99c5314992b4094360889e85157c75dbe5e6c01d332ea69f15dc933d3a70ae91885aec11897c753e4b8bbf13e2644f4ad5e9036da69b83e1786d2a70ceb6e4735a480c2d72b54eec30361888be3f2bd81e99ab13eb74e1749a8684631cc7798611733d5182bae5d9679f955d467146d06281a07591e941f3bd2e63add56a6d4341c6757498d01a99e6bff535cc981b7fc741d6e6b17ae7d3a0a08f4522702a0623109a1866f0b48320932753f47026e04c7407ff502925430e74b11e771f2d328e5fe7a30639ca5cef3a4d0cbd1bf5934735c41d66b0ae35ee846e29827636d3109d661094a11f0ebae6906a12c2d4275de37229671dc31d3f0b8f3e9721079ee78945a6c50d6f9873f11f7df4515198ec9d6768441385a2478fd1352b5ee2536c473391d92d3540a2528c31dd600e07d20e68b7f3654f4365cceaa1b79218678c280b172e1c191d1ddd10c7f1639665b52d327de32ce4a6a8e0d01c029f4fcf61a19ca2673a969d607558619dd0f9b9def1f481f4847096c97234890c22cd9eb0a7a3117328f0a6ebbaf7d3515eba74e908cf495df356c36913850b5fb060c14ba3a3a3eb5908ae94bad9719ca2362db593a511c2ddca8718f0fdba75ebb076ed5a99e2aa4b92ac532cdee3ae26e1893c1281a9ea4e91a69f42a11f3bd8258dd0e68a65cb968d18a125bc1df0c66af54fc18f391168a2b1cf9e7ec4fcf9f3db7e0d9148878f4e1b43232647d18fa092e688768a2643ec9cecd24f4a3cbd19d6d55ba153ba8e0631e7501eef605d8fcc1d4e488cf153734598cd5d7e8a55986f9b9e381578b39e99a7e75032d44f6caec9123d696fb301da2233a7b86ae8b4caf4ab53996ba7700ed049a6356f24b7f176c05bf5204393485d09a41dc6d8b0e04c65acfb624cee300bcce720c21b4a32bdddf0763c5d7216811cc7691348fb15f671c65369aeea78e45f354912218465596c03fc65cbb2c47afa5984ff0f0191c58f624db9370000000049454e44ae426082",
["Stinger"]="89504e470d0a1a0a0000000d4948445200000019000000190806000000c4e985630000068649444154789c8d950f6c55d51dc7bfe79c7bdf9ffee3bd3e5a4a0b6e8fd40a6463b1e20c014aa1133585317066c960c99625cbc688919a0cc7c0fdc1c9e2d8e63233132341234ae64c1c50d755d096ceb9524bfd83583bfadab442ffbefff7be77efbbf7fc59ee83115dc9d6939c93dc73effd7df2fdfd250fecda05d77531357185d52dae15c31f0edd5f5d53fb8af005a7474646beb5a3b5f5ccb9b36759d3c626e1ba3682413f5cee806800633afacef7e37fad9e9e1e50b81c7005ecbc4575ca90cd66bf78db8ae5d8dbd656555b57f7a793a74eddb9be7983e8ececd4749f0f524a4829402985655998cfa28c2b688aa0bca45430c610a95ad87569f02364f239d5b67f5f38bca8aae3c49f5f5ed972ef66ded5ddcd2401349f0fbce040a7da3c2120d028c5a2aa6aa994427d7dfd3947f09ef72ebecf6a6a6bdd43871f8f2c5df6f9cef6bfbed6b8e9ee16d1d5738e39ae53fc99313a3f88771042a0eb1a464747350fe4baee3f4dd3c43b03fde4f62faf16fb0eec5fc2fcbee367babb6a9a9a9ac4dbff789b7a6e1342ce0fe2c99750f8f4e7b9ac91cda4d22858367adfe963f7deb7993ff470db0a57889707873e2e5fb3769decededa34acd13c219c009a048f1597a014d2753e7125333c81ba6363e3686cb63e3da37767d937ffbbbdf597f7924f66a2010f0af5bb75ef6f7f793f92901a08a27a09452842a98a6f99e914aa6dcbc8d6cce5243b111c43319ed7bbb7fc8b7edf87acbc9f6f6a35467de771e8478def8ef55f4d0f57b6d7c6cf4c60b06a2e2f1045dde706b4ef2fc59239378c0571192f1b4cdc62713f0074ab51f3d7a9053869daf9c3871e5c8134f3cf28b438f6b4d1b3672e1b808e8bea21dae0414bd96146f79754215e0edeb4a60e673d4536364527ff7e2220985992f603699c1643c014999f660dbc3a2a979d3bedd7b1e7cacb97913efeeeed6827e3f8414451b4a48304a41c935293772f03f20c7711428f1322c9648ce42b8056a181924137124d249c4934904cb4ae9be0307e43df7b5fea4bdbd7d774bf346fee61b6f32bfa60352161589820325c46721375cc658b15efc7eff07393367170a16c9e74d95b34d145ca7b833b93ca9a85c487e7ae8317ce14bab7e73f2f4a9ad4d1b9a44575797d6db7b9e71cea1310d3ad36e0ea1942aaf6e0cc398347366cc30b3609a52b66dc3347348e772481926924696e82525eac7071ff5d5ddb2f45447e7dfb6ae59b796a7524945190317bc68aff18e3be642bc66e9f3f9b44824226ccb7edd716c2f70d2b6f3486733c8176cd82e07f3073c188936d4e3c9a7fe80e8adf5c79f3976744fceb2d60cc762015dd3e1701703172ecc85048341d8b6ad28d5bc66d9974d270029a8673c6d64114fa4902b387014c0a13072f5131a5dd1a00efef250f9e123bf7e72e33d5f796bfcea95875cc9313030c0eebcebaeb910af5d104224a30c33d3135de964c212ae4325e74a708e44228d9c5540229d050b94027a00ef7ef431290b87b1fbfb3f105bbeb6035cc9554cd7110a8595920a5a369bfd0cc40b3a21a4189782999b3553a9cbca715749c29463bb44d73972968360502191c922120ec3b23966337912988eb389991910465112080092831132578967dc0345a351dab0fc3629391fb20c133e429565dae0ae8061e4613b05589c7b230191aa6a684c875726972e7e082b5f8831a621954a5121046e3a10bcfe659a26f5ba8e74d5555e1028a33e65388e172f98460676a8028428185e641c0bf5cba2eaf5bf9cd43ee8bb9008054b9ff1e68d524af4f7f7cf8578002fc3bc7af1dabf5264897747282154008e5d80ebd828d8791070f868096a97d6a9b1d8b038fefc739a994e3db27ddbd64f5eebe8a05fddb6a5587373dce5c9aba8a820131313726a6a3a521e5ad052b7e416b88ea05200dcb1e1354e3f25585c5989da8595323638c87ff5b39f6bf1c9c93fdebf7dfbb3a74f9fa6ad5b5aa52b24fafafa6eeeaeeb452a14c1ed9f8b2e0b9784426ac698249a4f43893f80e8923a446b6b210ab67cf5a597c81b1d9d7a6a7af6f0f62dadfb5f3cfe02ddb973a7949480115634f6ff863429af0ca3b27a1182e1082a2bc32a120ea97079991a1d1ac48bcf1d63b1c14ba3015d3fb277cf9ea77fffdbdf91ea9a1a25d9b5e4e1dc9d178419e90c4afd1aca4b83dec424ff1a1f2799445c9ee968a7b313579f5ebb7af5de9ac5d585e78f1d650b42e5b2e5eecdca719ce238d734061080343636de2cbba8524a3a5c36942e089d2f5b50112ab81c96999b12ae33042989e4ee0b15a565cf5e7cff5db262e54a369b885f6b569f5adeb48d0d0fe3dfa2b2921c896a58c90000000049454e44ae426082",
["Micro-Converter"]="89504e470d0a1a0a0000000d494844520000007d0000007d08060000008f806c250000457749444154789cedbd67905ed77926f89c73c3973a37d0ddc88124408000988318c52451144599946ccbf2966dcd8c25ed68b66a776a6bbd9a5ffbc335aada3f2e8f3d35553b2b5b5a7bd76124d9e6485460b0485122cd1c01221060233680cedd5fbae1dcade7bdf77c7dfbeb08065b012feb63a3fb4bf79ef7bce979c3012ed245ba4817e9225da48b74912ed245ba4817e9225da48bf4f3420a3fe774c30d37fc8b7efff3cf3f8f5f36d2ffd2177091fef9e922d37f05e91791e93b007c1bc03480a4ed319d3dc7d75ca45f12a6ef01f01c808701742ef27c67f6dcc18b9be09783e994dea701f45ec07bec2678f5a206f8c564fad72e90e1792ae534c0f4affa06f84562fa3ded7f5089816b02f8a60e2709a010c9df1623a3ccaa4d804ae61ebf8cf4731fa7df7de71d300aa8ced685054a2968b2376aa2a022aceb7061e206261b099a8983581560a09124064a6928c7456802241a70e040850a4992407b7c4d2c8c4dd25598007093e3140e3986d210c91f1b718cfc36d23a95135e87257ede2f124ee0e2e79cc8f079bf8711944ae0391a6b3a8ab8e5ca0df055036f1e3a849920c2e4cc3802e32388c9e532c2d887721cc44984442918c7934dd14404cff7a082181a86dfd3ab13fc7f89519f8f131c528982d1e9c6d1b96bf8e762f687493ff74ccf2f2ba5d2f13ca838801b07d83a348807eeba129dce186edd1ba3d6a862b601bcfad63086cf1b1c1fa9a21a75a31916e1f81a2180baaf11382e22a780386ca2d3d17045b229cffada24899f4ba06f0f94f3a6a80032befd9a7e4199fd0bc3f405149b9606d87ec956ac5bb706e5a88a819e21ec7ffd59f4941c0c5cd387a633889fbe348c77dead62368c10fb250c4f4e63e755b760edce3de8df74094e9f388d27fefa6fe09087990e4f92a417889f374a7f1f48beaa93e4107ec9e8e79ee92ad19899991127cbd58e085f02073180effdf867d8d217e39e9bb6a03cd889cb77359377df7c5e15932ac2a48afbaef2915cb9063553c21b47a73012adc5f9c22c464f1fc6a9e92a3a3b7a412b6062aa6d0d57e49dce204a1a119dbd3b017d3b8037b3cbd9914511f7b6e10433001e03f055003ff79be4e7de91bbe79e7b303b3bfb6d630c9980442b349304f5a283a2aa629b338d3b2eefc3973f7f07de7dfd3154cc38bca4910a6ee6b1c7282270873096f4e285530d9c8e7a30e1f4a31995503d3f8963078e20091d78da8749e8c0cd73dde8e07d01c0ef00f84416fe2d457c6d7e93bc6ffad574e442435d7e8f4682482508e162bae0e013fff357303a721cb57f7a063f3bf8226e7deb8db03baa795a186db2ed6c803882ef69203a8d3e4ce0ae4d7d188fa670e4ec38ce354b182b163112cf22420549923a79c86d189d0836f0f7abbcdcde0c40fa4019ff2b17a7d7eaf53d71147525f4a6a111fa2eeefedc6fa0ffca3db8e4ee7bd15cb30193ba033f7971bf1beb5262949ee7f12bbade490847d55088c6d0139fc27a730ad7f5d7f09175217675cfe0e69d9d28c7a370e309d112a95397525ee623a5d17034663c17e34517a3451f53be8f061d43a5db19bf4325f2f8b64a30ad92057982257305d9b69df7ddffac92febef3d989163b689499670775a2533ba8cc72767007609e76b86289834873c115365cbd07134a2134313a366dc391175d1c1881ba75ef007c4da0a6d192540507c46b18db6b073004739481eb84283955f4ae2ba112d450bebc847746639c189f42136524ba84981b28e6e2a70c0d3286cf141d5cf9897b70c9653b3176e0285ef8ee0fd0dda8512b5829ea55467f43039727c6088ae8b8ae6cc630038ff85a95a0134accd69d89c24d5c079aaf3c5d77c30def4b3217330f1fb67adf912548e6c1a79a48c91c3276e732eaf06b7114f56ac6d90a683a1ad3be8b6667050d95208a0daebae1261cf8eeb7717c6c06cfbcfa2e3e795d4198ac5adf335f5eb42c7a00471e0d14540dfbb6f6e39a1baec3d15107df7dea35bc75741c8dd8c0f13ac080cd6a8e506bdcf46b0f60cb6d37426f5e07af50c2e63dfb103ac0febf7b0485300662c6fd421fe1ff94d6e287d41283d8d1480a3e9228861b84708901a4a1686fe6207ee6c362c4bc35f8903fff6b5051afd1912c1c556fc6f0ec77334f1d2ef2fe7bace3166aa0ea011f79e853a8970a689a188e52989e9e4623d2980d8a38766a0611f7b132a9d4ad144e2b03c7d5d8b8612d2eddb10e1fbd750ffeedbf7a00d75cd12f800f42aafab9cd133806fd7b77406d1a42a358c48caf511feac4f59f7900837b76a2e9398833c42ed1047cd2470331664b1e464b2ecebac07851a3517410705df8da7453dd6fd740e51e1f06833e4c49a76abe9f8b4566d3e645ca45429e248067a2343e4e55e2623b9d69d42e8146b442c3d5d875fdb5b8f4da6b51a55f161bf8618cf3a74ec2571a8ef6e0172aad65cad4a7a069cbd9c6286ae2dcc83002bf179d43c0e53b37e10b9fff24ea7ff65dbc75741281f120b2ab21e15dd3771170c39910491c23e0f70ef4e0fa07efc7b7deda8f350af0ac4de6756a17938ec2b59fba0f377fea13287777a27a7e0c6ffcf009fcec91ff0e150205235758fce792f60f53d27903c5288961a8deb4c6da3d9763f3c7ee4069df65a8f95e866e2f9a50d993493f5c95daf2d075b0fef2cbe177752288b95bb42457a646cea11807d071159d150749dc444c004719a815445d27069e9340c7354c9c3a8099d1234034854bb6ae15a46f6b3fe09b696813c0112cdf81f20b294a1819248d4010424af8ba6baf46df9edd628284e10ab251c77c17fb1e7a1057fce66751ddba09a73a2b686edd849d9fbe1fa3e5a2bcc63a6d7162ee5726d9a14c02fbf84562fa8e4c5d09566d3c17d58e12eef9fd2fe0fe7ff765fcd67ff8df70ed7df78a6364d521a53a7b9f6578ea073864b8c6b89f60e08a1d686a264c94481917fde5a79e44a1398d2b3657b07d5d01ae80ad5cc004067cac4009cd4408d39cc0d4b9630866c75070435cb56b03f6ee5887ae5202d733682246a0149c4211268ae1074d1c7ef55544b53a422854cb05acddb553ecbe90a239d0e8ddbb0bfb3e753fcc603f465da05a2e62aae8235c3f8087bff23fca6ba88e9820d28e53cc65ff967abcefd4b0fe30a55cbe403ba829e08afbef012edb8291928f5a5f0f76df7307a66903e73babdfc8339c0c6baa08b39ec167fffdff8468a81f814ae85a49a204b335949a0df425b3b8728b87bddb8a28b9110aae0b45a7a9cd135e8c12a3c0e8c0554d84b551cc8e9c0082590c0d74e0969bf6e2d24bd721421541c9c5dd0f3d88c4d570e308dd4184a3fff402500f1199044dcfc5fa1d9722c99c332a19fa2197dd7133e24d6bd07009f1c63071206662baa0b1eda66b618a2e62134b5228c949f632a9dd7c6af83d6d00fd01d7a8d987a067b4e3b504987614aebcef1e4c950b982db8a87a2eca5b36a05af4e62463cee3158647a21e81c9b2834f7ee95fa3f78a9d98759931a73a8ee03403b8f55954e2697cf2f65dd8b11ee82dcfa0e447703d070e336854b52bf03d617a15062e62b8a689eaf953c0ec24ed0a366d588b6d1b7b30b4b6138103746f588f98b7174508c72671fc8557109e1f831b25c2c8fe4deb651333c463b84729de72ed95a2c2551860eadd9378e5f1a750a469703c449502aebefb2ed47c5f4c98a6d4dbeb22bca056ccedbfa7ca2077a5387cfbf6edf2f3d8b163126f2749f209ad75896a3b8e8980a72a9cff765d573250ad7f7b0ea6e1e1817ff3fbe8d8b209a39e23af0f1d8366b980c1cbb7217ef9208c3120ef99ab3651248c8d7c07930560d7a7ee47ff2dd761daf7180d218cea22694ed0c4ccc8307c7306433dbdd832a850c12c5412022a96b89ea954473b50c6c875d9ec98c965c9986113c7120aca283466c6313d7a125dbd03e8edebc1cd575d8e378f8f4231ccaa88f2828a0c2ada432106c60f1ec1a62d5b30151bf4ac5d03fa30d40633718ca11d97a177702da61383354182e79f781ac387dfc1bd575c8968a81791e761cf7df7e29927fe1103d548c238891308052b172ec3bd0812a5846108edba620a22debfe7c9ba514b4551447e3cacb5bed3719cdbfbfafadeb43c598cbf2b7aef478f1eb5498616eecc2f135b6d0c3c8fcc888561bc30f9500211c6204c1c04251fbb6eba11e32691858d82000ea5c1d3b8eae61bf1caeb87452af9fa46cc3bd4683ac08c6370d3839fc2ee873e896647094e35846a34d19caec2e162d4eb88aae7f16f3e7f2f367bc751f4ebf0143d6a83c4e88cc9a9ebaeb2df8de1df4c5a3841c69b240b23594cc19f213cdd40c9650626808730e9f01ac9ba35a56473479fa30b29d3b9e9268f9fc4eeb5eb31f9ca1b88366d41df96f5e84b140a26411c4528948bb8ed861bd0530f5009353a26ab78fdef1e8113c678e5db7f8f3bffd56f234c80be75eb71ef5d77e38d477f08cf7150a9748861ebeaedc3d0e0200a4e0105c7c56cbd8677df1dc6997323b29179fd511441d3dcb8aefc9b5a328ee3a7c7c6c66eefe9e979937f5f8cd40a92bec718f3b4d67a416d1a996425db6e0092e338e9ae14f4ccc5a7fe97af60cb1db762d47750731cd466aa58d3db09376e6276ff61fcb7fff5ff40672d145c3d721c5185cd928b8ffec643b8eefebbd128b8086283eac8045e7cf165f46fdb8c62b184f0fc79246f3d91fcdee6b3e37b8aa7fa0b7a024e5c4d196ae818114a4ba5978ca6bda48427c27c4a3e71793e9fa4ead358255f84f1bb31b0fd0a04aa2379f7d4ac7aecc0d8fe67936dbbccceeb54dfd5fb50880d4e3df203f4cc36e02a0f89eba2a60c7a3acad8542aa3a814269b35381d150c6edb9e4a65bd8ea973a3f01c173d6bfa5055c04c6d16bbb65d8a9e4251547e21cbd55392639a8c3811a1e27a8a20c5066393e33870e0009efde9cf7076e42c12c422745c77329e3f9552134aa99b7a7b7b0f8d8d8d5d90a4b7aa4ff9a1beefb776178917f3e94f7f1af57a1d1b366cc0c8c808ce9d3b97a96a8dbd7bf7a263fd10fc4bb761b65ac7505cc0b9c951549204039e0fa563f4557af0b1bbee46676050eeed45efd05a5cba6f1fe2ce32a6dc58502c556da27afa3c8e3efb127efaa31fe137fefdbf832268529b4031a9aa9213f9a2ca5405c62d648858089dd425bf46454e49673184e6be544a366992d0de733328d9104ce828daf5a489309ac689832fc1a9ac5549500995a96d28151d35d90c44a5d7cf9e87aad5b17368233e72d575a8944a487c4a5f0cadc8ac104112a158aea0e41691448968b3704b2070b06819f1d86378be0fc50882485d92fa2c0545bc5809938d89e19b02822040a150c0bad27aac5dbb16b7dd7c2b9acd269e78f2313cfef8e3f299e48948bfd6e4d99231bfbb9aea53ee1e7e29771b1f5ff9ca57e40bb66ddb265fc60dc1dd58ad56e575a552095d5d5dd0050f4da5d16c18245188ad917c5d5298a8ab88796ce3e0aa071f1290c6384abc6dde683c3383be4a515037e5147078bc81370fbe8b8d5e41d4a7694ea12b3c875baedd89aef844474fdf46943b4be2085547cfa039751a716d189edb14b52dd21dcfd9722d126fa08cdb52f3b4d3b4fd603e1d0d51f9cde6285c1325ebd7f4741d0815dc3844b9dec4c157dec0dac8e0da2bf761ed40bf989b2021baa78481262ea01e05a894cb88239668b13e4fa3e015c5b1e426a39de6e6888286fce41374fe42c783f60c4cd3206c34e129200e4351e9dc305c7797588197aefbfdf7df8ff3e7cfe3d5575f9d57c3a7b5be7f6c6c6cc762790d77b5d5a7647cb95cc697bef425ecdebd5b7614771e995dabd5502c16d1d7d7d7b2e7fcf2b367cee2d4a953b2093a4a9d18181ce07b5438db90c4836c18eda019463046a350f484e90809a6d6e1349b189b98c21b8f3d89cda50a26bb7b802080760354e259f4b91dc9ba812daaa3c303bc82c422950d03f08b254c1c1f014c9d772faadb711d6136492488b1beb8c4a9fa97da3793c2c48abe05a37ce5a299544d57b15f15b8291a35788d1a5effe94f71e3c0069c3c79127dfdfda24d188598c420a8cea6ce6ca2d0d43ece8d8e21a683168458dbd727cfcdccccc0f10af08a1e0e1ddd8fc3ef1c41add680f64af03b3b65ed3c034c4d8cb394539c5b1690940b455cb26d3b2ebf7c2706d70ec8e7f0ba69a20f1f3e8ca9a92959ff8c9644f896633ac19296dde6aebae4924b50a9546403509d93d9efbefb2e262727d1d3d3234c27895d711c3cf74fcf11841620c57114b66edd2aefa75ab2f6479ca938812ef8a226abd3b372236b06fb717e7c0c6f1f3a2289099850c29e467506954e2df6af5228aa8e8e4ea090a1d4fce115e1f5ae477cca43ac143c32d72273e27f686849b792f9f6ef0e332322e96202324749993871b5895d13a25b25980c9aa8b030b3dec0e8d973f8d90b2fe0d4e82854b18833d52adc6201f589f3229961a4e0164b885c059761e6c424bc201394d848baa7d8dd89d00f11967c04e5120a7e09060e1034a1c3069a3a4dd2c073c4090ee326de3a7210070ebe8d4fdcf331f4f7f6ca3a767777cbdabef1c61bed3cb478fea10bf2def9a15c8075ebd661d7ae5df29376fce0c1833874e850cb9654a76770e2dd61515f8a10ab3288e99587043e3482b089a3c3ef6648999118de812bf0267912294a97964d424bacdf3d2abb9cc402c6eacc0caa4caeccd6d0dfdd898a7684f1696ccb2fa5ddf660a226b453902880524b86b7e04caa719daa7346109a0ea8e2a6a454f363e804a5397882a3ca38499cf8e5e99a812a96e1041e54a3817292606a720c6feeafe39de3c3b8eeeebbb1f5d68fa0e929c9293cf6c3efbfbee5d2cb766fdabedd8ddd047ea3899f7df32f516986b2b189ea510bac5d7729264a80db5d4277770fb60c6d4261a28afff8bfff071411e19ebbeec47537df2ce0cdccf824c64f9fc504fd890478edf5d770fbadb7c96dd1c6efdbb70fc3c3c3ac32cab36f51695f91e95435f2501a6bd6ac1189a794d38e508d4fcd4c0b2c998491d8aa10069d83fdd87ed51e0c6dda8c99733378edf997a09b012a6e19810ed1a487ee9751700b706a35200c003a3aac472f77c2f38b28157c0c1f781b7ebd81607a16d56a0d332173e5118a2a4609118a894141eb040e4597de7708c5c09b36d0498117fe5d140577237d86c4d0c0a619b8248143fbae339f220692c881562c993668249eaeb9dd6814d7e2ed915954d65d8a91e367518a29bd3182c68c246c5e78eb353cf0b95f43d2df834658479f13ed4c2a5daedaba055abb088e1dc78113273050652edf11c1a8bb1a83d7efc5ee873f8db39aa1af032730f8e9a3ff2fca09508083e71eff319e7dec1f53edc97a0056036b8d6baebc0a674e9d401c05f00abef8519b376f1681a430e6ec3a79b4a0496429a6b7901d7aee54b7c552519c33aa7baa75da8ff363a338767c586ad16983a83a033a40c78fe199375ea6bcc2312ebc50a1a75440b15284db5bc4d5f7de8df2653bc5ee39e39378e2fbdf47ad11e2ee071f40a96f2d2a6e01fef8347ef00fff8052ad81a2e3a54d071d056c5c3788b2cb3c7804df4990d0feba5cc82c656b2224623e622974a41e9760329370952174c4e5e51d34e5093d7a71ed897f43528174c89c52325e2da9aadf035dee46ffda7578e44fff0b3a636a812c83174538726c18af1d3d8c8135d7c0709d76ed2ad46b754c147cd155411c08d8e2e844cc471a3584f86f7ff3d7f8b7f77f0c4e5f1792b081436f1cc08fbffb3dac350ada44a26dc4c7c82e5a9ccec4607474141bd76fc0fe03fbb1efaaabc44c7674748879a5d6b54054e6c9772d10e425984e952094863709060606d0dbdb2bd2cd1c367fcecccc8a740b6eecd2454d2fb0ecfae808804a68506e86282621ead5198c4d8ee1d8899398d20685bd97c1bd7a17baaeb9024f9d3986cd9fba17e5db6f4074d5a588b60ee085575f866a84c2844027088a2e765ebf0f8343032812c428f8347588921046243add74fc7e3e986655da1795cfdbe4e239d97fadfb62d8a4534d90aa758a12a59e3f13c48ea7eae55ebc3a7c0e5d952e8c1d1f861b36a1a3109ef2404beb29073a8870faad832805b17c3e419c5257378c72e0c506e327473240488959a34d4790a0d48c70fcc9273178fa3ccc8b6fe2c5bffc1bf44609fc28161bee2ab7b5fe143e41e01c0767cf9e452368e2c041c2ef29d191a6a4f7f7f7b74cf252b494a4dfd3aede878686643791e88cf022c266539c3495ad1aa587f6d3e71e4df9907ac62c5af25c3464f73a78f1859731f4d95f93d227dd5d41f7eecb3178ddb5982d97500f9a304180c71efd3e86c4d3666ad641e012bd1a84572820aa69f8be5c7a6c4c44c32d9eb75c06995cea46b173031ad33110d5256e679d5ca2d25e37864b02d60930af5b524eadc04dc47b098d836a52c4b4bf0e8d5280cdebb7e1fffa933fc39a98902dd3ba40a3d190c52ec260e48db7e0cd56514302bf521661f092041dd0b25974065e718da8e10a9e0f84068f7dfd9b78f4cfbf091d27820154b8212ce219a74516792243f9a0b4af5fbf5eae8151155f4f1e5138f99cdd2019f3e739734b497a4b2558c9a1dab05fca9047bcdb04f09334bca0eae48392d3080942644489d17c3d810f0daf11e1d481a330b34dc48946b5e0e1dafb3e0eb7a31749ac51098173070ea364d21d4906097793042542942c74636b1299ab1dc4414cb716da90b1f42b78d19de8d8783dd66cbb03a5ee5d88753f8c2ec86227e29e1b51e19aec636f9c88396d7d02463c86da0525cca00f8fef3f8778cd4e9c1b6ba0a87c713ed34d96a0e817a468be1047183bf0164ebff22a2a7a4e925c434dd7c0c85b07507614c2a829f69c1684f1bc6f2274d79be8af07e80e02146da8e829313e06fa3b9d9d9d5c80efe48590c4509851109db716d3baba5ac81c85d2e646f29a7b39a6b788cc659c4dd5ce0fa477f8f6c1b7253e6f34887acd27dff7151f6efa73a776ddef28ad67882c51651578d7cd108dc95981245949ba75df3e38a5b22c64a156c74f1f79045e14808d842ed52f01ac18a8cdd411391e42cfc74c0884ca75c8487af72923d3cd08e301490f50dc88e2d02ef4addf09af7300700ba97dd439d56e8d3c51b0c425141bd59362326ad660b2b809d5c2107a87b6e1ecf069948d4eab7d5a59307afd067e02946a4dbcf8fd1fa120717f049f1534c6a07ef214ce1f7c1b2668ca57480e4e3b925461e4528c0d0a54e70c61a996592720c2a227b4d22c1aa51ff555ad75830cb730329d37e20474a86d484d9bced02d7b4f3e66bfe782989ee2d489ec307e08bf8cbf87718c7ab32929453e329ae6c6b071ba729c43bb76ecfa8c8e709d9bb872436434e3d6c9b1f3025ad0012b7677a36a02c666084e9fc1f9030764f13c2f352d8c9f8b1170eced63506e19a6d885a050410d1ea6833a6a615d4c0d5b9e885a891d177b5e060a6b80feed28f76d06dc2e1845c6333463f8168b16a2e78ec4476c0a3361585253418f3a51b81cfffdcd2a3ad66cc4e9778ee2b5a7ff1185a0218ccaa8c6a41c9b1c1d1da357699cde7f00d1cc8c98374d68b716c84660a8c67a1bd6e3a5363a7e4abbfa3b46ab195615d19c5083d06cb8899a41147f278ee39b366ed97c2863e821a5d4a3560885715a8b334dfb6e9d6d0ae7a5975e8acecece165cde56a0926e8845f83c2f274b06d26e59e287f10bc22884f6d22480f8c869eef7f10592ef16b077f7de436f1f3c20654c54a545281c7df925dcba6f372609ce1081e2238af1da3f3e8d9e20112026a457cd789bf8b372317ce430c23882dbdd87d98e3578e6c8610cc5e770d3659b095dc8e7fb4556a090e95e2abd947aa70c74af4334f20e5ccd6fcf90b9cc730f13e20a7e524d4a9d93495772beb005ffb0bf8a64602fd6addd8aeffee57fc63ac9ae11d34f83c304f8812808380fc721338774cc80779f7916bb3ff63181549b2367f1d20f1e437f9cc0a50222ac0c565ce28b4383eb0ed171a4d48b5f91d97cdf2920a0d4fb7e5af665c12ea528f5f7c7715ccc7e17f5ce0743e88d1b378a500ab0b5668d445899f76e59d18ad71763fa3cfdcf5d4447815ea1cda671b705f54626597394287c95cec4f0f0b0a4639552f7bef1daab52eb2ee007d3af117b54145efbfb4770c3ad37c3dfb11351d113c6c6d3b378e17b4f60a891d6c649b0151bf1906362580970f8e0dbd872ed1e789b7641f7f463f2c0cb78ea85a3b8ebe61da8a001a719a761975f021c3f037c789b2c6874a15c3f0deb1262ec3e12a703b12a633c72d5797f28fa2f8f1d719c6d1d08b75d834bb7ecc6a9675e416f98080e919a0206f386ed4b5f952810ea7ead0b459aa2ee48e1e93ffdaf681c3e8aad57ecc6b1fdfbd1d908e13187caf01402513f7ad55557895345a6a76158aab6e56fd91a5b669d3cfeae5d5ebee751adf5c3f36a038c91ac1b9d3a6e060235838383387efc789ee1f354bcbb1accfdca2baf14a673571d3b764cec0871df45e8c5e1e16161b24de23b44bc7215a9bc0c3f36e88f12bcf5a32771fdc66d0258e8a889d36f1c90308fcfcf7599d8ea56032f8970f4b5d770cd476e40ecfa54853837019893d378f407cfe2c17b6f808e031897dac18576958023263008eb11bcd2209a4cd6a32c52578d5dd4dd01549d1ed43abbf0973f7e3388777ebcdcbdf77624dddd6834633cf1bd1fa03f08453b4948974a5f2f600e5a04d12e2d4d90530b71f0d1c7f0e277bf27be4857ec8894e7d6b3efd5575fddb16fdf3ee9814f7997f922b9755b82be6aab922c51c5dbf42b7f5a15fff2cb2fcb86b029efbc73be18d3e705f3d67650553064a3c340bbbe04d35b0ce74d70c3d0ebce1343199f604a3dc41bdf7f1c9b2edb854bf6edc5e8c99378f5db8f485e3955a129c3c58b158894b5694073f834c65fdd8f8ddb37e1c0cf5ec6f0b32f638b4ffb09fcfd775fc4fdf75e07df4b5028100069024e88d80408eb2e1af11082b043f2d511f106af077ffecc51446b2b68fa45d4b6dd5b1ed87d3ddcbe41b8c50a9cb17138318127869a69ed7bbe6c49aeab2d1c1690aa1ea24bd03ff6d72ea08f6aad0fbef5d65bad7592756963bae4251676c32ec89831ef4181b47e17dfc7789dbce2738bd18a302c994c95cdd8dc22719478eb45b6a910f93d97cc17a8b3f51c6fca4bab3c8a5c8e7a8447fed39f4a86ca8d6361b8c4a90c9fa8f2b27a33c98164a1e1e88123f8f3fff87f0a80e205356c715c38650fb5ae12666b06dff89bc7d0d75b46a5d8218e2038842008045062d1c1b973a3189f9cc26c2dc054a90b5b1ffa7df45f7d2b4ae52e945c1f495707bc4a194e14e3cc912359f95524a00aed2e3b56e6eaee32f3965d6bfa27034f4b6087b47d6d3ed9a29355d28a5d40e409897c618445de30766702ec3d339d2a831f46e653addb4a0c5b1d632b68acd3d0e6354a0910771dfd02bb836d7995f476b969cf39557541bb9244713d4f3065023aae5fc4f8c404c647cf617262129d8981a91bf1ba597b5e458073cd1033cd08c5a904c5a24279b48e72d140b9cc65130c3198693451ad173156eb445395107a31a6bd0a7ae161cbfa41d45c1fca2f42177d09c1ccd97378e41bff15034e28af155b6e67def03ec350aed750a567ad4f0492645390dd995a959efa9cfdcd24785ecd9e7d2e0f86b50915eb1ad894f6fd76fe90c15c4f26c12cbff81e0ba4b59180342b329d0ce707f022b873b8a3ec85d98b24a3c9786b57e8ed33c77bdd75d749050d2f8c2955165958344fd2a5596d8b24139482ebd0d189251c24c6ea974a705d07b3b51a4e9c3c8abffddbbfc62bafbf8e98e89a8ed889802a9131865f81810e15543d81ab81a2efa150f2e1958b125206cce4b91ec235fddc2b525ce1170b78f5e04be8bf6637bc810d88987f0fd318faecc1e7b1717d11a5069132b665a5d7eb381e12f6acb19ca91aa11cf8d8bb739f6c54de67ad5a4d1946759b00b56a0db57a4deedd326639caab7c5b9bd036166d1e712df9fa23478e60c78e1df21e3a734cb7e6ccc43c0f7e45a65342c928f90266d372756664b82da562150df3ed6436cd01b33e72138e46c4d8d624e8ece9961836e2c56492ce7225567d9a7a13b55a1de7a6c6510bd8a5c2aa192db637f10c22d7e09abbaf47a3bf81b3d36759dc008725ce34252a11a08e703073e47c2fab526362069a929e20540c0d15b478ef648896bef53e3fc2f09167b0c6bb018166e99241ddd47068f859b86b1a12f545d2cb964d9522e30d071425e8357df8d2835fc4654397c077bdd6466e97624bb680c2fe7bb1a14534452fbef8229e79e619719a5722fb9967ce9c91f79217961fcf3efb6c7ed3b49cf41599ce12684a3a91b891b32372a1dcb1dc41f4141f7ef861dc77df7dad4c4ffb6e2583a5f180ff4945495af7253650d29b1a6363e3981e1b47a3598371629162e5a6289bebb160929535d318d894e0aae2109e79f1102a6e84729949174a660a5af20389d01168a18a0dc358ead3989c68c42142e6069c74b0908c17735d94548ceac9290c0e94ccc09a753a89029c3ff90efcfa31943a59c4c3eb48af93e4242ebca4004f1771f78db761df9edd28998a6ceab45539bd77cb544df395fdce07a1d2e598ce0d4b548d6550dffad6b7f0ed6fb39c7d69e267587b4ea066d3a64d228cfc9e457c87b43086526c774318860b8ae5a92af81aaa6d7e102f8e4ce7c5fdc11ffc01aeb9e69a45779f2587552934f3d905100cd10e0b2313d94867cf9e971dca9c3cbbf9b4aa43a95928671acaa923408830aea15e3f8f7a3c8db5a53a1ebc7d031271b0d8679e56df2cf86ee96ea126d2a8d71a92c8a15ad7ae93569a8a4b102352b1815bac223938aac78f05c6186f7da939b0775767398e23ad54b955dc41b61330f1c20e6ceebf061fbbf1a328254e0a134b2147e6cc335f91c51f7949cb33a1f56f7e2e858202115103a6398e4ab913bffb3b5fc0f5d75f8f3ffee33f1649cea758ada6e5bf693a48afbcf28a14a9f2efdc04e41d819b7672970366f217cdddc4d2289ba7fde217bf88abafbe1a174aac55238ac78b99989848259410ac5385d6b370dd6994ca75183d8e63270e4af933035d93d4e1394d200aa0349d48298f10b833bfc96c6b902c3aa55379e82c01a664a75298f41e92584c47238eb552d54ea0dac94211454896d07dc14a5eda2c994aba46621c74158770e3ee8fa05375488dfd224efa05916801c9f5a74c258045f25c0f575c7105fef00fff107ff1177f21030628709627d697a2c74e211c1f1f1741b249329ad9d5307d419585cdae713731ec11342e0870c71d77c8172e032408b5c21b5bbc600cc627c6246c327108a59a70dd29b8fe3928e71c2ae529c4e63cb46e62c3da199c199b85a1979ca4ea5e29e2cc2c5766f28337d7c6f48c03043ec824da7b9365d104ac50695b23132246b301830b9e4950be978c0bc7a44c56c82093e69222eab1c6a59b77a2bb340427e9caecfd7b27c93f351a99171e6176b6da6a1a11b0a55c9032e9ffe1777f079bb66ec10f7ff8439c397d5a9e770bbe14b0d8ba789b78b158fc121efc02a62fa8b2a0276e3d407e086bdbbff8fb5f9438d0e2f0abbc3df9ff9933a7456b181d880a4ff418bce234bcd204b41e41a4c6a03d569436d1d1e5e2b2beb54814ebb903793f0b2cf336d2cb7eb794073948116bcea5dc8b2a31c3a2e7e6c44ac1739a539fcbb8e5011386922969c4a60761b219ebd6ee864a28e5cefb1ed055adceca7a8c8f4fa05eafb5f0764baecb4a5e579228b76535718f3ff69864d82c2043a65310c92786d47c2d378175a61765ba0552f8661b47f3f78f7ef4a3a222c85c327b7a7adaf4f5f59dbefe86ebd727ec165805312b95867be318397f4e6c3a190e6f02ba700ea5e219283d864837a028cd92752a2089d38d464cdb71d2f8967e80b1bde77c88e64817dd322da6adcb98472de0b869e1046daec38687844e5c1a26921859e451433101361e975e456eacd42485a61b3d95cb50341b11c7acb64d4ba82f84ac2de69ad2bc9d3d3f867ab3d192eed61ecb887375a2d0209c9cc06cad8a6baebb1633d559cc3cf638a627a7040fb0bca3947303d98a65eb342eca74b9f90c54b1782ddf44864b71bdebda0f8a3ff7b9cf1de9eeeede60fbd9962bcb9135898dece0d1d13118e9f10e103bb33837f9162667df82e39e145b3e67db382840c3f11278da95220a8642e9ae26bbec9cb74c22b2ea17329ad7e33075eb3ab2004c658ac3c7dcb5d4ec28612061e022efcb6379631a53b7aed96e1886770469c4343009429bdb85ae8e6d70f45a31097cdfeac1b5b9cfe7da11f33875e634aaf514ddb4fe4e62cbb27364cba5680268bfafbdf63a299ea08de71e657ec3f28f926e932f74e616657a2ededec10bb2ce81adbce0177247befdf6db045aa2f5ebd7df1445916a875f97a280f56323231232c55e80c099c4e9a9b73132fd16223d2a1eb163e7f149e80568bad971242a59e6434aa10a2555d235d99c3899ec9856ca64037d52094f3784ca9ee734e7740c495aeeaca80d22d60344a215d84f3ecf96e7245d289b08d1a13a70ddde8f2076fb1085691826e1d985703c03b3e81b9139d51a8babd23e7ab92e6efae53651b6c966eb55dc77ff2770e6cc084e9f38d94ab3f29a986163284d78968edd92924ec64751f435ee0e4a761e2e24592cfdc61b6f74134ed85be5505cdec099b32312271b4fa1891a0e9e7c1967eb87618ad3489c26dc2cef9df623a44ca7ead6d9928a5d65d7a9a1acce55864a05a37c479a9aa4e326a33e7330673a6582e5188cd5d2d2e384dbc001424469dcae52356db7b03889d92621c53a829f30f5db85cedecb102505299196d66a29e3c20511a59555c4a3ec5ea1b031d3968b9256f291c4bc655bfbe31fff38fefcfffebafc6ecd037d302bb44b21802e5501bfe89d77deb9a7dd21e28ee18710f1b9e5965b18f7792b5d585ee5f342ea413dad65a06a8f6b385f1d465498466842c461024dccde81a872866f9e9b36142686fb31b3db19f492ae8bbdc614ef6698955e706a4ac24c6a6d8f1ad13e09e0a42d39f5ee533bcebbf7611cf6e145f23c9d4216230ad0c28a1a4ab322633c0cf66f475761000ec74b489848d33037597229a21910952e859806b3b5bab46a7151d27165f31dcf85345fa3e65fb66e683d366fd98ce3c3c75310482b747477a55844623036b18ca4a7b6d0e9ca7f3151215b8d41e631265f4d86c80e24e04f2668e888386e08159f437de66d14d5089c64525a2fa45d304cb5c81c84c9cecf5495d3860bca45b855325c6ddf2d423eff6fd6268a7f2073a132448c0d82846613d572de44b5b3d5d87afc7210c09c26918a209abfb8842d439743c71dd2f4285935cb90b42d76c9f5c8af97e7b998989e92f5944ea04552b3174a9f79f833f8a33ffa23f1f0d9174f5f26adc15ba6045a6ad0ace79b63181d374a3a9fe706c8974cad445c44aa317a9229a851455fe708067a67b0fb92f5a84725341a350461202899bc8695ad2c724c9498837abd21dd22b270f49e9166b0da49a428f73b5f67af8195aad25cc04e5836222769e285091d2a049a033a8ad2b72e9e3c3702e5402a51d3cfe7c68a8ae8ebdc08cda9e009d7c15e4796065e25b10183f63ca4b9f43e98696e4cac90c22048ab96b36248a2a844e416a11db4d152de64633e6bbf19e3312ee7ef4ccaaf96b86908e41007961a303a526612be3a81a24ba763161d5e1d894b15c95d29ed7db2c81119a1a9363b4412693b09a6d8146ebb9691babcf6bfe5468cc83d89a7973a4bd271e31584b9dc5c12d265e04e1019d49b21aaf500219336525f4ecde6a0a4b6a1bbd28f24a6c399316b95cc96d433a3843846ad5645a3de4827695c585e7d49a203f7852ffc1e9e7ffe05291363943438348852b188529910f202fa9a48ba31e66bf95c312f904ce76ea1baa07367438d952e9437239e29f16015c0751af0fd2938de2460c6a01d62ec76a23e6f3e1b72c0f04c66a84499e411754bed3b156dbc04d317fb7e7b2f791f458ee7a02318d5c57be715304b1733214eac5b39e8f50187d39ec459626cceeb2bc2f706052f90b361326c272d854ebdffe5880ca7a6e1f54c4c4cce31fb03603889a68fbc22eece7cfef0f0bb22e10c5dfbfbfae6ad43f6ef7bdc76f835b3efad42c83c22b71aa2faa2d72826c33130ee24bc4a1dc60d25d5c9f661f91e7ae4e2bd66b963fe9bfdac34937650002f92ff49eff7e2ce4e3be3a54e55f22d69cdaa9dd02471bc687c237dea1c11cebe7595356d50ea498e610f9c3511b4f71d28f915c9aa0551964691ca9ed400f0ba960bb384e10cc9008c8fcf1f05b29a0868254a37113b7efcb4973048914b42baed29de4c8b77b98b75b46cd9b245a4dc327db5313989f1a1fd62e8006e651661610661e242e95e4e48c9c094742a72cc4950cc96654c4f9366bc918ce999d9617bf3624c6f1f1936afaa3445ce33e3a1e0b2a5c9f03bb259742c49b6736433072e90f7eb74b2932a230a3ad1e9af45cc94aaf6a4ad393f1a7c554c411a47db754937f307474cd074757525d56a4dd197622b99388b6da053168e37177813f9b21d5b7ab32aca50590b1250e69807ffc9db2f60223c0ac31a3fc56c5a6a4f9d34dc47cc698dc274aad3b47c991eb3145666f656bc5161d07c0e2f36236e5e81a1e889b4a0910e1b195ef63d74713246996a9b597532654e8b58c96434c1b6e8c18e1e741507e027c5b43bd70e3fc8a28f65c1147b9db1c1f4ccb43872f6bdf99cfbfb21317fae665226d68d86cbd2323a8a947a8e3f2114cbcc9bad6aa28fe76623c3162c9845e7f2355d8b5ea0742a4ae72082289d3b238bec6b4c38c0cb8d2a8ed6aa29d3a4b03ff5af7566cbd390cb9a0ffb332bc59a27510b4dcc4a8301e5f36512730aa9a663c362a864161a847eed2910b6db92df61e5c0a018bad8d9e1e10f767e0ea83a28318e4ffb9e573d825fb004ad51e5b00049ed32905c29369ff7094b3f950d50a044c751e47273d5d9e4203914363e68a9a079edb5d7e6cf0d6acfa153d239d58036c2764c2c477486e8e5126420ac28e4b2e9be8923932771787a02a3251f5a2d0cf9ac1d5dfaa6deffd906f98d919f0fac5a3d6969bab54589dffaee0a9dcb8900555d4199851f82b7dbf7aedee4714d59c4d17e3d1f1459bbae1d1d2689a273aee6258eb24c9ced6dd3ed39747e00a719e4b36fcb391cb25c1efbd68089f171595856aa4efab3f8de4b3f42e050ad38e9a90ad9a138a9bd96e16dcb3ff07e1f9c2496353eb09559e05ab48ddca4f4a7e30bd2871d0690e6d1a390d29986952cba986378aeec7919e28253c2525bfbc14f754ef3112979ae17b7d2c344200dbdf9e116ac6e4d37593f2fff465086902b81195ee84a44744b7c53160304ec0597bf224ca651f066d0194da2d08c25ee9576a305f4619d54424a19defaa6ec309f24fb2915ae3643dcda64e9fbf8f772a83150e84431e60002fa1ccc68e53edec66f2b1017bbe5eb7c40a15a9ea4ea867e88eb384118a8b49c2a92fa44a95dc8989ef9670b1d398bc4ad262627a51da0597158866fb341a0339ec69e6e8da8a4113bf45a6d06ac9d565ab4f75399420f3d4d44a433d835aacd066a611341c4588171b82dabb2d9b974b438a5bbc7e9c2ed975d8f4ac3915669497d4a8c3677f2c26a64375fa071a1340f6bb0d53cb6442cab1fa0f79e650af5d62d5b0418b60d1ef95aba8c0a0b98ce189b0f865eacc0b850952408948ed1efc7f88ddbae8571cf022ab3f58bd14a927281e548f4311645e808f06866d7d2a98ce97003174a668fcf3966d254c88a18534487b31d1b3a6e4121e632a5b5f969462eedc0491b1897f7e0d35c783ac8e1bd846a96d1720f32a52275de44bb6658c6f818412f0dc72da8addbb6a9b41316adb2aa369a76b311de2d154f95fea31ffd089ffdec675b73e12eec2279a81d504aea28992a92680a5acdaef0a625189fab375ff5f7e706c84b5b942d7db2adc948a76548f1444cb4cf155bdff20108fdc61e60caf0fd2a0aa594719c3d275e31975bce8759fd75cd85b1ef8dec8691aa59660095123f8133f74e9d3c29a673ddd0101b17350595d24fd56ea748b6d1e364fae3f9ce094a2ab3632cb667f7e34a34d76c387781ec40e100470ee571dc005aa74ecce22a6e3949cfd9dc55525b71bf003efc0c6bcf0dd55de6c5b29131cdeecd7d8780463167ccd28e27700c5143578603b1472d9d3b96cd95cdc5ec4b11ef994d1c64184b9c2fd4a6d76667a5ca465475964be75c99f51b36a07f4b1f366fda24ce5ca5a3232b10c98e00af37f0766e10518ebecaca198eb6b8df18939dc4a045bdbff9e69bccb14bf1fcf23795e938c4829fd335d4da971cb4493cc1bc5bbb7cd1ddbe78c224a5398c7e299269cef3aea7edb599b76dc335cd2e98ec2d3e676208ce10676d4b4cfa90a9543e1e8a6e17745216c97739be2c1b7448622186ed625deea8181969ce2212cee9c9d474de1cb447adf3264d8c4f607a72421228eb0787248c66568d68a9758aa5252cb3d91229840d89a27efce4935223d0f6f1d4ea87dcbebebe43e3e3e38f3a8ef3b02d9122724314c7eeac65299ba14eef96b35d832ac7072632ebdd25d821e8dbea77f70235b8825614a76b99f7cbafad3fcddf1094d614ddb70919db90913a6b440e25d49301096dc70ca5bdb42bde8f74f3d09bb648dc2a3443fa3e230d0e97efb80ceb87865ac8a8684c49f7a623c6a4862f2302632c6b7be2f12770fcc4f156bb788e645288e839adf5579324b99323a3b3d2a914ef6e93a2c588592699cfc069491c7f3d9bce75e3ec37429ff2ec0598b3f94cd42baed44aa63265fae2ef57f277bb28a93f9eee113a6cec7e09d3745a7ef3675a87bdf2047656623c3376ad342f257285c510db9d79e5f4af04c9e47c3e26ab98ee359c4edd14693e71e284acaf9dc04d616569f4999133f2596d0c97e91972edbc989e9e9e43535353ec7f6e4d9495017c7e864e2d433674206e9e36388a8b84101cfb5542e054a065eeebea6871876739f5befc22a652bbc4fb551aa6a5ea399b38298310d8e4589085ee922a8c14ac59f0f615326cf6fac8b8d5523e9667c3e7c12387c52963ed1fcbbade39fa8e303ced348a2531443eb19d89750f9262cd72173960cd9ef62c430d5c1b43767777bf4987c1d6bd935603ce70e06e5acc98c6ba5485b1f611aa2262a713cd423f1299fdb23a5ab4cce77d7491a4373df77e93935a4e8692d7ccbb00054f9710d53562b7807e4a59b321c76ca70c49fbe9570b2a3184b46b2c4ee62a4e90b26b206d49a74fe2ad03fb459a6503c546eae0fa7afb502e95d059aac02fa490398926c1aaf51cf43a6fa0c18238dd0e0cb0254f2b5ea0dc08a735b2a1819934963e15311b78f8abef3f86c9f279045eda60b71afaa0a1ca76a6eb1c6c29859273c77f0a3184d39146419571d99a69fcd64d57607367a7b43f2d30ebab20c6cc1cd0df82425761ebec1a1024bb64fb255981e65cbc6e49249967c266be08f9c58755eb19c3a7db27582c607a7e514e2f1edc2ff2fa54c23d8fb3d81c342383d8eb46557563bc685065b0fb2fc4f4d4315a5a53c4ad5ebbd41397c20adf81890c66c6473178f035fcd6ad9772fe019cb49c769ec7bd927a97a24fcfbda09a04f95c8b2f105e15edbb70bbb0e1563643d61e6ded7abe9c7ab1f55c94e9f64d1c4bb51249ed7626280303833875fa1c5cd787c7e6806b3e8aef1cfb01aa44b956e9c02fbcc8d5dbc3c54849a1e3d264323f538aa9c463e7a8508e1a4be03612fce4f99fe0376fff34c2262b76fd0bae5ee5fd30c4a2ed6541a630e202d642339ddb36dfc7daebb42326cd25f0ec594ab91d0465ebe05929d3feb99a769c1d2c76284d1edc609ccef664fb458bed1a86b5b6abb3bbb707511cc8711895c0c7ae814be006e990ffb45b253d2847aa5e11c9e37d130705e61e090b2d738f7652997db50fe96dcbe26f399f8d679fb25992b36c11e3da5d97a0649a72882fe1593b21d31e96b72229838e72491c5c1685a4b1fddc63c9b76529d1f460a174349acdee51ab0aa640dc89d54784893c0795ae4ea97462f4c5c99c76ae6e3bb5afcab431a6cbee28e2ef0c0b388dc2b63bb5235e8b273934383ab71238b869e376bc32f24f8855231db6df72ca52866b4d0067eedd0b36d672d87c7eaa53ebfd8b7bd94b8137490e70c95f0367c86cefeac0951b7be03667a0c011a396d12cde4a69a5e3bac93c56b0d882d30f9a622bf599c0b29b98184b2cc30e6d7dfef24c174836af4a9e78e209dc76db6dab6478da24410f9237d811c5f8ec253bf0c9cb581f3701a559ac679bcfb29f6dc2be5c91fe622492a0967bff42a62e64fadc46607c4c93c5f0a8e4f4c0ab9f87138c41790348386b36df3cb9cabc00371031f1a5467cbd5fb29937a98bcb7016cee1e5f7b2d365c1f52c3591d0329e0515c47d79d1ab490f72a7b1e69d5fec1b077ebd8872cce24aeefa1980edc8b9b8ddce445d92692b846bed25c80b4d9059fe79b388476ce7e5443c1aab04f0903f2fedc597a8ed82c0a6d42c123e4d9b3f3e8ce824a5fc818832899dbf2fc2b276a61fd25acfcbbad9a2bad592ad99e7882ba082c86c93695871e4f1201cf8de3812a4219c1d6a9097d405da7dd9bc653ab36ddef7b79d39be509d27f37e6fcf960922c70dcfaa213832682846536aeb0c4f8c62cd9bcdbfaf827f565098b13c73fa0ca2ac6cea83687420d19993eb36898c33b367eb2c478bb9b6f3b26e9476ce19bdf7de7b577511b68a96c00225dec4acc7e617a563beeb3ca3cc635152138673e372b834a93d1695992f4b226a293e3eff02e6ff9a64b9e5d6efc9424e2db0e91c5ec0362bc573e7621c3af92e765d729564ddde8bf74e06d38367e264f8c4890f342c95fafeeca84e32dc9665e5568542bc22d3e70d9da53432e3b65aa6db6609ee6cda3076adeaa488181ba01c4f8ee5a825a710383c6c3e983b336d1192fc3755d55242911de7b514112be439c5f33549b2f09a1771e4a4c72f668911619908acbae2010511cff8cee5e75772e45aa35208ab7676ca01484c7b7e50c4f89d82c2cc28cdc722f7f7f86a984e7c769e8a7ff2c927f1e52f7f5910a295c84eb2e0a2b141feecf911d4891271cca9d66886d378e9c09b188bce21f49b089d48121776e1c3accdc852939dc3cb69f8b627798659ebdf4aa3c1b3ca732a3ec93936695145eeb35a35e90c91d25165bef1b0b56b168383b7e092ae6e38aad82aba5889e1f9fa357e346bd0fbba7b70b6713657d1f3fe886159b3d1e4e9d732027c1192244b9e96422e5a2ade823504f26fbae9a6d66130adacd162ea32f3fcd900e9baeb317c7c18094f84808ba2b71d036b6b383ff23a6ac93866dd1a8cc7119fe950c1c87673669d27a6909d87daa28ca9d9d0e0651d1b9648b5952b479214cac68ab16c9b73e6654245dae468bb62e45de9a14d989a9dc063fb5fc0c01d97a2d2006454ec2a29ed8fcfae270186d60ea2365bc5e4c4448a9ead80eab5c7f2d6fc895ae7b852a53076ee3c8e1c3a8ceacc5c85527a3091997ef18517577dd6ea3c154fe7ec9bdffca654d2b039ceb637afc636112cd8bc613d464e9f9299701a5dd8bafe6af46ed88277a68ee0a5132f234c1a48d044ac0ca2d62259cfb39db1f31761d902061928303ffda9dcaca0513a688022cf6b67b8134772a06fdc9a0e91a55099688d81e75f7b0ebf79e7c3887559ce9ab3a3c02f8478ade56211436b07e428935a93d8c5d2e9d6c5a2043b2a85668db37578fce72b2fbd8c93c3c75bd9355286bf3fbee8752c717d56c50bd93c2d196fe798acb62587aa9012bf65db06948abe1c45558c0b589b0c606fef35f8e8e6bb3098ac831b15d37e711e8ec31c8e141ee63640eba157fd487bd46cb7f9fc87ab157cade484a40e15a3c3d5e82914640a3591335b5221d26e0cb60ef5a1a2d2b2caf48a389ce0c27bcc29303c6e831340e8dcd99a035b8f9f7f5806e51fe9eb81a2e74b5e9df35f79fc298134dba790f1a5e138ce02d54e5aeeaa45c5e7cb77593747affcb77ffbb7e78df05e5599b476b165db25383f3a89d1d17184418cb2767159f74e1e69879f1e7e0a018fdae6b8313a4e0e9d9d5c5bf37b4cb5f228ac058e8fa2cd4efbd3a5f28723c859edc3f19a0c7de224853839a70e0a1b4bbdd8d6e5c2cc9e41c129a6ea82273b115e16e0fec22d3319cfc104a7ce9c45b5c6c9d14b249bda8313adc5212478f477ffcf5fe0c4f0b078ec7678a0d5c25a6b1efdb140b5cb47726af312c41eb7d7b2435ae7d1e73fff79fcfaafff7a6b3aa17cd022c3f7e4ef99d393b60fa553a26666d3a9c51c08c879ec91c323389a986d9ec5c8b943a8d58fc371a76482857584e47359092a25ce46ca8a1dc74f071ab48609a6a1566b8160d0c1d161328060eefa742b2c943115f22f697624cceab83232454aa588c5eb0274a8e1050ecaee7adc79dbbf86ebad93c37e1ce6d8575352b604f19a3983867deb6363a3ad93b0f2c42a2466d9b8d634adbd7d7d383e3c8cfff4277f2209b1d6e1c176bdd38922135aeb9b8ac5e2a1a79f7efa82245d0e8a596cc6f85ffdd55f09b31f78e00109cd2cc8926f9098b3f9f3214b3ad25d9d3d32377d6a6a424e630e1a2c43f7518246df1a07f5660766670e43b1bd592a58090e51e7dbc36ee2b4a255713e0d335059a95332bfee5d122849530e0a4a67c56657623d7e7106e7982e216050cbc693a4797825e78f3988e54c3607d59943e8e8e2899203301c06fc3e26460a2e5fe99066432276cda0298d8e94623ba3a650f0c40c942b1561fcb33f7b165fffb3afe3ec082772db06eb39ca187e3b19bee4f72e23e956da9fcb4e1610b2e118d5fb5d77dd85871e7aa8357938dff53a9fe64f4216c08815b3718ceacc84f80b32e355946c1dae378bc89cc1f4e45138f12c5c271b18c86335e226b4cb8d1001aa0947b10d79cebf98ffddb4dd592ab0ad2bd7527af2b20dfdd8791b671e7efa9a9867ca308289798e6f373a3b3663cbf65b51e8bc4a24febdd4e6e749c6afd8b1df2c91ce8d07935671391d3a11289ce6957e156d395f6333713992b2a862b1f8a655f54f3df5d405339d24c76d0178d00e266a154e1a23a70950d5b325d61e0820850359c7abad4a699d5b4f9b4a242e664f3513fe0cc463c9e64d4f4f427b94c859686706036b8b50d1347efacc13e0b96eae9ba0504cc785fabec6e5bbb6a3e453da333b9de598e7282b87cacd929dcff4396f97da221d24a804ddb2f17ffecc52496f264574765d86a10db7a2dcb9155a95de5feb159b2a73e6ab9dd8f449a1f8ce77be234c27c3f33378b2ebaf67477d7c95129eaf8ffbc94f7eb2e03357d44db94df16da5949c09b6e0c28c117b438f940e0a55150bf2f993bf13d4e186b0755ce99190be1cdfe1b8e98404db34df6cd6313d3389c989b3e8ec2cf2007a7ceb5b7f8b38eb67a73a4fbb3d14d6f477a05266f3bd93569770c46836b5ba75833c94a0d610e9b5aa5f2d36c68470b0f4b6cd0d0bb0e7d3542a9c1b6ee43eeab526b42aa3a36b233e72f33db8fa9a5be0b9a57913baec94aef64dd69aaad156b898af5ab5cf594799800bcde91b6fbcd19adddb46134b1dea43e228d176ba9098e3abd9a941f3068e5a15c3e1421c1adc3aa52967d72df64c9bc42c1cbd4ffa02fcc951278ce5d954c19fdc1cd4025154c0abafbe8be3276b305823f8bd1cee6bfbad238391b3b4e73cb3351bff192f9c4a4dc78ef8f95c958f694d835c2cbb977f2ead4d0be0b80d49bcb82cb0907351689a86f1c493cfe3777fef4bb8edd63be57edace376d31ceae81dd48799cc36e14fbb7fc01b984bfbffef5af4b21cb7b61f852742192ce8be2e831aafa4f6407c9cc2bafb237647f979027abd9ca3f670ffee14d525d595360cf73e54f7b0a517b4838e781f3b398370e538023273d794ac799cc79ef26df8d9b0bb516ad0ab2e7ccca62cfd59d113994c8819febb8723811e7dff3940b32df3274b1eb6955c5e67ecf6f0612ef9bb13719be7ffffedcfdce3b126d550c5f4cd22f94e97671ac9dff8431a694678c7d4dfec6f2c30d6c8867df6317a5756c576643251f9fd57bd9f7da0d61679bdbd388d2e950b932e345627a0bbd92e6312263bcb5a79cbc38a7de33e666518874abb45e97967547266c6d6e46337bf6ec9142128b5c5a49b76a5f4685b2b2a5cd04f0271d623e4f55fe8d6f7c436a19f8b9f6fd99da6fd9efc50ee7fb30996e8993a3c9fc7bdb4f5f2459a62c96e85f0ed45902e2b53b9be84dee3b976f806c97b4645124716e43d828a41565b4de9849218f0477d9a7172d7918e18d37de28e68c3e0099c6aa62a699ed60fe0ba5dc9a4d28a56e574abd991796e5e8fddaf4c5e850b15894937a2d591bc543801cc7f95a9224ad0df15e4829356f67678bdcfa4eb750582654044cb8b072462d90f4b970536ad409f210b7e769ce9ec5a6328d61a41f600f80a78d31bded4ce7e73cf7dc73adefc99f46f97ef2e86438e36f327ca97b5d2d7d30034a739473dca87a3e432fbefdf9fc451f3f7edc9a8a79dac29e339a1d21dd52638b7ade3625da96b810fcbaddf749da4680b4f0f34ccd4b4a35cdb8f1e3d290d31ecec3613e0a7ea9f866bd5ebdc9f19dafc1ccf937f9fbcbe319d623cfabf30ba1c524fcfdd0fb66faa24509b91025bfc3f3176cffbd7bf76ed91cedefb7ef6117e672dfd75625f2815362db5eb39fb6fab4a3a372288ac3cf04f5a0e5df90f979959f07acf25efd05506be31347ffa04aac3eccf5fa25249dfd348bf93c0b34d622d47e4af2a236f7c3a60f5cbdff729359eec9051aebe795decfe8a68bf40b4a1799fe2b481799fe2b481799fe2b481799fe2b4817997e912ed245ba4817e9225da48b74912e127e41e8ff076abdf2b0d031a6d20000000049454e44ae426082",
["Ant Pass"]="89504e470d0a1a0a0000000d494844520000006600000066080600000039dfe4620000263b49444154789ced7d09b4a64759e653f52dff7697ee2c046706417464ce99ccf11c670c5b1296400841021c6851c6038e041064808839203a20e2388cc3ae402092516130068c512024316c910ca191804e38b2194c02330949f7ed7befbf7c5b55cd79deaafaffefbf7db7ee4e4c3cdcb7cfd7ff5e555fbdf56ecffb565d608ff6688ff6688ff6688ff6688ff6688ff6688ff6688ff6688ff6688ff6688ff6688f7ef048dfdf03f867385fc73f67ea894f3a17ced470ce40271aceaad0ac95c71f7ed8c361a79df059e57fe87ca7a79c72ea090ddff7f2cf77b9dd7aeb77e064ca2c64ea9c8696b9d1500eb8fdbbb7016aebbb3c78f0e0a6efa76ca461cbd2aa055402ed00e9435958d748674e65be73f90e3b4ae5fdc65af9fef1505803f72b594ee1718e9fa49492c9b24ac99c412938a7a039a727707f695d36a8aaea478da9deea9c7b62a2dca26790e7f2d7bff6f7c27d4719527cd6841b9aadb5285dc77d7327303127427ea59f28cdee3e2e34edb00ee84f69875743d95b8fa7d5b42eca7f635cf3bf01bd3fcd3494359c2a008974e42587abc121919ff8ffb950e4e6ecfd34ab0f00e2fcb8a051da0bcc015cdccf34c0e312e8b301dc72ac6da78dab7f07b0fb95d2b0b609ab28a8b528198ebacdab2c133a57719d84411dd78de17e26e71f8efb0ea85538559c1b9d408545da5803a51517ed7e287d038063664e6ab43d87ab9f02d9e80a553e82d18d4c3cbbb1ca0f5b3b8bcc6ae4264762359296a0b4d5dab190bed7d4c9fda346356d301a18183489f3f656e75026816e3274b23e8c71fb011c337352a7b124461e40d159c759cffd09149db5a997e1f5263d0d6050e678d385af41bfea4cbdb2a9dff00349d6cf51de605d1778cbfbde81a6ca70dd5ffc359626a7c2d606f00b3b32e7d100beb19b96d3b62b474919750e63dcbb475ecfad667103bbb0e93a946dc24ad322c6d1de6c45c7eaf55875ecbfdfb8f2b9d8c2af8fa1af9d94ebd16d69d7c0a81a35d6314cef8449bb78c281c7e0737f7a107dad91d61d689746e6fc0e8067fb016e3fae54db96774553420e879988118d7fe140fd6590c0d029a0fa73d6334c6ea83511ec743a31761b7511fbf63152943e27fdd95d4d978cd9f1318ed37fdbc4df870564c3eb24beddd206b35e8eee696efae2626cf715dad17ca21d9aac46d35dc3237ffe27f1e93ffd024e1eff0b6493046992c23977be75cde9a79c72ca2d0932586371c64f3d6ad33847c7d09157544f32cc0d2a6a36b9663a79f2b9341adcebd8c1ae981227a3fdb8ddf7eca6dfe384fb499ef5ef994035b34dbb5b7ed66245bcb76d68767ffe77266930566b187756f1c4e73c16851a23ed30dc30b0ce76a9d25656564ef701fdd6e3d885d5e6e47a8f2cb1569c024a88e7196fbe81d58d4c82dc061fe3448595e9940e1736b9ecf41237c20b26c4c190cb4bc3f40afdcfa4d4c7576ccb688b5a5b798c8baa3d96b909b5de6ece5f1adaa6d0369ff6379da2f6f3e922f01a03a2aafce78e0e40a2605d0124155cb7c4d8d2663712036aadf7575575c3a123779f4e15b8151d933be56f76ebd5db66e69c6a3b86eeb80255ebda097372ba419d9618e7138cb20926d904455a8bba65502c2db4267fbeafcdda6de9104eb8cd012e749707e66cbcb7f6c54f28192574daa0d2eb78dc331f8d7a7184221d0239edb1419625fb1bd3dc70f8d0e1d3b7baaf5d490c57b3d15c91be63a529981e01108f4d56592a8d25caf895c1497316ae6160eaffcd4dba489d57759ca07825146f2d8ab2b522c36aa44d6b8f4bd728931263556015431cc22a0e6188354c50729cb2eaf9558b8446d106099bb6cefe3da6152f674b2834489483b264cc02945d86693a707c1dc6a154d29294d68432189715d5c0e605d697eec4239f733ac6fd55146a08a32ab9ef046abf7212e36cca9c7427a688c83aaf2eb80a2b185117da70000a2a626c8154c48a54d72b9a2c85359e8912a78a55db4cda3cf3c7aa814b7d9bb5ada174eedb95ff894acca6b586458102effc93dfc7282b90f5e9642a2ca825fcf2d35e8622299171e1c081cb46a71a09e528a8c9293ed8224e2a27de9a2eacede0b9cfb91096ce6b52e38a8ffc312c56e13856d3204b5268e7e437ec451ca769431686aaaca33106f0d8679f811bafbc096e643050cb51ed6d1980aa33ce38632ae0c3deddf8f72ff8118cfa77cdd496e2a472d5e6e85639f6957dbcfe851763603ac8a822b5675abc4146bc14ffa6ec40a90c59ee64053a57cb6069f4da581c75bd304d5b5141f7a812af7ad3c522958e6da5893c52926402124b5580ac9342650a7566e03227ae7ed64ba03315e4b3834e9a22d71a3d97e2f9673e0f03f4d1418f9fa05f7691a98c239b5bf5b2b06c0698259c7bee73b0b8f42028647edc7a8ccb3ffa5ee87402ebaa60eb1a5499c18a2af1a6cbfe3bc6dd1a751203740de314d2a40b5d65e88f9771d3476e4677b28c8e1d40d5a9d85e002b1b639c1d24c61b6e1930d592b2a854232b7573d2b00d55430f8f3ffb7c61a6d2353efbb9eb906419ac9dc884cf7922c158d7498d111abcf2cd1763d2652cedff358c9384314a7e9b680595286444c1c9a83c03127a380e95346da13a19545220c91371587a4986777fe1522c9a01fa6680e73deee7d0741602349b22713932d309aa2b87333d9cf7e403506e41ec8bb10a69da8183c3cf1cf8055cf1d14b91a4ecac82760928e039f89841c9c263cb81d15ac1b812aa6b5042e3093f7b263e73f9e76147163dbd18d5e15131ce0e8c21a8d9962f2f4102fe8718406288f05d7662dd021ef3a87301b70c850e502b3cedbc5fc4c73e7939d29c2b64b50dc5a1498189aef0d2dffacf58cf6ad43a153cce054b2d03e41c3474cf145cc0828c4c400255354872361961f614c415453556561a289c131b5e88fd9be0ed37bf1ba9565868ba78fe7ff8792ca9452cb805f4d4a998947d9c7fde7391eb019a3ac1eae1359c7cf249a8a51fda2c422e1d58e7f130681fa3270c264d0a671334b61157380988898ca6a950271687930a8f7af64fe08b1ffd5b74263974ed6d2b80f3696f7abdc12d89f6f67a07dadc2b8aee6e648ee7a05779532fc676e16c07aee9e1bc730fe029e71d40d3f4605d172ac9502516235de265bff96a0c738b3aa762a063e1602d734116b4f79a9c12bfd781e0b7330ea651a86b0353f1b2f21efd11618a71f2e88c058c110c8bcc1f2513ac67431ceeaee19ede0abe3f388cf7fdcdfb71d9e73e8826cb3169149efad4030006282ada4ada1b274ca0979550452923c135555e9ae6624f995ccc90e2e20b7f057dd7456e13e9bb71f534a6f273d6a0cc87a87b433cee82476394aec3eaa9cbdc85d3379465797ad3d4f766be38daa3d940382895fae7da7461267d3cf5dce741a925144a6192d478e96fbd02eb9d0a136360eb445c3fc5cb2a287a1bd60973fc24313ef0cc31d6c0344698e32f0bc3ef3640d3907116b6b6b00d217103671a41cfadade188a21b8040ca916c1d471626b8f4baab70f6337f062eeb09d3b5a63127072c56d7eec6caeaedf8e0877f0f575cf97ea874049d18344dc5bca22cc8b449d0458ad73cff222ca0879cd242c72dc47591d22c43a90b940b635483b1d8a399e789fdc6543714f5e411f71263dac15703e84af42f9f2f2d2d88ada07b99e82e9a2ac739e73c0bb5cdf0ab6ff82f98240e756ee074422456261f84cf03f4c0d548660873844933e6504a6ced82d478c931862e3a3fe39c2a792ecc699c9720b62d9ff1bd0cba1ec08cfab8e43d7f02537750573317b8c1042a19c1aa23b8f6fa8f40a705942ee150885cd3c3ac9bda33d028744c8a0564e88e81dc68a4d1b199423f1a8d69e0b206453ec459cf7a1446bd23021e133190ef325560ddefdc7b124323c698202971f04b9f417f4161b090a1917a02e78d3e2cb27400d83ece7bd27f44532c21711d34650398c6e35e96f1839716c2e79b05713300d0d72850af5ba3618d12464555d634fc8c79a604aed1d04d02556b20303399f4b0effb0fc527dff6052c1c390583721909d31a74f11303a405aefdcce5b8eed31f164f4c255ed12a45e605a4826261e9945099a5e89b04af7fd1c5e8151de47507091d8a106ec8ba554a3449910d31ea1dc2993ff793585dba0b4532161baa7546c4e19c7b8131f328804389daace29abffa485865eb48d3b178670d558a4c7a17995bc2df7ff936649325748a45a4b627f15fd4eb8eba5b24c54b8d488a7cbee17dbea6f45022281d545f73cc89d2c2cfb4b8ad79b5807e712a16d74fc3c72fb901bdc3a760a1da2f46b8cec618a943a83a47f089cf5e019b1e01f410d085d702dba01e8c8f729ba26b32bcf6c25f45b74c9198b67f15eb23e8e136d21791fc273cf30cd8ac84b1537bb37cefd62445bc2b35c83a1324e9215c7bfd65b8faba3f824bc65009e3182f11599561502ce1bb37aee17b07c748c68b4841a7613347b135cc3666e5ef71ca20328e2aae69ac678871a2595d4d1b63445af4b88b85e16938f9d0c3f1f177dc88eeeac9e898653897a0490b8c16eec268ff7771e5a7de8d32fd1e6c32028869cdd9cfa32fc66a3eabab91b91cfbed225eff8bbf8ecc6c820e04b481290387216c32449a32248cb0ce2ee298dd935f4529036a4be9a890675d38fa597983abaefb109e72fe01f1c898ddcbea447215a8735141dfbbe51e3ce4df3e082a1dc3242e00a3f49b696f3c8826f6478c8d8711a8a6fc9d2a61083da6e0387b979e374f530505a39d6405292d7ffe47d763797c1a96c60f46974ca1d5c8d73059388c67bcec1cb8ce1afef0af2fc1cf9ef50ca46a113ac9196e796fbc85afc57cd50c61b6a0ab4b53d631391a05f4aa3cc469047bed34ede02b27f884683d9d12da478334668cdb7c8f1d6d96a8da3a59e551638f2ad36d65e71a19f30d358db4126357770fe161672ee1a1672d61b8fc7d987ce26f2455e8b81e06abfb71d7978fa0572ea0e3ba624cd324f1b00f834ac1a03cece19f87f7055cf3c41bab6b2e8a669a7faf0d53be3eed6bd866d543b7ee79f5590d0423a83a23ac2cdf86f35ef148dcbdff3bb86bdfedb8a3771bde77e3a558c318856ad0707507a45b6225a41eaa6923df2cf3325e5df1ca5d8a37bef035d85ff4e5b9b74dfe333a06547d863894ca25344804def0a8c851aa2c322532e998b28f539f3db8cbda4a0039b443ace33046bdc328168fe0c71ff3104c064730eeae61920ce5fb3ddb47a7eee3b66fde210ce5ca3b9ac49d6a8f76f32413b598a53ab3333b64954c6ea34bd449253856950f7177fe5d1c1edc86f35f7a165617fe2fc69d439864ab1876d671a4b78e3ff8fc6518a2c0302dd1e446567fbb9fed889142d768bce685af84a6b3da4af5da3964a59dac0b6de30429a670a57937cb8bf0c63901e37484523bbceaedbf8149cfcaebb5f46efcd05927e35f3efe648cfb2bb2624b3766f88c862b274fa7d08d971602857a1a5bf8d75e6a3623ef5e3b91204b973af0b351250ee7ff0f4f7cc11938b27407eed9f72d3ceea247e0cc573e02ab0bb763921e1168943a9086b8d013dcd93f84b7ddf42e1cc20a56b02ad091578e2137b50d7324e96b21402a2124da393f3ffe62d8b615b8752fda98901656d4993e6155c1820aebd56f7d2dc6698932c0e99a0c62509856f891331e2c6ae55b7f77bb70f6e1ffee61a8f49ae8dde9b00326ef033e074d6846f335b1e2cd6fcdb28488d68306350981aa3630d904c3e46e3cf9171e23c0e4a1c177800503632a28a790d030f3bbcaa1662e5f1b6041e1d2831fc0e268112f7ec28518640be8ba2e121a911d28d5c91c34339ba71d7e877b91c89426010a342851a184c5c5effc754c3a0c201d72957a8f89ca9a37ae472cbd41d51de1418f5d14b8bd4c88a535020c4a2e3da4097c719d09d13f1d004ebb47bebde444c60583af7cf42ed04e6d051ba314527a2c1ff3ef812abf49ad8f8935994cdfc208601ad31a84b50b53891aa3ad79d7e7df83979cf9129ca452c1aab908b7921a8e9c2a956213c3809d0a57ee13c670f2c894df78cb6f62a8c71867258a4e834a317e09c12227887ce1e450b212aa9d06c61532e9897855767ab33ee9c449e58f7cc103753557b424ab824aa367b5c5a83ceacd2090ae7348b015590995b0842211232c093fcd2418d518ad3ca17e06a68d478809a28268a9c5873ff9bff0f2a7be5cbcbe446cc4bd5fba78c28c118f36ac02425baca2196606c3b441c98a11c5248183a2db4bcf84cbd97132652abc5717de13c030a82d2b5e4e8b512162f6de98f78309fbc7ea03becf8925fc33373e51770445fd8ad5f4eac84f9108329722c415ed93008cb504ad61df042a99552d1d96cd00cbe305fcd2935f8cbe5b44b7ea2093982b66728fa6a9b7bbc5bc91dcee18b37355c846f25e45480123418d09b2e0e6a6492e1139b37c20bce252a4ce43e392f994517395326741c6f8b435429289539e09537d258cf447db42f5c6c7a495e0e2ef0419f0aa48d4a0086928e64d7ca651358aa183e4dfa5ee38a9456a72db17d7997198a84fc2fb4a23b3167d9be2a54fba10cb58c0825b445e76a0e9ed119e4977f2a1fce28bb73b73eeb7a774b34a7dd94130cdafcf1a16e2ca6302ab6990ba8e047a349af24da7304873fcd797bf01bff6f6d7a3682a3847689cab95b8490a8501ea8a89a0aee0573e35ddae948fc8b4fc1f46302b832233d85d235ad1c92210c3215f5452a1e2d3dbcc76c227e828316c2f380da0dbdb5947d39da0ceade075bdc949e8d58be85a8d973fef45e822934954600e47149e44f129b39b645c087ee7ca1036903779be405f06c3fec3768d582842152dd21ee2b328427312a35a70819fa479f863b68169fe7dcf487e3f45cf254063f0db17bd41329d8904629e99ec2ec112ceffe9030264b2e8cdff6e5662e49f63daaeacfc69511f258637e7dd4d4a404269a2440675463c4ed49e632c44d5ea55986f2f91b1d46981265fc7939e7e269a6e2148c467ae38884ed993f1bffeb96f44c73550a69c06aab17d6947222affffe69536ad891127c5c751f41345a587baf0e942979c4f80ab826a4e638c29ff87aa1246ee31a5dc269998a3de9dd58fc9abb24127cf45f572f2b46205a25753201ce3f663717c92a46f29415cf5f1a6a71388f9c2c3583bddb669b245442a59823486342ee397f6a34ca6a53a0d0b4b2bd4caa0b2237ce583df45ad2a64aa8393470f47ce82705d43970ba8710f52d179decec9b8c2f8e6277ffb28d36383ec9c052cde0d171b1a66928c926a22260119c3857b9f494c801408533345dad0c5935fce56f23c2b5a863f54d2c81c73328c424e91a7da9922c59c20a661357a4d0fae19a03634d8b3b6da0c46acd30adbe722b557704c33b725c6bba4fe318993dafa0d576d9668f4f522ccd06281412befa3f1d5922a6df0d3e73d1b1fbfe6529fe812a7e5c4abe6a752eff5d8ecde7665fc1d61eaae008b7015d38ed3dc7b98817073fe9131427467419758be436608c64a275e74aa874ec4aa02749be91111504c32ef9a86ba65da35a9ff120afd1211a432487c4c225e1d36828751f785e7e1512622302596fc8adb2d00a7b71c8c71c4d3cb80a676e269b1123355a98786766daeb720badaac6b137ccc2b317a9efcb75df93097e2faf4854b71ddc73e0bdd74c00a2c4a02dd4c5eb1114ebfec2f9bae4c7f89fb19f465145fef79c5f7181cf2d7e15112247164b3a28eac6ad02d2ab93a65858eb1c839a10debb86215c76eaa41e7c9177e5be475854e55605014e855053af4e268c1adf1ed87023ac9ed881bed4ee82253444dd58690e714e0dc695f4e6ab5bd5e5bfd2c79c55564fa48ec00c68e4269fc4cbf8adea66125df439a576a2e9545160d9d40ef5e85c9ef7c48e77b133be399c38c3b25946c8e939c9906fb6a836ed3f88239a5b18e1474680db73b90a9747fa71e9cd47b6e7d773e8bec19c39220ebb05cd7e83368746c3fc528cb5124294a4e226bc0180bd1f00b0c3067a637250905b6fb9ca557ca5f92dade65e4c86d18af03208c518e51703a4d8726842944c7520505959038bcfdbdefc01bffd3ebfc67e2e2f96d0e5eeb6d550f1caa685a249e9853122b0c9a028b5583571e782e7a81318dd65883c6073e7a2556328742e76001eb517d6ce919798992f66d85c5aac2ab0e1cc0a0a9905aa20e1a239de1bd575c8e239d1c434114b2d66ee313cf23c6d2db8b5e74117efbb2ff26f31736336dead1450f377de8bf7ae8d7efb8e38ef0b691fa2d42140c02eb3ac01e2146e14a25bc92b04244f932239182a0e204c78a1dc4954435274fe8aa32e648fc3e4e79df7fd2af0a3cb42cf18a0b9e8185432bc81a0f847290a7c1e1b54f3907bf7bf55fe24e53437717d0305e91483daa84cdad28a5512b835e39c143ca022f7bfa0558fefedde8321d10e07b9d26f8b5279d83375f7b359afe0023d608b0ee8f10172b2919436de2a1468af676338a5e2c0b14d942c7e530ac8110bca29d85a5f748d3c1d0c23b086d77c7ef9199cb0ec462071f17701064882f49a0fef5d1b3bf6cebbdd9f3696d7828b488f97a32873ba407c6606952e025e79c8b7df71cc2f2ea1a1687eb585e1f61dfda08a78e8638797515af3cff6938ad3662735a5badb65dd5b41d9dc662a92af0d2a79e8707afafe2a4e1104be321968605968663ec3bb286078fc7b8e8fc0b70eaa44087552c534f3054b9b4a2c8787fbb25efb472cfaa2fbe8fc5f3b164c93b281b34c9bd22abbb267617eb96bdaaca8dc5d26484979cff349cb43e447f7d88a41c01c518981472b9a2466f7d8c1fbaf3307ee5094fc1625db61264db5f54614b6581173fede9581c8e910d47d0e3315c5184ab82290be4ab43fcf0a175bceaf1e761a10ef665c3a6a58dcc880cdaf1120722d8e41decd17d862eef8a5a7916aadb6e5d235f5f473e19232f5917ef494a9242acc27aff4ea5316419aab8d7249f848f3a79334a5c836e5d22591b225d5b17a62459126c62dc3bd3a043c7a058c3a271c2ccd8a08fa166ed1d8ba49c281dc51881332483377315c3b0fc60839b4cbd2b872f6ce3f7493144b041724be2263752291f0f6ea05f86a680ab27704519b0322d1e99a89492a5a99e49ccf8495b5393c2ed120c1967d4ce6ab22f26e692ba405696e22a0b7c2f47b07835c2ea4cdf6606dbf5e02be16741b2b90d24d8d8ad68a314b4110c5686c6e28af6f7e59a72bced5ecfecd93fad2a93b3692a7ce2ea8f4d1185da598ccb02e3f104a8aba062c6f2e8555989723296ef5471b1d8dde9fa98e61e97634cd6d780b2f4ed53328b31543186ae6ad4eca3ae302cb96038b1be667a5ac3769cd789d031abb23677dd2ee288a97316403f6e5f60e046a25414598655164eb0407ccc626a5f91c9e845e2536eaf300ed5c232d625604b24bbc80c25899e5d1b9c682303545745a2b14aa9d00ad53a6b8ee73d2643e0334d51247d0cc52961fb3e389e433db6998fddcdd7b131eb28898911f86c7368d056f1c005a9f38ad1fb7ca5e4a6d78655579613a93ba3c857ca623d4d70f5cd5fc69d790777a799df32d1d452a4675934ee3456758e5b8dc59507bf8c32c456ed1b8d704bcc79c48b8c5f710ed77ce5667c2fc970b8d34729413491635fcb35320d0e3be01fb5c65f7ce566543a850d8dc9a6aae33d922524de22ba6d434df651bcdea27d1debc1dabc221c212e5c2cec66ccc1a89fa0636c985e86e05891bf5b5c71576fa86d66be44e269c752206035056eebe4f89fdffe36beb96f1f86792744cab45f09862ac7a1de323ef40fb7e25bfbf661354fd1b44a8804470889365e3421f1622148ddebe3ae7e1f1ff8d637f1f5a52589f4e5de78a4974a31ee0c70f7d23efcf1b7bf896fef5fc691dca706c4ce701787d4a3617a6d5c78b3037efcee6ebf687d4ce7cb41fcbe33992509d4434db649c4c199425a2cba67255098b9a38d7f88dea5908dc1d60e2747c84ad8429d89ba889216a0175169043c1db7d73a343ac5b09be0760d5cfef5afe1053ffeafb196f933d34a9d62dcede38a9bbf8a3b96073894e57092b5b4f3b1d616282d3f9bf0f32447d5cf70c537bf8117fcd88f49fb244ac7912cc355ffe716dcbeb488954ec63267a4ccbe6a3a00b9ec036ddf379d9f4d56b7c0f9d35c92a025feb812be1fe12c7178a63b9f67da29e69aee5f77798e98b5633ada609226f84e37c7dbfff15bc865336ddccdaf502c0f4492247b19df8dc9bc1de0736e29a2d36033853ba0f07bdfb9151dee9309ce41ad35c6fb1630eef6a4b584b19635e0396e69ee35c476ed7b751f0a3ea6b0949d4becc591ceca96763e16e97e658cb8abdc6e9e6698706b42b78355029b6af639dd4d42ef3553d9e17702c7c41d6c3b9277bdc9a2f58ec67a1e25d8d374eb60630470a47dcb338d0b2e3880abfef24340b673150cc723df68b9f1e2caf320089dc816bfe976fc6956b66d068e81311eb2f69583fe465aa5afd6a0a929e2d9b607c9f92df6016596a5e4b166c9958bb83b4173636ce4ef2d6b1db94568470e49116f8ae8b2d4fbca5799cb6f75b46d2cc54989a843d4f7be562d625d5203cd85c002125ba1028bc27324dc6dbd4d07324f021408f882dad548b344b607f2ac0143f0553598287f2804cf32b3a2ca67838f5eea034895796aab8b586a4bf2d17958105413539b375f42b27d8d8a47082223da6a6973fb196d56745a98d6d8bafd79b9656d5a86d25640c682468b226ff0d6f7bf93a5e9689858220589df2e2773c28cd92ec8935511448e9891dfe7efd1822831d37c7d701274a87831648a64157c4d9a58975038c80c603c9b73eaf96d41fe849b38207f9e80b41f5e730ca2e844b20362cef6992d65402b86621b5526b7c174091b31a839ae6e82892a51e50e6fbee47fa0c9596eeb0b52221424bfdb12170f8cd96ec54db93a778454ab42669ba0c9a7cce204fa423a0f47f88043808916e4e32b82fc1af409b7d9e4f9ef528df93b9aa5667708dce44bb3754d06f810211678f0f7d355e4bd464252f2be112c4d764b6fd2b49f64fea209f6833baf2deacce2adef7d27eaae4399f233e78be525bae5b8bd54f2b1537765cfcef458afc898f87276a80e9d12a69463ee2fdc40f8a17707d31033f8a9df8e66276c845be3ea92e0550e0f992b6d95186cd3adeb5aaabbe6dae5b8223cbf5dadc4dc823abaea267a4b3e82080a2d1498488d0083c250c8de565b4d58f9128f119d5006656a31c91abcfb03ef41d367ce8a87cc793b49c9e73610b1614c8b1047ab722cae3d1807aff92ad2b2ef8b197d6cb4b6a32a6bdf801f497cbedb88b8ad4adafb40b81a8340b42676634c62b7ecc7db999d46e17fbf610c9beca969452afe6b1beae74c441962339429ce616a50e91a63dde09d7f78098aac81c98257168e0a9b8e9892c20277f490d50abdc9b230259f2c20e1291233ba7ee7234ba660572c9af39ed60c12d909ff89bff7419d57650c2d99f3e7dec6eda756ef5470b19db4c4d397361e0e37b740361fb23f3dd74ba3771abcfaf15bf57cbcc2ed7b555261985478db65ef41c1d96466d719a4690acb6c70ac040eaa2b67cd7331c017affb1a7ad51274d94792b26c78ba1380e7cabceed81913deb3bb664cab1c49fc7d868cbef2c6db9fa3378fcec8afbcade67e4748f0a8933b5ac92fb1616d15db661e4b4c6a7f5e41accb6ee57d7ca06851a50d7ef703ef40d13128320797a7120f91aac6ef40260225aadbe4489b2ebacd126ebafeab58ac1f0437d190f490381e229d2b80e3494cdfd8923172c801ab07374c5adcc9e5cfe522ce836322d69b71dfa16ce5b3ccc66c27311629f7d65b662d8955715f7d2bdfb2cb3e55eb7848a50daebaea4a5f0fa7b8c5c2f83d34d38df833063ab7264e083d2eee998cf69236a5480ddef207bf8f61d7a24c833daeb901364a8787a07848516612e4f502b2d122bef8577f87bcde2fdc256ee8e74f1a5e71d69dad95ba852be0be8f63361c222a6fd1454d891e73abf6d6ea48c9715a15feeccf3f1ace6e61b9edbcfad956d1b5209238e13c10c2604d5c60a96d16752a754647a593a54681279c09101b76433391482f8bae312fb631573c11ee51d49e2f42ef9a016ebae62bc879a6417d12b2266f4b6b01e01a38fd6afe0d8713cec74455b6f309f21bdc5e09be6b5cf167974cf1a5ad4048c5485c765cf89ac47840c3aeb7cc31a8dc0010cab15a92a5b530751dd0eed6dae078e4a6185cb27225b8ca3cc93d7c1e7a97620fd6799be946de193849a2ea5a2c4ec68d9ffc1bf4cd6972f8039915ffa8059c5e710a67dbb943e47c1b29730e1b23d069b4b259dd93a401e48c3bd9a4e4dbd9ad8716ab378d1cff21467487b260273b909960e34981fefc963689c7bc850311ab77e7c96fae90da661eb91b16ceb446592c7084f3c98c388bb3e279626091625565440be48055d9ae91a25b2ee18b9ff82afad54948552f3803d3b1ae6c777a793a1e8ea72ea4ecd16010c77356528586a7ec4d27ddc72cdcabcef72aee4d613e5dcec4dc7dd1b5df3719dd94d97e90adbf0f39134c76dac939949b7c698bfee357e7f698b554a18011d3aaf6789f61f5c738c5237ee180387fb884d54c5950a5314d5078ac8b2bcc24e8980efacd12be74ed57918c3ae8bb6568cb7d44b4cb9c2d5b40e11a0788eadaeaefc748ef9badb7988f39ea66437dd9bbdeff6e54ba91206ad7a53c4795f6041bb4ddb5139dc01f7d909f4f935e3167d27aed78226cdcbb42d9e179653c61239533c998e266f139d16f9e10d8330bc827cbb8e9eaafc8f18abd663f52c393caa709304ac94f85cad76dff7c899c0b1bfdece929e1d362375fa0d6267f56a5935c3c0f57f0a7eee1b82f0f8d6f73298ecb6c71ede2f72770c904898d225ae137d1fa3fa8c07824c1cb5ff04bb27d23a11b3c5e407fb80f7f7bedd7d129f643db6eb0bfbb535d1bc9cbed9c374275e6b76364d3c3a4dbdbefb8e5cd6fd5533c6ad06470048aee2b523bc4f7272831db9128efd0be3f929e2ebe776078d2459e6bd91e585a872f7fee1664e32eb26a801403f98dce98a637deeb0aaa6bb77da7f1648bb841c8bb783df0e44fba757160d17b9218c6286426832a17a04ce6f7bc6c413b95186d5717ec697e17f2d17482fb5776a059ce679660f35b2281bc06069393f0a5cfdd88ac5a446e3bdc662b7688108bb576451dc7df8e999d05aa2cfdd14591962ac5c14fdf8c0ac300b97ba1f24708fa4d3e3c2d9541f1c16b7e59a4271ed17b3cb4d1cb9a27bbcb56ee2ba999b9f2d33fcb1251eae05954daa28b2528eb6d891c5342c7c058515dea3898424ac359fcd7d320d1d5d3aa8f7a54a29fee0ffebf5f91cc00f2bb8c03580396c20f64b3ec5b9b5aeee1a6149c9dcd49ed9231f7953a93feb901d66f512111339ba50cfc71c20c4ee5d16b94c258734da2d5abf7eddb77ebcacaea71759d064ff37570faf1506abfab2cbae900b6aa90c929e11e8a6030254cac0d721998df2a37cd9b6c756f3b9cd1b16d2ec5f1bf9d98731fdab7d8ff14120c2906f118fd57fc79a6de0e2ae556e070f6a9a79e7a4bdcd970bcc493cae3f31f05f056004ff46a6db30dab3fb8a4b69f0b9a824f6d66e0b78a5376a23624f30f009ed9fe708f21f7df5cfc131695efd1b1d01e631ea0b4c7980728ed31e6014a7b8c7980d21e63f6688ff6688ff6688ff6688ff6688fb015fd7f2667f497f080e4f20000000049454e44ae426082"}
function HopperData.loadEmbeddedIcon(label,key)
    local ok,err=pcall(function()
        local assetFn=getcustomasset or getsynasset
        assert(type(assetFn)=="function" and type(writefile)=="function","Local image assets unavailable")
        local hex=assert(HopperData.embeddedIcons[key],"Missing icon")
        local file="bss_embedded_v1_" .. key:gsub("[^%w]","") .. ".png"
        if not (type(isfile)=="function" and isfile(file)) then
            local data=hex:gsub("..",function(pair) return string.char(tonumber(pair,16)) end)
            writefile(file,data)
        end
        label.Image=assetFn(file)
    end)
    if not ok then warn("[Hopper icons] " .. key .. ": " .. tostring(err)) end
end
HopperData.sproutImages={
 basic="5/58/Seedling.png",rare="f/f3/Rare_Seedling.png",epic="2/21/Epic_Seedling.png",
 legendary="f/fd/Legendary_Seedling.png",supreme="a/ae/Myth.png",moon="b/bd/Moonsprout.png",
 gummy="3/34/TGum_%281%29.png",festive="2/2a/RobloxScreenShot20191225_175630715.png",
}
local SPROUT_RARITY_META = {}
for _,entry in ipairs({{"basic","Basic"},{"rare","Rare"},{"epic","Epic"},{"legendary","Legendary"},{"supreme","Supreme"},{"moon","Moon"},{"gummy","Gummy"},{"festive","Festive"}}) do
    SPROUT_RARITY_META[#SPROUT_RARITY_META+1]={key=entry[1],name=entry[2],color=C.accent,bg=C.card}
end
sproutGrid.Size=UDim2.new(1,0,0,88)

local sproutCountLabels = {}
for idx, rMeta in ipairs(SPROUT_RARITY_META) do
    local card = new("Frame", {
        BackgroundColor3 = rMeta.bg,
        BorderSizePixel = 0,
        LayoutOrder = idx,
        Parent = sproutGrid,
    })
    round(card, 6)
    stroke(card, rMeta.color, 0.8)

    -- Clean seedling silhouette drawn from UI shapes: no inventory screenshot or badge.
    local sproutIcon=new("Frame",{Size=UDim2.fromOffset(24,28),Position=UDim2.new(0,5,0.5,-14),BackgroundTransparency=1,Parent=card})
    local colors={basic=Color3.fromRGB(96,205,99),rare=Color3.fromRGB(199,207,220),epic=Color3.fromRGB(245,199,65),
        legendary=Color3.fromRGB(83,221,235),supreme=Color3.fromRGB(48,232,157),moon=Color3.fromRGB(205,231,255),
        gummy=Color3.fromRGB(193,119,239),festive=Color3.fromRGB(240,85,89)}
    local tint=colors[rMeta.key] or C.accent
    if rMeta.key=="moon" then
        for _,layer in ipairs({{28,0.95},{21,0.91},{14,0.85}}) do
            local halo=new("Frame",{AnchorPoint=Vector2.new(0.5,0.5),Position=UDim2.fromOffset(12,13),
                Size=UDim2.fromOffset(layer[1],layer[1]),BackgroundColor3=Color3.fromRGB(174,220,255),
                BackgroundTransparency=layer[2],BorderSizePixel=0,Parent=sproutIcon})
            round(halo,layer[1])
            TweenService:Create(halo,TweenInfo.new(2.2,Enum.EasingStyle.Sine,Enum.EasingDirection.InOut,-1,true),
                {BackgroundTransparency=math.max(0.7,layer[2]-0.08)}):Play()
        end
        tint=Color3.fromRGB(236,249,255)
    end
    local stem=new("Frame",{Size=UDim2.fromOffset(3,17),Position=UDim2.fromOffset(11,9),BorderSizePixel=0,BackgroundColor3=tint,Parent=sproutIcon})
    round(stem,2)
    for _,leaf in ipairs({{3,5,-35},{12,2,35}}) do
        local shape=new("Frame",{Size=UDim2.fromOffset(11,7),Position=UDim2.fromOffset(leaf[1],leaf[2]),Rotation=leaf[3],
            BorderSizePixel=0,BackgroundColor3=tint,Parent=sproutIcon})
        round(shape,7)
    end
    new("TextLabel", {
        Size = UDim2.new(1, -66, 1, 0),
        Position = UDim2.new(0, 32, 0, 0),
        BackgroundTransparency = 1,
        Text = rMeta.name,
        TextColor3 = rMeta.color,
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = card,
    })
    local cntLbl = new("TextLabel", {
        Size = UDim2.new(0, 32, 1, 0),
        Position = UDim2.new(1, -38, 0, 0),
        BackgroundTransparency = 1,
        Text = "0",
        TextColor3 = Color3.fromRGB(255, 255, 255),
        Font = Enum.Font.GothamBold,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Right,
        Parent = card,
    })
    sproutCountLabels[rMeta.key] = cntLbl
end

section(PAGE_LOOTED, "Rare Loot & Items Bag", 5)

local itemsGrid = new("Frame", {
    Size = UDim2.new(1, 0, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1,
    LayoutOrder = 6,
    Parent = PAGE_LOOTED,
})
new("UIGridLayout", {
    CellSize = UDim2.new(1/3, -6, 0, 34),
    CellPadding = UDim2.new(0, 8, 0, 6),
    SortOrder = Enum.SortOrder.LayoutOrder,
    Parent = itemsGrid,
})

local TRACKED_BAG_ITEMS = {}
for _,name in ipairs({"Honey","Sunflower Seed","Strawberry","Blueberry","Pineapple","Bitterberry","Neonberry","Coconut","Gumdrops","Royal Jelly","Star Jelly","Moon Charm","Ticket","Magic Bean","Red Extract","Blue Extract","Oil","Enzymes","Glue","Glitter","Field Dice","Jelly Beans","Micro-Converter","Tropical Drink","Cloud Vial","Ant Pass","Silver Egg","Gold Egg","Diamond Egg","Mythic Egg","Star Egg","Gifted Silver Egg","Gifted Gold Egg","Gifted Diamond Egg","Gifted Mythic Egg","Star Treat","Stinger","Gingerbread Bear","Snowflake","Festive Bean","Festive Planter"}) do
    TRACKED_BAG_ITEMS[#TRACKED_BAG_ITEMS+1]={name=name,icon="·",color=C.accent}
end

HopperData.bagIcons={
 ["Strawberry"]="1952740625",["Blueberry"]="2028453802",["Pineapple"]="1952796032",["Coconut"]="3012679515",
 ["Bitterberry"]="4483236276",["Gumdrops"]="1838129169",["Royal Jelly"]="1471882621",["Moon Charm"]="2306224708",
 ["Field Dice"]="2863468407",["Jelly Beans"]="3080740120",["Silver Egg"]="1471848094",["Gifted Silver Egg"]="1987253833",
 ["Festive Planter"]="8310370747",
}
HopperData.bagWikiImages={
 ["Ant Pass"]="d/da/Ant_Pass.png",["Festive Bean"]="1/1b/Festive_Bean.png",Honey="c/c6/Honey.png",["Micro-Converter"]="7/71/Micro-Converter.png",Stinger="b/b6/Stinger.png",
}
local bagItemLabels = {}
for idx, itemMeta in ipairs(TRACKED_BAG_ITEMS) do
    local card = new("Frame", {
        BackgroundColor3 = C.card,
        BorderSizePixel = 0,
        LayoutOrder = idx,
        Parent = itemsGrid,
    })
    round(card, 6)
    stroke(card, C.border, 1)

    local asset=tonumber(HopperData.bagIcons[itemMeta.name])
    for _,entry in ipairs(HopperData.FAST_RARE_OPTIONS) do
        if entry[1]==itemMeta.name or (itemMeta.name=="Ticket" and entry[1]=="Tickets") then asset=tonumber(entry[2]);break end
    end
    asset=asset or tonumber(HopperData.ATLAS_TREAT_ICONS[itemMeta.name])
    local itemImage=new("ImageLabel",{Size=UDim2.fromOffset(22,22),Position=UDim2.new(0,5,0.5,-11),
        BackgroundTransparency=1,Image=asset and ("rbxassetid://" .. tostring(asset)) or "",ScaleType=Enum.ScaleType.Fit,Parent=card})
    task.spawn(function()
        local path=HopperData.bagWikiImages[itemMeta.name]
        if path then
            HopperData.loadEmbeddedIcon(itemImage,itemMeta.name)
        elseif not asset then
            pcall(function()
                local eggs=require(game:GetService("ReplicatedStorage").EggTypes)
                local meta=eggs.Get(itemMeta.name)
                local icon=meta and (meta.Icon or meta.Image or meta.Texture)
                if icon then itemImage.Image=tostring(icon):match("^%d+$") and ("rbxassetid://" .. icon) or tostring(icon) end
            end)
        end
    end)
    new("TextLabel", {
        Size = UDim2.new(1, -54, 1, 0),
        Position = UDim2.new(0, 26, 0, 0),
        BackgroundTransparency = 1,
        Text = itemMeta.name,
        TextColor3 = C.text,
        Font = Enum.Font.GothamMedium,
        TextSize = 9,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = card,
    })
    local cntLbl = new("TextLabel", {
        Size = UDim2.new(0, 26, 1, 0),
        Position = UDim2.new(1, -30, 0, 0),
        BackgroundTransparency = 1,
        Text = "0",
        TextColor3 = itemMeta.color,
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Right,
        Parent = card,
    })
    bagItemLabels[itemMeta.name] = cntLbl
end

section(PAGE_LOOTED, "Recent Loot Feed (Live Log)", 7)

local feedContainer = new("ScrollingFrame", {
    Size = UDim2.new(1, 0, 0, 120),
    BackgroundColor3 = Color3.fromRGB(14, 18, 25),
    BorderSizePixel = 0,
    ScrollBarThickness = 3,
    ScrollBarImageColor3 = C.border,
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
    CanvasSize = UDim2.new(),
    LayoutOrder = 8,
    Parent = PAGE_LOOTED,
})
round(feedContainer, 8)
stroke(feedContainer, C.border, 1)
new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2), Parent = feedContainer })
new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), Parent = feedContainer })

makeBtn(PAGE_LOOTED, "Reset Session Loot Counters", "🔄", Color3.fromRGB(70, 25, 30), 9, function()
    HopperData.LOOT_REPORT_STATS.startTime = os.clock()
    HopperData.LOOT_REPORT_STATS.startHoney = getPlayerHoney()
    HopperData.LOOT_REPORT_STATS.lastHoney = HopperData.LOOT_REPORT_STATS.startHoney
    HopperData.LOOT_REPORT_STATS.sprouts = 0
    HopperData.LOOT_REPORT_STATS.vicious = 0
    HopperData.LOOT_REPORT_STATS.windy = 0
    HopperData.LOOT_REPORT_STATS.meteors = 0
    HopperData.LOOT_REPORT_STATS.planters = 0
    HopperData.LOOT_REPORT_STATS.sproutsByRarity = { basic=0, silver=0, gold=0, diamond=0, epic=0, legendary=0, supreme=0, moon=0 }
    HopperData.LOOT_REPORT_STATS.viciousByKind = { wild=0, rogue=0 }
    HopperData.LOOT_REPORT_STATS.items = {}
    HopperData.LOOT_REPORT_STATS.periodItems = {}
    table.clear(HopperData.LOOT_HISTORY)
    if updateLootedUI then updateLootedUI() end
end)

local lastLootedUIRefresh = 0
updateLootedUI = function()
    if not PAGE_LOOTED.Visible then return end
    local now = os.clock()
    if now - lastLootedUIRefresh < 0.5 then return end
    lastLootedUIRefresh = now
    local curHoney = getPlayerHoney()
    if HopperData.LOOT_REPORT_STATS.startHoney == 0 and curHoney > 0 then
        HopperData.LOOT_REPORT_STATS.startHoney = curHoney
    end
    local totalHoney = math.max(0, curHoney - (HopperData.LOOT_REPORT_STATS.startHoney > 0 and HopperData.LOOT_REPORT_STATS.startHoney or curHoney))
    honeyValLbl.Text = "+" .. formatNumber(totalHoney)
    local totalSprouts=0
    for _,n in pairs(HopperData.report and HopperData.report.sprouts or {}) do totalSprouts+=n end
    sproutsValLbl.Text=tostring(totalSprouts)
    viciousValLbl.Text = tostring(HopperData.LOOT_REPORT_STATS.vicious or 0)

    local uptimeMins = math.floor((os.clock() - HopperData.LOOT_REPORT_STATS.startTime) / 60)
    local h = math.floor(uptimeMins / 60)
    local m = uptimeMins % 60
    uptimeValLbl.Text = (h > 0) and string.format("%dh %dm", h, m) or string.format("%dm", m)

    for rKey, lbl in pairs(sproutCountLabels) do
        local counts=HopperData.report and HopperData.report.sprouts or HopperData.LOOT_REPORT_STATS.sproutsByRarity or {}
        local count=counts[rKey] or 0
        lbl.Text = tostring(count)
    end

    for itemName, lbl in pairs(bagItemLabels) do
        local count = 0
        if HopperData.LOOT_REPORT_STATS.items then
            if itemName == "Gifted Egg" then
                local gains=HopperData.report and HopperData.report.gained or {}
                count=(gains.GiftedSilverEgg or gains["Gifted Silver Egg"] or 0)+(gains.GiftedGoldEgg or gains["Gifted Gold Egg"] or 0)+(gains.GiftedDiamondEgg or gains["Gifted Diamond Egg"] or 0)
            else
                local gains=HopperData.report and HopperData.report.gained or {}
                local key=itemName:gsub(" ","")
                count=gains[itemName] or gains[key] or (itemName=="Ticket" and (gains.Tickets or 0)) or 0
            end
        end
        lbl.Text = tostring(count)
    end

    -- Update feed log
    for _, child in ipairs(feedContainer:GetChildren()) do
        if child:IsA("TextLabel") then child:Destroy() end
    end
    for idx, entry in ipairs(HopperData.LOOT_HISTORY) do
        if idx > 35 then break end
        local tStr = os.date("%X", entry.time or os.time())
        local lbl = new("TextLabel", {
            Size = UDim2.new(1, 0, 0, 16),
            BackgroundTransparency = 1,
            Text = string.format("[%s] %s", tStr, entry.text),
            TextColor3 = (entry.rarity == "ultra") and Color3.fromRGB(255, 215, 0)
                or (entry.rarity == "vicious" and Color3.fromRGB(255, 100, 100))
                or (entry.rarity == "supreme" and Color3.fromRGB(255, 215, 0))
                or C.text,
            Font = (entry.rarity == "ultra" or entry.rarity == "supreme") and Enum.Font.GothamBold or Enum.Font.Gotham,
            TextSize = 9,
            TextXAlignment = Enum.TextXAlignment.Left,
            LayoutOrder = idx,
            Parent = feedContainer,
        })
    end
end

-- ══════════════════════════════════════════════════════════════════════
--  TAB 5: TELEGRAM REMOTE CONTROL & ALERTS
-- ══════════════════════════════════════════════════════════════════════
local PAGE_TELEGRAM = new("Frame", {
    Size = UDim2.new(1, 0, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1,
    Visible = false,
    Parent = content,
})
new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = PAGE_TELEGRAM })

section(PAGE_TELEGRAM, "Telegram Bot Configuration", 1)

local fTgTok = makeField(PAGE_TELEGRAM, "Telegram Bot Token", CONFIG.TELEGRAM_BOT_TOKEN or "", "e.g. 123456789:ABCdef-ghijk...", 2, function(v)
    CONFIG.TELEGRAM_BOT_TOKEN = v; saveNow()
end)

local fTgCId = makeField(PAGE_TELEGRAM, "Your Telegram Chat ID", CONFIG.TELEGRAM_CHAT_ID or "", "e.g. 123456789", 3, function(v)
    CONFIG.TELEGRAM_CHAT_ID = v; saveNow()
end)

makeToggle(PAGE_TELEGRAM, "Enable Remote Command Polling", "Allows you to control this account from phone via Telegram", CONFIG.TELEGRAM_BOT_POLLING ~= false, 4, function(v)
    CONFIG.TELEGRAM_BOT_POLLING = v; saveNow()
end)

makeToggle(PAGE_TELEGRAM, "Instant Ultra-Rare Drop Alerts", "Sends instant phone notification upon looting Mythic Eggs, Star Eggs, Turpentine, etc.", CONFIG.ALERT_ULTRA_RARE_ITEMS ~= false, 5, function(v)
    CONFIG.ALERT_ULTRA_RARE_ITEMS = v; saveNow()
end)

makeBtn(PAGE_TELEGRAM, "Send Test Ping to Telegram", "✈️", C.card, 6, function()
    sendTelegramMessage(string.format("👋 *Test Notification!*\nAccount `%s` connected successfully to BSS Hopper Remote Engine!", player.Name))
end)

section(PAGE_TELEGRAM, "Remote Phone Commands Reference", 10)

local cmdsCard = new("Frame", {
    Size = UDim2.new(1, 0, 0, 110),
    BackgroundColor3 = Color3.fromRGB(16, 20, 28),
    BorderSizePixel = 0,
    LayoutOrder = 11,
    Parent = PAGE_TELEGRAM,
})
round(cmdsCard, 8)
stroke(cmdsCard, C.border, 1)

local cmdLines = {
    "/status   — Full live status (Honey gained, sprouts, ping, current mode, server)",
    "/searcher — Switch account to Searcher mode",
    "/looter   — Switch account to Looter mode",
    "/solo     — Switch account to Solo mode",
    "/pause    — Toggle pause / resume farming",
    "/hop      — Force immediate server hop",
}
for i, line in ipairs(cmdLines) do
    new("TextLabel", {
        Size = UDim2.new(1, -20, 0, 16),
        Position = UDim2.new(0, 10, 0, 6 + (i - 1) * 17),
        BackgroundTransparency = 1,
        Text = line,
        TextColor3 = C.dim,
        Font = Enum.Font.GothamMedium,
        TextSize = 9,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = cmdsCard,
    })
end

-- ══════════════════════════════════════════════════════════════════════
--  TAB NAVIGATION LOGIC
-- ══════════════════════════════════════════════════════════════════════
local pages = {
    main = PAGE_HOME,
    sprouts = PAGE_SPROUTS,
    planters_mobs = PAGE_PLANTERS_MOBS,
    looted = PAGE_LOOTED,
    telegram = PAGE_TELEGRAM,
    configs = PAGE_CONFIGS,
    settings = PAGE_SETTINGS,
}

showPage = function(which)
    if not pages[which] then which = "main" end
    for key, pg in pairs(pages) do pg.Visible = (key == which) end
    for key, button in pairs(tabButtons) do
        button.BackgroundTransparency = key == which and 0 or 1
    end
    content.CanvasPosition = Vector2.new(0, 0)
    if which == "looted" and updateLootedUI then updateLootedUI() end
    if refresh then pcall(refresh) end
end

for key, button in pairs(tabButtons) do
    button.MouseButton1Click:Connect(function()
        if not isOpen then setWindow(true) end
        showPage(key)
    end)
end
showPage("main")

-- ══════════════════════════════════════════════════════════════════════
--  INPUTS & WINDOW CONTROLS
-- ══════════════════════════════════════════════════════════════════════
snake.MouseButton1Click:Connect(function() Hopper.Toggle() end)

local function openMenu()
    if not isOpen then setWindow(true) end
    showPage("main")
end
snake.MouseButton2Click:Connect(openMenu)

UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end
    if input.UserInputType == Enum.UserInputType.MouseButton2 then
        local ok, center = pcall(function() return snake.AbsolutePosition + snake.AbsoluteSize/2 end)
        if ok and center then
            local radius = math.max(snake.AbsoluteSize.X, snake.AbsoluteSize.Y)/2 + 8
            if (Vector2.new(input.Position.X, input.Position.Y) - center).Magnitude <= radius then openMenu() end
        end
    end
end)

UserInputService.InputBegan:Connect(function(inp, gpe)
    if gpe then return end
    if inp.KeyCode == Enum.KeyCode.Escape and isOpen then setWindow(false) end
    if inp.KeyCode == Enum.KeyCode.F then openMenu() end
    if inp.KeyCode == Enum.KeyCode.P then Hopper.Toggle() end
end)

setWindow = function(show)
    isOpen = show
    TweenService:Create(win,
        TweenInfo.new(0.25, Enum.EasingStyle.Quart,
            show and Enum.EasingDirection.Out or Enum.EasingDirection.In),
        { Size = UDim2.new(0, WIN_W, 0, show and WIN_H or HEADER_H) }):Play()
    sidebar.Visible = show
    content.Visible = show
    if closeBtn then
        closeBtn.Text = "×"
        closeBtn.TextColor3 = show and C.dim or C.accent
    end
    if menuToggleBtn then menuToggleBtn.Visible = false end
    hint.Text = show and "LMB: Toggle Bot  •  RMB / F: Menu  •  P: Pause"
        or "Click header or floating icon to expand menu"
    uiState.winOpen = show
    saveNow()
end

snake:GetPropertyChangedSignal("Position"):Connect(function()
    uiState.snakePos = snake.Position
    saveNow()
end)

local function rememberWinPos()
    local cam = workspace.CurrentCamera
    local viewX = cam and cam.ViewportSize.X or 1920
    local viewY = cam and cam.ViewportSize.Y or 1080
    uiState.winPos = UDim2.new(
        win.Position.X.Scale,
        math.max(0, math.min(win.Position.X.Offset, viewX - WIN_W)),
        win.Position.Y.Scale,
        math.max(0, math.min(win.Position.Y.Offset, viewY - 60))
    )
    saveNow()
end

do
    local dragging, dragInput, dragStart, startPos
    head.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1
            or inp.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = inp.Position
            startPos = win.Position
            inp.Changed:Connect(function()
                if inp.UserInputState == Enum.UserInputState.End then
                    dragging = false
                    rememberWinPos()
                end
            end)
        end
    end)
    head.InputChanged:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseMovement
            or inp.UserInputType == Enum.UserInputType.Touch then
            dragInput = inp
        end
    end)
    UserInputService.InputChanged:Connect(function(inp)
        if dragging and inp == dragInput then
            local d = inp.Position - dragStart
            win.Position = UDim2.new(
                startPos.X.Scale, startPos.X.Offset + d.X,
                startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end)
end

-- ══════════════════════════════════════════════════════════════════════
--  SYNC GUI WITH CONFIG & REFRESH
-- ══════════════════════════════════════════════════════════════════════
syncGuiWithConfig = function()
    pcall(function()
        if fDigTool and CONFIG.DIG_TOOL_KEYWORD ~= nil then fDigTool.Text = tostring(CONFIG.DIG_TOOL_KEYWORD) end
        if fBurstTime and CONFIG.BURST_LOOT_TIME ~= nil then fBurstTime.Text = tostring(CONFIG.BURST_LOOT_TIME) end
        if fWindyH and CONFIG.WINDY_HOVER_HEIGHT ~= nil then fWindyH.Text = tostring(CONFIG.WINDY_HOVER_HEIGHT) end
        if fVicH and CONFIG.VICIOUS_HOVER_HEIGHT ~= nil then fVicH.Text = tostring(CONFIG.VICIOUS_HOVER_HEIGHT) end
        if fVicChannel and CONFIG.VICIOUS_CHANNEL_ID ~= nil then fVicChannel.Text = tostring(CONFIG.VICIOUS_CHANNEL_ID) end
        if fDisc and CONFIG.DISCORD_WEBHOOK_URL ~= nil then fDisc.Text = tostring(CONFIG.DISCORD_WEBHOOK_URL) end
        if fTgToken and CONFIG.TELEGRAM_BOT_TOKEN ~= nil then fTgToken.Text = tostring(CONFIG.TELEGRAM_BOT_TOKEN) end
        if fTgChat and CONFIG.TELEGRAM_CHAT_ID ~= nil then fTgChat.Text = tostring(CONFIG.TELEGRAM_CHAT_ID) end
        if fRepInterval and CONFIG.PERIODIC_REPORT_INTERVAL ~= nil then fRepInterval.Text = tostring(CONFIG.PERIODIC_REPORT_INTERVAL) end
        if fMaxP and CONFIG.MAX_PLAYERS ~= nil then fMaxP.Text = tostring(CONFIG.MAX_PLAYERS) end
        if fTag and CONFIG.SELF_TAG ~= nil then fTag.Text = tostring(CONFIG.SELF_TAG) end
        if fUrl and CONFIG.API_URL ~= nil then fUrl.Text = tostring(CONFIG.API_URL) end
        if fKey and CONFIG.API_KEY ~= nil then fKey.Text = tostring(CONFIG.API_KEY) end
        if fHop and CONFIG.HOP_DELAY ~= nil then fHop.Text = tostring(CONFIG.HOP_DELAY) end
        if fPoll and CONFIG.POLL_INTERVAL ~= nil then fPoll.Text = tostring(CONFIG.POLL_INTERVAL) end
        if fWait and CONFIG.BROKEN_WAIT ~= nil then fWait.Text = tostring(CONFIG.BROKEN_WAIT) end
        if fConn and CONFIG.CONNECT_TIMEOUT ~= nil then fConn.Text = tostring(CONFIG.CONNECT_TIMEOUT) end
        if fSprinkler and CONFIG.SPRINKLER_KEYWORD ~= nil then fSprinkler.Text = tostring(CONFIG.SPRINKLER_KEYWORD) end
        if fSprinklerCount and CONFIG.SPRINKLER_COUNT ~= nil then fSprinklerCount.Text = tostring(CONFIG.SPRINKLER_COUNT) end
        if fSlotKeyword and CONFIG.EMPTY_SLOT_KEYWORD ~= nil then fSlotKeyword.Text = tostring(CONFIG.EMPTY_SLOT_KEYWORD) end
        if fHoneyKeyword and CONFIG.MY_HIVE_KEYWORD ~= nil then fHoneyKeyword.Text = tostring(CONFIG.MY_HIVE_KEYWORD) end
        if fWalk and CONFIG.WALK_SPEED_MULT ~= nil then fWalk.Text = tostring(CONFIG.WALK_SPEED_MULT) end
        if fFly and CONFIG.FLY_SPEED ~= nil then fFly.Text = tostring(CONFIG.FLY_SPEED) end
        if fCfgName then fCfgName.Text = tostring(currentActiveConfig or "default") end
        if updateFieldPickerUI then updateFieldPickerUI() end
        if refreshConfigButtons then refreshConfigButtons() end
        if refreshBindsList then refreshBindsList() end
    end)
end

refresh = function()
    if planterHudFrame and planterHudContent and CONFIG.SHOW_PLANTER_HUD~=false and not CONFIG.PLANTER_HUD_COLLAPSED
        and os.clock()-(planterHudFrame:GetAttribute("RefreshedAt") or -10)>=3 then
        planterHudFrame:SetAttribute("RefreshedAt",os.clock())
        pcall(function() refreshPlanterHud(findMyActivePlanters()) end)
    end
    if checkedServersLabel then
        local count,cycle=getServerScanProgress()
        checkedServersLabel.Text=string.format("Shared servers: %d / 1000 · Cycle %d · %s",count,cycle,ServerSync.status)
    end

    if planterEngineLabel then planterEngineLabel.Text=planterState.status end
    if teleportStatusLabel then teleportStatusLabel.Text="Teleport auto-start: "..teleportQueueStatus end
    for k, v in pairs(modeButtons) do
        local on = (k == lastMode and Hopper.Mode ~= nil)
        v.bar.Visible = on
        v.btn.BackgroundColor3 = on and C.cardHi or C.card
        v.title.TextColor3 = on and C.accent or C.text
        if v.outline then
            v.outline.Color = on and C.accent or C.border
            v.outline.Thickness = on and 1.5 or 1
            v.outline.Transparency = on and 0.05 or 0.2
        end
    end

    dot.BackgroundColor3 = Hopper.Mode and C.accent or C.danger
    if readyPill then
        local isActive = (Hopper.Mode ~= nil)
        pillLabel.Text = isActive and "ACTIVE" or "IDLE"
        pillLabel.TextColor3 = isActive and C.accent or C.dim
        pillDot.BackgroundColor3 = isActive and C.accent or C.danger
    end

    if not Hopper.Mode then
        statusVal.Text = "Stopped"
        statusVal.TextColor3 = C.dim
        lastVal.Text = "None"
        lastVal.TextColor3 = C.dim
        return
    end

    local s = Hopper.Mode:GetStats()
    local st = s.currentStatus or ""

    statusVal.Text = st
    statusVal.TextColor3 = (string.find(st,"Error",1,true) or string.find(st,"failed",1,true)) and C.danger or C.accent

    if s.lastTask then
        lastVal.Text = string.format("%s • %ds ago", tostring(s.lastTask.fieldName or "?"), s.lastTask.age or 0)
        lastVal.TextColor3 = C.warn
    elseif s.lastSprout then
        lastVal.Text = tostring(s.lastSprout.fieldName or "Sprout")
        lastVal.TextColor3 = C.accent
    else
        lastVal.Text = "Searching..."
        lastVal.TextColor3 = C.dim
    end
end

task.spawn(function()
    local lastWatch = 0
    while gui and gui.Parent do
        if not alive() then return end
        refresh()
        if Hopper.Mode and os.clock() - lastWatch >= 3 then
            lastWatch = os.clock()
            pcall(Hopper.Supervise)
        end
        task.wait(0.5)
    end
end)
end)


if not guiOk then showFatal(guiErr) end

-- ══════════════════════════════════════════════════════════════════════
--  СТАРТ
-- ══════════════════════════════════════════════════════════════════════
local function boot()
    if not alive() then return end
    Hopper.OnModeChanged = function(mode)
        if HopperData.VALID_MODES[mode] then
            lastMode = mode
            CONFIG.MODE = mode
        end
        showPage("main")
        local accentColor = (C and C.accent) or Color3.fromRGB(70,220,145)
        local normalTextColor = (C and C.text) or Color3.fromRGB(210,218,230)
        for k, v in pairs(modeButtons or {}) do
            if v then
                if v.bar then v.bar.Visible = (k == mode) end
                if v.title then
                    v.title.TextColor3 = (k == mode) and accentColor or normalTextColor
                end
            end
        end
        refresh()
    end

    CONFIG.AUTO_START = true
    local startMode = lastMode
    if not Hopper.instances[startMode] then startMode = CONFIG.MODE end
    if not Hopper.instances[startMode] then startMode = "searcher" end
    ServerSync.start()
    Hopper.SwitchMode(startMode, true)
    saveNow()
    armTeleportPersistence()

    isOpen = true
    setWindow(true)
end

do
    local okBoot, errBoot = pcall(boot)
    if not okBoot then
        log("ERR", "Ошибка запуска: " .. tostring(errBoot))
        if Hopper.OnModeChanged then pcall(function() Hopper.OnModeChanged("off") end) end
    end
end

trace("Запуск завершён")
task.spawn(function()
    local warned=false
    while alive() do
        local shared
        if HAS_FS then
            pcall(function()
                local data=HttpService:JSONDecode(readfile("bss_searcher_render.json"))
                if type(data.disabled)=="boolean" then shared=data.disabled end
            end)
        end
        if shared~=nil and CONFIG.SEARCHER_DISABLE_3D~=shared then
            CONFIG.SEARCHER_DISABLE_3D=shared
            saveNow()
        end
        if Hopper.currentKey=="searcher" and CONFIG.SEARCHER_DISABLE_3D~=nil and not isTeleportInProgress then
            local ok,err=pcall(function()
                HopperData.setRendering(not CONFIG.SEARCHER_DISABLE_3D)
            end)
            if not ok and not warned then
                warned=true
                warn("[Hopper] Searcher rendering failed: " .. tostring(err))
            end
        end
        task.wait(1)
    end
end)

print("=====================================================")
print("  BSS HOPPER v1.1 ЗАГРУЖЕН")
print("  Bypass  : " .. (_G.BSS_BYPASS_ACTIVE and "session_bypass.lua" or "встроенный"))
print("  Тег     : " .. tostring(CONFIG.SELF_TAG))
print("  Бот     : " .. tostring(CONFIG.API_URL))
print("  ЛКМ змейка — вкл/выкл | ПКМ/F — меню | P — вкл/выкл")
print("=====================================================")

if not alive() then return end
_G.BSS_Hopper = {
    Switch = Hopper.SwitchMode,
    Toggle = Hopper.Toggle,
    Open = function() setWindow(true); showPage("main") end,
    Close = function() setWindow(false) end,
    Save = saveNow,
    Mode = function() return lastMode end,
    Destroy = stopEverything,
    Config = CONFIG,
    Bypass = _G.ExtraHopBypass,
    TeleportStatus = function() return teleportQueueStatus end,
}

