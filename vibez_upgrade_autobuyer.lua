--[[
    Vibez's Upgrade Tree â€” Upgrade Autobuyer
    Author: olliE
    Modular state-driven upgrade autobuyer, reset layer controller,
    misc utilities, and JSON config manager with WindUI dashboard.
]]

--// =========================================================================
--// 1. LIFECYCLE & CLEAN RELOAD GUARD
--// =========================================================================

local GLOBAL_KEY = "VibezUpgradeAutobuyer"

local function getGlobalEnv()
    local ok, env = pcall(getgenv)
    if ok and type(env) == "table" then
        return env
    end
    return _G
end

local GlobalEnv = getGlobalEnv()
if type(GlobalEnv[GLOBAL_KEY]) == "table" and type(GlobalEnv[GLOBAL_KEY].destroy) == "function" then
    pcall(GlobalEnv[GLOBAL_KEY].destroy)
end

--// =========================================================================
--// 2. SERVICES & SAFE UTILS
--// =========================================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local GuiService = game:GetService("GuiService")
local TeleportService = game:GetService("TeleportService")
local SoundService = game:GetService("SoundService")
local VirtualUser = game:GetService("VirtualUser")

local LocalPlayer = Players.LocalPlayer

local SafeUtils = {}

function SafeUtils.safeCall(fn, ...)
    if type(fn) ~= "function" then
        return false, "not a function"
    end
    local ok, a, b, c = pcall(fn, ...)
    return ok, a, b, c
end

function SafeUtils.safeFireClickDetector(cd, distance)
    if not cd or typeof(cd) ~= "Instance" or not cd:IsA("ClickDetector") then
        return false, "invalid ClickDetector"
    end
    if type(fireclickdetector) ~= "function" then
        return false, "fireclickdetector unavailable"
    end
    local ok, err = pcall(fireclickdetector, cd, distance or 0)
    return ok, err
end

function SafeUtils.safeFireServer(remote, ...)
    if not remote or typeof(remote) ~= "Instance" or not remote:IsA("RemoteEvent") then
        return false, "invalid RemoteEvent"
    end
    local ok, err = pcall(remote.FireServer, remote, ...)
    return ok, err
end

function SafeUtils.safeInvokeServer(remoteFn, timeoutSec, ...)
    if not remoteFn or typeof(remoteFn) ~= "Instance" or not remoteFn:IsA("RemoteFunction") then
        return false, "invalid RemoteFunction"
    end
    local args = table.pack(...)
    local done = false
    local callOk = false
    local callRes = nil
    task.spawn(function()
        callOk, callRes = pcall(remoteFn.InvokeServer, remoteFn, table.unpack(args, 1, args.n))
        done = true
    end)
    local deadline = os.clock() + math.max(0.5, tonumber(timeoutSec) or 5)
    while not done and os.clock() < deadline do
        task.wait(0.05)
    end
    if not done then
        return false, "timeout"
    end
    return callOk, callRes
end

function SafeUtils.httpPostJson(url, payloadTable)
    local req = (type(syn) == "table" and syn.request)
        or http_request
        or request
        or (type(http) == "table" and http.request)
    if type(req) ~= "function" then
        return false, "HTTP request API unavailable"
    end
    local okEnc, jsonBody = SafeUtils.jsonEncode(payloadTable)
    if not okEnc then
        return false, "JSON encode failed"
    end
    local okReq, resp = pcall(req, {
        Url = url,
        Method = "POST",
        Headers = { ["Content-Type"] = "application/json" },
        Body = jsonBody,
    })
    if not okReq then
        return false, tostring(resp)
    end
    local status = type(resp) == "table" and (tonumber(resp.StatusCode) or tonumber(resp.Status) or 0) or 0
    if status >= 200 and status < 300 then
        return true, status
    end
    return false, "HTTP " .. tostring(status)
end

function SafeUtils.jsonEncode(tbl)
    local ok, res = pcall(HttpService.JSONEncode, HttpService, tbl)
    if ok and type(res) == "string" then
        return true, res
    end
    return false, res
end

function SafeUtils.jsonDecode(str)
    if type(str) ~= "string" or str == "" then
        return false, "empty json"
    end
    local ok, res = pcall(HttpService.JSONDecode, HttpService, str)
    if ok and type(res) == "table" then
        return true, res
    end
    return false, res
end

function SafeUtils.hasFS()
    return type(isfolder) == "function"
        and type(makefolder) == "function"
        and type(isfile) == "function"
        and type(readfile) == "function"
        and type(writefile) == "function"
        and type(listfiles) == "function"
end

function SafeUtils.ensureFolder(path)
    if not SafeUtils.hasFS() then
        return false
    end
    local okExists, exists = pcall(isfolder, path)
    if okExists and exists then
        return true
    end
    local okMake = pcall(makefolder, path)
    return okMake
end

function SafeUtils.readTextFile(path)
    if type(isfile) ~= "function" or type(readfile) ~= "function" then
        return false, nil
    end
    local okExists, exists = pcall(isfile, path)
    if not okExists or not exists then
        return false, nil
    end
    local okRead, content = pcall(readfile, path)
    if okRead and type(content) == "string" then
        return true, content
    end
    return false, nil
end

function SafeUtils.writeTextFile(path, content)
    if type(writefile) ~= "function" then
        return false
    end
    local ok = pcall(writefile, path, content)
    return ok
end

function SafeUtils.deleteFile(path)
    if type(delfile) ~= "function" or type(isfile) ~= "function" then
        return false
    end
    local okExists, exists = pcall(isfile, path)
    if not okExists or not exists then
        return true
    end
    local okDel = pcall(delfile, path)
    return okDel
end

function SafeUtils.shallowCopy(tbl)
    local out = {}
    if type(tbl) == "table" then
        for k, v in pairs(tbl) do
            out[k] = v
        end
    end
    return out
end

function SafeUtils.deepCopy(tbl)
    if type(tbl) ~= "table" then
        return tbl
    end
    local out = {}
    for k, v in pairs(tbl) do
        out[k] = SafeUtils.deepCopy(v)
    end
    return out
end

local SUFFIXES = {
    "", "k", "M", "B", "T", "Qd", "Qn", "Sx", "Sp", "O", "N", "De",
    "UDe", "DDe", "TDe", "QdDe", "QnDe", "SxDe", "SpDe", "OcDe", "NoDe",
    "Vt", "UVt", "DVt", "TVt", "QdVt", "QnVt", "SxVt", "SpVt", "OcVt", "NoVt",
    "Tg", "UTg", "DTg", "TTg", "QdTg", "QnTg", "SxTg", "SpTg", "OcTg", "NoTg",
}

function SafeUtils.formatNumber(n)
    if type(n) ~= "number" or n ~= n or n <= 0 then
        return "0"
    end
    if n == math.huge then
        return "INF"
    end
    if n < 100 then
        return (string.format("%.2f", n):gsub("%.00", ""))
    end
    if n < 1000 then
        return (string.format("%.1f", n):gsub("%.0", ""))
    end
    local tier = math.floor(math.log10(n) / 3)
    if tier + 1 > #SUFFIXES then
        local exp = math.floor(math.log10(n))
        return (string.format("%.2fe%d", n / (10 ^ exp), exp):gsub("%.00e", "e"))
    end
    local scaled = n / (10 ^ (tier * 3))
    return (string.format("%.1f%s", scaled, SUFFIXES[tier + 1]):gsub("%.0", ""))
end

local SUFFIX_POWERS = {
    [""] = 0,
    k = 3, K = 3,
    M = 6, m = 6,
    B = 9, b = 9,
    T = 12, t = 12,
    Qd = 15, Qn = 18, Sx = 21, Sp = 24,
    Oc = 27, O = 27, N = 30, De = 33,
    UDe = 36, DDe = 39, TDe = 42, QdDe = 45, QnDe = 48, SxDe = 51, SpDe = 54, OcDe = 57, NoDe = 60,
    Vt = 63, UVt = 66, DVt = 69, TVt = 72, QdVt = 75, QnVt = 78, SxVt = 81, SpVt = 84, OcVt = 87, NoVt = 90,
    Tg = 93, UTg = 96, DTg = 99, TTg = 102, QdTg = 105, QnTg = 108, SxTg = 111, SpTg = 114, OcTg = 117, NoTg = 120,
}

function SafeUtils.parseFormattedNumber(text)
    if type(text) ~= "string" then
        return nil
    end
    local cleaned = text:gsub(",", "")
    local sciBase, sciExp = string.match(cleaned, "([%d%.]+)[eE]%+?(%d+)")
    if sciBase and sciExp then
        local b = tonumber(sciBase)
        local e = tonumber(sciExp)
        if b and e then
            return b * (10 ^ e)
        end
    end
    local numStr, suffix = string.match(cleaned, "([%d%.]+)%s*(%a*)")
    if not numStr then
        return nil
    end
    local val = tonumber(numStr)
    if not val then
        return nil
    end
    suffix = suffix or ""
    local pow = SUFFIX_POWERS[suffix]
    if pow == nil and suffix ~= "" then
        local first = string.sub(suffix, 1, 1)
        local lower = string.lower(suffix)
        if lower == "k" or lower == "m" or lower == "b" or lower == "t" then
            pow = SUFFIX_POWERS[lower]
        elseif SUFFIX_POWERS[first] ~= nil then
            pow = SUFFIX_POWERS[first]
        else
            pow = 0
        end
    end
    return val * (10 ^ (pow or 0))
end

function SafeUtils.formatDuration(seconds)
    local s = math.max(0, math.floor(tonumber(seconds) or 0))
    local m = math.floor(s / 60)
    local rem = s % 60
    if m > 0 then
        return string.format("%dm %02ds", m, rem)
    end
    return string.format("%ds", rem)
end

function SafeUtils.formatETA(current, target, ratePerSec)
    if type(current) ~= "number" or type(target) ~= "number" then
        return "N/A"
    end
    if current >= target then
        return "READY"
    end
    if type(ratePerSec) ~= "number" or ratePerSec <= 0 then
        return "∞ (0/s)"
    end
    local sec = math.ceil((target - current) / ratePerSec)
    if sec > 86400 * 99 then
        return ">99d"
    end
    if sec < 60 then
        return string.format("%ds", sec)
    elseif sec < 3600 then
        return string.format("%dm %02ds", math.floor(sec / 60), sec % 60)
    elseif sec < 86400 then
        local h = math.floor(sec / 3600)
        local m = math.floor((sec % 3600) / 60)
        return string.format("%dh %02dm", h, m)
    else
        local d = math.floor(sec / 86400)
        local h = math.floor((sec % 86400) / 3600)
        return string.format("%dd %dh", d, h)
    end
end

function SafeUtils.getGuiContainer()
    if type(gethui) == "function" then
        local ok, hui = pcall(gethui)
        if ok and typeof(hui) == "Instance" then
            return hui
        end
    end
    return CoreGui
end

--// =========================================================================
--// 3. RUNTIME STATE, JANITOR & DEFAULT CONFIG
--// =========================================================================

local TREE_ORDER = {
    "Basic",
    "Rebirth",
    "Extra",
    "UselessRebirth",
    "Sacrifice",
    "Ascension",
    "Blackhole",
    "Halloween",
    "Million",
    "Desert",
    "Cactus",
}

local RESET_LAYER_DEFS = {
    { id = "Rebirth", label = "Auto Rebirth", remote = "TriggerRebirth", isClickButton = false },
    { id = "Prestige", label = "Auto Prestige", remote = nil, isClickButton = true },
    { id = "Sacrifice", label = "Auto Sacrifice", remote = "TriggerSacrifice", isClickButton = false },
    { id = "Ascension", label = "Auto Ascension", remote = "TriggerAscension", isClickButton = false },
    { id = "DarkMatter", label = "Auto Dark Matter", remote = "DarkMatterRequest", isClickButton = false },
    { id = "Reboot", label = "Auto Reboot", remote = "RebootRequest", isClickButton = false },
    { id = "UselessRebirth", label = "Auto Useless Rebirth", remote = "TriggerUselessRebirth", isClickButton = false },
    { id = "Zombie", label = "Auto Zombify", remote = "ZombieRequest", isClickButton = false },
    { id = "Ghost", label = "Auto Ghost", remote = "GhostRequest", isClickButton = false },
    { id = "HalloweenLoop", label = "Auto Halloween Loop", remote = "HalloweenLoopRequest", isClickButton = false },
}

local TREE_BRANCH = {
    Basic = "Main",
    Rebirth = "Main",
    Sacrifice = "Main",
    Ascension = "Main",
    Blackhole = "Main",
    Extra = "Useless",
    UselessRebirth = "Useless",
    Halloween = "Halloween",
    Million = "Million",
    Desert = "Studs",
    Cactus = "Studs",
}

local RESET_BRANCH_ORDER = { "Main", "Useless", "Halloween" }

local RESET_BRANCH_PRIORITY = {
    Main = { "Reboot", "DarkMatter", "Ascension", "Sacrifice", "Prestige", "Rebirth" },
    Useless = { "UselessRebirth" },
    Halloween = { "HalloweenLoop", "Ghost", "Zombie" },
}

local LAYER_BRANCH = {
    Rebirth = "Main",
    Prestige = "Main",
    Sacrifice = "Main",
    Ascension = "Main",
    DarkMatter = "Main",
    Reboot = "Main",
    UselessRebirth = "Useless",
    Zombie = "Halloween",
    Ghost = "Halloween",
    HalloweenLoop = "Halloween",
}

local LAYER_REWARD_STAT = {
    Rebirth = "RebirthPoints",
    Prestige = "Prestige",
    Sacrifice = "Sacrifices",
    Ascension = "Ascensions",
    DarkMatter = "DarkMatter",
    Reboot = "Reboot",
    UselessRebirth = "UselessRebirthPoints",
    Zombie = "Zombies",
    Ghost = "Ghosts",
    HalloweenLoop = "HalloweenLoop",
}

local DEFAULT_CONFIG = {
    AutoBuyEnabled = false,
    AutoBuyUselessTree = false,
    ScanInterval = 0.15,
    MaxBuysPerTick = 10,
    Strategy = "Cheapest", -- "Cheapest", "Most Expensive", "Tree Order", "Nearest"
    CurrencyReservePct = 0,
    AllowRemoteClick = true,
    ClickRange = 115,
    AutoTP = false,
    ApproachSettleDelay = 0.08,
    ReturnToOrigin = true,
    EnabledTrees = {
        Basic = true,
        Rebirth = true,
        Extra = true,
        UselessRebirth = true,
        Sacrifice = true,
        Ascension = true,
        Blackhole = true,
        Halloween = true,
        Million = true,
        Desert = true,
        Cactus = true,
    },

    -- Reset Layers (ALL OFF BY DEFAULT)
    ResetTimerEnabled = true,
    ResetCountdownSeconds = 15,
    ResetCooldownSeconds = 3,
    ResetLayerCooldowns = {
        Rebirth = 3,
        Prestige = 3,
        Sacrifice = 3,
        Ascension = 3,
        DarkMatter = 3,
        Reboot = 3,
        UselessRebirth = 3,
        Zombie = 3,
        Ghost = 3,
        HalloweenLoop = 3,
    },
    ResetRequireBuySinceReset = true,
    ResetWaitUntilNoUpgrades = true,
    ResetSmartRoiEnabled = false,
    ResetMinGainMultiplier = 1.0,
    ResetWaitByBranch = {
        Main = true,
        Useless = true,
        Halloween = true,
    },
    ResetMinPendingGain = {
        Rebirth = 0,
        Sacrifice = 0,
        Ascension = 0,
        UselessRebirth = 0,
    },
    ResetLayers = {
        Rebirth = false,
        Prestige = false,
        Sacrifice = false,
        Ascension = false,
        DarkMatter = false,
        Reboot = false,
        UselessRebirth = false,
        Zombie = false,
        Ghost = false,
        HalloweenLoop = false,
    },

    -- Studs Automation (ALL ACTIVE AUTOMATION OFF BY DEFAULT)
    AutoStudClick = false,
    StudClickExtraDelay = 0.02,
    AutoStudUpgrades = false,
    StudUpgradeBuyMax = true,
    StudUpgradePriority = "Cooldown > Mult > Gain",
    EnabledStudUpgrades = {
        StudGain = true,
        StudMultiplier = true,
        StudCooldown = true,
    },
    StudifySaveThresholdPct = 0,
    AutoBuyStudTrees = false,
    AutoStudify = false,
    StudifyWaitForDesert = false,
    AutoCactusReset = false,
    CactusWaitForDesert = false,
    AutoSnowstorm = false,
    AutoSingularity = false,
    StudResetCooldown = 1.5,
    StudResetCooldowns = {
        Studify = 1.5,
        Cactus = 1.5,
        Snowstorm = 1.5,
        Singularity = 1.5,
    },

    -- Events Automation (1M Event & Halloween — ALL ACTIVE AUTOMATION OFF BY DEFAULT)
    AutoBuyMillionTree = false,
    EnabledMillionSubtrees = {
        Visits = true,
        Likes = true,
        Ccu = true,
    },
    MillionWaitUntilNoUpgrades = true,
    MillionRlWaitNoUpgrades = {
        Update = true,
        Ccuify = true,
        NewGame = true,
    },
    AutoMillionUpdate = false,
    MillionUpdateWaitForUpgrades = false,
    AutoCcuify = false,
    MinCcuifyGain = 0,
    CcuifyWaitForUpgrades = false,
    AutoNewGame = false,
    EventResetCooldowns = {
        Update = 1.5,
        Ccuify = 2.0,
        NewGame = 2.0,
    },
    AutoBuyHalloweenTree = false,
    EnabledHalloweenSubtrees = {
        Pumpkins = true,
        Zombies = true,
        Ghosts = true,
    },
    HalloweenWaitUntilNoUpgrades = true,
    HalloweenRlWaitNoUpgrades = {
        Zombie = true,
        Ghost = true,
        HalloweenLoop = true,
    },
    HalloweenBypassGlobalTimer = false,

    -- Misc
    WalkSpeedEnabled = false,
    WalkSpeed = 32,
    JumpPowerEnabled = false,
    JumpPower = 60,
    InfiniteJump = false,
    FlightEnabled = false,
    FlightSpeed = 75,
    NoclipEnabled = false,
    Fullbright = false,
    NoFog = false,
    FOVEnabled = false,
    FOVValue = 90,
    UnlockMaxZoom = false,
    GpuOptimizer = false,
    FPSCapEnabled = false,
    FPSCap = 60,
    BlackScreen = false,
    AutoCollectAtoms = false,
    AtomCollectInterval = 0.5,
    AtomSyncCooldown = true,
    AtomCleanVisuals = false,
    AntiAfkEnabled = false,
    AutoReconnect = false,
    AutoQueueOnTeleport = false,
    ReconnectScriptUrl = "",
    BlockJumpscares = false,

    -- Extras & Webhooks (ALL ACTIVE AUTOMATION OFF BY DEFAULT)
    AutoRedeemCodes = false,
    AutoEquipNametag = false,
    PreferredNametag = "",
    WebhookEnabled = false,
    WebhookUrl = "",
    WebhookMinIntervalSec = 15,
    WebhookMilestones = {
        Reboot = true,
        Prestige = true,
        Studify = true,
        Singularity = true,
        Snowstorm = true,
        MillionUpdate = true,
        Ccuify = true,
        NewGame = true,
        HalloweenLoop = true,
    },
}

local Config = SafeUtils.deepCopy(DEFAULT_CONFIG)

local State = {
    Running = true,
    RunSerial = (tonumber(GlobalEnv.__VIBEZ_RUN_SERIAL) or 0) + 1,
    UIReady = false,
    ApplyingConfig = false,
    ApplySeq = 0,

    Connections = {},
    Overlays = {},
    Window = nil,

    LastUpgradeBoughtAt = os.clock(),
    LastUpgradeBoughtAtByBranch = {
        Main = os.clock(),
        Useless = os.clock(),
        Halloween = os.clock(),
        Million = os.clock(),
        Studs = os.clock(),
    },
    LastBuyTickAt = 0,
    SessionBuys = 0,
    TotalTickRuns = 0,
    LastResetAt = 0,
    LastResetAtByBranch = {
        Main = 0,
        Useless = 0,
        Halloween = 0,
        Million = 0,
        Studs = 0,
    },
    LastResetLayer = "None",
    LastActionMessage = "Idle (fail-closed on startup)",
    ActivityLog = {},

    SessionStudClicks = 0,
    SessionStudUpgrades = 0,
    LastStudAction = "Idle",
    LastEventAction = "Idle",

    NodeAttempts = {},
    Rates = {
        Points = 0,
        RebirthPoints = 0,
        Sacrifices = 0,
        Ascensions = 0,
        AscensionPoints = 0,
        Matter = 0,
        Pumpkins = 0,
        SandStuds = 0,
        Visits = 0,
        Likes = 0,
        CcuGain = 0,
    },

    OriginCFrame = nil,
    MovedByAutoTP = false,

    OriginalLighting = nil,
    OriginalFog = nil,
    OriginalFOV = nil,
    OriginalMaxZoom = nil,
    Original3DRender = true,
    BodyVelocity = nil,
    BodyGyro = nil,
    BlackScreenGui = nil,

    SessionStartTime = os.clock(),
    AtomsCollectedSession = 0,
    ActiveAtomsFolder = nil,
    LastAtomsFolderLookup = 0,
    DisabledIdleConns = {},
    OwnIdleConn = nil,
    OriginalJumpscareVolume = nil,
    Reconnecting = false,
    TeleportQueued = false,
    LastCodeStatus = "Idle",
    WebhooksSent = 0,
    LastWebhookStatus = "Idle",
}
GlobalEnv.__VIBEZ_RUN_SERIAL = State.RunSerial

local function trackConn(conn)
    if conn then
        table.insert(State.Connections, conn)
    end
    return conn
end

local function logActivity(msg)
    local stamp = os.date("%H:%M:%S")
    table.insert(State.ActivityLog, 1, string.format("[%s] %s", stamp, tostring(msg)))
    if #State.ActivityLog > 14 then
        table.remove(State.ActivityLog)
    end
    State.LastActionMessage = tostring(msg)
end

--// =========================================================================
--// 4. STUD CONFIG LOADER & GAME STATE READER (LIVE DATA)
--// =========================================================================

local cachedStudConfig = nil

local function buildStudConfigFallback()
    local t = {
        REQUIRED_REBOOT = 10,
        BASE_GAIN = 1,
        BASE_MULTIPLIER = 1,
        BASE_COOLDOWN = 1,
        MIN_COOLDOWN = 0.1,
        COOLDOWN_PER_LEVEL = 0.1,
        XP_PER_CLICK = 1,
        BASE_XP_GOAL = 10,
        XP_GOAL_GROWTH = 10,
        LEVEL_STUD_MULT = 2,
        DESERT_REQUIRED_STUDIFY = 5,
        BASE_SAND_PER_SECOND = 1,
        DESERT_DEFAULT_CURRENCY = "SandStuds",
        SNOWY_REQUIRED_STUDIFY = 10,
        SNOWSTORM_REWARDS = { StudMult = 5, SandMult = 5, UnlocksCactus = true },
        CACTUS_REQUIRED_STUDIFY = 7,
        CACTUS_RESET_COST = 100000000,
        SINGULARITY_UNLOCK_BUTTON = "Button8",
        SINGULARITY_REWARDS = {
            Studs = 3,
            StudXP = 5,
            SandStuds = 2,
        },
        UpgradeOrder = { "StudGain", "StudMultiplier", "StudCooldown" },
        Upgrades = {
            StudGain = {
                LevelStat = "StudGainLevel",
                CapBonusStat = "StudGainCapBonus",
                StudifyCapKey = "GainCapBonus",
                BaseMaxLevel = 9,
                BaseCost = 10,
                CostGrowth = 1.25,
            },
            StudMultiplier = {
                LevelStat = "StudMultiplierLevel",
                CapBonusStat = "StudMultiplierCapBonus",
                StudifyCapKey = "MultCapBonus",
                BaseMaxLevel = 9,
                BaseCost = 100,
                CostGrowth = 3,
            },
            StudCooldown = {
                LevelStat = "StudCooldownLevel",
                BaseMaxLevel = 9,
                BaseCost = 100,
                CostGrowth = 2.5,
            },
        },
        StudifyTiers = {
            { Cost = 2500000, StudMult = 2, GainCapBonus = 10, MultCapBonus = 10 },
            { Cost = 250000000, StudMult = 2, AutoClickInterval = 1 },
            { Cost = 1000000000, StudMult = 3, GainCapBonus = 30 },
            { Cost = 100000000000, StudMult = 3, MultCapBonus = 5, AutoClickInterval = 0.25 },
            { Cost = 25000000000000, StudMult = 2 },
            { Cost = 500000000000000, StudMult = 4, SandMult = 2, MultCapBonus = 10 },
            { Cost = 1E+18, StudMult = 2, UnlockDesertButtons = { "Button10" } },
            { Cost = 5E+20, SandMult = 2, MultCapBonus = 15, AutoClickInterval = 0.1 },
            { Cost = 5E+25, AutobuyUpgrades = true, GainCapBonus = 200 },
            { Cost = 5E+26 },
        },
        DesertButtons = {
            Button1 = { StartSand = true, Currency = "Studs" },
            Button2 = { SandMult = 2 },
            Button3 = { SandMult = 1.5 },
            Button4 = { SandMult = 5 },
            Button5 = { SandMult = 2 },
            Button6 = { SandMult = 4 },
            Button7 = { SandMult = 1.25 },
            Button8 = { SandMult = 8 },
            Button9 = { StudMult = 10 },
            Button10 = { SandMult = 3 },
            Button11 = { SandMult = 2 },
            Button12 = { SandMult = 1.4 },
            Button13 = { SandMult = 2 },
            Button14 = { SandMult = 10 },
            Button15 = { StudMult = 100 },
        },
        CactusButtons = {
            Button1 = { SandMult = 2 },
            Button2 = { SandMult = 2 },
            Button3 = { CactusMult = 2 },
            Button4 = { CactusMult = 2 },
            Button5 = { SandMult = 2 },
            Button6 = { SandMult = 2 },
            Button7 = { CactusMult = 2 },
            Button8 = {},
        },
    }
    t.MAX_STUDIFY = #t.StudifyTiers

    function t.read(hs, statName)
        local obj = hs and hs:FindFirstChild(statName)
        return (obj and obj:IsA("ValueBase") and type(obj.Value) == "number") and obj.Value or 0
    end

    function t.hasSnowstormed(hs)
        return t.read(hs, "Snowstorm") >= 1
    end

    function t.hasSingularity(hs)
        return t.read(hs, "Singularity") >= 1
    end

    function t.isSnowyUnlocked(hs)
        return t.hasSnowstormed(hs) or t.hasSingularity(hs) or t.read(hs, "Studify") >= t.SNOWY_REQUIRED_STUDIFY
    end

    function t.canSnowstorm(hs)
        return not t.hasSnowstormed(hs) and t.read(hs, "Studify") >= t.SNOWY_REQUIRED_STUDIFY
    end

    function t.getSnowstormMultiplier(hs, key)
        if t.hasSnowstormed(hs) then
            return t.SNOWSTORM_REWARDS[key] or 1
        end
        return 1
    end

    function t.getSingularityMultiplier(hs, key)
        if t.hasSingularity(hs) then
            return t.SINGULARITY_REWARDS[key] or 1
        end
        return 1
    end

    function t.isCactusUnlocked(hs)
        return t.hasSnowstormed(hs) and t.read(hs, "Studify") >= t.CACTUS_REQUIRED_STUDIFY
    end

    local function cactusProduct(ownedCactus, key)
        local prod = 1
        if not ownedCactus then
            return prod
        end
        for btnName, info in pairs(t.CactusButtons) do
            if info[key] and ownedCactus:FindFirstChild(btnName) then
                prod *= info[key]
            end
        end
        return prod
    end

    function t.getCactusGain(ownedCactus)
        return cactusProduct(ownedCactus, "CactusMult")
    end

    function t.getCactusSandMultiplier(ownedCactus)
        return cactusProduct(ownedCactus, "SandMult")
    end

    function t.isCactusButtonUnlocked(btnName, hs, parents, ownedCactus)
        if not t.isCactusUnlocked(hs) then
            return false
        end
        if btnName == "Button1" then
            return true
        end
        if parents and ownedCactus then
            for _, p in ipairs(parents) do
                if ownedCactus:FindFirstChild(p) then
                    return true
                end
            end
        end
        return false
    end

    function t.getStudifyBonus(studify, key)
        local total = 0
        for i = 1, math.min(studify, t.MAX_STUDIFY) do
            total += t.StudifyTiers[i][key] or 0
        end
        return total
    end

    function t.getStudifyMultiplier(studify)
        local prod = 1
        for i = 1, math.min(studify, t.MAX_STUDIFY) do
            prod *= t.StudifyTiers[i].StudMult or 1
        end
        return prod
    end

    function t.getStudifySandMultiplier(studify)
        local prod = 1
        for i = 1, math.min(studify, t.MAX_STUDIFY) do
            prod *= t.StudifyTiers[i].SandMult or 1
        end
        return prod
    end

    function t.getStudifyCost(studify)
        local tier = t.StudifyTiers[studify + 1]
        return tier and tier.Cost or nil
    end

    function t.getMaxLevel(upgradeId, hs)
        local upg = t.Upgrades[upgradeId]
        local bonus = upg.CapBonusStat and t.read(hs, upg.CapBonusStat) or 0
        if upg.StudifyCapKey then
            bonus += t.getStudifyBonus(t.read(hs, "Studify"), upg.StudifyCapKey)
        end
        return upg.BaseMaxLevel + bonus
    end

    function t.getCost(upgradeId, lv)
        local upg = t.Upgrades[upgradeId]
        return math.round(upg.BaseCost * (upg.CostGrowth ^ lv))
    end

    function t.getGain(lv)
        return t.BASE_GAIN + lv
    end

    function t.getMultiplier(lv)
        return t.BASE_MULTIPLIER * (2 ^ lv)
    end

    function t.getCooldown(lv)
        return math.max(t.MIN_COOLDOWN, math.round((t.BASE_COOLDOWN - t.COOLDOWN_PER_LEVEL * lv) * 10) / 10)
    end

    function t.getXpGoal(lv)
        return t.BASE_XP_GOAL * (t.XP_GOAL_GROWTH ^ lv)
    end

    function t.getDesertCurrency(btnName)
        local info = t.DesertButtons[btnName]
        return (info and info.Currency) or t.DESERT_DEFAULT_CURRENCY
    end

    function t.getDesertGateTier(btnName)
        for idx, tier in ipairs(t.StudifyTiers) do
            if tier.UnlockDesertButtons and table.find(tier.UnlockDesertButtons, btnName) then
                return idx
            end
        end
        return nil
    end

    function t.isDesertButtonUnlocked(btnName, studify, parents, ownedDesert)
        if studify < t.DESERT_REQUIRED_STUDIFY then
            return false
        end
        local gateTier = t.getDesertGateTier(btnName)
        if gateTier and studify < gateTier then
            return false
        end
        if btnName == "Button1" then
            return true
        end
        local hasParents = parents ~= nil and #parents > 0
        if hasParents and ownedDesert then
            for _, p in ipairs(parents) do
                if ownedDesert:FindFirstChild(p) then
                    return true
                end
            end
        end
        return (gateTier ~= nil) and (not hasParents)
    end

    function t.getSandPerSecond(hs, ownedDesert)
        if not ownedDesert then
            return 0
        end
        local rate = t.BASE_SAND_PER_SECOND
        local started = false
        for btnName, info in pairs(t.DesertButtons) do
            if ownedDesert:FindFirstChild(btnName) then
                if info.StartSand then
                    started = true
                end
                if info.SandMult then
                    rate *= info.SandMult
                end
            end
        end
        if not started then
            return 0
        end
        local parent = hs and hs.Parent
        local ownedCactus = parent and parent:FindFirstChild("OwnedCactusButtons")
        return rate
            * t.getStudifySandMultiplier(t.read(hs, "Studify"))
            * t.getSnowstormMultiplier(hs, "SandMult")
            * t.getCactusSandMultiplier(ownedCactus)
            * t.getSingularityMultiplier(hs, "SandStuds")
    end

    function t.getDesertStudMultiplier(ownedDesert)
        if not ownedDesert then
            return 1
        end
        local prod = 1
        for btnName, info in pairs(t.DesertButtons) do
            if info.StudMult and ownedDesert:FindFirstChild(btnName) then
                prod *= info.StudMult
            end
        end
        return prod
    end

    function t.getStudsPerClick(hs)
        local parent = hs and hs.Parent
        local ownedDesert = parent and parent:FindFirstChild("OwnedDesertButtons")
        local gain = t.getGain(t.read(hs, "StudGainLevel"))
        local mult = t.getMultiplier(t.read(hs, "StudMultiplierLevel"))
        local lvMult = t.LEVEL_STUD_MULT ^ t.read(hs, "StudLevel")
        local studifyMult = t.getStudifyMultiplier(t.read(hs, "Studify"))
        local desertMult = t.getDesertStudMultiplier(ownedDesert)
        local snowMult = t.getSnowstormMultiplier(hs, "StudMult")
        local singMult = t.getSingularityMultiplier(hs, "Studs")
        return gain * mult * lvMult * studifyMult * desertMult * snowMult * singMult
    end

    function t.canSingularity(hs, ownedCactus)
        return not t.hasSingularity(hs) and (ownedCactus ~= nil and ownedCactus:FindFirstChild(t.SINGULARITY_UNLOCK_BUTTON) ~= nil)
    end

    return t
end

local function getStudConfig()
    if type(cachedStudConfig) == "table" then
        return cachedStudConfig
    end
    local mod = ReplicatedStorage:FindFirstChild("StudConfig")
    if mod and mod:IsA("ModuleScript") then
        local ok, loaded = pcall(require, mod)
        if ok and type(loaded) == "table" then
            cachedStudConfig = loaded
            return cachedStudConfig
        end
    end
    cachedStudConfig = buildStudConfigFallback()
    return cachedStudConfig
end

local MILLION_UPDATE_REQ = {
    Button15 = 4,
    Button16 = 4,
    Button17 = 4,
    Button18 = 10,
    Button11l = 7,
    Button12l = 7,
    Button13l = 7,
}

local MILLION_ROOTS = {
    Button1 = true,
    Button1l = true,
    Button15 = true,
    Button18 = true,
    Button11l = true,
    Button1c = true,
    Button2c = true,
    Button3c = true,
}

local MILLION_UPDATE_COSTS = {
    1e6,
    2.5e6,
    1e8,
    4e8,
    1e10,
    1e11,
    1e12,
    1e13,
    1e14,
    2.5e14,
}

local CCUIFY_MIN_VISITS = 1e15

local TREE_DEFS = {
    {
        id = "Basic",
        wsFolder = "Buttons",
        ownedFolder = "OwnedBasicButtons",
        boughtEvent = "BasicButtonBought",
        root = "Button1",
        excluded = {},
    },
    {
        id = "Rebirth",
        wsFolder = "RebirthButtons",
        ownedFolder = "OwnedRebirthButtons",
        boughtEvent = "RebirthButtonBought",
        root = "Button1",
        excluded = { RebirthButton = true, PrestigeButton1 = true },
    },
    {
        id = "Extra",
        wsFolder = "ExtraButtons",
        ownedFolder = "OwnedExtraButtons",
        boughtEvent = "ExtraButtonBought",
        root = "Button1",
        excluded = {},
    },
    {
        id = "UselessRebirth",
        wsFolder = "UselessRebirthButtons",
        ownedFolder = "OwnedUselessRebirthButtons",
        boughtEvent = "UselessRebirthButtonBought",
        root = "Button1",
        excluded = { UselessRebirthButton = true },
    },
    {
        id = "Sacrifice",
        wsFolder = "SacrificeButtons",
        ownedFolder = "OwnedSacrificeButtons",
        boughtEvent = "SacrificeButtonBought",
        root = "Button1",
        excluded = { SacrificeButton = true },
    },
    {
        id = "Ascension",
        wsFolder = "AscensionButtons",
        ownedFolder = "OwnedAscensionButtons",
        boughtEvent = "AscensionButtonBought",
        root = "Button1a",
        excluded = { AscensionButton = true },
    },
    {
        id = "Blackhole",
        wsFolder = "BlackholeButtons",
        ownedFolder = "OwnedBlackholeButtons",
        boughtEvent = "BlackholeButtonBought",
        root = "Button1at",
        excluded = { AscensionButton = true },
    },
    {
        id = "Halloween",
        wsFolder = "HalloweenButtons",
        ownedFolder = "OwnedHalloweenButtons",
        boughtEvent = "HalloweenButtonBought",
        root = "Button1p",
        excluded = {},
    },
    {
        id = "Million",
        wsFolder = "MillionButtons",
        ownedFolder = "OwnedMillionButtons",
        boughtEvent = "MillionButtonBought",
        root = "Button1",
        excluded = { CcuifyButton = true },
    },
    {
        id = "Desert",
        wsFolder = "DesertButtons",
        ownedFolder = "OwnedDesertButtons",
        boughtEvent = "DesertButtonBought",
        root = "Button1",
        excluded = {},
    },
    {
        id = "Cactus",
        wsFolder = "CactusButtons",
        ownedFolder = "OwnedCactusButtons",
        boughtEvent = "CactusButtonBought",
        root = "Button1",
        excluded = { CactusButton = true },
    },
}

local GameState = {}

local function getNumberStat(folder, name)
    if not folder then
        return 0
    end
    local obj = folder:FindFirstChild(name)
    if obj and obj:IsA("ValueBase") and type(obj.Value) == "number" then
        return obj.Value
    end
    return 0
end

local function getOwnedSet(folderName)
    local set = {}
    local f = LocalPlayer and LocalPlayer:FindFirstChild(folderName)
    if f then
        for _, child in ipairs(f:GetChildren()) do
            set[child.Name] = true
        end
    end
    return set
end

local function countSet(set)
    local n = 0
    for _ in pairs(set) do
        n += 1
    end
    return n
end

local function resolveCurrencyForButton(treeId, btnName)
    if treeId == "Basic" then
        return "Points"
    elseif treeId == "Rebirth" then
        return "RebirthPoints"
    elseif treeId == "Extra" then
        if string.find(btnName, "^UselessButton") or string.find(btnName, "^UslessButton") then
            return "UselessPoints"
        end
        return "Points"
    elseif treeId == "UselessRebirth" then
        return "UselessRebirthPoints"
    elseif treeId == "Sacrifice" then
        return "Sacrifices"
    elseif treeId == "Ascension" then
        if string.find(btnName, "ap") then
            return "AscensionPoints"
        elseif string.find(btnName, "a") then
            return "Ascensions"
        end
        return "Sacrifices"
    elseif treeId == "Blackhole" then
        local suffix = string.match(btnName, "^Button%d+(%a+)$")
        if suffix == "rt" then
            return "RebootTokens"
        elseif suffix == "at" then
            return "Atoms"
        elseif suffix == "m" then
            return "Matter"
        end
        return "DarkMatter"
    elseif treeId == "Halloween" then
        if string.find(btnName, "p") then
            return "Pumpkins"
        elseif string.find(btnName, "z") then
            return "Zombies"
        end
        return "Ghosts"
    elseif treeId == "Million" then
        local suffix = string.match(btnName, "^Button%d+(%a*)$")
        if suffix == "l" then
            return "Likes"
        elseif suffix == "c" then
            return "Ccu"
        end
        return "Visits"
    elseif treeId == "Desert" then
        return getStudConfig().getDesertCurrency(btnName)
    elseif treeId == "Cactus" then
        return "Cactus"
    end
    return "Points"
end

local function isResetTriggerName(treeDef, btnName)
    if treeDef.excluded[btnName] then
        return true
    end
    if string.find(btnName, "^PrestigeButton") then
        return true
    end
    return false
end

local function parseOrderNum(btnName)
    local num = string.match(btnName, "(%d+)")
    return tonumber(num) or 999999
end

local function readButtonTexts(model)
    local btnPart = model:FindFirstChild("Button")
    if not btnPart then
        return model.Name, ""
    end
    local sg = btnPart:FindFirstChild("SurfaceGui")
    local frame = sg and sg:FindFirstChild("Frame")
    if not frame then
        return model.Name, ""
    end
    local uName = frame:FindFirstChild("UpgradeName")
    local uNum = frame:FindFirstChild("UpgradeNumber")
    local title = (uName and uName:IsA("TextLabel") and uName.Text ~= "") and uName.Text or model.Name
    local numTag = (uNum and uNum:IsA("TextLabel")) and uNum.Text or ""
    return title, numTag
end

local function collectNextButtons(model, outSet)
    local bs = model:FindFirstChild("ButtonStuff")
    local nb = bs and bs:FindFirstChild("NextButtons")
    if not nb then
        return
    end
    for _, nv in ipairs(nb:GetChildren()) do
        if nv:IsA("ObjectValue") then
            local targetName = (nv.Value and nv.Value.Name) or nv.Name
            if type(targetName) == "string" and targetName ~= "" then
                outSet[targetName] = true
            end
        end
    end
end

function GameState:GetCurrencies()
    local ls = LocalPlayer and LocalPlayer:FindFirstChild("leaderstats")
    local hs = LocalPlayer and LocalPlayer:FindFirstChild("HiddenStats")
    return {
        Points = getNumberStat(ls, "Points"),
        Level = getNumberStat(ls, "Level"),
        RebirthPoints = getNumberStat(hs, "RebirthPoints"),
        Prestige = getNumberStat(hs, "Prestige"),
        Sacrifices = getNumberStat(hs, "Sacrifices"),
        Ascensions = getNumberStat(hs, "Ascensions"),
        AscensionPoints = getNumberStat(hs, "AscensionPoints"),
        UselessPoints = getNumberStat(hs, "UselessPoints"),
        UselessRebirthPoints = getNumberStat(hs, "UselessRebirthPoints"),
        Atoms = getNumberStat(hs, "Atoms"),
        Matter = getNumberStat(hs, "Matter"),
        DarkMatter = getNumberStat(hs, "DarkMatter"),
        Reboot = getNumberStat(hs, "Reboot"),
        RebootTokens = getNumberStat(hs, "RebootTokens"),
        Pumpkins = getNumberStat(hs, "Pumpkins"),
        Zombies = getNumberStat(hs, "Zombies"),
        Ghosts = getNumberStat(hs, "Ghosts"),
        HalloweenLoop = getNumberStat(hs, "HalloweenLoop"),
        XP = getNumberStat(hs, "XP"),
        Studs = getNumberStat(hs, "Studs"),
        StudLevel = getNumberStat(hs, "StudLevel"),
        StudXP = getNumberStat(hs, "StudXP"),
        StudGainLevel = getNumberStat(hs, "StudGainLevel"),
        StudGainCapBonus = getNumberStat(hs, "StudGainCapBonus"),
        StudMultiplierLevel = getNumberStat(hs, "StudMultiplierLevel"),
        StudMultiplierCapBonus = getNumberStat(hs, "StudMultiplierCapBonus"),
        StudCooldownLevel = getNumberStat(hs, "StudCooldownLevel"),
        Studify = getNumberStat(hs, "Studify"),
        SandStuds = getNumberStat(hs, "SandStuds"),
        Cactus = getNumberStat(hs, "Cactus"),
        Snowstorm = getNumberStat(hs, "Snowstorm"),
        Singularity = getNumberStat(hs, "Singularity"),
        Visits = getNumberStat(hs, "Visits"),
        Likes = getNumberStat(hs, "Likes"),
        Updates = getNumberStat(hs, "Updates"),
        Ccu = getNumberStat(hs, "Ccu"),
        Ccuifies = getNumberStat(hs, "Ccuifies"),
        NewGames = getNumberStat(hs, "NewGames"),
    }
end

function GameState:GetPlayerRoot()
    local char = LocalPlayer and LocalPlayer.Character
    if not char then
        return nil
    end
    return char:FindFirstChild("HumanoidRootPart")
end

function GameState:GetSnapshot()
    local currencies = self:GetCurrencies()
    local hrp = self:GetPlayerRoot()
    local playerPos = hrp and hrp.Position or nil
    local sc = getStudConfig()

    local ownedByTree = {}
    for _, def in ipairs(TREE_DEFS) do
        ownedByTree[def.id] = getOwnedSet(def.ownedFolder)
    end

    local gateOpen = {
        Basic = true,
        Rebirth = ownedByTree.Basic["Button10"] == true,
        Extra = true,
        UselessRebirth = ownedByTree.Extra["UselessButton20"] == true,
        Sacrifice = currencies.Prestige >= 5 or currencies.Sacrifices > 0 or countSet(ownedByTree.Sacrifice) > 0,
        Ascension = ownedByTree.Sacrifice["Button38"] == true or currencies.Ascensions > 0 or countSet(ownedByTree.Ascension) > 0,
        BlackholeMain = ownedByTree.Ascension["Button11a"] == true or currencies.Atoms > 0 or currencies.Matter > 0 or currencies.DarkMatter > 0,
        Halloween = true,
        Million = true,
        Desert = currencies.Reboot >= sc.REQUIRED_REBOOT and currencies.Studify >= sc.DESERT_REQUIRED_STUDIFY,
        Cactus = currencies.Reboot >= sc.REQUIRED_REBOOT and currencies.Snowstorm >= 1 and currencies.Studify >= sc.CACTUS_REQUIRED_STUDIFY,
    }

    local nodes = {}
    local treeStats = {}

    for _, def in ipairs(TREE_DEFS) do
        local wsFolder = Workspace:FindFirstChild(def.wsFolder)
        local ownedSet = ownedByTree[def.id]
        local unlockedSet = {}
        local rtUnlockedSet = {}
        local parentsByChild = {}

        if wsFolder then
            for _, model in ipairs(wsFolder:GetChildren()) do
                if def.id == "Desert" then
                    local bs = model:FindFirstChild("ButtonStuff")
                    local nb = bs and bs:FindFirstChild("NextButtons")
                    if nb then
                        for _, nv in ipairs(nb:GetChildren()) do
                            if nv:IsA("ObjectValue") then
                                local targetName = (nv.Value and nv.Value.Name) or nv.Name
                                if type(targetName) == "string" and targetName ~= "" then
                                    parentsByChild[targetName] = parentsByChild[targetName] or {}
                                    table.insert(parentsByChild[targetName], model.Name)
                                end
                            end
                        end
                    end
                end
                if ownedSet[model.Name] and not isResetTriggerName(def, model.Name) then
                    if def.id == "Blackhole" then
                        if string.match(model.Name, "^Button%d+rt$") then
                            collectNextButtons(model, rtUnlockedSet)
                        else
                            collectNextButtons(model, unlockedSet)
                        end
                    else
                        collectNextButtons(model, unlockedSet)
                    end
                end
            end
        end

        -- Cross-tree unlock rules verified from game controllers
        if def.id == "Basic" then
            if ownedByTree.Rebirth["Button6"] then
                unlockedSet["Button11"] = true
            end
            if currencies.Reboot >= 4 then
                unlockedSet["Button18"] = true
            end
        elseif def.id == "Rebirth" then
            if currencies.Reboot >= 4 then
                unlockedSet["Button21"] = true
            end
        elseif def.id == "Sacrifice" then
            if ownedByTree.Ascension["Button12ap"] then
                unlockedSet["Button39"] = true
            end
        end

        local totalUpgrades = 0
        local ownedUpgrades = 0
        local unlockedUpgrades = 0
        local ownedFolderInst = LocalPlayer and LocalPlayer:FindFirstChild(def.ownedFolder)

        if wsFolder then
            for _, model in ipairs(wsFolder:GetChildren()) do
                if not isResetTriggerName(def, model.Name) then
                    local bs = model:FindFirstChild("ButtonStuff")
                    local priceObj = bs and bs:FindFirstChild("Price")
                    local cd = model:FindFirstChildOfClass("ClickDetector")
                    local btnPart = model:FindFirstChild("Button")
                    if priceObj and priceObj:IsA("ValueBase") and cd then
                        totalUpgrades += 1
                        local isOwned = ownedSet[model.Name] == true
                        if isOwned then
                            ownedUpgrades += 1
                        end

                        local isUnlocked = false
                        if not isOwned then
                            if def.id == "Blackhole" then
                                local rtNum = tonumber(string.match(model.Name, "^Button(%d+)rt$"))
                                if rtNum then
                                    if rtNum <= 4 then
                                        isUnlocked = (currencies.Reboot >= 6) or (rtUnlockedSet[model.Name] == true)
                                    else
                                        isUnlocked = (rtUnlockedSet[model.Name] == true)
                                    end
                                elseif gateOpen.BlackholeMain then
                                    isUnlocked = (model.Name == def.root) or (unlockedSet[model.Name] == true)
                                end
                            elseif def.id == "Desert" then
                                if gateOpen.Desert then
                                    isUnlocked = sc.isDesertButtonUnlocked(model.Name, currencies.Studify, parentsByChild[model.Name], ownedFolderInst)
                                end
                            elseif def.id == "Million" then
                                local suffix = string.match(model.Name, "^Button%d+(%a*)$")
                                local subtreeOpen = false
                                if suffix == "" then
                                    subtreeOpen = true
                                elseif suffix == "l" then
                                    subtreeOpen = (currencies.Updates >= 2)
                                elseif suffix == "c" then
                                    subtreeOpen = (currencies.Updates >= 10 or currencies.Ccuifies >= 1)
                                end
                                if subtreeOpen and currencies.Updates >= (MILLION_UPDATE_REQ[model.Name] or 0) then
                                    isUnlocked = (MILLION_ROOTS[model.Name] == true) or (unlockedSet[model.Name] == true)
                                end
                            else
                                if gateOpen[def.id] then
                                    isUnlocked = (model.Name == def.root) or (unlockedSet[model.Name] == true)
                                end
                            end
                        end

                        if isUnlocked then
                            unlockedUpgrades += 1
                        end

                        local pos = btnPart and btnPart.Position or nil
                        local dist = (pos and playerPos) and (pos - playerPos).Magnitude or 0
                        local title, numTag = readButtonTexts(model)

                        table.insert(nodes, {
                            key = def.id .. ":" .. model.Name,
                            treeId = def.id,
                            name = model.Name,
                            title = title,
                            numTag = numTag,
                            price = tonumber(priceObj.Value) or 0,
                            currency = resolveCurrencyForButton(def.id, model.Name),
                            owned = isOwned,
                            unlocked = isUnlocked,
                            isResetTrigger = false,
                            clickDetector = cd,
                            position = pos,
                            distance = dist,
                            orderNum = parseOrderNum(model.Name),
                        })
                    end
                end
            end
        end

        treeStats[def.id] = {
            total = totalUpgrades,
            owned = ownedUpgrades,
            unlocked = unlockedUpgrades,
            gateOpen = (def.id == "Blackhole") and (gateOpen.BlackholeMain or currencies.Reboot >= 6) or (gateOpen[def.id] == true),
        }
    end

    return {
        currencies = currencies,
        ownedByTree = ownedByTree,
        gateOpen = gateOpen,
        nodes = nodes,
        treeStats = treeStats,
        playerPos = playerPos,
    }
end

local MILESTONE_BOARDS = {
    { name = "Singularities", gui = "SingularityBoardGui", prefix = "Singularity", stat = "Singularity" },
    { name = "Reboots", gui = "RebootBoardGui", prefix = "Reboot", stat = "Reboot" },
    { name = "Prestiges", gui = "PrestigeGui", prefix = "Prestige", stat = "Prestige" },
    { name = "Dark Matter", gui = "DarkMatterGui", prefix = "DarkMatter", stat = "DarkMatter" },
    { name = "Studify", gui = "StudifyBoardGui", prefix = "Studify", stat = "Studify" },
    { name = "Snowstorms", gui = "SnowstormBoardGui", prefix = "Snowstorm", stat = "Snowstorm" },
    { name = "Halloween Loops", gui = "HalloweenLoopGui", prefix = "Loop", stat = "HalloweenLoop" },
    { name = "Updates", gui = "UpdateBoardGui", prefix = "Update", stat = "Updates" },
    { name = "New Game Loops", gui = "NewGameGui", prefix = "NewGame", stat = "NewGames" },
}

local function readMilestoneText(label)
    local text = label.Text:gsub("<[^>]*>", "")
    text = text:gsub("[ \t][ \t][ \t]+", "\n"):gsub("[ \t]+", " ")
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

function GameState:GetMilestoneInfo(boardName, currencies)
    local result = { available = false, entries = {}, notes = {}, current = 0 }
    local playerGui = LocalPlayer and LocalPlayer:FindFirstChild("PlayerGui")
    for _, def in ipairs(MILESTONE_BOARDS) do
        if def.name == boardName then
            result.current = (currencies or self:GetCurrencies())[def.stat] or 0
            local gui = playerGui and playerGui:FindFirstChild(def.gui)
            if not gui then
                return result
            end
            local scrolling = gui:FindFirstChild("ScrollingFrame", true)
            if not scrolling then
                return result
            end
            for _, row in ipairs(scrolling:GetChildren()) do
                local threshold = tonumber(string.match(row.Name, "^" .. def.prefix .. "(%d+)$"))
                if row:IsA("GuiObject") and threshold then
                    local rewards = {}
                    for _, label in ipairs(row:GetDescendants()) do
                        if label:IsA("TextLabel") and label.Name ~= "Number" then
                            local visible = true
                            local parent = label
                            while parent and parent ~= row do
                                if parent:IsA("GuiObject") and not parent.Visible then
                                    visible = false
                                    break
                                end
                                parent = parent.Parent
                            end
                            local text = readMilestoneText(label)
                            local isHeading = label.Name == "Title" and tonumber(string.match(text, "(%d+)%s*$")) == threshold
                            if visible and text ~= "" and not isHeading then
                                table.insert(rewards, { text = text, order = label.LayoutOrder, y = label.AbsolutePosition.Y, x = label.AbsolutePosition.X, name = label.Name })
                            end
                        end
                    end
                    table.sort(rewards, function(a, b)
                        if a.order ~= b.order then return a.order < b.order end
                        if a.y ~= b.y then return a.y < b.y end
                        if a.x ~= b.x then return a.x < b.x end
                        return a.name < b.name
                    end)
                    local lines = {}
                    for _, reward in ipairs(rewards) do table.insert(lines, reward.text) end
                    table.insert(result.entries, { threshold = threshold, reward = table.concat(lines, "\n") })
                end
            end
            table.sort(result.entries, function(a, b) return a.threshold < b.threshold end)
            local bg = gui:FindFirstChild("BG")
            for _, container in ipairs({ scrolling, bg or gui }) do
                for _, label in ipairs(container:GetChildren()) do
                    if (label:IsA("TextLabel") or label:IsA("TextButton")) and label.Visible then
                        local text = readMilestoneText(label)
                        if text ~= "" and (container == scrolling or label:IsA("TextButton") and string.find(text, "%d")) then
                            table.insert(result.notes, text)
                        end
                    end
                end
            end
            result.available = #result.entries > 0
            return result
        end
    end
    return result
end

--// =========================================================================
--// 5. PURCHASE POLICY (PURE EVALUATOR)
--// =========================================================================

local PurchasePolicy = {}

local function isBlockedByAttempt(attempts, key, now)
    local rec = attempts[key]
    if not rec then
        return false, "none"
    end
    if rec.pendingVerify and (now - (rec.lastAttemptAt or 0)) < 0.35 then
        return true, "pending"
    end
    if rec.nextRetryAt and now < rec.nextRetryAt then
        return true, "backoff"
    end
    return false, "ready"
end

function PurchasePolicy.Evaluate(snapshot, cfg, attempts, now)
    now = now or os.clock()
    local reservePct = math.clamp(tonumber(cfg.CurrencyReservePct) or 0, 0, 99)
    local clickRange = math.max(10, tonumber(cfg.ClickRange) or 115)
    local allowRemote = cfg.AllowRemoteClick == true

    local budget = {}
    for currName, bal in pairs(snapshot.currencies) do
        if type(bal) == "number" then
            budget[currName] = bal * (1 - reservePct / 100)
        end
    end

    local eligible = {}
    local blockedCount = 0
    local unaffordableCount = 0

    for _, node in ipairs(snapshot.nodes) do
        if not node.owned and not node.isResetTrigger and node.unlocked then
            local subtreeEnabled = true
            if node.treeId == "Million" and type(cfg.EnabledMillionSubtrees) == "table" and cfg.EnabledMillionSubtrees[node.currency] == false then
                subtreeEnabled = false
            elseif node.treeId == "Halloween" and type(cfg.EnabledHalloweenSubtrees) == "table" and cfg.EnabledHalloweenSubtrees[node.currency] == false then
                subtreeEnabled = false
            end
            if cfg.EnabledTrees[node.treeId] and subtreeEnabled then
                local blocked = isBlockedByAttempt(attempts, node.key, now)
                if blocked then
                    blockedCount += 1
                else
                    local bal = budget[node.currency] or 0
                    if node.price == 0 or bal >= node.price then
                        table.insert(eligible, node)
                    else
                        unaffordableCount += 1
                    end
                end
            end
        end
    end

    local strategy = cfg.Strategy or "Cheapest"
    table.sort(eligible, function(a, b)
        if strategy == "Most Expensive" then
            if a.price ~= b.price then
                return a.price > b.price
            end
        elseif strategy == "Tree Order" then
            if a.treeId ~= b.treeId then
                return a.treeId < b.treeId
            end
            if a.orderNum ~= b.orderNum then
                return a.orderNum < b.orderNum
            end
        elseif strategy == "Nearest" then
            if math.abs(a.distance - b.distance) > 1 then
                return a.distance < b.distance
            end
        else -- "Cheapest"
            if a.price ~= b.price then
                return a.price < b.price
            end
        end
        if a.orderNum ~= b.orderNum then
            return a.orderNum < b.orderNum
        end
        return a.key < b.key
    end)

    local nearby = {}
    local far = {}

    for _, node in ipairs(eligible) do
        local rem = budget[node.currency] or 0
        if node.price == 0 or rem >= node.price then
            if node.price > 0 then
                budget[node.currency] = rem - node.price
            end
            if allowRemote or node.distance <= clickRange then
                table.insert(nearby, node)
            else
                table.insert(far, node)
            end
        end
    end

    return {
        nearby = nearby,
        far = far,
        totalEligible = #eligible,
        blockedCount = blockedCount,
        unaffordableCount = unaffordableCount,
    }
end

--// =========================================================================
--// 6. UPGRADE AUTOBUYER ENGINE
--// =========================================================================

local UpgradeAutobuyer = {}

function UpgradeAutobuyer:ReconcileAttempts(snapshot, now)
    for _, node in ipairs(snapshot.nodes) do
        local rec = State.NodeAttempts[node.key]
        if rec then
            if node.owned then
                State.NodeAttempts[node.key] = nil
            elseif rec.pendingVerify and (now - (rec.lastAttemptAt or 0)) >= 0.45 then
                rec.pendingVerify = false
                rec.fails = (rec.fails or 0) + 1
                local delay = math.min(5.0, 0.6 * (2 ^ (rec.fails - 1)))
                rec.nextRetryAt = now + delay
            end
        end
    end
end

function UpgradeAutobuyer:ClearBackoff()
    State.NodeAttempts = {}
    logActivity("Cleared pending/backoff table")
end

function UpgradeAutobuyer:FireNode(node, now)
    local cd = node.clickDetector
    if not cd or not cd.Parent then
        return false
    end
    local ok = SafeUtils.safeFireClickDetector(cd, 0)
    if ok then
        local prev = State.NodeAttempts[node.key]
        State.NodeAttempts[node.key] = {
            pendingVerify = true,
            lastAttemptAt = now,
            fails = prev and prev.fails or 0,
            nextRetryAt = nil,
        }
    end
    return ok
end

function UpgradeAutobuyer:GetPurchaseConfig(isManual, onlyUseless)
    local scopedCfg = SafeUtils.shallowCopy(Config)
    scopedCfg.EnabledTrees = {}
    for treeId, enabled in pairs(Config.EnabledTrees) do
        if TREE_BRANCH[treeId] == "Useless" then
            scopedCfg.EnabledTrees[treeId] = enabled and (onlyUseless == true or (not isManual and Config.AutoBuyUselessTree == true))
        else
            scopedCfg.EnabledTrees[treeId] = enabled and not onlyUseless and (isManual or Config.AutoBuyEnabled == true)
        end
    end
    return scopedCfg
end

function UpgradeAutobuyer:Step(isManual, onlyUseless, resettingBranches)
    if not State.Running then
        return 0
    end
    local mySerial = State.RunSerial
    local now = os.clock()
    local snapshot = GameState:GetSnapshot()
    self:ReconcileAttempts(snapshot, now)

    local scopedCfg = self:GetPurchaseConfig(isManual, onlyUseless)
    if not isManual and resettingBranches then
        for treeId in pairs(scopedCfg.EnabledTrees) do
            if resettingBranches[TREE_BRANCH[treeId]] then scopedCfg.EnabledTrees[treeId] = false end
        end
    end
    local plan = PurchasePolicy.Evaluate(snapshot, scopedCfg, State.NodeAttempts, now)
    local maxBuys = math.max(1, math.floor(tonumber(Config.MaxBuysPerTick) or 10))
    local fired = 0

    for _, node in ipairs(plan.nearby) do
        if not State.Running or State.RunSerial ~= mySerial or fired >= maxBuys then
            break
        end
        if self:FireNode(node, now) then
            fired += 1
            logActivity(string.format("Buy [%s] %s (%s)", node.treeId, node.title, node.price == 0 and "Free" or SafeUtils.formatNumber(node.price)))
        end
    end

    if fired == 0 and Config.AutoTP and #plan.far > 0 and State.Running and State.RunSerial == mySerial then
        local target = plan.far[1]
        local hrp = GameState:GetPlayerRoot()
        if hrp and target.position then
            if not State.MovedByAutoTP then
                State.OriginCFrame = hrp.CFrame
                State.MovedByAutoTP = true
            end
            hrp.CFrame = CFrame.new(target.position + Vector3.new(0, 4, 0))
            local settle = math.clamp(tonumber(Config.ApproachSettleDelay) or 0.08, 0, 0.5)
            if settle > 0 then
                task.wait(settle)
            end
            local targetEnabled = (TREE_BRANCH[target.treeId] == "Useless" and Config.AutoBuyUselessTree)
                or (TREE_BRANCH[target.treeId] ~= "Useless" and Config.AutoBuyEnabled)
            if State.Running and State.RunSerial == mySerial and (isManual or targetEnabled) then
                if self:FireNode(target, os.clock()) then
                    fired += 1
                    logActivity(string.format("TP+Buy [%s] %s", target.treeId, target.title))
                end
            end
        end
    elseif #plan.far == 0 and State.MovedByAutoTP then
        if Config.ReturnToOrigin and State.OriginCFrame then
            local hrp = GameState:GetPlayerRoot()
            if hrp then
                hrp.CFrame = State.OriginCFrame
            end
        end
        State.OriginCFrame = nil
        State.MovedByAutoTP = false
    end

    State.LastBuyTickAt = now
    State.TotalTickRuns += 1
    return fired
end

function UpgradeAutobuyer:BuyOnce()
    return self:Step(true)
end

function UpgradeAutobuyer:BuyUselessOnce()
    return self:Step(true, true)
end

--// =========================================================================
--// 7. RESET LAYER CONTROLLER
--// =========================================================================

local EventsController

local RESET_REQUIREMENT_STAT = { DarkMatter = "Matter", Reboot = "DarkMatter" }

local ResetLayerController = {
    LastLayerFireAt = {},
    LayerAttempts = {},
    WaitingReasons = {},
}

function ResetLayerController:ClearLayerBackoff()
    self.LayerAttempts = {}
end

function ResetLayerController:CanTriggerLayer(layerId, snapshot)
    local c = snapshot.currencies
    local o = snapshot.ownedByTree

    if layerId == "Rebirth" then
        return o.Basic["Button10"] == true and c.Points >= 100000, "Needs Basic #10 and 100k Points"
    elseif layerId == "Prestige" then
        if o.Basic["Button10"] ~= true or c.Prestige >= 5 then
            return false, c.Prestige >= 5 and "Prestige complete" or "Needs Basic #10"
        end
        local rb = Workspace:FindFirstChild("RebirthButtons")
        local pb1 = rb and rb:FindFirstChild("PrestigeButton1")
        local bs = pb1 and pb1:FindFirstChild("ButtonStuff")
        local priceObj = bs and bs:FindFirstChild("Price")
        local cd = pb1 and pb1:FindFirstChildOfClass("ClickDetector")
        if priceObj and cd then
            return c.RebirthPoints >= (tonumber(priceObj.Value) or math.huge), "Needs " .. SafeUtils.formatNumber(tonumber(priceObj.Value) or 0) .. " Rebirth Points"
        end
        return false, "Prestige button not loaded"
    elseif layerId == "Sacrifice" then
        return c.Prestige >= 5, "Needs Prestige 5"
    elseif layerId == "Ascension" then
        return o.Sacrifice["Button38"] == true and c.Prestige >= 5 and c.Sacrifices >= 2500000, "Needs Sacrifice #38, Prestige 5 and 2.5M Sacrifices"
    elseif layerId == "DarkMatter" then
        return (o.Blackhole["Button11m"] == true or c.DarkMatter > 0) and c.Matter > 0, "Needs Matter and the Dark Matter unlock"
    elseif layerId == "Reboot" then
        local requiredDM = 5
        if c.Reboot >= 9 then
            requiredDM = 100
        elseif c.Reboot >= 8 then
            requiredDM = 75
        elseif c.Reboot >= 7 then
            requiredDM = 50
        elseif c.Reboot >= 6 then
            requiredDM = 25
        elseif c.Reboot >= 3 then
            requiredDM = 10
        end
        return c.DarkMatter >= requiredDM, "Needs " .. tostring(requiredDM) .. " Dark Matter"
    elseif layerId == "UselessRebirth" then
        return o.Extra["UselessButton20"] == true and c.UselessPoints >= 10000000, "Needs Useless #20 and 10M Useless Points"
    elseif layerId == "Zombie" then
        return (o.Halloween["Button15p"] == true or c.Zombies > 0) and c.Pumpkins >= 1000000000, "Needs Pumpkin #15 and 1B Pumpkins"
    elseif layerId == "Ghost" then
        return (o.Halloween["Button11z"] == true or c.Ghosts > 0) and c.Zombies >= 500, "Needs Zombie #11 and 500 Zombies"
    elseif layerId == "HalloweenLoop" then
        return (o.Halloween["Button31g"] == true or c.HalloweenLoop > 0) and c.Ghosts > 0, "Needs Ghost #31 and Ghosts"
    end
    return false
end

function ResetLayerController:ConfirmLayer(layerId)
    if not State.Running then return end
    local rec = self.LayerAttempts[layerId]
    local confirmedAt = rec and rec.firedAt or os.clock()
    self.LayerAttempts[layerId] = nil
    self.WaitingReasons[layerId] = "Confirmed"
    if confirmedAt >= State.LastResetAt then State.LastResetLayer = layerId end
    State.LastResetAt = math.max(State.LastResetAt, confirmedAt)
    self.LastLayerFireAt[layerId] = math.max(self.LastLayerFireAt[layerId] or 0, confirmedAt)
    local branch = LAYER_BRANCH[layerId]
    if branch then
        State.LastResetAtByBranch[branch] = math.max(State.LastResetAtByBranch[branch] or 0, confirmedAt)
        for key in pairs(State.NodeAttempts) do
            local treeId = string.match(key, "^([^:]+):")
            if treeId and TREE_BRANCH[treeId] == branch then State.NodeAttempts[key] = nil end
        end
    end
    logActivity("Confirmed Reset Layer: " .. layerId)
end

function ResetLayerController:ReconcileLayerAttempts(snapshot, now)
    now = now or os.clock()
    for layerId, rec in pairs(self.LayerAttempts) do
        if rec.pending and (now - (rec.firedAt or 0)) >= 0.4 then
            rec.pending = false
            rec.fails = (rec.fails or 0) + 1
            local delay = math.min(4.0, 0.5 * (2 ^ (rec.fails - 1)))
            rec.nextRetryAt = now + delay
        end
        local inputStat = RESET_REQUIREMENT_STAT[layerId]
        local inputValue = inputStat and snapshot.currencies[inputStat]
        if not rec.pending and type(inputValue) == "number" and inputValue > (rec.inputValue or math.huge) then
            rec.nextRetryAt = nil
            rec.fails = 0
        end
    end
end

function ResetLayerController:IsLayerBlocked(layerId, now)
    local rec = self.LayerAttempts[layerId]
    if not rec then
        return false
    end
    if rec.pending and (now - (rec.firedAt or 0)) < 0.4 then
        return true
    end
    if rec.nextRetryAt and now < rec.nextRetryAt then
        return true
    end
    return false
end

local LAYER_GAIN_BUTTON = {
    Rebirth = { folder = "RebirthButtons", button = "RebirthButton" },
    Sacrifice = { folder = "SacrificeButtons", button = "SacrificeButton" },
    Ascension = { folder = "AscensionButtons", button = "AscensionButton" },
    UselessRebirth = { folder = "UselessRebirthButtons", button = "UselessRebirthButton" },
}

function ResetLayerController:GetPendingLayerGain(layerId)
    local spec = LAYER_GAIN_BUTTON[layerId]
    if not spec then
        return nil
    end
    local folder = Workspace:FindFirstChild(spec.folder)
    local model = folder and folder:FindFirstChild(spec.button)
    if not model then
        return nil
    end
    for _, d in ipairs(model:GetDescendants()) do
        if d:IsA("TextLabel") and type(d.Text) == "string" then
            local afterPlus = string.match(d.Text, "^%s*%+%s*(.+)$")
            if afterPlus then
                local val = SafeUtils.parseFormattedNumber(afterPlus)
                if val ~= nil then
                    return val
                end
            end
        end
    end
    return nil
end

function ResetLayerController:PassesRoiGate(layerId, snapshot)
    if not Config.ResetSmartRoiEnabled then
        return true
    end
    local gain = self:GetPendingLayerGain(layerId)
    if gain == nil then
        return true
    end
    if gain <= 0 then
        return false
    end
    local minFlat = tonumber(type(Config.ResetMinPendingGain) == "table" and Config.ResetMinPendingGain[layerId] or 0) or 0
    if minFlat > 0 and gain < minFlat then
        return false
    end
    local mult = math.max(0, tonumber(Config.ResetMinGainMultiplier) or 0)
    if mult > 0 and snapshot and snapshot.currencies then
        local statName = LAYER_REWARD_STAT[layerId]
        local curr = (statName and tonumber(snapshot.currencies[statName])) or 0
        if curr > 0 and gain < (curr * mult) then
            return false
        end
    end
    return true
end

function ResetLayerController:FireLayer(layerId, snapshot)
    if not State.Running then return false end
    local now = os.clock()
    local inputStat = RESET_REQUIREMENT_STAT[layerId]
    local currencies = snapshot and snapshot.currencies or GameState:GetCurrencies()
    local prevRec = self.LayerAttempts[layerId]
    local attempt = {
        pending = true,
        firedAt = now,
        fails = prevRec and prevRec.fails or 0,
        inputValue = inputStat and currencies[inputStat] or nil,
    }
    self.LayerAttempts[layerId] = attempt
    local ok = false
    if layerId == "Prestige" then
        local rb = Workspace:FindFirstChild("RebirthButtons")
        local pb1 = rb and rb:FindFirstChild("PrestigeButton1")
        local cd = pb1 and pb1:FindFirstChildOfClass("ClickDetector")
        if cd then
            ok = SafeUtils.safeFireClickDetector(cd, 0)
        end
    else
        local events = ReplicatedStorage:FindFirstChild("Events")
        local remoteName = nil
        for _, def in ipairs(RESET_LAYER_DEFS) do
            if def.id == layerId then
                remoteName = def.remote
                break
            end
        end
        local rem = events and remoteName and events:FindFirstChild(remoteName)
        if rem and rem:IsA("RemoteEvent") then
            ok = SafeUtils.safeFireServer(rem)
        end
    end

    if not State.Running then
        self.LayerAttempts[layerId] = nil
        return false
    end
    if ok then
        self.LastLayerFireAt[layerId] = math.max(self.LastLayerFireAt[layerId] or 0, now)
        if self.LayerAttempts[layerId] == attempt then
            self.WaitingReasons[layerId] = "Awaiting server confirmation"
            logActivity("Requested Reset Layer: " .. layerId)
        end
    else
        if self.LayerAttempts[layerId] == attempt then self.LayerAttempts[layerId] = prevRec end
        self.WaitingReasons[layerId] = "Reset remote / button unavailable or request failed"
    end
    return ok
end

function ResetLayerController:GetCountdownRemaining(now, branch)
    now = now or os.clock()
    if not Config.ResetTimerEnabled then
        return 0
    end
    local waitSec = math.max(0, tonumber(Config.ResetCountdownSeconds) or 0)
    local anchor = branch and (State.LastUpgradeBoughtAtByBranch[branch] or State.LastUpgradeBoughtAt) or State.LastUpgradeBoughtAt
    local lastReset = branch and (State.LastResetAtByBranch[branch] or 0) or State.LastResetAt
    if not Config.ResetRequireBuySinceReset and lastReset > anchor then
        anchor = lastReset
    end
    local elapsed = now - anchor
    return math.max(0, waitSec - elapsed)
end

function ResetLayerController:GetLayerCooldown(layerId)
    local map = Config.ResetLayerCooldowns
    local raw = type(map) == "table" and map[layerId] or nil
    if raw == nil then
        raw = Config.ResetCooldownSeconds
    end
    return math.max(0, tonumber(raw) or 3)
end

function ResetLayerController:GetLayerCooldownRemaining(layerId, now)
    now = now or os.clock()
    local lastFire = self.LastLayerFireAt[layerId] or 0
    if lastFire <= 0 then
        return 0
    end
    local cd = self:GetLayerCooldown(layerId)
    return math.max(0, cd - (now - lastFire))
end

function ResetLayerController:ShouldWaitForHalloweenRl(layerId)
    local branchOn = (Config.HalloweenWaitUntilNoUpgrades ~= false)
        and ((type(Config.ResetWaitByBranch) ~= "table") or (Config.ResetWaitByBranch.Halloween ~= false))
    if not branchOn then
        return false
    end
    return (type(Config.HalloweenRlWaitNoUpgrades) ~= "table") or (Config.HalloweenRlWaitNoUpgrades[layerId] ~= false)
end

function ResetLayerController:GetLayerWaitReason(layerId, snapshot, now)
    local cooldown = self:GetLayerCooldownRemaining(layerId, now)
    if cooldown > 0 then return string.format("Cooldown %.1fs", cooldown) end
    local rec = self.LayerAttempts[layerId]
    if rec and self:IsLayerBlocked(layerId, now) then
        if rec.pending then return "Awaiting server confirmation" end
        return string.format("No confirmation; retry in %.1fs", math.max(0, (rec.nextRetryAt or now) - now))
    end
    local ready, reason = self:CanTriggerLayer(layerId, snapshot)
    if not ready then return reason or "Requirements not met" end
    if not self:PassesRoiGate(layerId, snapshot) then return "Waiting for ROI target" end
    return nil
end

function ResetLayerController:Step()
    if not State.Running then
        return
    end
    local anyEnabled = false
    for _, def in ipairs(RESET_LAYER_DEFS) do
        if Config.ResetLayers[def.id] then
            anyEnabled = true
            break
        end
    end
    self.WaitingReasons = {}
    if not anyEnabled then
        return
    end

    local now = os.clock()
    local snapshot = GameState:GetSnapshot()
    self:ReconcileLayerAttempts(snapshot, now)

    local eligibleByBranch = { Main = 0, Useless = 0, Halloween = 0 }
    if Config.ResetWaitUntilNoUpgrades then
        local resetCfg = UpgradeAutobuyer:GetPurchaseConfig(false)
        local plan = PurchasePolicy.Evaluate(snapshot, resetCfg, State.NodeAttempts, now)
        for _, node in ipairs(plan.nearby) do
            local b = TREE_BRANCH[node.treeId]
            if b then
                eligibleByBranch[b] = (eligibleByBranch[b] or 0) + 1
            end
        end
        if Config.AutoTP then
            for _, node in ipairs(plan.far) do
                local b = TREE_BRANCH[node.treeId]
                if b then eligibleByBranch[b] = (eligibleByBranch[b] or 0) + 1 end
            end
        end
    end

    local resettingBranches = {}
    for _, branch in ipairs(RESET_BRANCH_ORDER) do
        local branchList = RESET_BRANCH_PRIORITY[branch]
        local branchEnabled = false
        for _, layerId in ipairs(branchList) do
            if Config.ResetLayers[layerId] then
                branchEnabled = true
                break
            end
        end

        if branchEnabled then
            local branchReason
            local bypassTimer = (branch == "Halloween" and Config.HalloweenBypassGlobalTimer == true)
            local waitBranch = (type(Config.ResetWaitByBranch) ~= "table") or (Config.ResetWaitByBranch[branch] ~= false)
            if not bypassTimer and self:GetCountdownRemaining(now, branch) > 0 then
                branchReason = string.format("Countdown %.1fs", self:GetCountdownRemaining(now, branch))
            elseif not bypassTimer and Config.ResetRequireBuySinceReset and (State.LastUpgradeBoughtAtByBranch[branch] or 0) <= (State.LastResetAtByBranch[branch] or 0) then
                branchReason = "Waiting for a purchase since the last confirmed reset"
            elseif branch ~= "Halloween" and Config.ResetWaitUntilNoUpgrades and waitBranch and (eligibleByBranch[branch] or 0) > 0 then
                branchReason = "Waiting for affordable upgrades"
            end

            local requestedLayer
            for _, layerId in ipairs(branchList) do
                local rec = self.LayerAttempts[layerId]
                if rec and rec.pending and self:IsLayerBlocked(layerId, now) then
                    requestedLayer = layerId
                    break
                end
            end
            do
                for _, layerId in ipairs(branchList) do
                    if Config.ResetLayers[layerId] then
                        local blockedByHalloweenUpgrades = (branch == "Halloween")
                            and self:ShouldWaitForHalloweenRl(layerId)
                            and EventsController:HasAvailableEventUpgrades("Halloween", snapshot, now)
                        local reason = branchReason
                            or (blockedByHalloweenUpgrades and "Waiting for Halloween upgrades")
                            or self:GetLayerWaitReason(layerId, snapshot, now)
                        self.WaitingReasons[layerId] = reason or "Ready"
                        if not reason then
                            if requestedLayer then
                                self.WaitingReasons[layerId] = "Waiting for priority: " .. requestedLayer
                            elseif self:FireLayer(layerId, snapshot) then
                                requestedLayer = layerId
                            end
                        end
                    end
                end
            end
            if requestedLayer then resettingBranches[branch] = true end
        end
    end
    return resettingBranches
end

--// =========================================================================
--// 7B. STUDS AUTOMATION CONTROLLER (CLICKER, BOARD, DESERT, CACTUS, RESETS)
--// =========================================================================

local StudsController = {
    LastClickAt = 0,
    LastUpgradeAt = 0,
    LastTreeBuyAt = 0,
    LastResetFireAt = {},
}

function StudsController:IsUnlocked()
    local hs = LocalPlayer and LocalPlayer:FindFirstChild("HiddenStats")
    local sc = getStudConfig()
    return sc.read(hs, "Reboot") >= sc.REQUIRED_REBOOT
end

function StudsController:GetStatus()
    local sc = getStudConfig()
    local hs = LocalPlayer and LocalPlayer:FindFirstChild("HiddenStats")
    local ownedDesert = LocalPlayer and LocalPlayer:FindFirstChild("OwnedDesertButtons")
    local ownedCactus = LocalPlayer and LocalPlayer:FindFirstChild("OwnedCactusButtons")
    local reboot = sc.read(hs, "Reboot")
    local unlocked = reboot >= sc.REQUIRED_REBOOT
    local studs = sc.read(hs, "Studs")
    local studLv = sc.read(hs, "StudLevel")
    local studXP = sc.read(hs, "StudXP")
    local studify = sc.read(hs, "Studify")
    local sandStuds = sc.read(hs, "SandStuds")
    local cactus = sc.read(hs, "Cactus")
    local snowstorm = sc.read(hs, "Snowstorm")
    local singularity = sc.read(hs, "Singularity")

    local gainLv = sc.read(hs, "StudGainLevel")
    local multLv = sc.read(hs, "StudMultiplierLevel")
    local cdLv = sc.read(hs, "StudCooldownLevel")
    local gainMax = sc.getMaxLevel("StudGain", hs)
    local multMax = sc.getMaxLevel("StudMultiplier", hs)
    local cdMax = sc.getMaxLevel("StudCooldown", hs)

    local desertOwned = ownedDesert and #ownedDesert:GetChildren() or 0
    local cactusOwned = ownedCactus and #ownedCactus:GetChildren() or 0

    return {
        unlocked = unlocked,
        reboot = reboot,
        requiredReboot = sc.REQUIRED_REBOOT,
        studs = studs,
        studsPerClick = hs and sc.getStudsPerClick(hs) or 0,
        cooldown = sc.getCooldown(cdLv),
        studLevel = studLv,
        studXP = studXP,
        xpGoal = sc.getXpGoal(studLv),
        gainLv = gainLv,
        gainMax = gainMax,
        gainCost = gainLv < gainMax and sc.getCost("StudGain", gainLv) or nil,
        multLv = multLv,
        multMax = multMax,
        multCost = multLv < multMax and sc.getCost("StudMultiplier", multLv) or nil,
        cdLv = cdLv,
        cdMax = cdMax,
        cdCost = cdLv < cdMax and sc.getCost("StudCooldown", cdLv) or nil,
        studify = studify,
        maxStudify = sc.MAX_STUDIFY,
        nextStudifyCost = sc.getStudifyCost(studify),
        sandStuds = sandStuds,
        sandPerSec = hs and sc.getSandPerSecond(hs, ownedDesert) or 0,
        cactus = cactus,
        cactusGain = sc.getCactusGain(ownedCactus),
        cactusCost = sc.CACTUS_RESET_COST,
        cactusUnlocked = hs and sc.isCactusUnlocked(hs) or false,
        snowstorm = snowstorm,
        canSnowstorm = hs and sc.canSnowstorm(hs) or false,
        singularity = singularity,
        canSingularity = hs and sc.canSingularity(hs, ownedCactus) or false,
        desertUnlocked = unlocked and studify >= sc.DESERT_REQUIRED_STUDIFY,
        desertOwned = desertOwned,
        cactusOwned = cactusOwned,
    }
end

function StudsController:ClickOnce()
    if not self:IsUnlocked() then
        return false, "Locked (Requires Reboot 10)"
    end
    local events = ReplicatedStorage:FindFirstChild("Events")
    local rem = events and events:FindFirstChild("StudClick")
    if not rem or not rem:IsA("RemoteEvent") then
        return false, "StudClick remote missing"
    end
    local ok, err = SafeUtils.safeFireServer(rem)
    if ok then
        self.LastClickAt = os.clock()
        State.SessionStudClicks += 1
        State.LastStudAction = "StudClick"
        return true, "Clicked Stud"
    end
    return false, tostring(err)
end

function StudsController:StepClick()
    if not State.Running or not Config.AutoStudClick or not self:IsUnlocked() then
        return false
    end
    local sc = getStudConfig()
    local hs = LocalPlayer and LocalPlayer:FindFirstChild("HiddenStats")
    local cd = sc.getCooldown(sc.read(hs, "StudCooldownLevel"))
    local extra = math.clamp(tonumber(Config.StudClickExtraDelay) or 0.02, 0, 0.5)
    local interval = math.max(0.05, cd + extra)
    if (os.clock() - self.LastClickAt) >= interval then
        return self:ClickOnce()
    end
    return false
end

function StudsController:ShouldHoldForStudify(studs, studify)
    local pct = math.clamp(tonumber(Config.StudifySaveThresholdPct) or 0, 0, 100)
    if pct <= 0 then
        return false
    end
    local sc = getStudConfig()
    if studify >= sc.MAX_STUDIFY then
        return false
    end
    local nextCost = sc.getStudifyCost(studify)
    if not nextCost or nextCost <= 0 then
        return false
    end
    return studs >= (nextCost * (pct / 100))
end

local STUD_PRIORITY_RANK = {
    ["Cooldown > Mult > Gain"] = { StudCooldown = 1, StudMultiplier = 2, StudGain = 3 },
    ["Mult > Gain > Cooldown"] = { StudMultiplier = 1, StudGain = 2, StudCooldown = 3 },
    ["Gain > Mult > Cooldown"] = { StudGain = 1, StudMultiplier = 2, StudCooldown = 3 },
}

function StudsController:GetAffordableBoardUpgrades()
    if not self:IsUnlocked() then
        return {}
    end
    local sc = getStudConfig()
    local hs = LocalPlayer and LocalPlayer:FindFirstChild("HiddenStats")
    if not hs then
        return {}
    end
    local studs = sc.read(hs, "Studs")
    local out = {}
    for _, id in ipairs(sc.UpgradeOrder) do
        if Config.EnabledStudUpgrades[id] ~= false then
            local upg = sc.Upgrades[id]
            local lv = sc.read(hs, upg.LevelStat)
            local maxLv = sc.getMaxLevel(id, hs)
            if lv < maxLv then
                local cost = sc.getCost(id, lv)
                if studs >= cost then
                    table.insert(out, {
                        id = id,
                        level = lv,
                        maxLevel = maxLv,
                        cost = cost,
                    })
                end
            end
        end
    end

    local prio = Config.StudUpgradePriority or "Cooldown > Mult > Gain"
    local rankMap = STUD_PRIORITY_RANK[prio]
    table.sort(out, function(a, b)
        if prio == "Cheapest" or not rankMap then
            if a.cost ~= b.cost then
                return a.cost < b.cost
            end
            return a.id < b.id
        end
        local ra = rankMap[a.id] or 99
        local rb = rankMap[b.id] or 99
        if ra ~= rb then
            return ra < rb
        end
        return a.cost < b.cost
    end)
    return out
end

function StudsController:BuyBoardUpgradesOnce(ignoreSaveThreshold)
    if not self:IsUnlocked() then
        return false, "Locked (Requires Reboot 10)"
    end
    local sc = getStudConfig()
    local hs = LocalPlayer and LocalPlayer:FindFirstChild("HiddenStats")
    if not hs then
        return false, "HiddenStats missing"
    end
    if not ignoreSaveThreshold and self:ShouldHoldForStudify(sc.read(hs, "Studs"), sc.read(hs, "Studify")) then
        return false, "Holding Studs for Studify"
    end
    local affordable = self:GetAffordableBoardUpgrades()
    if #affordable == 0 then
        return false, "No affordable Stud board upgrades"
    end
    local events = ReplicatedStorage:FindFirstChild("Events")
    local rem = events and events:FindFirstChild("StudUpgrade")
    if not rem or not rem:IsA("RemoteEvent") then
        return false, "StudUpgrade remote missing"
    end
    local top = affordable[1]
    local buyMax = Config.StudUpgradeBuyMax == true
    local ok, err = SafeUtils.safeFireServer(rem, top.id, buyMax)
    if ok then
        self.LastUpgradeAt = os.clock()
        State.SessionStudUpgrades += 1
        local msg = string.format("StudUpgrade: %s (%s)", top.id, buyMax and "Max" or "x1")
        State.LastStudAction = msg
        logActivity(msg)
        return true, msg
    end
    return false, tostring(err)
end

function StudsController:BuyStudTreesOnce()
    if not self:IsUnlocked() then
        return 0
    end
    local now = os.clock()
    local snapshot = GameState:GetSnapshot()
    UpgradeAutobuyer:ReconcileAttempts(snapshot, now)

    local scopedCfg = SafeUtils.shallowCopy(Config)
    scopedCfg.EnabledTrees = {
        Desert = Config.EnabledTrees.Desert ~= false,
        Cactus = Config.EnabledTrees.Cactus ~= false,
    }
    local plan = PurchasePolicy.Evaluate(snapshot, scopedCfg, State.NodeAttempts, now)
    local maxBuys = math.max(1, math.floor(tonumber(Config.MaxBuysPerTick) or 10))
    local fired = 0
    for _, node in ipairs(plan.nearby) do
        if fired >= maxBuys then
            break
        end
        if UpgradeAutobuyer:FireNode(node, now) then
            fired += 1
            local msg = string.format("Buy [%s] %s (%s)", node.treeId, node.title, node.price == 0 and "Free" or SafeUtils.formatNumber(node.price))
            State.LastStudAction = msg
            logActivity(msg)
        end
    end
    if fired == 0 and Config.AutoTP and #plan.far > 0 then
        local target = plan.far[1]
        local hrp = GameState:GetPlayerRoot()
        if hrp and target.position then
            if not State.MovedByAutoTP then
                State.OriginCFrame = hrp.CFrame
                State.MovedByAutoTP = true
            end
            hrp.CFrame = CFrame.new(target.position + Vector3.new(0, 4, 0))
            local settle = math.clamp(tonumber(Config.ApproachSettleDelay) or 0.08, 0, 0.5)
            if settle > 0 then
                task.wait(settle)
            end
            if UpgradeAutobuyer:FireNode(target, os.clock()) then
                fired += 1
                local msg = string.format("TP+Buy [%s] %s", target.treeId, target.title)
                State.LastStudAction = msg
                logActivity(msg)
            end
        end
    end
    self.LastTreeBuyAt = now
    return fired
end

function StudsController:HasAffordableTreeNode(treeId, snapshot)
    snapshot = snapshot or GameState:GetSnapshot()
    for _, node in ipairs(snapshot.nodes) do
        if node.treeId == treeId and not node.owned and not node.isResetTrigger and node.unlocked then
            local bal = snapshot.currencies[node.currency] or 0
            if node.price == 0 or bal >= node.price then
                return true
            end
        end
    end
    return false
end

local function clearStudBranchAttempts(treePrefix)
    for key, _ in pairs(State.NodeAttempts) do
        if string.sub(key, 1, #treePrefix) == treePrefix then
            State.NodeAttempts[key] = nil
        end
    end
end

function StudsController:TriggerStudify(force)
    if not self:IsUnlocked() then
        return false, "Locked (Requires Reboot 10)"
    end
    local sc = getStudConfig()
    local hs = LocalPlayer and LocalPlayer:FindFirstChild("HiddenStats")
    local studify = sc.read(hs, "Studify")
    if studify >= sc.MAX_STUDIFY then
        return false, "Studify already maxed"
    end
    local nextCost = sc.getStudifyCost(studify)
    if not force and (not nextCost or sc.read(hs, "Studs") < nextCost) then
        return false, "Not enough Studs for Studify"
    end
    local events = ReplicatedStorage:FindFirstChild("Events")
    local rem = events and events:FindFirstChild("StudifyRequest")
    if not rem or not rem:IsA("RemoteEvent") then
        return false, "StudifyRequest remote missing"
    end
    local ok, err = SafeUtils.safeFireServer(rem)
    if ok then
        local now = os.clock()
        self.LastResetFireAt.Studify = now
        State.LastResetAtByBranch.Studs = now
        clearStudBranchAttempts("Desert:")
        State.LastStudAction = "Triggered Studify"
        logActivity("Triggered Studs Reset: Studify")
        return true, "Triggered Studify"
    end
    return false, tostring(err)
end

function StudsController:TriggerCactus(force)
    if not self:IsUnlocked() then
        return false, "Locked (Requires Reboot 10)"
    end
    local sc = getStudConfig()
    local hs = LocalPlayer and LocalPlayer:FindFirstChild("HiddenStats")
    if not force then
        if not sc.isCactusUnlocked(hs) then
            return false, "Cactus reset locked (requires Snowstorm + Studify 7)"
        end
        if sc.read(hs, "SandStuds") < sc.CACTUS_RESET_COST then
            return false, "Not enough SandStuds (need 100M)"
        end
    end
    local cb = Workspace:FindFirstChild("CactusButtons")
    local btn = cb and cb:FindFirstChild("CactusButton")
    local cd = btn and (btn:FindFirstChildOfClass("ClickDetector") or btn:FindFirstChildWhichIsA("ClickDetector", true))
    if not cd then
        return false, "CactusButton ClickDetector missing/not streamed"
    end
    local ok, err = SafeUtils.safeFireClickDetector(cd, 0)
    if ok then
        local now = os.clock()
        self.LastResetFireAt.Cactus = now
        State.LastResetAtByBranch.Studs = now
        clearStudBranchAttempts("Desert:")
        State.LastStudAction = "Triggered Cactus Reset"
        logActivity("Triggered Studs Reset: Cactus")
        return true, "Triggered Cactus Reset"
    end
    return false, tostring(err)
end

function StudsController:TriggerSnowstorm(force)
    if not self:IsUnlocked() then
        return false, "Locked (Requires Reboot 10)"
    end
    local sc = getStudConfig()
    local hs = LocalPlayer and LocalPlayer:FindFirstChild("HiddenStats")
    if not force and not sc.canSnowstorm(hs) then
        return false, "Snowstorm unavailable (already done or Studify < 10)"
    end
    local events = ReplicatedStorage:FindFirstChild("Events")
    local rem = events and events:FindFirstChild("SnowstormRequest")
    if not rem or not rem:IsA("RemoteEvent") then
        return false, "SnowstormRequest remote missing"
    end
    local ok, err = SafeUtils.safeFireServer(rem)
    if ok then
        local now = os.clock()
        self.LastResetFireAt.Snowstorm = now
        State.LastResetAtByBranch.Studs = now
        clearStudBranchAttempts("Desert:")
        State.LastStudAction = "Triggered Snowstorm"
        logActivity("Triggered Studs Reset: Snowstorm")
        return true, "Triggered Snowstorm"
    end
    return false, tostring(err)
end

function StudsController:TriggerSingularity(force)
    if not self:IsUnlocked() then
        return false, "Locked (Requires Reboot 10)"
    end
    local sc = getStudConfig()
    local hs = LocalPlayer and LocalPlayer:FindFirstChild("HiddenStats")
    local ownedCactus = LocalPlayer and LocalPlayer:FindFirstChild("OwnedCactusButtons")
    if not force and not sc.canSingularity(hs, ownedCactus) then
        return false, "Singularity unavailable (requires Cactus Button8)"
    end
    local events = ReplicatedStorage:FindFirstChild("Events")
    local rem = events and events:FindFirstChild("SingularityRequest")
    if not rem or not rem:IsA("RemoteEvent") then
        return false, "SingularityRequest remote missing"
    end
    local ok, err = SafeUtils.safeFireServer(rem)
    if ok then
        local now = os.clock()
        self.LastResetFireAt.Singularity = now
        State.LastResetAtByBranch.Studs = now
        clearStudBranchAttempts("Desert:")
        clearStudBranchAttempts("Cactus:")
        State.LastStudAction = "Triggered Singularity"
        logActivity("Triggered Studs Reset: Singularity")
        return true, "Triggered Singularity"
    end
    return false, tostring(err)
end

function StudsController:GetResetCooldown(layerId)
    local map = Config.StudResetCooldowns
    local raw = type(map) == "table" and map[layerId] or nil
    if raw == nil then
        raw = Config.StudResetCooldown
    end
    return math.max(0.5, tonumber(raw) or 1.5)
end

function StudsController:Step()
    if not State.Running or not self:IsUnlocked() then
        return
    end
    local now = os.clock()

    if Config.AutoStudUpgrades and (now - self.LastUpgradeAt) >= 0.15 then
        self:BuyBoardUpgradesOnce(false)
    end

    if Config.AutoBuyStudTrees and not Config.AutoBuyEnabled and (now - self.LastTreeBuyAt) >= 0.2 then
        self:BuyStudTreesOnce()
    end

    local anyReset = Config.AutoSingularity or Config.AutoSnowstorm or Config.AutoStudify or Config.AutoCactusReset
    if not anyReset then
        return
    end

    local snapshot = nil
    local function getSnap()
        if not snapshot then
            snapshot = GameState:GetSnapshot()
        end
        return snapshot
    end

    if Config.AutoSingularity and (now - (self.LastResetFireAt.Singularity or 0)) >= self:GetResetCooldown("Singularity") then
        if self:TriggerSingularity(false) then
            return
        end
    end

    if Config.AutoSnowstorm and (now - (self.LastResetFireAt.Snowstorm or 0)) >= self:GetResetCooldown("Snowstorm") then
        if self:TriggerSnowstorm(false) then
            return
        end
    end

    if Config.AutoStudify and (now - (self.LastResetFireAt.Studify or 0)) >= self:GetResetCooldown("Studify") then
        local blockedByDesert = Config.StudifyWaitForDesert and self:HasAffordableTreeNode("Desert", getSnap())
        if not blockedByDesert and self:TriggerStudify(false) then
            return
        end
    end

    if Config.AutoCactusReset and (now - (self.LastResetFireAt.Cactus or 0)) >= self:GetResetCooldown("Cactus") then
        local blockedByDesert = Config.CactusWaitForDesert and self:HasAffordableTreeNode("Desert", getSnap())
        if not blockedByDesert then
            self:TriggerCactus(false)
        end
    end
end

--// =========================================================================
--// 7C. EVENTS CONTROLLER (1M EVENT & HALLOWEEN EVENT)
--// =========================================================================

EventsController = {
    LastTreeBuyAt = { Million = 0, Halloween = 0 },
    LastResetFireAt = {},
}

local function clearBranchNodeAttempts(prefix)
    for key, _ in pairs(State.NodeAttempts) do
        if string.sub(key, 1, #prefix) == prefix then
            State.NodeAttempts[key] = nil
        end
    end
end

function EventsController:GetResetCooldown(layerId)
    local map = Config.EventResetCooldowns
    local raw = type(map) == "table" and map[layerId] or nil
    return math.max(0, tonumber(raw) or 1.5)
end

function EventsController:GetPendingCcuGain()
    if type(State.Rates.CcuGain) == "number" and State.Rates.CcuGain > 0 then
        return State.Rates.CcuGain
    end
    local mb = Workspace:FindFirstChild("MillionButtons")
    local ccuBtn = mb and mb:FindFirstChild("CcuifyButton")
    local btn = ccuBtn and ccuBtn:FindFirstChild("Button")
    local sg = btn and btn:FindFirstChild("SurfaceGui")
    local frame = sg and sg:FindFirstChild("Frame")
    local inner = frame and frame:FindFirstChild("Frame")
    local lbl = inner and inner:FindFirstChild("TextLabel")
    if lbl and lbl:IsA("TextLabel") and type(lbl.Text) == "string" then
        local numStr = string.match(lbl.Text, "%+([%d%.]+)")
        local parsed = tonumber(numStr)
        if parsed and parsed > 0 then
            return parsed
        end
    end
    return 0
end

function EventsController:GetMillionStatus(snapshot)
    snapshot = snapshot or GameState:GetSnapshot()
    local c = snapshot.currencies
    local ownedM = snapshot.ownedByTree.Million or {}
    local ts = snapshot.treeStats.Million or { owned = 0, total = 58 }
    local nextUpdateCost = (c.Updates < #MILLION_UPDATE_COSTS) and MILLION_UPDATE_COSTS[c.Updates + 1] or nil
    local sub = {
        Visits = { owned = 0, total = 0 },
        Likes = { owned = 0, total = 0 },
        Ccu = { owned = 0, total = 0 },
    }
    for _, node in ipairs(snapshot.nodes) do
        if node.treeId == "Million" and sub[node.currency] then
            sub[node.currency].total += 1
            if node.owned then
                sub[node.currency].owned += 1
            end
        end
    end
    return {
        visits = c.Visits,
        visitsPerSec = State.Rates.Visits or 0,
        likes = c.Likes,
        likesPerSec = State.Rates.Likes or 0,
        updates = c.Updates,
        maxUpdates = #MILLION_UPDATE_COSTS,
        nextUpdateCost = nextUpdateCost,
        updateUnlocked = (ownedM["Button14"] == true or c.Updates > 0),
        ccu = c.Ccu,
        pendingCcuGain = self:GetPendingCcuGain(),
        ccuifies = c.Ccuifies,
        newGames = c.NewGames,
        newGameUnlocked = (ownedM["Button26c"] == true),
        owned = ts.owned,
        total = ts.total,
        subtrees = sub,
    }
end

function EventsController:GetHalloweenStatus(snapshot)
    snapshot = snapshot or GameState:GetSnapshot()
    local c = snapshot.currencies
    local ts = snapshot.treeStats.Halloween or { owned = 0, total = 63 }
    local sub = {
        Pumpkins = { owned = 0, total = 0 },
        Zombies = { owned = 0, total = 0 },
        Ghosts = { owned = 0, total = 0 },
    }
    for _, node in ipairs(snapshot.nodes) do
        if node.treeId == "Halloween" and sub[node.currency] then
            sub[node.currency].total += 1
            if node.owned then
                sub[node.currency].owned += 1
            end
        end
    end
    return {
        pumpkins = c.Pumpkins,
        pumpkinsPerSec = State.Rates.Pumpkins or 0,
        zombies = c.Zombies,
        ghosts = c.Ghosts,
        halloweenLoop = c.HalloweenLoop,
        owned = ts.owned,
        total = ts.total,
        subtrees = sub,
    }
end

function EventsController:HasAvailableEventUpgrades(treeId, snapshot, now)
    now = now or os.clock()
    snapshot = snapshot or GameState:GetSnapshot()

    local branch = TREE_BRANCH[treeId]
    local lastBuy = branch and (State.LastUpgradeBoughtAtByBranch[branch] or 0) or 0
    local lastReset = branch and (State.LastResetAtByBranch[branch] or 0) or 0
    local settleWindow = math.max(0.35, (tonumber(Config.ScanInterval) or 0.15) * 1.5 + 0.1)
    if State.SessionBuys > 0 and lastBuy > lastReset and (now - lastBuy) < settleWindow then
        return true
    end

    local prefix = treeId .. ":"
    for key, rec in pairs(State.NodeAttempts) do
        if string.sub(key, 1, #prefix) == prefix and rec.pendingVerify and (now - (rec.lastAttemptAt or 0)) < 0.45 then
            return true
        end
    end

    local scopedCfg = SafeUtils.shallowCopy(Config)
    scopedCfg.EnabledTrees = {
        Million = (treeId == "Million"),
        Halloween = (treeId == "Halloween"),
    }
    local plan = PurchasePolicy.Evaluate(snapshot, scopedCfg, State.NodeAttempts, now)
    return (#plan.nearby > 0) or (Config.AutoTP == true and #plan.far > 0)
end

function EventsController:HasAffordableEventNode(treeId, snapshot)
    return self:HasAvailableEventUpgrades(treeId, snapshot, os.clock())
end

function EventsController:ShouldWaitForMillionRl(rlId)
    if Config.MillionWaitUntilNoUpgrades == false then
        return false
    end
    return (type(Config.MillionRlWaitNoUpgrades) ~= "table") or (Config.MillionRlWaitNoUpgrades[rlId] ~= false)
end

function EventsController:BuyEventTreeOnce(treeId)
    local now = os.clock()
    self.LastTreeBuyAt[treeId] = now
    local snapshot = GameState:GetSnapshot()
    UpgradeAutobuyer:ReconcileAttempts(snapshot, now)

    local scopedCfg = SafeUtils.shallowCopy(Config)
    scopedCfg.EnabledTrees = {
        Million = (treeId == "Million"),
        Halloween = (treeId == "Halloween"),
    }
    local plan = PurchasePolicy.Evaluate(snapshot, scopedCfg, State.NodeAttempts, now)
    local maxBuys = math.max(1, math.floor(tonumber(Config.MaxBuysPerTick) or 10))
    local fired = 0
    for _, node in ipairs(plan.nearby) do
        if fired >= maxBuys then
            break
        end
        if UpgradeAutobuyer:FireNode(node, now) then
            fired += 1
            local msg = string.format("Buy [%s] %s (%s)", node.treeId, node.title, node.price == 0 and "Free" or SafeUtils.formatNumber(node.price))
            State.LastEventAction = msg
            logActivity(msg)
        end
    end
    if fired == 0 and Config.AutoTP and #plan.far > 0 then
        local target = plan.far[1]
        local hrp = GameState:GetPlayerRoot()
        if hrp and target.position then
            if not State.MovedByAutoTP then
                State.OriginCFrame = hrp.CFrame
                State.MovedByAutoTP = true
            end
            hrp.CFrame = CFrame.new(target.position + Vector3.new(0, 4, 0))
            local settle = math.clamp(tonumber(Config.ApproachSettleDelay) or 0.08, 0, 0.5)
            if settle > 0 then
                task.wait(settle)
            end
            if UpgradeAutobuyer:FireNode(target, os.clock()) then
                fired += 1
                local msg = string.format("TP+Buy [%s] %s", target.treeId, target.title)
                State.LastEventAction = msg
                logActivity(msg)
            end
        end
    end
    return fired
end

function EventsController:TriggerUpdate(force)
    local cur = GameState:GetCurrencies()
    local ownedM = getOwnedSet("OwnedMillionButtons")
    if cur.Updates >= #MILLION_UPDATE_COSTS then
        return false, "Updates already maxed (10/10)"
    end
    if not force then
        if not ownedM["Button14"] and cur.Updates <= 0 then
            return false, "Update locked (requires Button14)"
        end
        local reqVisits = MILLION_UPDATE_COSTS[cur.Updates + 1]
        if not reqVisits or cur.Visits < reqVisits then
            return false, string.format("Need %s Visits for Update %d", reqVisits and SafeUtils.formatNumber(reqVisits) or "?", cur.Updates + 1)
        end
    end
    local events = ReplicatedStorage:FindFirstChild("Events")
    local rem = events and events:FindFirstChild("UpdateRequest")
    if not rem or not rem:IsA("RemoteEvent") then
        return false, "UpdateRequest remote missing"
    end
    local ok, err = SafeUtils.safeFireServer(rem)
    if ok then
        local now = os.clock()
        self.LastResetFireAt.Update = now
        State.LastResetAtByBranch.Million = now
        clearBranchNodeAttempts("Million:")
        State.LastEventAction = "Triggered 1M Update"
        logActivity("Triggered 1M Event: Update")
        return true, "Triggered Update"
    end
    return false, tostring(err)
end

function EventsController:TriggerCcuify(force)
    local cur = GameState:GetCurrencies()
    local gain = self:GetPendingCcuGain()
    if not force then
        if cur.Updates < 10 and cur.Ccuifies < 1 then
            return false, "CCU-Ify locked (requires Update 10)"
        end
        if cur.Visits < CCUIFY_MIN_VISITS and gain <= 0 then
            return false, "Need 1Qd Visits for CCU-Ify"
        end
        local minGain = math.max(0, tonumber(Config.MinCcuifyGain) or 0)
        if minGain > 0 and gain < minGain then
            return false, string.format("Pending CCU (+%.2f) below min (%.2f)", gain, minGain)
        end
    end
    local mb = Workspace:FindFirstChild("MillionButtons")
    local btn = mb and mb:FindFirstChild("CcuifyButton")
    local cd = btn and (btn:FindFirstChildOfClass("ClickDetector") or btn:FindFirstChildWhichIsA("ClickDetector", true))
    if not cd then
        return false, "CcuifyButton ClickDetector missing/not streamed"
    end
    local ok, err = SafeUtils.safeFireClickDetector(cd, 0)
    if ok then
        local now = os.clock()
        self.LastResetFireAt.Ccuify = now
        State.LastResetAtByBranch.Million = now
        clearBranchNodeAttempts("Million:")
        State.LastEventAction = "Triggered CCU-Ify"
        logActivity("Triggered 1M Event: CCU-Ify")
        return true, "Triggered CCU-Ify"
    end
    return false, tostring(err)
end

function EventsController:TriggerNewGame(force)
    local ownedM = getOwnedSet("OwnedMillionButtons")
    if not force and not ownedM["Button26c"] then
        return false, "New Game locked (requires Button26c)"
    end
    local events = ReplicatedStorage:FindFirstChild("Events")
    local rem = events and events:FindFirstChild("NewGameRequest")
    if not rem or not rem:IsA("RemoteEvent") then
        return false, "NewGameRequest remote missing"
    end
    local ok, err = SafeUtils.safeFireServer(rem)
    if ok then
        local now = os.clock()
        self.LastResetFireAt.NewGame = now
        State.LastResetAtByBranch.Million = now
        clearBranchNodeAttempts("Million:")
        State.LastEventAction = "Triggered New Game Loop"
        logActivity("Triggered 1M Event: New Game")
        return true, "Triggered New Game"
    end
    return false, tostring(err)
end

function EventsController:StepTrees(resettingBranches)
    if not State.Running then
        return
    end
    local now = os.clock()

    if Config.AutoBuyMillionTree and not (Config.AutoBuyEnabled and Config.EnabledTrees.Million) then
        if (now - (self.LastTreeBuyAt.Million or 0)) >= 0.2 then
            self:BuyEventTreeOnce("Million")
        end
    end

    if Config.AutoBuyHalloweenTree and not (resettingBranches and resettingBranches.Halloween)
        and not (Config.AutoBuyEnabled and Config.EnabledTrees.Halloween) then
        if (now - (self.LastTreeBuyAt.Halloween or 0)) >= 0.2 then
            self:BuyEventTreeOnce("Halloween")
        end
    end
end

function EventsController:StepResets()
    if not State.Running then
        return
    end
    local now = os.clock()
    local anyMillionReset = Config.AutoNewGame or Config.AutoCcuify or Config.AutoMillionUpdate
    if not anyMillionReset then
        return
    end

    local snapshot = nil
    local function getSnap()
        if not snapshot then
            snapshot = GameState:GetSnapshot()
        end
        return snapshot
    end

    if Config.AutoNewGame and (now - (self.LastResetFireAt.NewGame or 0)) >= self:GetResetCooldown("NewGame") then
        local blocked = self:ShouldWaitForMillionRl("NewGame") and self:HasAvailableEventUpgrades("Million", getSnap(), now)
        if not blocked and self:TriggerNewGame(false) then
            return
        end
    end

    if Config.AutoCcuify and (now - (self.LastResetFireAt.Ccuify or 0)) >= self:GetResetCooldown("Ccuify") then
        local blocked = self:ShouldWaitForMillionRl("Ccuify") and self:HasAvailableEventUpgrades("Million", getSnap(), now)
        if not blocked and self:TriggerCcuify(false) then
            return
        end
    end

    if Config.AutoMillionUpdate and (now - (self.LastResetFireAt.Update or 0)) >= self:GetResetCooldown("Update") then
        local blocked = self:ShouldWaitForMillionRl("Update") and self:HasAvailableEventUpgrades("Million", getSnap(), now)
        if not blocked then
            self:TriggerUpdate(false)
        end
    end
end

function EventsController:Step()
    self:StepTrees()
    self:StepResets()
end

--// =========================================================================
--// 7D. EXTRAS CONTROLLER (CODES, NAMETAGS, LIVE ETAS, DISCORD WEBHOOKS)
--// =========================================================================

local KNOWN_SEED_CODES = {
    "1kLikes",
    "2kLikes!!!",
}

local ExtrasController = {
    RedeemingBusy = false,
    BaselineStats = nil,
    LastWebhookAt = 0,
    PendingMilestones = {},
    LastNametagCheckAt = 0,
}

function ExtrasController:GetRedeemedCodes()
    local map = {}
    local list = {}
    local folder = LocalPlayer and LocalPlayer:FindFirstChild("RedeemedCodes")
    if folder then
        for _, child in ipairs(folder:GetChildren()) do
            map[child.Name] = true
            table.insert(list, child.Name)
        end
        table.sort(list)
    end
    return map, list
end

function ExtrasController:DiscoverCandidateCodes()
    local seen = {}
    local out = {}
    local function addCode(code)
        if type(code) ~= "string" then
            return
        end
        local trimmed = (code:gsub("^%s+", ""):gsub("%s+$", ""))
        if trimmed ~= "" and not seen[trimmed] then
            seen[trimmed] = true
            table.insert(out, trimmed)
        end
    end

    for _, code in ipairs(KNOWN_SEED_CODES) do
        addCode(code)
    end

    local pg = LocalPlayer and LocalPlayer:FindFirstChild("PlayerGui")
    local mainGui = pg and pg:FindFirstChild("Main")
    if mainGui then
        for _, containerName in ipairs({ "UpdateLogFrame", "NextUpdate", "Codes" }) do
            local container = mainGui:FindFirstChild(containerName)
            if container then
                for _, d in ipairs(container:GetDescendants()) do
                    if d:IsA("TextLabel") and type(d.Text) == "string" and d.Text ~= "" then
                        for match in string.gmatch(d.Text, "[Cc]ode[:%s]+[\"']?([%w_!]+)[\"']?") do
                            addCode(match)
                        end
                        for match in string.gmatch(d.Text, "(%d+[kKmMbB]Likes!*)") do
                            addCode(match)
                        end
                    end
                end
            end
        end
    end

    return out
end

function ExtrasController:RedeemCode(codeStr)
    local clean = type(codeStr) == "string" and (codeStr:gsub("^%s+", ""):gsub("%s+$", "")) or ""
    if clean == "" then
        State.LastCodeStatus = "Empty code"
        return false, "Empty code"
    end
    local events = ReplicatedStorage:FindFirstChild("Events")
    local rem = events and events:FindFirstChild("RedeemCode")
    if not rem or not rem:IsA("RemoteFunction") then
        State.LastCodeStatus = "RedeemCode remote missing"
        return false, "RedeemCode remote missing"
    end
    local ok, res = SafeUtils.safeInvokeServer(rem, 5, clean)
    local statusText = ok and tostring(res) or ("Error: " .. tostring(res))
    State.LastCodeStatus = clean .. " -> " .. statusText
    if ok and res == "Claimed" then
        logActivity("Redeemed code: " .. clean)
    end
    return ok, statusText
end

function ExtrasController:RedeemAllCodes()
    if self.RedeemingBusy then
        return false, "Already redeeming codes"
    end
    self.RedeemingBusy = true
    local claimed, already, invalid = 0, 0, 0
    local redeemedMap = self:GetRedeemedCodes()
    local candidates = self:DiscoverCandidateCodes()
    for _, code in ipairs(candidates) do
        if not State.Running then
            break
        end
        if not redeemedMap[code] then
            local ok, res = self:RedeemCode(code)
            if ok and res == "Claimed" then
                claimed += 1
            elseif ok and res == "AlreadyClaimed" then
                already += 1
            else
                invalid += 1
            end
            task.wait(0.35)
        end
    end
    self.RedeemingBusy = false
    local summary = string.format("Claimed %d, Already %d, Invalid %d", claimed, already, invalid)
    State.LastCodeStatus = summary
    logActivity("Code Redeemer: " .. summary)
    return true, summary
end

function ExtrasController:GetOwnedNametags()
    local seen = {}
    local tags = {}
    local function addTag(name)
        if type(name) == "string" and name ~= "" and name ~= "None" and not seen[name] then
            seen[name] = true
            table.insert(tags, name)
        end
    end

    if LocalPlayer then
        local attr = tostring(LocalPlayer:GetAttribute("OwnedNametags") or "")
        for _, part in ipairs(string.split(attr, ",")) do
            local trimmed = (part:gsub("^%s+", ""):gsub("%s+$", ""))
            addTag(trimmed)
        end
        local folder = LocalPlayer:FindFirstChild("UnlockedNametags")
        if folder then
            for _, child in ipairs(folder:GetChildren()) do
                addTag(child.Name)
            end
        end
    end

    table.sort(tags)
    table.insert(tags, 1, "None")
    return tags
end

function ExtrasController:GetEquippedNametag()
    if LocalPlayer then
        local attr = LocalPlayer:GetAttribute("EquippedNametag")
        if type(attr) == "string" and attr ~= "" then
            return attr
        end
        local hs = LocalPlayer:FindFirstChild("HiddenStats")
        local valObj = hs and hs:FindFirstChild("EquippedNametag")
        if valObj and type(valObj.Value) == "string" and valObj.Value ~= "" then
            return valObj.Value
        end
    end
    return "None"
end

function ExtrasController:EquipNametag(tagName)
    local events = ReplicatedStorage:FindFirstChild("Events")
    local rem = events and events:FindFirstChild("EquipNametag")
    if not rem or not rem:IsA("RemoteEvent") then
        return false, "EquipNametag remote missing"
    end
    local target = (type(tagName) == "string" and tagName ~= "" and tagName ~= "None") and tagName or ""
    local ok, err = SafeUtils.safeFireServer(rem, target)
    if ok then
        logActivity(target == "" and "Unequipped nametag" or ("Equipped nametag: " .. target))
        return true, target == "" and "None" or target
    end
    return false, tostring(err)
end

function ExtrasController:GetEffectiveRate(currency)
    if currency == "Studs" then
        if StudsController:IsUnlocked() then
            local st = StudsController:GetStatus()
            local interval = math.max(0.05, st.cooldown + (Config.AutoStudClick and (tonumber(Config.StudClickExtraDelay) or 0.02) or 0))
            return st.studsPerClick / interval
        end
        return 0
    end
    return tonumber(State.Rates[currency]) or 0
end

function ExtrasController:BuildEtaSummary(snapshot)
    if not snapshot then
        return "Loading..."
    end
    local c = snapshot.currencies
    local lines = {}

    local bestByBranch = {}
    for _, node in ipairs(snapshot.nodes) do
        local bal = c[node.currency] or 0
        if not node.owned and node.unlocked and Config.EnabledTrees[node.treeId] and node.price > bal then
            local branch = TREE_BRANCH[node.treeId] or "Other"
            local curBest = bestByBranch[branch]
            if not curBest or node.price < curBest.price then
                bestByBranch[branch] = node
            end
        end
    end

    for _, branch in ipairs({ "Main", "Halloween", "Million", "Studs" }) do
        local n = bestByBranch[branch]
        if n then
            local bal = c[n.currency] or 0
            local rate = self:GetEffectiveRate(n.currency)
            local eta = SafeUtils.formatETA(bal, n.price, rate)
            local rateLabel = (n.currency == "Studs" and not Config.AutoStudClick) and " (click)" or ""
            table.insert(lines, string.format("[%s] %s (%s): %s / %s %s -> %s%s",
                branch, n.title, n.treeId, SafeUtils.formatNumber(bal), SafeUtils.formatNumber(n.price), n.currency, eta, rateLabel))
        end
    end

    if c.Prestige < 5 then
        local rb = Workspace:FindFirstChild("RebirthButtons")
        local pb1 = rb and rb:FindFirstChild("PrestigeButton1")
        local bs = pb1 and pb1:FindFirstChild("ButtonStuff")
        local priceObj = bs and bs:FindFirstChild("Price")
        local pPrice = priceObj and tonumber(priceObj.Value)
        if pPrice and pPrice > 0 then
            table.insert(lines, string.format("Prestige %d: %s / %s RP -> %s",
                c.Prestige + 1, SafeUtils.formatNumber(c.RebirthPoints), SafeUtils.formatNumber(pPrice),
                SafeUtils.formatETA(c.RebirthPoints, pPrice, State.Rates.RebirthPoints)))
        end
    end

    if c.Prestige >= 5 and c.Sacrifices < 2500000 then
        table.insert(lines, string.format("Ascension Gate: %s / 2.5M Sacrifices -> %s",
            SafeUtils.formatNumber(c.Sacrifices), SafeUtils.formatETA(c.Sacrifices, 2500000, State.Rates.Sacrifices)))
    end

    if c.Pumpkins < 1000000000 then
        table.insert(lines, string.format("Zombify: %s / 1B Pumpkins -> %s",
            SafeUtils.formatNumber(c.Pumpkins), SafeUtils.formatETA(c.Pumpkins, 1000000000, State.Rates.Pumpkins)))
    end

    local ms = EventsController:GetMillionStatus(snapshot)
    if ms.nextUpdateCost then
        table.insert(lines, string.format("1M Update %d/10: %s / %s Visits -> %s",
            ms.updates + 1, SafeUtils.formatNumber(c.Visits), SafeUtils.formatNumber(ms.nextUpdateCost),
            SafeUtils.formatETA(c.Visits, ms.nextUpdateCost, State.Rates.Visits or 0)))
    end
    if ms.updates >= 10 or ms.ccuifies >= 1 then
        table.insert(lines, string.format("CCU-Ify: %s / 1Qd Visits -> %s",
            SafeUtils.formatNumber(c.Visits), SafeUtils.formatETA(c.Visits, CCUIFY_MIN_VISITS, State.Rates.Visits)))
    end

    if StudsController:IsUnlocked() then
        local st = StudsController:GetStatus()
        if st.nextStudifyCost then
            local rateLabel = Config.AutoStudClick and "" or " (click)"
            table.insert(lines, string.format("Studify %d/%d: %s / %s Studs -> %s%s",
                st.studify + 1, st.maxStudify, SafeUtils.formatNumber(st.studs), SafeUtils.formatNumber(st.nextStudifyCost),
                SafeUtils.formatETA(st.studs, st.nextStudifyCost, self:GetEffectiveRate("Studs")), rateLabel))
        end
    end

    if #lines == 0 then
        return "All tracked upgrades/milestones ready or maxed."
    end
    return table.concat(lines, "\n")
end

function ExtrasController:IsValidWebhookUrl(url)
    if type(url) ~= "string" then
        return false
    end
    return url:match("^https://discord%.com/api/webhooks/%d+/[%w_%-]+") ~= nil
        or url:match("^https://discordapp%.com/api/webhooks/%d+/[%w_%-]+") ~= nil
end

function ExtrasController:SendWebhook(title, description, colorInt)
    if not self:IsValidWebhookUrl(Config.WebhookUrl) then
        State.LastWebhookStatus = "Invalid Discord webhook URL"
        return false, "Invalid Discord webhook URL"
    end
    local c = GameState:GetCurrencies()
    local uptime = SafeUtils.formatDuration(os.clock() - State.SessionStartTime)
    local payload = {
        username = "Vibez Upgrade Tree",
        embeds = {
            {
                title = tostring(title or "Milestone Update"),
                description = tostring(description or ""),
                color = tonumber(colorInt) or 0x57F287,
                fields = {
                    { name = "Session Uptime", value = uptime, inline = true },
                    { name = "Reboot / Prestige", value = string.format("%d / %d", c.Reboot, c.Prestige), inline = true },
                    { name = "Studify / Updates", value = string.format("%d / %d", c.Studify, c.Updates), inline = true },
                },
            },
        },
    }
    local ok, res = SafeUtils.httpPostJson(Config.WebhookUrl, payload)
    if ok then
        State.WebhooksSent += 1
        State.LastWebhookStatus = "Sent (" .. tostring(res) .. ")"
    else
        State.LastWebhookStatus = "Failed: " .. tostring(res)
    end
    return ok, res
end

function ExtrasController:Step(snapshot)
    if not State.Running or not snapshot then
        return
    end
    local c = snapshot.currencies
    local currentStats = {
        Prestige = c.Prestige,
        Reboot = c.Reboot,
        Studify = c.Studify,
        Singularity = c.Singularity,
        Snowstorm = c.Snowstorm,
        MillionUpdate = c.Updates,
        Ccuify = c.Ccuifies,
        NewGame = c.NewGames,
        HalloweenLoop = c.HalloweenLoop,
    }

    if not self.BaselineStats then
        self.BaselineStats = currentStats
    else
        for key, curr in pairs(currentStats) do
            local prev = self.BaselineStats[key] or 0
            if curr > prev then
                self.BaselineStats[key] = curr
                if Config.WebhookEnabled and type(Config.WebhookMilestones) == "table" and Config.WebhookMilestones[key] then
                    table.insert(self.PendingMilestones, string.format("• **%s**: %d -> %d", key, prev, curr))
                end
            elseif curr < prev then
                self.BaselineStats[key] = curr
            end
        end

        local now = os.clock()
        local minCd = math.max(5, tonumber(Config.WebhookMinIntervalSec) or 15)
        if #self.PendingMilestones > 0 and (now - self.LastWebhookAt) >= minCd then
            if Config.WebhookEnabled and self:IsValidWebhookUrl(Config.WebhookUrl) then
                local body = table.concat(self.PendingMilestones, "\n")
                self.PendingMilestones = {}
                self.LastWebhookAt = now
                task.spawn(function()
                    self:SendWebhook("Milestone Reached!", body, 0x57F287)
                end)
            else
                self.PendingMilestones = {}
            end
        end
    end

    if Config.AutoEquipNametag and type(Config.PreferredNametag) == "string" and Config.PreferredNametag ~= "" then
        local now = os.clock()
        if (now - self.LastNametagCheckAt) >= 5 then
            self.LastNametagCheckAt = now
            if self:GetEquippedNametag() ~= Config.PreferredNametag then
                for _, tag in ipairs(self:GetOwnedNametags()) do
                    if tag == Config.PreferredNametag then
                        self:EquipNametag(tag)
                        break
                    end
                end
            end
        end
    end
end

--// =========================================================================
--// 8. MISC CONTROLLER (MOVEMENT, VISUALS, OPTIMIZER, BLACK SCREEN)
--// =========================================================================

local MiscController = {}

local function ensureOriginalVisuals()
    if not State.OriginalLighting then
        State.OriginalLighting = {
            Brightness = Lighting.Brightness,
            ClockTime = Lighting.ClockTime,
            GlobalShadows = Lighting.GlobalShadows,
            Ambient = Lighting.Ambient,
            OutdoorAmbient = Lighting.OutdoorAmbient,
        }
    end
    if not State.OriginalFog then
        State.OriginalFog = {
            FogEnd = Lighting.FogEnd,
            FogStart = Lighting.FogStart,
        }
    end
    local cam = Workspace.CurrentCamera
    if cam and not State.OriginalFOV then
        State.OriginalFOV = cam.FieldOfView
    end
    if LocalPlayer and not State.OriginalMaxZoom then
        State.OriginalMaxZoom = LocalPlayer.CameraMaxZoomDistance
    end
end

function MiscController:SetBlackScreen(enabled)
    Config.BlackScreen = enabled == true
    if Config.BlackScreen then
        pcall(function()
            RunService:Set3dRenderingEnabled(false)
        end)
        if not State.BlackScreenGui or not State.BlackScreenGui.Parent then
            local sg = Instance.new("ScreenGui")
            sg.Name = "VibezBlackScreenOverlay"
            sg.IgnoreGuiInset = true
            sg.ResetOnSpawn = false
            sg.DisplayOrder = 999999

            local bg = Instance.new("Frame")
            bg.Name = "Backdrop"
            bg.Size = UDim2.fromScale(1, 1)
            bg.BackgroundColor3 = Color3.new(0, 0, 0)
            bg.BorderSizePixel = 0
            bg.Parent = sg

            local btn = Instance.new("TextButton")
            btn.Name = "DisableBtn"
            btn.Size = UDim2.fromOffset(260, 54)
            btn.Position = UDim2.fromScale(0.5, 0.5)
            btn.AnchorPoint = Vector2.new(0.5, 0.5)
            btn.BackgroundColor3 = Color3.fromRGB(28, 28, 32)
            btn.TextColor3 = Color3.fromRGB(240, 240, 245)
            btn.Font = Enum.Font.GothamBold
            btn.TextSize = 18
            btn.Text = "Disable Black Screen"
            btn.Parent = bg

            local corner = Instance.new("UICorner")
            corner.CornerRadius = UDim.new(0, 10)
            corner.Parent = btn

            local stroke = Instance.new("UIStroke")
            stroke.Color = Color3.fromRGB(90, 90, 110)
            stroke.Thickness = 1.5
            stroke.Parent = btn

            trackConn(btn.MouseButton1Click:Connect(function()
                self:SetBlackScreen(false)
            end))

            sg.Parent = SafeUtils.getGuiContainer()
            State.BlackScreenGui = sg
            table.insert(State.Overlays, sg)
        end
        State.BlackScreenGui.Enabled = true
    else
        pcall(function()
            RunService:Set3dRenderingEnabled(true)
        end)
        if State.BlackScreenGui then
            State.BlackScreenGui.Enabled = false
        end
    end
end

function MiscController:ApplyFPSCap()
    if type(setfpscap) ~= "function" then
        return
    end
    if Config.FPSCapEnabled then
        pcall(setfpscap, math.clamp(tonumber(Config.FPSCap) or 60, 10, 240))
    else
        pcall(setfpscap, 0)
    end
end

function MiscController:ApplyGpuOptimizer(enabled)
    Config.GpuOptimizer = enabled == true
    if enabled then
        pcall(function()
            Lighting.GlobalShadows = false
            for _, d in ipairs(Workspace:GetDescendants()) do
                if d:IsA("ParticleEmitter") or d:IsA("Trail") then
                    d.Enabled = false
                end
            end
        end)
    else
        if State.OriginalLighting then
            pcall(function()
                Lighting.GlobalShadows = State.OriginalLighting.GlobalShadows
            end)
        end
    end
end

function MiscController:TeleportToZone(zoneName)
    local hrp = GameState:GetPlayerRoot()
    if not hrp then
        return false
    end
    local tpFolder = Workspace:FindFirstChild("TeleportParts")
    local target = nil
    if zoneName == "Spawn" then
        target = tpFolder and tpFolder:FindFirstChild("TeleportPartSpawn") or Workspace:FindFirstChild("SpawnLocation")
    elseif zoneName == "Halloween" then
        target = tpFolder and tpFolder:FindFirstChild("TeleportPartHalloween")
    elseif zoneName == "Blackhole" then
        target = tpFolder and tpFolder:FindFirstChild("TeleportPartBlackhole")
    elseif zoneName == "Rebirth" then
        local f = Workspace:FindFirstChild("RebirthButtons")
        local b = f and f:FindFirstChild("Button1")
        target = b and b:FindFirstChild("Button")
    elseif zoneName == "Sacrifice" then
        local f = Workspace:FindFirstChild("SacrificeButtons")
        local b = f and f:FindFirstChild("Button1")
        target = b and b:FindFirstChild("Button")
    elseif zoneName == "Ascension" then
        local f = Workspace:FindFirstChild("AscensionButtons")
        local b = f and f:FindFirstChild("Button1a")
        target = b and b:FindFirstChild("Button")
    elseif zoneName == "Extra" then
        local f = Workspace:FindFirstChild("ExtraButtons")
        local b = f and f:FindFirstChild("Button1")
        target = b and b:FindFirstChild("Button")
    elseif zoneName == "Studs" then
        target = tpFolder and tpFolder:FindFirstChild("TeleportPartStuds")
    elseif zoneName == "1M Event" or zoneName == "Million" then
        target = tpFolder and tpFolder:FindFirstChild("TeleportPart1Million")
    end

    if target and target:IsA("BasePart") then
        if LocalPlayer and type(LocalPlayer.RequestStreamAroundAsync) == "function" then
            pcall(LocalPlayer.RequestStreamAroundAsync, LocalPlayer, target.Position, 2)
        end
        hrp.CFrame = target.CFrame + Vector3.new(0, 4, 0)
        logActivity("Teleported to " .. zoneName)
        return true
    end
    logActivity("Zone not streamed/unlocked: " .. zoneName)
    return false
end

function MiscController:IsAtomCollectorUnlocked()
    local hs = LocalPlayer and LocalPlayer:FindFirstChild("HiddenStats")
    local rebootVal = hs and hs:FindFirstChild("Reboot")
    local reboot = rebootVal and tonumber(rebootVal.Value) or 0
    local ownedAsc = LocalPlayer and LocalPlayer:FindFirstChild("OwnedAscensionButtons")
    return (reboot >= 1) or (ownedAsc ~= nil and ownedAsc:FindFirstChild("Button11a") ~= nil)
end

function MiscController:GetEffectiveAtomCooldown()
    local cd = 1.5
    local ownedBH = LocalPlayer and LocalPlayer:FindFirstChild("OwnedBlackholeButtons")
    if ownedBH then
        local reductions = {
            Button2at = 0.2,
            Button6at = 0.2,
            Button8at = 0.1,
            Button11at = 0.1,
            Button12at = 0.15,
            Button5rt = 0.25,
        }
        for btnName, delta in pairs(reductions) do
            if ownedBH:FindFirstChild(btnName) then
                cd -= delta
            end
        end
    end
    return math.max(0.1, tonumber(string.format("%.2f", cd)) or 0.1)
end

function MiscController:CleanVisualAtoms()
    if not State.ActiveAtomsFolder or not State.ActiveAtomsFolder.Parent then
        local now = os.clock()
        if (now - State.LastAtomsFolderLookup) >= 5 then
            State.LastAtomsFolderLookup = now
            local cz = Workspace:FindFirstChild("CollectionZoneBH", true)
            State.ActiveAtomsFolder = cz and cz:FindFirstChild("ActiveAtoms") or nil
        end
    end
    if State.ActiveAtomsFolder and State.ActiveAtomsFolder.Parent then
        pcall(State.ActiveAtomsFolder.ClearAllChildren, State.ActiveAtomsFolder)
    end
end

function MiscController:SetAntiAfk(enabled)
    Config.AntiAfkEnabled = enabled == true
    if type(getconnections) == "function" and LocalPlayer then
        if Config.AntiAfkEnabled then
            local okConns, conns = pcall(getconnections, LocalPlayer.Idled)
            if okConns and type(conns) == "table" then
                for _, conn in ipairs(conns) do
                    if conn ~= State.OwnIdleConn and type(conn.Disable) == "function" then
                        local ok = pcall(conn.Disable, conn)
                        if ok then
                            table.insert(State.DisabledIdleConns, conn)
                        end
                    end
                end
            end
        else
            for _, conn in ipairs(State.DisabledIdleConns) do
                if type(conn.Enable) == "function" then
                    pcall(conn.Enable, conn)
                end
            end
            State.DisabledIdleConns = {}
        end
    end
end

function MiscController:SetBlockJumpscares(enabled)
    Config.BlockJumpscares = enabled == true
    local sfx = ReplicatedStorage:FindFirstChild("JumpscareSFX")
    if sfx and sfx:IsA("Sound") then
        if State.OriginalJumpscareVolume == nil then
            State.OriginalJumpscareVolume = sfx.Volume
        end
        pcall(function()
            sfx.Volume = Config.BlockJumpscares and 0 or (State.OriginalJumpscareVolume or 0.5)
        end)
    end
    if Config.BlockJumpscares then
        local pg = LocalPlayer and LocalPlayer:FindFirstChild("PlayerGui")
        local popup = pg and pg:FindFirstChild("ImagePopupGui")
        local img = popup and popup:FindFirstChild("ImageLabel")
        if img and img:IsA("GuiObject") then
            pcall(function()
                img.Visible = false
            end)
        end
    end
end

function MiscController:ApplySilentGameSettings()
    local events = ReplicatedStorage:FindFirstChild("Events")
    local rem = events and events:FindFirstChild("ToggleSetting")
    if not rem or not rem:IsA("RemoteEvent") then
        return false, "ToggleSetting remote missing"
    end
    for _, key in ipairs({ "HideOtherPlayers", "MuteMusic", "HideEffects", "MuteButtonSFX" }) do
        SafeUtils.safeFireServer(rem, key, true)
    end
    logActivity("Applied silent AFK game settings")
    return true
end

function MiscController:QueueReloadOnTeleport()
    if State.TeleportQueued then
        return true
    end
    local qfn = queue_on_teleport
        or (type(syn) == "table" and syn.queue_on_teleport)
        or (type(fluxus) == "table" and fluxus.queue_on_teleport)
    if type(qfn) ~= "function" then
        return false, "queue_on_teleport unavailable"
    end
    local payload
    if type(Config.ReconnectScriptUrl) == "string" and Config.ReconnectScriptUrl:match("^https?://") then
        payload = string.format("loadstring(game:HttpGet(%q))()", Config.ReconnectScriptUrl)
    else
        payload = 'if type(isfile)=="function" and type(readfile)=="function" and isfile("vibez_upgrade_autobuyer.lua") then loadstring(readfile("vibez_upgrade_autobuyer.lua"))() end'
    end
    local ok, err = pcall(qfn, payload)
    if ok then
        State.TeleportQueued = true
        return true
    end
    return false, tostring(err)
end

function MiscController:TriggerReconnect(reason)
    if not State.Running or not Config.AutoReconnect or State.Reconnecting then
        return
    end
    State.Reconnecting = true
    logActivity("Disconnect detected (" .. tostring(reason) .. ") - rejoining in 2.5s")
    if Config.AutoQueueOnTeleport then
        self:QueueReloadOnTeleport()
    end
    task.delay(2.5, function()
        if not State.Running or not Config.AutoReconnect then
            State.Reconnecting = false
            return
        end
        local ok = pcall(TeleportService.TeleportToPlaceInstance, TeleportService, game.PlaceId, game.JobId, LocalPlayer)
        if not ok then
            pcall(TeleportService.Teleport, TeleportService, game.PlaceId, LocalPlayer)
        end
        task.delay(10, function()
            State.Reconnecting = false
        end)
    end)
end

function MiscController:ClearFlight()
    if State.BodyVelocity then
        pcall(State.BodyVelocity.Destroy, State.BodyVelocity)
        State.BodyVelocity = nil
    end
    if State.BodyGyro then
        pcall(State.BodyGyro.Destroy, State.BodyGyro)
        State.BodyGyro = nil
    end
end

function MiscController:RestoreAll()
    self:SetBlackScreen(false)
    self:SetAntiAfk(false)
    self:SetBlockJumpscares(false)
    self:ClearFlight()
    if type(setfpscap) == "function" then
        pcall(setfpscap, 0)
    end
    if State.OriginalLighting then
        pcall(function()
            Lighting.Brightness = State.OriginalLighting.Brightness
            Lighting.ClockTime = State.OriginalLighting.ClockTime
            Lighting.GlobalShadows = State.OriginalLighting.GlobalShadows
            Lighting.Ambient = State.OriginalLighting.Ambient
            Lighting.OutdoorAmbient = State.OriginalLighting.OutdoorAmbient
        end)
    end
    if State.OriginalFog then
        pcall(function()
            Lighting.FogEnd = State.OriginalFog.FogEnd
            Lighting.FogStart = State.OriginalFog.FogStart
        end)
    end
    local cam = Workspace.CurrentCamera
    if cam and State.OriginalFOV then
        pcall(function()
            cam.FieldOfView = State.OriginalFOV
        end)
    end
    if LocalPlayer and State.OriginalMaxZoom then
        pcall(function()
            LocalPlayer.CameraMaxZoomDistance = State.OriginalMaxZoom
        end)
    end
end

function MiscController:StartLoops()
    ensureOriginalVisuals()

    trackConn(UserInputService.JumpRequest:Connect(function()
        if not State.Running or not Config.InfiniteJump then
            return
        end
        local char = LocalPlayer and LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum then
            hum:ChangeState(Enum.HumanoidStateType.Jumping)
        end
    end))

    trackConn(RunService.Heartbeat:Connect(function()
        if not State.Running then
            return
        end
        local char = LocalPlayer and LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local hrp = char and char:FindFirstChild("HumanoidRootPart")

        if hum then
            if Config.WalkSpeedEnabled then
                hum.WalkSpeed = math.clamp(tonumber(Config.WalkSpeed) or 16, 16, 250)
            end
            if Config.JumpPowerEnabled then
                hum.UseJumpPower = true
                hum.JumpPower = math.clamp(tonumber(Config.JumpPower) or 50, 50, 300)
            end
        end

        if Config.Fullbright then
            Lighting.Brightness = 2
            Lighting.ClockTime = 14
            Lighting.GlobalShadows = false
            Lighting.Ambient = Color3.fromRGB(178, 178, 178)
            Lighting.OutdoorAmbient = Color3.fromRGB(178, 178, 178)
        end
        if Config.NoFog then
            Lighting.FogEnd = 100000
            Lighting.FogStart = 100000
        end
        local cam = Workspace.CurrentCamera
        if cam and Config.FOVEnabled then
            cam.FieldOfView = math.clamp(tonumber(Config.FOVValue) or 70, 50, 120)
        end
        if LocalPlayer and Config.UnlockMaxZoom then
            LocalPlayer.CameraMaxZoomDistance = 1000
        end

        if Config.FlightEnabled and hrp and cam then
            if not State.BodyVelocity or State.BodyVelocity.Parent ~= hrp then
                self:ClearFlight()
                local bv = Instance.new("BodyVelocity")
                bv.MaxForce = Vector3.new(9e9, 9e9, 9e9)
                bv.Velocity = Vector3.zero
                bv.Parent = hrp
                State.BodyVelocity = bv

                local bg = Instance.new("BodyGyro")
                bg.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
                bg.P = 9e4
                bg.Parent = hrp
                State.BodyGyro = bg
            end
            local move = Vector3.zero
            if UserInputService:IsKeyDown(Enum.KeyCode.W) then
                move += cam.CFrame.LookVector
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.S) then
                move -= cam.CFrame.LookVector
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.A) then
                move -= cam.CFrame.RightVector
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.D) then
                move += cam.CFrame.RightVector
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
                move += Vector3.new(0, 1, 0)
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
                move -= Vector3.new(0, 1, 0)
            end
            local speed = math.clamp(tonumber(Config.FlightSpeed) or 75, 16, 400)
            State.BodyVelocity.Velocity = (move.Magnitude > 0) and (move.Unit * speed) or Vector3.zero
            State.BodyGyro.CFrame = cam.CFrame
        elseif State.BodyVelocity then
            self:ClearFlight()
        end
    end))

    trackConn(RunService.Stepped:Connect(function()
        if not State.Running or not Config.NoclipEnabled then
            return
        end
        local char = LocalPlayer and LocalPlayer.Character
        if char then
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") and part.CanCollide then
                    part.CanCollide = false
                end
            end
        end
    end))

    -- Anti-AFK idle hook
    if LocalPlayer then
        State.OwnIdleConn = trackConn(LocalPlayer.Idled:Connect(function()
            if not State.Running or not Config.AntiAfkEnabled then
                return
            end
            pcall(function()
                VirtualUser:CaptureController()
                VirtualUser:ClickButton2(Vector2.zero)
            end)
            logActivity("Anti-AFK prevented idle kick")
        end))

        trackConn(LocalPlayer.OnTeleport:Connect(function(teleportState)
            if teleportState == Enum.TeleportState.Started and Config.AutoQueueOnTeleport then
                self:QueueReloadOnTeleport()
            end
        end))
    end

    -- Admin jumpscare blocker
    trackConn(SoundService.ChildAdded:Connect(function(child)
        if State.Running and Config.BlockJumpscares and child:IsA("Sound") and child.Name == "JumpscareSFX" then
            pcall(function()
                child.Volume = 0
                child:Stop()
            end)
            local pg = LocalPlayer and LocalPlayer:FindFirstChild("PlayerGui")
            local popup = pg and pg:FindFirstChild("ImagePopupGui")
            local img = popup and popup:FindFirstChild("ImageLabel")
            if img and img:IsA("GuiObject") then
                pcall(function()
                    img.Visible = false
                end)
            end
        end
    end))

    local trigAdminImg = ReplicatedStorage:FindFirstChild("TriggerAdminImage")
    if trigAdminImg and trigAdminImg:IsA("RemoteEvent") then
        trackConn(trigAdminImg.OnClientEvent:Connect(function()
            if not State.Running or not Config.BlockJumpscares then
                return
            end
            task.defer(function()
                local pg = LocalPlayer and LocalPlayer:FindFirstChild("PlayerGui")
                local popup = pg and pg:FindFirstChild("ImagePopupGui")
                local img = popup and popup:FindFirstChild("ImageLabel")
                if img and img:IsA("GuiObject") then
                    pcall(function()
                        img.Visible = false
                    end)
                end
            end)
        end))
    end

    -- Disconnect / ErrorPrompt auto-reconnect
    trackConn(GuiService.ErrorMessageChanged:Connect(function(msg)
        if State.Running and Config.AutoReconnect and type(msg) == "string" and msg ~= "" then
            self:TriggerReconnect(msg)
        end
    end))

    task.spawn(function()
        local mySerial = State.RunSerial
        while State.Running and State.RunSerial == mySerial do
            if Config.AutoReconnect then
                local promptGui = CoreGui:FindFirstChild("RobloxPromptGui")
                local overlay = promptGui and promptGui:FindFirstChild("promptOverlay")
                local errPrompt = overlay and overlay:FindFirstChild("ErrorPrompt")
                if errPrompt and errPrompt:IsA("GuiObject") and errPrompt.Visible then
                    self:TriggerReconnect("ErrorPrompt")
                end
            end
            task.wait(3)
        end
    end)

    -- Upgraded Blackhole Atom Collector loop (unlocked via Button11a OR Reboot >= 1)
    task.spawn(function()
        local mySerial = State.RunSerial
        while State.Running and State.RunSerial == mySerial do
            local interval = Config.AtomSyncCooldown
                and self:GetEffectiveAtomCooldown()
                or math.clamp(tonumber(Config.AtomCollectInterval) or 0.5, 0.05, 2.0)
            if Config.AutoCollectAtoms and self:IsAtomCollectorUnlocked() then
                local events = ReplicatedStorage:FindFirstChild("Events")
                local collectAtom = events and events:FindFirstChild("CollectAtom")
                if collectAtom then
                    local ok = SafeUtils.safeFireServer(collectAtom)
                    if ok then
                        State.AtomsCollectedSession += 1
                    end
                end
            end
            if Config.AtomCleanVisuals then
                self:CleanVisualAtoms()
            end
            task.wait(interval)
        end
    end)
end

--// =========================================================================
--// 9. CONFIG MANAGER (JSON SAVE / LOAD / DELETE / AUTOLOAD)
--// =========================================================================

local ConfigManager = {
    Folder = "VibezUpgradeAutobuyerConfigs",
    AutoloadFile = "VibezUpgradeAutobuyerConfigs/_autoload.json",
    WidgetRefreshers = {},
}

function ConfigManager:SanitizeName(name)
    local clean = tostring(name or ""):gsub("[^%w%-%_]", "")
    return clean
end

function ConfigManager:GetConfigPath(name)
    return self.Folder .. "/" .. self:SanitizeName(name) .. ".json"
end

function ConfigManager:ListConfigs()
    if not SafeUtils.ensureFolder(self.Folder) then
        return {}
    end
    local okList, files = pcall(listfiles, self.Folder)
    if not okList or type(files) ~= "table" then
        return {}
    end
    local out = {}
    for _, fullPath in ipairs(files) do
        local normalized = tostring(fullPath):gsub("\\", "/")
        local fileName = normalized:match("([^/]+)$") or normalized
        local cfgName = fileName:match("^(.+)%.json$")
        if cfgName and cfgName ~= "_autoload" then
            table.insert(out, cfgName)
        end
    end
    table.sort(out)
    return out
end

function ConfigManager:ExportTable()
    return SafeUtils.deepCopy(Config)
end

function ConfigManager:MergeIntoConfig(loaded)
    local fresh = SafeUtils.deepCopy(DEFAULT_CONFIG)
    if type(loaded) == "table" then
        for k, v in pairs(fresh) do
            if type(v) == "table" and type(loaded[k]) == "table" then
                for subK, _ in pairs(v) do
                    if loaded[k][subK] ~= nil then
                        fresh[k][subK] = loaded[k][subK]
                    end
                end
            elseif loaded[k] ~= nil and type(loaded[k]) == type(v) then
                fresh[k] = loaded[k]
            end
        end
        -- Backward compatibility: migrate legacy scalar cooldowns into per-layer tables
        if type(loaded.ResetLayerCooldowns) ~= "table" and type(loaded.ResetCooldownSeconds) == "number" then
            local legacyCd = math.max(0, loaded.ResetCooldownSeconds)
            for layerId, _ in pairs(fresh.ResetLayerCooldowns) do
                fresh.ResetLayerCooldowns[layerId] = legacyCd
            end
        end
        if type(loaded.StudResetCooldowns) ~= "table" and type(loaded.StudResetCooldown) == "number" then
            local legacyStudCd = math.max(0.5, loaded.StudResetCooldown)
            for layerId, _ in pairs(fresh.StudResetCooldowns) do
                fresh.StudResetCooldowns[layerId] = legacyStudCd
            end
        end
    end
    for k, v in pairs(fresh) do
        Config[k] = v
    end
end

function ConfigManager:RunWithApplyGuard(fn)
    State.ApplySeq += 1
    local mySeq = State.ApplySeq
    State.ApplyingConfig = true
    local ok, err = pcall(fn)
    task.defer(function()
        if State.ApplySeq == mySeq then
            State.ApplyingConfig = false
        end
    end)
    return ok, err
end

function ConfigManager:RefreshAllWidgets()
    self:RunWithApplyGuard(function()
        for _, refreshFn in ipairs(self.WidgetRefreshers) do
            pcall(refreshFn)
        end
    end)
end

function ConfigManager:Save(name)
    local clean = self:SanitizeName(name)
    if clean == "" then
        return false, "Invalid config name"
    end
    if not SafeUtils.ensureFolder(self.Folder) then
        return false, "Filesystem unavailable"
    end
    local okEnc, json = SafeUtils.jsonEncode(self:ExportTable())
    if not okEnc then
        return false, "JSON encode failed"
    end
    local okWrite = SafeUtils.writeTextFile(self:GetConfigPath(clean), json)
    if okWrite then
        logActivity("Saved config: " .. clean)
        return true, clean
    end
    return false, "Write failed"
end

function ConfigManager:Load(name)
    local clean = self:SanitizeName(name)
    if clean == "" then
        return false, "Invalid config name"
    end
    local okRead, content = SafeUtils.readTextFile(self:GetConfigPath(clean))
    if not okRead then
        return false, "Config not found"
    end
    local okDec, tbl = SafeUtils.jsonDecode(content)
    if not okDec then
        return false, "Invalid JSON"
    end
    self:MergeIntoConfig(tbl)
    self:RefreshAllWidgets()
    MiscController:ApplyFPSCap()
    MiscController:ApplyGpuOptimizer(Config.GpuOptimizer)
    MiscController:SetBlackScreen(Config.BlackScreen)
    MiscController:SetAntiAfk(Config.AntiAfkEnabled)
    MiscController:SetBlockJumpscares(Config.BlockJumpscares)
    if Config.AutoRedeemCodes then
        task.spawn(function()
            ExtrasController:RedeemAllCodes()
        end)
    end
    logActivity("Loaded config: " .. clean)
    return true, clean
end

function ConfigManager:Delete(name)
    local clean = self:SanitizeName(name)
    if clean == "" then
        return false
    end
    local ok = SafeUtils.deleteFile(self:GetConfigPath(clean))
    if ok then
        if self:GetAutoload() == clean then
            self:ClearAutoload()
        end
        logActivity("Deleted config: " .. clean)
    end
    return ok
end

function ConfigManager:GetAutoload()
    local okRead, content = SafeUtils.readTextFile(self.AutoloadFile)
    if not okRead then
        return nil
    end
    local okDec, tbl = SafeUtils.jsonDecode(content)
    if okDec and type(tbl.autoload) == "string" and tbl.autoload ~= "" then
        return tbl.autoload
    end
    return nil
end

function ConfigManager:SetAutoload(name)
    local clean = self:SanitizeName(name)
    if clean == "" then
        return false
    end
    if not SafeUtils.ensureFolder(self.Folder) then
        return false
    end
    local okEnc, json = SafeUtils.jsonEncode({ autoload = clean })
    if not okEnc then
        return false
    end
    local ok = SafeUtils.writeTextFile(self.AutoloadFile, json)
    if ok then
        logActivity("Autoload set: " .. clean)
    end
    return ok
end

function ConfigManager:ClearAutoload()
    local ok = SafeUtils.deleteFile(self.AutoloadFile)
    if ok then
        logActivity("Autoload cleared")
    end
    return ok
end

function ConfigManager:TryAutoload()
    local autoName = self:GetAutoload()
    if autoName then
        local ok = self:Load(autoName)
        return ok, autoName
    end
    return false, nil
end

--// =========================================================================
--// 10. EVENT BINDINGS & BACKGROUND LOOPS
--// =========================================================================

local function bindGameEvents()
    local events = ReplicatedStorage:FindFirstChild("Events")
    if events then
        local rateMap = {
            UpdatePPS = "Points",
            UpdateRPS = "RebirthPoints",
            UpdateSPS = "Sacrifices",
            UpdateAPS = "Ascensions",
            UpdateAPPS = "AscensionPoints",
            UpdateMPS = "Matter",
            UpdatePumpsPS = "Pumpkins",
            UpdateSandPS = "SandStuds",
            UpdateVisitsPS = "Visits",
            UpdateLikesPS = "Likes",
            UpdateCcuGain = "CcuGain",
        }
        for remoteName, rateKey in pairs(rateMap) do
            local rem = events:FindFirstChild(remoteName)
            if rem and rem:IsA("RemoteEvent") then
                trackConn(rem.OnClientEvent:Connect(function(val)
                    if type(val) == "number" then
                        State.Rates[rateKey] = val
                    end
                end))
            end
        end

        for _, def in ipairs(RESET_LAYER_DEFS) do
            local confirmation = events:FindFirstChild("Trigger" .. def.id)
            if confirmation and confirmation:IsA("RemoteEvent") then
                trackConn(confirmation.OnClientEvent:Connect(function()
                    ResetLayerController:ConfirmLayer(def.id)
                end))
            end
        end

        local resetAttemptClear = {
            TriggerUpdate = "Million:",
            TriggerCcuify = "Million:",
            TriggerNewGame = "Million:",
            TriggerZombie = "Halloween:",
            TriggerGhost = "Halloween:",
            TriggerHalloweenLoop = "Halloween:",
        }
        for remoteName, prefix in pairs(resetAttemptClear) do
            local rem = events:FindFirstChild(remoteName)
            if rem and rem:IsA("RemoteEvent") then
                trackConn(rem.OnClientEvent:Connect(function()
                    clearBranchNodeAttempts(prefix)
                end))
            end
        end
    end

    for _, def in ipairs(TREE_DEFS) do
        local branch = TREE_BRANCH[def.id]
        local ownedFolder = LocalPlayer and LocalPlayer:FindFirstChild(def.ownedFolder)
        if ownedFolder then
            trackConn(ownedFolder.ChildAdded:Connect(function(child)
                local now = os.clock()
                State.LastUpgradeBoughtAt = now
                if branch then
                    State.LastUpgradeBoughtAtByBranch[branch] = now
                end
                State.SessionBuys += 1
                State.NodeAttempts[def.id .. ":" .. child.Name] = nil
            end))
        end
        if events then
            local boughtEvent = events:FindFirstChild(def.boughtEvent)
            if boughtEvent and boughtEvent:IsA("RemoteEvent") then
                trackConn(boughtEvent.OnClientEvent:Connect(function(btnName)
                    if type(btnName) == "string" then
                        local now = os.clock()
                        State.LastUpgradeBoughtAt = now
                        if branch then
                            State.LastUpgradeBoughtAtByBranch[branch] = now
                        end
                        State.NodeAttempts[def.id .. ":" .. btnName] = nil
                    end
                end))
            end
        end
    end
end

local function startEngineLoops()
    task.spawn(function()
        local mySerial = State.RunSerial
        while State.Running and State.RunSerial == mySerial do
            local resetOk, resetResult = pcall(function()
                return ResetLayerController:Step()
            end)
            if not resetOk and ResetLayerController.LastError ~= tostring(resetResult) then
                logActivity("Reset controller error: " .. tostring(resetResult))
            end
            ResetLayerController.LastError = not resetOk and tostring(resetResult) or nil
            local resettingBranches = resetOk and resetResult or nil
            if Config.AutoBuyEnabled or Config.AutoBuyUselessTree then
                pcall(function()
                    UpgradeAutobuyer:Step(false, false, resettingBranches)
                end)
            end
            pcall(function()
                EventsController:StepTrees(resettingBranches)
            end)
            pcall(function()
                StudsController:Step()
            end)
            pcall(function()
                EventsController:StepResets()
            end)
            pcall(function()
                ExtrasController:Step(GameState:GetSnapshot())
            end)
            local waitTime = math.clamp(tonumber(Config.ScanInterval) or 0.15, 0, 2.0)
            task.wait(waitTime)
        end
    end)

    task.spawn(function()
        local mySerial = State.RunSerial
        while State.Running and State.RunSerial == mySerial do
            if Config.AutoStudClick then
                pcall(function()
                    StudsController:StepClick()
                end)
            end
            task.wait(0.05)
        end
    end)
end

--// =========================================================================
--// 11. WINDUI DASHBOARD
--// =========================================================================

local function buildUI()
    local okLoad, WindUI = pcall(function()
        return loadstring(game:HttpGet("https://github.com/Footagesus/WindUI/releases/latest/download/main.lua"))()
    end)
    if not okLoad or type(WindUI) ~= "table" then
        warn("[VibezUpgradeAutobuyer] Failed to load WindUI: " .. tostring(WindUI))
        return nil
    end

    local Window = WindUI:CreateWindow({
        Title = "Vibez's Upgrade Tree",
        Icon = "sparkles",
        Author = "by olliE",
        Folder = "VibezUpgradeAutobuyerUI",
        Size = UDim2.fromOffset(620, 480),
        Transparent = true,
        Theme = "Dark",
        ToggleKey = Enum.KeyCode.RightShift,
        OpenButton = {
            Title = "Vibez's Upgrade Tree",
            Icon = "sparkles",
            Enabled = true,
            Draggable = true,
            OnlyMobile = false,
        },
    })
    State.Window = Window
    if type(Window.EditOpenButton) == "function" then
        pcall(Window.EditOpenButton, Window, {
            Title = "Vibez's Upgrade Tree",
            Icon = "sparkles",
            Enabled = true,
            Draggable = true,
            OnlyMobile = false,
        })
    end
    if type(Window.SetToggleKey) == "function" then
        pcall(Window.SetToggleKey, Window, Enum.KeyCode.RightShift)
    end

    local function registerToggle(tab, opts, getter, setter)
        local t = tab:Toggle({
            Title = opts.Title,
            Desc = opts.Desc,
            Value = getter(),
            Callback = function(v)
                if State.ApplyingConfig or not State.UIReady then
                    return
                end
                setter(v == true)
            end,
        })
        table.insert(ConfigManager.WidgetRefreshers, function()
            if t and type(t.Set) == "function" then
                t:Set(getter())
            end
        end)
        return t
    end

    local function registerSlider(tab, opts, getter, setter)
        local s = tab:Slider({
            Title = opts.Title,
            Desc = opts.Desc,
            Step = opts.Step,
            Value = { Min = opts.Min, Max = opts.Max, Default = getter() },
            Callback = function(v)
                if State.ApplyingConfig or not State.UIReady then
                    return
                end
                local num = tonumber(v)
                if num then
                    setter(num)
                end
            end,
        })
        table.insert(ConfigManager.WidgetRefreshers, function()
            if s and type(s.Set) == "function" then
                s:Set(getter())
            end
        end)
        return s
    end

    local function registerDropdown(tab, opts, getter, setter)
        local d = tab:Dropdown({
            Title = opts.Title,
            Desc = opts.Desc,
            Values = opts.Values,
            Value = getter(),
            Multi = opts.Multi == true,
            AllowNone = opts.AllowNone == true,
            Callback = function(v)
                if State.ApplyingConfig or not State.UIReady then
                    return
                end
                setter(v)
            end,
        })
        table.insert(ConfigManager.WidgetRefreshers, function()
            if d and type(d.Select) == "function" then
                d:Select(getter())
            end
        end)
        return d
    end

    --// Tab 1: Autobuyer
    local TabAuto = Window:Tab({ Title = "Autobuyer", Icon = "shopping-cart" })
    TabAuto:Section({ Title = "Core Controls" })

    registerToggle(TabAuto, {
        Title = "Enable Upgrade Autobuyer",
        Desc = "Automatically buys unlocked & affordable upgrades across selected trees. Useless trees are controlled in Optional.",
    }, function() return Config.AutoBuyEnabled end, function(v)
        Config.AutoBuyEnabled = v
        logActivity(v and "Autobuyer ENABLED" or "Autobuyer DISABLED")
    end)

    TabAuto:Button({
        Title = "Buy Once (Single Pass)",
        Desc = "Runs one immediate evaluation and purchase pass without toggling Auto-Buy.",
        Callback = function()
            local count = UpgradeAutobuyer:BuyOnce()
            WindUI:Notify({ Title = "Buy Once", Content = "Fired " .. tostring(count) .. " upgrade(s).", Duration = 2.5 })
        end,
    })

    TabAuto:Button({
        Title = "Clear Pending / Backoff",
        Desc = "Resets retry backoff timers for all buttons and reset layers.",
        Callback = function()
            UpgradeAutobuyer:ClearBackoff()
            ResetLayerController:ClearLayerBackoff()
        end,
    })

    TabAuto:Section({ Title = "Policy & Speed" })

    registerDropdown(TabAuto, {
        Title = "Purchase Strategy",
        Desc = "Order in which eligible upgrades are bought.",
        Values = { "Cheapest", "Most Expensive", "Tree Order", "Nearest" },
    }, function() return Config.Strategy end, function(v)
        if type(v) == "string" then
            Config.Strategy = v
        end
    end)

    local mainTreeOrder = {}
    for _, id in ipairs(TREE_ORDER) do
        if TREE_BRANCH[id] ~= "Useless" then
            table.insert(mainTreeOrder, id)
        end
    end
    registerDropdown(TabAuto, {
        Title = "Enabled Upgrade Trees",
        Desc = "Select which upgrade trees the autobuyer can purchase from.",
        Values = mainTreeOrder,
        Multi = true,
        AllowNone = true,
    }, function()
        local selected = {}
        for _, id in ipairs(mainTreeOrder) do
            if Config.EnabledTrees[id] then
                table.insert(selected, id)
            end
        end
        return selected
    end, function(v)
        local newMap = SafeUtils.shallowCopy(Config.EnabledTrees)
        for _, id in ipairs(mainTreeOrder) do
            newMap[id] = false
        end
        if type(v) == "table" then
            for k, item in pairs(v) do
                if type(item) == "string" and newMap[item] ~= nil then
                    newMap[item] = true
                elseif type(k) == "string" and item == true and newMap[k] ~= nil then
                    newMap[k] = true
                end
            end
        end
        Config.EnabledTrees = newMap
    end)

    registerSlider(TabAuto, {
        Title = "Scan Interval (s)",
        Desc = "Delay between autobuyer ticks.",
        Step = 0.05,
        Min = 0,
        Max = 2.0,
    }, function() return Config.ScanInterval end, function(v) Config.ScanInterval = v end)

    registerSlider(TabAuto, {
        Title = "Max Buys Per Tick",
        Desc = "Maximum upgrades fired in a single scan.",
        Step = 1,
        Min = 1,
        Max = 25,
    }, function() return Config.MaxBuysPerTick end, function(v) Config.MaxBuysPerTick = v end)

    registerSlider(TabAuto, {
        Title = "Currency Reserve (%)",
        Desc = "Keep this percentage of each currency unspent (0% = spend freely; free buttons always buy).",
        Step = 5,
        Min = 0,
        Max = 95,
    }, function() return Config.CurrencyReservePct end, function(v) Config.CurrencyReservePct = v end)

    TabAuto:Section({ Title = "Range & Auto-TP" })

    registerToggle(TabAuto, {
        Title = "Allow Remote Click",
        Desc = "Fire ClickDetectors from any distance without teleporting.",
    }, function() return Config.AllowRemoteClick end, function(v) Config.AllowRemoteClick = v end)

    registerSlider(TabAuto, {
        Title = "Click Range (studs)",
        Desc = "Distance threshold when Allow Remote Click is off.",
        Step = 5,
        Min = 20,
        Max = 250,
    }, function() return Config.ClickRange end, function(v) Config.ClickRange = v end)

    registerToggle(TabAuto, {
        Title = "Auto-TP to Far Upgrades",
        Desc = "Teleports to 1 far upgrade per tick when Allow Remote Click is off.",
    }, function() return Config.AutoTP end, function(v) Config.AutoTP = v end)

    registerSlider(TabAuto, {
        Title = "TP Settle Delay (s)",
        Desc = "Wait after teleporting before firing ClickDetector.",
        Step = 0.01,
        Min = 0,
        Max = 0.50,
    }, function() return Config.ApproachSettleDelay end, function(v) Config.ApproachSettleDelay = v end)

    registerToggle(TabAuto, {
        Title = "Return to Origin After TP",
        Desc = "Returns character to starting position once far queue empties.",
    }, function() return Config.ReturnToOrigin end, function(v) Config.ReturnToOrigin = v end)

    --// Optional: Useless Tree
    local TabOptional = Window:Tab({ Title = "Optional", Icon = "list-plus" })
    TabOptional:Section({ Title = "Useless Tree Upgrade Buyer" })
    TabOptional:Paragraph({
        Title = "Optional Automation",
        Desc = "Runs independently of the main autobuyer. Shares its strategy, scan interval, buy limit, reserve, and range / Auto-TP settings. Useless Rebirth resets are in Reset Layers.",
    })

    registerToggle(TabOptional, {
        Title = "Enable Useless Tree Autobuyer",
        Desc = "Automatically buys unlocked, affordable upgrades in the selected Useless trees. Off by default.",
    }, function() return Config.AutoBuyUselessTree end, function(v)
        Config.AutoBuyUselessTree = v
        logActivity(v and "Useless tree autobuyer ENABLED" or "Useless tree autobuyer DISABLED")
    end)

    registerToggle(TabOptional, {
        Title = "Buy Extra / Useless Upgrades",
        Desc = "Includes the Points unlock path to the Useless Zone and the Useless Points upgrades.",
    }, function() return Config.EnabledTrees.Extra end, function(v) Config.EnabledTrees.Extra = v end)

    registerToggle(TabOptional, {
        Title = "Buy Useless Rebirth Upgrades",
        Desc = "Buys upgrades with Useless Rebirth Points once the island is unlocked; excludes the reset button.",
    }, function() return Config.EnabledTrees.UselessRebirth end, function(v) Config.EnabledTrees.UselessRebirth = v end)

    TabOptional:Button({
        Title = "Buy Useless Tree Once",
        Desc = "Runs one purchase pass for the selected Useless trees without enabling automation.",
        Callback = function()
            local count = UpgradeAutobuyer:BuyUselessOnce()
            WindUI:Notify({ Title = "Useless Tree", Content = "Fired " .. tostring(count) .. " upgrade(s).", Duration = 2.5 })
        end,
    })

    --// Tab 2: Reset Layers
    local TabReset = Window:Tab({ Title = "Reset Layers", Icon = "refresh-cw" })
    TabReset:Section({ Title = "Countdown Timer (From Latest Upgrade Bought)" })

    local resetStatusPara = TabReset:Paragraph({
        Title = "Reset Status & Wait Reasons",
        Desc = "Initializing...",
    })

    registerToggle(TabReset, {
        Title = "Enable Countdown Timer",
        Desc = "Waits X seconds after the latest upgrade purchase before triggering enabled reset layers.",
    }, function() return Config.ResetTimerEnabled end, function(v) Config.ResetTimerEnabled = v end)

    registerSlider(TabReset, {
        Title = "Countdown Seconds",
        Desc = "Seconds after latest upgrade bought before resetting.",
        Step = 1,
        Min = 0,
        Max = 300,
    }, function() return Config.ResetCountdownSeconds end, function(v) Config.ResetCountdownSeconds = v end)

    registerToggle(TabReset, {
        Title = "Require Buy Since Last Reset",
        Desc = "Only trigger a reset if at least 1 upgrade was bought since the last reset.",
    }, function() return Config.ResetRequireBuySinceReset end, function(v) Config.ResetRequireBuySinceReset = v end)

    registerToggle(TabReset, {
        Title = "Wait Until No Upgrades Eligible",
        Desc = "Pause auto-reset while enabled upgrade trees still have affordable upgrades.",
    }, function() return Config.ResetWaitUntilNoUpgrades end, function(v) Config.ResetWaitUntilNoUpgrades = v end)

    TabReset:Section({ Title = "Smart Reset ROI & Branch Gates" })

    registerToggle(TabReset, {
        Title = "Enable Smart Reset ROI Gate",
        Desc = "Holds Rebirth/Sacrifice/Ascension/UselessRebirth until pending gain >= multiplier x current stat.",
    }, function() return Config.ResetSmartRoiEnabled end, function(v) Config.ResetSmartRoiEnabled = v end)

    registerSlider(TabReset, {
        Title = "Min Pending Gain Multiplier (x Current)",
        Desc = "Required pending gain ratio (e.g. 1.0 = double current, 0 = >0 gain only).",
        Step = 0.1,
        Min = 0,
        Max = 10,
    }, function() return Config.ResetMinGainMultiplier end, function(v) Config.ResetMinGainMultiplier = v end)

    local resetBranchOrder = { "Main", "Useless", "Halloween" }
    registerDropdown(TabReset, {
        Title = "Wait for Upgrades: Branches",
        Desc = "Branches that pause auto-reset while affordable upgrades remain.",
        Values = resetBranchOrder,
        Multi = true,
        AllowNone = true,
    }, function()
        local selected = {}
        for _, branch in ipairs(resetBranchOrder) do
            if type(Config.ResetWaitByBranch) ~= "table" or Config.ResetWaitByBranch[branch] ~= false then
                table.insert(selected, branch)
            end
        end
        return selected
    end, function(val)
        local newMap = { Main = false, Useless = false, Halloween = false }
        if type(val) == "table" then
            for k, v in pairs(val) do
                if type(k) == "string" and newMap[k] ~= nil and v == true then
                    newMap[k] = true
                elseif type(v) == "string" and newMap[v] ~= nil then
                    newMap[v] = true
                end
            end
        end
        Config.ResetWaitByBranch = newMap
        Config.HalloweenWaitUntilNoUpgrades = (newMap.Halloween == true)
        ConfigManager:RefreshAllWidgets()
    end)

    TabReset:Section({ Title = "Auto Reset Layers (Separate Cooldowns, All Off by Default)" })

    for _, def in ipairs(RESET_LAYER_DEFS) do
        registerToggle(TabReset, {
            Title = def.label,
            Desc = "Automatically trigger " .. def.id .. " when requirements, timer & cooldown are met.",
        }, function() return Config.ResetLayers[def.id] == true end, function(v)
            Config.ResetLayers[def.id] = v
            ResetLayerController.LayerAttempts[def.id] = nil
            if def.id == "Zombie" or def.id == "Ghost" or def.id == "HalloweenLoop" then
                ConfigManager:RefreshAllWidgets()
            end
        end)

        registerSlider(TabReset, {
            Title = def.id .. " Cooldown (s)",
            Desc = "Minimum seconds between consecutive " .. def.id .. " triggers.",
            Step = 0.5,
            Min = 0,
            Max = 300,
        }, function()
            return ResetLayerController:GetLayerCooldown(def.id)
        end, function(v)
            Config.ResetLayerCooldowns[def.id] = v
            if def.id == "Zombie" or def.id == "Ghost" or def.id == "HalloweenLoop" then
                ConfigManager:RefreshAllWidgets()
            end
        end)

        TabReset:Button({
            Title = "Trigger " .. def.id .. " Now",
            Desc = "Manually fire " .. def.id .. " once.",
            Callback = function()
                local ok = ResetLayerController:FireLayer(def.id)
                WindUI:Notify({
                    Title = "Reset Layer",
                    Content = ok and ("Triggered " .. def.id) or (def.id .. " unavailable / not streamed"),
                    Duration = 2.5,
                })
            end,
        })
    end

    --// Tab 2B: Studs Automation
    local TabStuds = Window:Tab({ Title = "Studs", Icon = "box" })
    local studsStatusPara = TabStuds:Paragraph({
        Title = "Studs Status",
        Desc = "Loading...",
    })

    TabStuds:Section({ Title = "Stud Clicker" })

    registerToggle(TabStuds, {
        Title = "Auto Click Stud",
        Desc = "Fires StudClick respecting StudCooldown + Extra Delay.",
    }, function() return Config.AutoStudClick end, function(v)
        Config.AutoStudClick = v
        logActivity(v and "Auto Stud Click ENABLED" or "Auto Stud Click DISABLED")
    end)

    registerSlider(TabStuds, {
        Title = "Click Extra Delay (s)",
        Desc = "Safety buffer added on top of StudCooldown.",
        Step = 0.01,
        Min = 0,
        Max = 0.50,
    }, function() return Config.StudClickExtraDelay end, function(v) Config.StudClickExtraDelay = v end)

    TabStuds:Button({
        Title = "Click Stud Once",
        Callback = function()
            local ok, msg = StudsController:ClickOnce()
            WindUI:Notify({ Title = "Stud Click", Content = tostring(msg), Duration = 2 })
        end,
    })

    TabStuds:Button({
        Title = "Teleport to Studs Zone",
        Callback = function()
            MiscController:TeleportToZone("Studs")
        end,
    })

    TabStuds:Section({ Title = "Stud Board Upgrades" })

    registerToggle(TabStuds, {
        Title = "Auto Buy Stud Upgrades",
        Desc = "Automatically buys StudGain, StudMultiplier, and StudCooldown.",
    }, function() return Config.AutoStudUpgrades end, function(v) Config.AutoStudUpgrades = v end)

    registerToggle(TabStuds, {
        Title = "Use Buy Max",
        Desc = "Passes max=true to StudUpgrade when buying board upgrades.",
    }, function() return Config.StudUpgradeBuyMax end, function(v) Config.StudUpgradeBuyMax = v end)

    registerDropdown(TabStuds, {
        Title = "Upgrade Priority",
        Desc = "Order in which Stud board upgrades are purchased.",
        Values = { "Cooldown > Mult > Gain", "Cheapest", "Mult > Gain > Cooldown", "Gain > Mult > Cooldown" },
    }, function() return Config.StudUpgradePriority end, function(v)
        if type(v) == "string" then
            Config.StudUpgradePriority = v
        end
    end)

    local studUpgradeOrder = { "StudGain", "StudMultiplier", "StudCooldown" }
    registerDropdown(TabStuds, {
        Title = "Enabled Board Upgrades",
        Desc = "Select which Stud board upgrades Auto Buy can purchase.",
        Values = studUpgradeOrder,
        Multi = true,
        AllowNone = true,
    }, function()
        local selected = {}
        for _, id in ipairs(studUpgradeOrder) do
            if Config.EnabledStudUpgrades[id] ~= false then
                table.insert(selected, id)
            end
        end
        return selected
    end, function(v)
        local newMap = { StudGain = false, StudMultiplier = false, StudCooldown = false }
        if type(v) == "table" then
            for k, item in pairs(v) do
                if type(item) == "string" and newMap[item] ~= nil then
                    newMap[item] = true
                elseif type(k) == "string" and item == true and newMap[k] ~= nil then
                    newMap[k] = true
                end
            end
        end
        Config.EnabledStudUpgrades = newMap
    end)

    registerSlider(TabStuds, {
        Title = "Hold Upgrades Near Studify (%)",
        Desc = "Pause board upgrades once Studs reach this % of next Studify cost (0 = never hold).",
        Step = 5,
        Min = 0,
        Max = 100,
    }, function() return Config.StudifySaveThresholdPct end, function(v) Config.StudifySaveThresholdPct = v end)

    TabStuds:Button({
        Title = "Buy Stud Upgrades Once",
        Callback = function()
            local ok, msg = StudsController:BuyBoardUpgradesOnce(true)
            WindUI:Notify({ Title = "Stud Upgrades", Content = tostring(msg), Duration = 2.5 })
        end,
    })

    TabStuds:Section({ Title = "Desert & Cactus Trees" })

    registerToggle(TabStuds, {
        Title = "Auto Buy Desert & Cactus Trees",
        Desc = "Standalone Desert/Cactus autobuyer when main Upgrade Autobuyer is off.",
    }, function() return Config.AutoBuyStudTrees end, function(v) Config.AutoBuyStudTrees = v end)

    TabStuds:Button({
        Title = "Buy Desert & Cactus Once",
        Callback = function()
            local count = StudsController:BuyStudTreesOnce()
            WindUI:Notify({ Title = "Stud Trees", Content = "Fired " .. tostring(count) .. " button(s).", Duration = 2.5 })
        end,
    })

    TabStuds:Section({ Title = "Studs Resets (Separate Cooldowns, All Off by Default)" })

    registerToggle(TabStuds, {
        Title = "Auto Studify",
        Desc = "Triggers StudifyRequest when Studs meet the next Studify tier cost.",
    }, function() return Config.AutoStudify end, function(v) Config.AutoStudify = v end)

    registerSlider(TabStuds, {
        Title = "Studify Cooldown (s)",
        Desc = "Minimum seconds between Studify triggers.",
        Step = 0.5,
        Min = 0.5,
        Max = 300,
    }, function() return StudsController:GetResetCooldown("Studify") end, function(v)
        Config.StudResetCooldowns.Studify = v
    end)

    registerToggle(TabStuds, {
        Title = "Studify: Wait for Affordable Desert Buttons",
        Desc = "Delays Auto Studify while affordable Desert buttons remain.",
    }, function() return Config.StudifyWaitForDesert end, function(v) Config.StudifyWaitForDesert = v end)

    TabStuds:Button({
        Title = "Trigger Studify Now",
        Callback = function()
            local ok, msg = StudsController:TriggerStudify(false)
            WindUI:Notify({ Title = "Studify", Content = tostring(msg), Duration = 2.5 })
        end,
    })

    registerToggle(TabStuds, {
        Title = "Auto Cactus Reset",
        Desc = "Clicks CactusButton when Snowstorm >= 1, Studify >= 7, and SandStuds >= 100M.",
    }, function() return Config.AutoCactusReset end, function(v) Config.AutoCactusReset = v end)

    registerSlider(TabStuds, {
        Title = "Cactus Reset Cooldown (s)",
        Desc = "Minimum seconds between Cactus reset triggers.",
        Step = 0.5,
        Min = 0.5,
        Max = 300,
    }, function() return StudsController:GetResetCooldown("Cactus") end, function(v)
        Config.StudResetCooldowns.Cactus = v
    end)

    registerToggle(TabStuds, {
        Title = "Cactus: Wait for Affordable Desert Buttons",
        Desc = "Delays Auto Cactus Reset while affordable Desert buttons remain.",
    }, function() return Config.CactusWaitForDesert end, function(v) Config.CactusWaitForDesert = v end)

    TabStuds:Button({
        Title = "Trigger Cactus Reset Now",
        Callback = function()
            local ok, msg = StudsController:TriggerCactus(false)
            WindUI:Notify({ Title = "Cactus Reset", Content = tostring(msg), Duration = 2.5 })
        end,
    })

    registerToggle(TabStuds, {
        Title = "Auto Snowstorm",
        Desc = "Triggers SnowstormRequest once Studify >= 10.",
    }, function() return Config.AutoSnowstorm end, function(v) Config.AutoSnowstorm = v end)

    registerSlider(TabStuds, {
        Title = "Snowstorm Cooldown (s)",
        Desc = "Minimum seconds between Snowstorm triggers.",
        Step = 0.5,
        Min = 0.5,
        Max = 300,
    }, function() return StudsController:GetResetCooldown("Snowstorm") end, function(v)
        Config.StudResetCooldowns.Snowstorm = v
    end)

    TabStuds:Button({
        Title = "Trigger Snowstorm Now",
        Callback = function()
            local ok, msg = StudsController:TriggerSnowstorm(false)
            WindUI:Notify({ Title = "Snowstorm", Content = tostring(msg), Duration = 2.5 })
        end,
    })

    registerToggle(TabStuds, {
        Title = "Auto Singularity (Full Main + Studs Reset)",
        Desc = "WARNING: Wipes Main + Studs stats/folders when Cactus Button8 is owned!",
    }, function() return Config.AutoSingularity end, function(v) Config.AutoSingularity = v end)

    registerSlider(TabStuds, {
        Title = "Singularity Cooldown (s)",
        Desc = "Minimum seconds between Singularity triggers.",
        Step = 0.5,
        Min = 0.5,
        Max = 300,
    }, function() return StudsController:GetResetCooldown("Singularity") end, function(v)
        Config.StudResetCooldowns.Singularity = v
    end)

    TabStuds:Button({
        Title = "Trigger Singularity Now",
        Desc = "Requires Cactus Button8 (resets Main + Studs).",
        Callback = function()
            local ok, msg = StudsController:TriggerSingularity(false)
            WindUI:Notify({ Title = "Singularity", Content = tostring(msg), Duration = 3 })
        end,
    })

    --// Tab 2C: Events (1M Event & Halloween Event)
    local TabEvents = Window:Tab({ Title = "Events", Icon = "gift" })
    local millionStatusPara = TabEvents:Paragraph({ Title = "1M Event Status", Desc = "Loading..." })

    TabEvents:Section({ Title = "1M Visits Event" })

    TabEvents:Button({
        Title = "Teleport to 1M Event Zone",
        Callback = function()
            MiscController:TeleportToZone("1M Event")
        end,
    })

    registerToggle(TabEvents, {
        Title = "Auto Buy 1M Event Upgrades",
        Desc = "Standalone 1M Event autobuyer (Visits, Likes, CCU) when main Upgrade Autobuyer is off.",
    }, function() return Config.AutoBuyMillionTree end, function(v)
        Config.AutoBuyMillionTree = v
        logActivity(v and "1M Event Autobuyer ENABLED" or "1M Event Autobuyer DISABLED")
    end)

    local millionSubtreeOrder = { "Visits", "Likes", "Ccu" }
    registerDropdown(TabEvents, {
        Title = "Enabled 1M Subtrees",
        Desc = "Select which 1M Event subtrees can be purchased.",
        Values = millionSubtreeOrder,
        Multi = true,
        AllowNone = true,
    }, function()
        local selected = {}
        for _, id in ipairs(millionSubtreeOrder) do
            if Config.EnabledMillionSubtrees[id] ~= false then
                table.insert(selected, id)
            end
        end
        return selected
    end, function(v)
        local newMap = { Visits = false, Likes = false, Ccu = false }
        if type(v) == "table" then
            for k, item in pairs(v) do
                if type(item) == "string" and newMap[item] ~= nil then
                    newMap[item] = true
                elseif type(k) == "string" and item == true and newMap[k] ~= nil then
                    newMap[k] = true
                end
            end
        end
        Config.EnabledMillionSubtrees = newMap
    end)

    TabEvents:Button({
        Title = "Buy 1M Event Upgrades Once",
        Callback = function()
            local count = EventsController:BuyEventTreeOnce("Million")
            WindUI:Notify({ Title = "1M Event", Content = "Fired " .. tostring(count) .. " upgrade(s).", Duration = 2.5 })
        end,
    })

    TabEvents:Section({ Title = "1M Event RLs (Separate Cooldowns)" })

    registerToggle(TabEvents, {
        Title = "1M RLs: Wait Until No Upgrades Available",
        Desc = "Master gate: pauses 1M Event RLs while affordable 1M upgrades remain or are settling.",
    }, function() return Config.MillionWaitUntilNoUpgrades end, function(v) Config.MillionWaitUntilNoUpgrades = v end)

    registerToggle(TabEvents, {
        Title = "Auto Update (0 -> 10)",
        Desc = "Triggers UpdateRequest when Visits meet the next Update cost.",
    }, function() return Config.AutoMillionUpdate end, function(v) Config.AutoMillionUpdate = v end)

    registerSlider(TabEvents, {
        Title = "Update Cooldown (s)",
        Desc = "Minimum seconds between Update triggers.",
        Step = 0.5,
        Min = 0,
        Max = 300,
    }, function() return EventsController:GetResetCooldown("Update") end, function(v)
        Config.EventResetCooldowns.Update = v
    end)

    registerToggle(TabEvents, {
        Title = "Update: Wait Until No Upgrades Available",
        Desc = "Delays Auto Update while affordable 1M upgrades remain or are settling.",
    }, function() return Config.MillionRlWaitNoUpgrades.Update ~= false end, function(v) Config.MillionRlWaitNoUpgrades.Update = v end)

    TabEvents:Button({
        Title = "Trigger Update Now",
        Callback = function()
            local ok, msg = EventsController:TriggerUpdate(false)
            WindUI:Notify({ Title = "1M Update", Content = tostring(msg), Duration = 2.5 })
        end,
    })

    registerToggle(TabEvents, {
        Title = "Auto CCU-Ify",
        Desc = "Clicks CcuifyButton when Update 10 is reached and CCU gain meets threshold.",
    }, function() return Config.AutoCcuify end, function(v) Config.AutoCcuify = v end)

    registerSlider(TabEvents, {
        Title = "CCU-Ify Cooldown (s)",
        Desc = "Minimum seconds between CCU-Ify triggers.",
        Step = 0.5,
        Min = 0,
        Max = 300,
    }, function() return EventsController:GetResetCooldown("Ccuify") end, function(v)
        Config.EventResetCooldowns.Ccuify = v
    end)

    registerSlider(TabEvents, {
        Title = "CCU-Ify Minimum Gain (CCU)",
        Desc = "Wait until pending +CCU reaches this amount (0 = trigger as soon as eligible).",
        Step = 0.5,
        Min = 0,
        Max = 500,
    }, function() return Config.MinCcuifyGain end, function(v) Config.MinCcuifyGain = v end)

    registerToggle(TabEvents, {
        Title = "CCU-Ify: Wait Until No Upgrades Available",
        Desc = "Delays Auto CCU-Ify while affordable 1M upgrades remain or are settling.",
    }, function() return Config.MillionRlWaitNoUpgrades.Ccuify ~= false end, function(v) Config.MillionRlWaitNoUpgrades.Ccuify = v end)

    TabEvents:Button({
        Title = "Trigger CCU-Ify Now",
        Callback = function()
            local ok, msg = EventsController:TriggerCcuify(false)
            WindUI:Notify({ Title = "CCU-Ify", Content = tostring(msg), Duration = 2.5 })
        end,
    })

    registerToggle(TabEvents, {
        Title = "Auto New Game Loop",
        Desc = "Triggers NewGameRequest when CCU Button26c is owned.",
    }, function() return Config.AutoNewGame end, function(v) Config.AutoNewGame = v end)

    registerSlider(TabEvents, {
        Title = "New Game Cooldown (s)",
        Desc = "Minimum seconds between New Game Loop triggers.",
        Step = 0.5,
        Min = 0,
        Max = 300,
    }, function() return EventsController:GetResetCooldown("NewGame") end, function(v)
        Config.EventResetCooldowns.NewGame = v
    end)

    registerToggle(TabEvents, {
        Title = "New Game: Wait Until No Upgrades Available",
        Desc = "Delays Auto New Game Loop while affordable 1M upgrades remain or are settling.",
    }, function() return Config.MillionRlWaitNoUpgrades.NewGame ~= false end, function(v) Config.MillionRlWaitNoUpgrades.NewGame = v end)

    TabEvents:Button({
        Title = "Trigger New Game Now",
        Callback = function()
            local ok, msg = EventsController:TriggerNewGame(false)
            WindUI:Notify({ Title = "New Game", Content = tostring(msg), Duration = 2.5 })
        end,
    })

    local halloweenStatusPara = TabEvents:Paragraph({ Title = "Halloween Event Status", Desc = "Loading..." })
    TabEvents:Section({ Title = "Halloween Event" })

    TabEvents:Button({
        Title = "Teleport to Halloween Zone",
        Callback = function()
            MiscController:TeleportToZone("Halloween")
        end,
    })

    registerToggle(TabEvents, {
        Title = "Auto Buy Halloween Upgrades",
        Desc = "Standalone Halloween autobuyer (Pumpkins, Zombies, Ghosts) when main Autobuyer is off.",
    }, function() return Config.AutoBuyHalloweenTree end, function(v)
        Config.AutoBuyHalloweenTree = v
        logActivity(v and "Halloween Autobuyer ENABLED" or "Halloween Autobuyer DISABLED")
    end)

    local halloweenSubtreeOrder = { "Pumpkins", "Zombies", "Ghosts" }
    registerDropdown(TabEvents, {
        Title = "Enabled Halloween Subtrees",
        Desc = "Select which Halloween subtrees can be purchased.",
        Values = halloweenSubtreeOrder,
        Multi = true,
        AllowNone = true,
    }, function()
        local selected = {}
        for _, id in ipairs(halloweenSubtreeOrder) do
            if Config.EnabledHalloweenSubtrees[id] ~= false then
                table.insert(selected, id)
            end
        end
        return selected
    end, function(v)
        local newMap = { Pumpkins = false, Zombies = false, Ghosts = false }
        if type(v) == "table" then
            for k, item in pairs(v) do
                if type(item) == "string" and newMap[item] ~= nil then
                    newMap[item] = true
                elseif type(k) == "string" and item == true and newMap[k] ~= nil then
                    newMap[k] = true
                end
            end
        end
        Config.EnabledHalloweenSubtrees = newMap
    end)

    TabEvents:Button({
        Title = "Buy Halloween Upgrades Once",
        Callback = function()
            local count = EventsController:BuyEventTreeOnce("Halloween")
            WindUI:Notify({ Title = "Halloween", Content = "Fired " .. tostring(count) .. " upgrade(s).", Duration = 2.5 })
        end,
    })

    TabEvents:Section({ Title = "Halloween Event RLs (Synced & Separate Cooldowns)" })

    registerToggle(TabEvents, {
        Title = "Halloween RLs: Wait Until No Upgrades Available",
        Desc = "Master gate: pauses Halloween RLs while affordable Halloween upgrades remain or are settling.",
    }, function() return Config.HalloweenWaitUntilNoUpgrades end, function(v)
        Config.HalloweenWaitUntilNoUpgrades = v
        if type(Config.ResetWaitByBranch) == "table" then
            Config.ResetWaitByBranch.Halloween = v
        end
        ConfigManager:RefreshAllWidgets()
    end)

    registerToggle(TabEvents, {
        Title = "Halloween: Bypass Global Countdown Timer",
        Desc = "Ignore Reset Countdown Seconds and Require Buy for Zombie, Ghost, and HalloweenLoop.",
    }, function() return Config.HalloweenBypassGlobalTimer end, function(v) Config.HalloweenBypassGlobalTimer = v end)

    local halloweenResetDefs = {
        { id = "Zombie", label = "Auto Zombify" },
        { id = "Ghost", label = "Auto Ghost" },
        { id = "HalloweenLoop", label = "Auto Halloween Loop" },
    }
    for _, hDef in ipairs(halloweenResetDefs) do
        registerToggle(TabEvents, {
            Title = hDef.label,
            Desc = "Synced with Reset Layers tab; triggers " .. hDef.id .. " on its own cooldown.",
        }, function() return Config.ResetLayers[hDef.id] == true end, function(v)
            Config.ResetLayers[hDef.id] = v
            ResetLayerController.LayerAttempts[hDef.id] = nil
            ConfigManager:RefreshAllWidgets()
        end)

        registerSlider(TabEvents, {
            Title = hDef.id .. " Cooldown (s)",
            Desc = "Minimum seconds between consecutive " .. hDef.id .. " triggers.",
            Step = 0.5,
            Min = 0,
            Max = 300,
        }, function()
            return ResetLayerController:GetLayerCooldown(hDef.id)
        end, function(v)
            Config.ResetLayerCooldowns[hDef.id] = v
            ConfigManager:RefreshAllWidgets()
        end)

        registerToggle(TabEvents, {
            Title = hDef.id .. ": Wait Until No Upgrades Available",
            Desc = "Delays " .. hDef.id .. " while affordable Halloween upgrades remain or are settling.",
        }, function() return Config.HalloweenRlWaitNoUpgrades[hDef.id] ~= false end, function(v)
            Config.HalloweenRlWaitNoUpgrades[hDef.id] = v
        end)

        TabEvents:Button({
            Title = "Trigger " .. hDef.id .. " Now",
            Callback = function()
                local ok = ResetLayerController:FireLayer(hDef.id)
                WindUI:Notify({
                    Title = "Halloween Reset",
                    Content = ok and ("Triggered " .. hDef.id) or (hDef.id .. " unavailable / not streamed"),
                    Duration = 2.5,
                })
            end,
        })
    end

    --// Tab 2D: Extras (Codes, Nametags, Webhooks)
    local TabExtras = Window:Tab({ Title = "Extras", Icon = "award" })
    TabExtras:Section({ Title = "Code Redeemer" })

    local codesStatusPara = TabExtras:Paragraph({ Title = "Codes Status", Desc = "Loading..." })
    local customCodeInput = ""

    registerToggle(TabExtras, {
        Title = "Auto Redeem Codes on Load",
        Desc = "Automatically redeems known and scraped codes when a config loads.",
    }, function() return Config.AutoRedeemCodes end, function(v) Config.AutoRedeemCodes = v end)

    TabExtras:Button({
        Title = "Redeem All Known / Scraped Codes",
        Desc = "Scans UpdateLog/UI and redeems all unredeemed codes.",
        Callback = function()
            task.spawn(function()
                local ok, msg = ExtrasController:RedeemAllCodes()
                WindUI:Notify({ Title = "Codes", Content = tostring(msg), Duration = 3 })
            end)
        end,
    })

    TabExtras:Input({
        Title = "Custom Code",
        Placeholder = "Enter code...",
        Value = "",
        Callback = function(v)
            if type(v) == "string" then
                customCodeInput = v
            end
        end,
    })

    TabExtras:Button({
        Title = "Redeem Custom Code",
        Callback = function()
            task.spawn(function()
                local ok, msg = ExtrasController:RedeemCode(customCodeInput)
                WindUI:Notify({ Title = "Codes", Content = tostring(msg), Duration = 3 })
            end)
        end,
    })

    TabExtras:Section({ Title = "Nametag Manager" })
    local nametagStatusPara = TabExtras:Paragraph({ Title = "Nametag Status", Desc = "Loading..." })
    local selectedNametag = ExtrasController:GetEquippedNametag()
    local nametagDropdown = TabExtras:Dropdown({
        Title = "Unlocked Nametags",
        Values = ExtrasController:GetOwnedNametags(),
        Value = selectedNametag,
        AllowNone = false,
        Callback = function(v)
            if type(v) == "string" and v ~= "" then
                selectedNametag = v
                if Config.AutoEquipNametag then
                    Config.PreferredNametag = v
                end
            end
        end,
    })
    table.insert(ConfigManager.WidgetRefreshers, function()
        if nametagDropdown and type(nametagDropdown.Refresh) == "function" then
            nametagDropdown:Refresh(ExtrasController:GetOwnedNametags())
        end
        local target = (type(Config.PreferredNametag) == "string" and Config.PreferredNametag ~= "")
            and Config.PreferredNametag
            or ExtrasController:GetEquippedNametag()
        selectedNametag = target
        if nametagDropdown and type(nametagDropdown.Select) == "function" then
            nametagDropdown:Select(target)
        end
    end)

    TabExtras:Button({
        Title = "Equip Selected Nametag",
        Callback = function()
            local ok, msg = ExtrasController:EquipNametag(selectedNametag)
            WindUI:Notify({ Title = "Nametags", Content = ok and ("Equipped: " .. tostring(msg)) or tostring(msg), Duration = 2.5 })
        end,
    })

    TabExtras:Button({
        Title = "Refresh Nametags",
        Callback = function()
            local list = ExtrasController:GetOwnedNametags()
            if nametagDropdown and type(nametagDropdown.Refresh) == "function" then
                nametagDropdown:Refresh(list)
            end
            WindUI:Notify({ Title = "Nametags", Content = string.format("Found %d options", #list), Duration = 2 })
        end,
    })

    registerToggle(TabExtras, {
        Title = "Auto Equip Selected Nametag",
        Desc = "Re-equips your selected nametag if it resets.",
    }, function() return Config.AutoEquipNametag end, function(v)
        Config.AutoEquipNametag = v
        if v and type(selectedNametag) == "string" and selectedNametag ~= "" then
            Config.PreferredNametag = selectedNametag
        end
    end)

    TabExtras:Section({ Title = "Discord Webhook Milestones" })
    local webhookStatusPara = TabExtras:Paragraph({ Title = "Webhook Status", Desc = "Idle" })

    registerToggle(TabExtras, {
        Title = "Enable Milestone Webhooks",
        Desc = "Sends anonymous milestone alerts (no username/UserId) to your Discord webhook.",
    }, function() return Config.WebhookEnabled end, function(v) Config.WebhookEnabled = v end)

    local webhookUrlInput = TabExtras:Input({
        Title = "Discord Webhook URL",
        Placeholder = "https://discord.com/api/webhooks/...",
        Value = Config.WebhookUrl,
        Callback = function(v)
            if State.ApplyingConfig or not State.UIReady then
                return
            end
            if type(v) == "string" then
                Config.WebhookUrl = v
            end
        end,
    })
    table.insert(ConfigManager.WidgetRefreshers, function()
        if webhookUrlInput and type(webhookUrlInput.Set) == "function" then
            webhookUrlInput:Set(Config.WebhookUrl or "")
        end
    end)

    registerSlider(TabExtras, {
        Title = "Min Webhook Cooldown (s)",
        Step = 5,
        Min = 5,
        Max = 120,
    }, function() return Config.WebhookMinIntervalSec end, function(v) Config.WebhookMinIntervalSec = v end)

    local milestoneOrder = { "Reboot", "Prestige", "Studify", "Singularity", "Snowstorm", "MillionUpdate", "Ccuify", "NewGame", "HalloweenLoop" }
    registerDropdown(TabExtras, {
        Title = "Tracked Milestones",
        Values = milestoneOrder,
        Multi = true,
        AllowNone = true,
    }, function()
        local selected = {}
        for _, key in ipairs(milestoneOrder) do
            if type(Config.WebhookMilestones) ~= "table" or Config.WebhookMilestones[key] ~= false then
                table.insert(selected, key)
            end
        end
        return selected
    end, function(val)
        local newMap = {}
        for _, key in ipairs(milestoneOrder) do
            newMap[key] = false
        end
        if type(val) == "table" then
            for k, v in pairs(val) do
                if type(k) == "string" and newMap[k] ~= nil and v == true then
                    newMap[k] = true
                elseif type(v) == "string" and newMap[v] ~= nil then
                    newMap[v] = true
                end
            end
        end
        Config.WebhookMilestones = newMap
    end)

    TabExtras:Button({
        Title = "Send Test Webhook",
        Callback = function()
            task.spawn(function()
                local ok, msg = ExtrasController:SendWebhook("Test Notification", "Webhook connection verified from Vibez's Upgrade Tree.", 0x5865F2)
                WindUI:Notify({ Title = "Webhook", Content = ok and "Test webhook sent!" or tostring(msg), Duration = 3 })
            end)
        end,
    })

    --// Info: Live Milestone Boards
    local TabInfo = Window:Tab({ Title = "Info", Icon = "info" })
    TabInfo:Section({ Title = "Milestone Boards" })
    local milestoneNames = {}
    for _, def in ipairs(MILESTONE_BOARDS) do table.insert(milestoneNames, def.name) end
    local selectedMilestoneBoard = milestoneNames[1]
    local milestoneProgressPara
    local milestoneRewardsPara
    local lastMilestoneRefresh = 0
    local function refreshMilestoneInfo(currencies)
        if not State.Running then return end
        local info = GameState:GetMilestoneInfo(selectedMilestoneBoard, currencies)
        local summary = "Current " .. selectedMilestoneBoard .. ": " .. SafeUtils.formatNumber(info.current)
        local rewards = {}
        local nextThreshold
        for _, entry in ipairs(info.entries) do
            local reached = info.current >= entry.threshold
            if not reached and not nextThreshold then nextThreshold = entry.threshold end
            table.insert(rewards, string.format("%s %s %s\n%s",
                reached and "[Met]" or "[Not met]", selectedMilestoneBoard, SafeUtils.formatNumber(entry.threshold),
                entry.reward ~= "" and entry.reward or "No reward text currently available."))
        end
        if info.available then
            summary = summary .. (nextThreshold and (" | Next milestone: " .. SafeUtils.formatNumber(nextThreshold)) or " | All listed milestones met")
            if #info.notes > 0 then summary = summary .. "\n" .. table.concat(info.notes, "\n") end
            summary = summary .. "\nStatus uses your current count. Refreshes every 2 seconds."
        else
            summary = summary .. "\nThis board is not available yet. It will refresh when the game loads it."
        end
        if milestoneProgressPara and type(milestoneProgressPara.SetDesc) == "function" then
            milestoneProgressPara:SetDesc(summary)
        end
        if milestoneRewardsPara and type(milestoneRewardsPara.SetDesc) == "function" then
            milestoneRewardsPara:SetDesc(#rewards > 0 and table.concat(rewards, "\n\n") or "Waiting for milestone board text...")
        end
        lastMilestoneRefresh = os.clock()
    end
    TabInfo:Dropdown({
        Title = "Milestone Board",
        Desc = "Browse every listed milestone and its rewards, including goals you have not reached.",
        Values = milestoneNames,
        Value = selectedMilestoneBoard,
        Callback = function(value)
            if type(value) == "string" and table.find(milestoneNames, value) then
                selectedMilestoneBoard = value
                pcall(refreshMilestoneInfo)
            end
        end,
    })
    milestoneProgressPara = TabInfo:Paragraph({ Title = "Progress & Requirements", Desc = "Loading..." })
    milestoneRewardsPara = TabInfo:Paragraph({ Title = "Milestones & Rewards", Desc = "Loading..." })
    TabInfo:Button({
        Title = "Refresh Milestones",
        Callback = function() pcall(refreshMilestoneInfo) end,
    })
    pcall(refreshMilestoneInfo)

    --// Tab 3: Status
    local TabStatus = Window:Tab({ Title = "Status", Icon = "activity" })
    local statusCurrPara = TabStatus:Paragraph({ Title = "Currencies & Income", Desc = "Loading..." })
    local statusEtaPara = TabStatus:Paragraph({ Title = "Live Progression & Reset ETAs", Desc = "Loading..." })
    local statusTreePara = TabStatus:Paragraph({ Title = "Tree Progress", Desc = "Loading..." })
    local statusQueuePara = TabStatus:Paragraph({ Title = "Next Buyable Queue", Desc = "Loading..." })
    local statusLogPara = TabStatus:Paragraph({ Title = "Recent Activity", Desc = "Idle" })

    --// Tab 4: Misc
    local TabMisc = Window:Tab({ Title = "Misc", Icon = "sliders" })
    TabMisc:Section({ Title = "Movement" })

    registerToggle(TabMisc, { Title = "Override WalkSpeed" }, function() return Config.WalkSpeedEnabled end, function(v) Config.WalkSpeedEnabled = v end)
    registerSlider(TabMisc, { Title = "WalkSpeed", Step = 2, Min = 16, Max = 200 }, function() return Config.WalkSpeed end, function(v) Config.WalkSpeed = v end)
    registerToggle(TabMisc, { Title = "Override JumpPower" }, function() return Config.JumpPowerEnabled end, function(v) Config.JumpPowerEnabled = v end)
    registerSlider(TabMisc, { Title = "JumpPower", Step = 5, Min = 50, Max = 250 }, function() return Config.JumpPower end, function(v) Config.JumpPower = v end)
    registerToggle(TabMisc, { Title = "Infinite Jump" }, function() return Config.InfiniteJump end, function(v) Config.InfiniteJump = v end)
    registerToggle(TabMisc, { Title = "Flight (WASD + Space/Ctrl)" }, function() return Config.FlightEnabled end, function(v) Config.FlightEnabled = v end)
    registerSlider(TabMisc, { Title = "Flight Speed", Step = 5, Min = 20, Max = 300 }, function() return Config.FlightSpeed end, function(v) Config.FlightSpeed = v end)
    registerToggle(TabMisc, { Title = "Noclip" }, function() return Config.NoclipEnabled end, function(v) Config.NoclipEnabled = v end)

    TabMisc:Section({ Title = "Zone Teleports" })
    local selectedZone = "Spawn"
    TabMisc:Dropdown({
        Title = "Select Zone",
        Values = { "Spawn", "Extra", "Rebirth", "Sacrifice", "Ascension", "Blackhole", "Halloween", "1M Event", "Studs" },
        Value = "Spawn",
        Callback = function(v)
            if type(v) == "string" then
                selectedZone = v
            end
        end,
    })
    TabMisc:Button({
        Title = "Teleport to Selected Zone",
        Callback = function()
            MiscController:TeleportToZone(selectedZone)
        end,
    })

    TabMisc:Section({ Title = "Visuals" })
    registerToggle(TabMisc, { Title = "Fullbright" }, function() return Config.Fullbright end, function(v) Config.Fullbright = v end)
    registerToggle(TabMisc, { Title = "No Fog" }, function() return Config.NoFog end, function(v) Config.NoFog = v end)
    registerToggle(TabMisc, { Title = "Custom Camera FOV" }, function() return Config.FOVEnabled end, function(v) Config.FOVEnabled = v end)
    registerSlider(TabMisc, { Title = "Camera FOV", Step = 2, Min = 50, Max = 120 }, function() return Config.FOVValue end, function(v) Config.FOVValue = v end)
    registerToggle(TabMisc, { Title = "Unlock Max Camera Zoom" }, function() return Config.UnlockMaxZoom end, function(v) Config.UnlockMaxZoom = v end)

    TabMisc:Section({ Title = "GPU & AFK Optimization" })
    registerToggle(TabMisc, {
        Title = "GPU Optimizer",
        Desc = "Disables shadows and particle trails to reduce GPU load.",
    }, function() return Config.GpuOptimizer end, function(v) MiscController:ApplyGpuOptimizer(v) end)

    registerToggle(TabMisc, { Title = "Enable FPS Cap" }, function() return Config.FPSCapEnabled end, function(v)
        Config.FPSCapEnabled = v
        MiscController:ApplyFPSCap()
    end)
    registerSlider(TabMisc, { Title = "FPS Cap", Step = 5, Min = 10, Max = 240 }, function() return Config.FPSCap end, function(v)
        Config.FPSCap = v
        MiscController:ApplyFPSCap()
    end)

    registerToggle(TabMisc, {
        Title = "Black Screen Mode",
        Desc = "Disables 3D rendering and shows a centered 'Disable Black Screen' button.",
    }, function() return Config.BlackScreen end, function(v) MiscController:SetBlackScreen(v) end)

    registerToggle(TabMisc, {
        Title = "Anti-AFK (20m Idle Bypass)",
        Desc = "Prevents Roblox's 20-minute idle disconnect.",
    }, function() return Config.AntiAfkEnabled end, function(v) MiscController:SetAntiAfk(v) end)

    registerToggle(TabMisc, {
        Title = "Block Admin Jumpscares",
        Desc = "Mutes JumpscareSFX and hides admin popup overlays.",
    }, function() return Config.BlockJumpscares end, function(v) MiscController:SetBlockJumpscares(v) end)

    TabMisc:Button({
        Title = "Apply Silent AFK Game Settings",
        Desc = "Enables HideOtherPlayers, MuteMusic, HideEffects, and MuteButtonSFX.",
        Callback = function()
            local ok, msg = MiscController:ApplySilentGameSettings()
            WindUI:Notify({ Title = "AFK Preset", Content = ok and "Silent game settings applied" or tostring(msg), Duration = 2.5 })
        end,
    })

    registerToggle(TabMisc, {
        Title = "Auto Reconnect on Disconnect",
        Desc = "Automatically rejoins if disconnected or ErrorPrompt appears.",
    }, function() return Config.AutoReconnect end, function(v) Config.AutoReconnect = v end)

    registerToggle(TabMisc, {
        Title = "Queue Script Reload on Teleport",
        Desc = "Uses queue_on_teleport to reload the script after rejoin.",
    }, function() return Config.AutoQueueOnTeleport end, function(v) Config.AutoQueueOnTeleport = v end)

    local reconnectUrlInput = TabMisc:Input({
        Title = "Auto-Run Script URL (Optional)",
        Placeholder = "https://raw.githubusercontent.com/... (blank = local file)",
        Value = Config.ReconnectScriptUrl,
        Callback = function(v)
            if State.ApplyingConfig or not State.UIReady then
                return
            end
            if type(v) == "string" then
                Config.ReconnectScriptUrl = v
            end
        end,
    })
    table.insert(ConfigManager.WidgetRefreshers, function()
        if reconnectUrlInput and type(reconnectUrlInput.Set) == "function" then
            reconnectUrlInput:Set(Config.ReconnectScriptUrl or "")
        end
    end)

    TabMisc:Section({ Title = "Blackhole Helper" })
    local atomStatusPara = TabMisc:Paragraph({ Title = "Atom Collector Status", Desc = "Loading..." })
    registerToggle(TabMisc, {
        Title = "Auto Collect Atoms",
        Desc = "Fires CollectAtom once unlocked (Ascension Button11a or Reboot >= 1).",
    }, function() return Config.AutoCollectAtoms end, function(v) Config.AutoCollectAtoms = v end)
    registerToggle(TabMisc, {
        Title = "Auto-Sync Cooldown to Upgrades (1.5s -> 0.1s)",
        Desc = "Matches CollectAtom delay to your owned Blackhole AtomCooldown buttons.",
    }, function() return Config.AtomSyncCooldown end, function(v) Config.AtomSyncCooldown = v end)
    registerSlider(TabMisc, { Title = "Manual Atom Collect Interval (s)", Step = 0.05, Min = 0.05, Max = 2.0 }, function() return Config.AtomCollectInterval end, function(v) Config.AtomCollectInterval = v end)
    registerToggle(TabMisc, {
        Title = "Clear Visual Atom Clones (FPS Boost)",
        Desc = "Removes client-side ActiveAtoms models while keeping remote collection active.",
    }, function() return Config.AtomCleanVisuals end, function(v) Config.AtomCleanVisuals = v end)

    --// Tab 5: Configs
    local TabCfg = Window:Tab({ Title = "Configs", Icon = "save" })
    local configNameInput = "default"
    local selectedConfig = "default"

    local autoloadPara = TabCfg:Paragraph({
        Title = "Autoload Status",
        Desc = "Autoload: " .. (ConfigManager:GetAutoload() or "None"),
    })

    TabCfg:Input({
        Title = "Config Name",
        Placeholder = "default",
        Value = "default",
        Callback = function(v)
            if type(v) == "string" and v ~= "" then
                configNameInput = v
            end
        end,
    })

    local cfgDropdown = TabCfg:Dropdown({
        Title = "Saved Configs",
        Values = ConfigManager:ListConfigs(),
        Value = ConfigManager:GetAutoload() or "default",
        AllowNone = true,
        Callback = function(v)
            if type(v) == "string" and v ~= "" then
                selectedConfig = v
            end
        end,
    })

    local function refreshConfigUI()
        local list = ConfigManager:ListConfigs()
        if cfgDropdown and type(cfgDropdown.Refresh) == "function" then
            ConfigManager:RunWithApplyGuard(function()
                cfgDropdown:Refresh(list)
            end)
        end
        if autoloadPara and type(autoloadPara.SetDesc) == "function" then
            autoloadPara:SetDesc("Autoload: " .. (ConfigManager:GetAutoload() or "None"))
        end
    end

    TabCfg:Button({
        Title = "Save Config",
        Callback = function()
            local ok, msg = ConfigManager:Save(configNameInput)
            refreshConfigUI()
            WindUI:Notify({ Title = "Configs", Content = ok and ("Saved " .. msg) or tostring(msg), Duration = 2.5 })
        end,
    })

    TabCfg:Button({
        Title = "Load Selected Config",
        Callback = function()
            local ok, msg = ConfigManager:Load(selectedConfig)
            refreshConfigUI()
            WindUI:Notify({ Title = "Configs", Content = ok and ("Loaded " .. msg) or tostring(msg), Duration = 2.5 })
        end,
    })

    TabCfg:Button({
        Title = "Delete Selected Config",
        Callback = function()
            local ok = ConfigManager:Delete(selectedConfig)
            refreshConfigUI()
            WindUI:Notify({ Title = "Configs", Content = ok and ("Deleted " .. selectedConfig) or "Delete failed", Duration = 2.5 })
        end,
    })

    TabCfg:Button({
        Title = "Refresh Config List",
        Callback = refreshConfigUI,
    })

    TabCfg:Button({
        Title = "Set Selected as Autoload",
        Callback = function()
            local ok = ConfigManager:SetAutoload(selectedConfig)
            refreshConfigUI()
            WindUI:Notify({ Title = "Autoload", Content = ok and ("Autoload set to " .. selectedConfig) or "Failed", Duration = 2.5 })
        end,
    })

    TabCfg:Button({
        Title = "Clear Autoload",
        Callback = function()
            ConfigManager:ClearAutoload()
            refreshConfigUI()
            WindUI:Notify({ Title = "Autoload", Content = "Autoload cleared", Duration = 2.5 })
        end,
    })

    --// Tab 6: Diagnostics
    local TabDiag = Window:Tab({ Title = "Diagnostics", Icon = "terminal" })
    local diagPara = TabDiag:Paragraph({ Title = "Engine Diagnostics", Desc = "Loading..." })

    TabDiag:Button({
        Title = "Copy Diagnostics Report",
        Callback = function()
            local snap = GameState:GetSnapshot()
            local plan = PurchasePolicy.Evaluate(snap, UpgradeAutobuyer:GetPurchaseConfig(false), State.NodeAttempts, os.clock())
            local report = string.format(
                "PlaceId=%d | RunSerial=%d | SessionBuys=%d | TickRuns=%d | Nodes=%d | Nearby=%d | Far=%d | Blocked=%d",
                game.PlaceId,
                State.RunSerial,
                State.SessionBuys,
                State.TotalTickRuns,
                #snap.nodes,
                #plan.nearby,
                #plan.far,
                plan.blockedCount
            )
            if type(setclipboard) == "function" then
                pcall(setclipboard, report)
            end
            WindUI:Notify({ Title = "Diagnostics", Content = report, Duration = 4 })
        end,
    })

    TabDiag:Button({
        Title = "Unload Script",
        Desc = "Stops all loops, restores visuals/FPS, and closes the UI.",
        Callback = function()
            if type(GlobalEnv[GLOBAL_KEY]) == "table" and type(GlobalEnv[GLOBAL_KEY].destroy) == "function" then
                GlobalEnv[GLOBAL_KEY].destroy()
            end
        end,
    })

    -- Live UI Status Updater (0.5s)
    task.spawn(function()
        local mySerial = State.RunSerial
        while State.Running and State.RunSerial == mySerial do
            pcall(function()
                local now = os.clock()
                local snap = GameState:GetSnapshot()
                local plan = PurchasePolicy.Evaluate(snap, UpgradeAutobuyer:GetPurchaseConfig(false), State.NodeAttempts, now)
                local c = snap.currencies

                if now - lastMilestoneRefresh >= 2 then
                    pcall(refreshMilestoneInfo, c)
                end

                if statusCurrPara and type(statusCurrPara.SetDesc) == "function" then
                    statusCurrPara:SetDesc(string.format(
                        "Points: %s (%s/s) | Level: %s | Prestige: %d | Reboot: %d\nRP: %s (%s/s) | Sacrifices: %s | Asc: %s | AP: %s\nUP: %s | URP: %s | Atoms: %s | Matter: %s | DM: %s | RT: %s\nPumpkins: %s | Zombies: %s | Ghosts: %s | HLoop: %s\n1M Event: Visits %s | Likes %s | Updates %d/10 | CCU %s | NewGames %d\nStuds: %s | StudLv: %d | Studify: %d | SandStuds: %s (%s/s) | Cactus: %s",
                        SafeUtils.formatNumber(c.Points), SafeUtils.formatNumber(State.Rates.Points),
                        SafeUtils.formatNumber(c.Level), c.Prestige, c.Reboot,
                        SafeUtils.formatNumber(c.RebirthPoints), SafeUtils.formatNumber(State.Rates.RebirthPoints),
                        SafeUtils.formatNumber(c.Sacrifices), SafeUtils.formatNumber(c.Ascensions), SafeUtils.formatNumber(c.AscensionPoints),
                        SafeUtils.formatNumber(c.UselessPoints), SafeUtils.formatNumber(c.UselessRebirthPoints),
                        SafeUtils.formatNumber(c.Atoms), SafeUtils.formatNumber(c.Matter), SafeUtils.formatNumber(c.DarkMatter), SafeUtils.formatNumber(c.RebootTokens),
                        SafeUtils.formatNumber(c.Pumpkins), SafeUtils.formatNumber(c.Zombies), SafeUtils.formatNumber(c.Ghosts), SafeUtils.formatNumber(c.HalloweenLoop),
                        SafeUtils.formatNumber(c.Visits), SafeUtils.formatNumber(c.Likes), c.Updates, c.Ccu < 1000 and string.format("%.2f", c.Ccu) or SafeUtils.formatNumber(c.Ccu), c.NewGames,
                        SafeUtils.formatNumber(c.Studs), c.StudLevel, c.Studify, SafeUtils.formatNumber(c.SandStuds), SafeUtils.formatNumber(State.Rates.SandStuds), SafeUtils.formatNumber(c.Cactus)
                    ))
                end

                if statusEtaPara and type(statusEtaPara.SetDesc) == "function" then
                    statusEtaPara:SetDesc(ExtrasController:BuildEtaSummary(snap))
                end

                if codesStatusPara and type(codesStatusPara.SetDesc) == "function" then
                    local _, redeemedList = ExtrasController:GetRedeemedCodes()
                    codesStatusPara:SetDesc(string.format(
                        "Redeemed (%d): %s\nLast Action: %s",
                        #redeemedList,
                        #redeemedList > 0 and table.concat(redeemedList, ", ") or "None",
                        State.LastCodeStatus
                    ))
                end

                if nametagStatusPara and type(nametagStatusPara.SetDesc) == "function" then
                    local ownedTags = ExtrasController:GetOwnedNametags()
                    nametagStatusPara:SetDesc(string.format(
                        "Equipped: %s | Unlocked: %d | Auto-Equip: %s",
                        ExtrasController:GetEquippedNametag(),
                        math.max(0, #ownedTags - 1),
                        Config.AutoEquipNametag and ("ON (" .. (Config.PreferredNametag ~= "" and Config.PreferredNametag or "None") .. ")") or "OFF"
                    ))
                end

                if webhookStatusPara and type(webhookStatusPara.SetDesc) == "function" then
                    local validUrl = ExtrasController:IsValidWebhookUrl(Config.WebhookUrl)
                    webhookStatusPara:SetDesc(string.format(
                        "Status: %s | URL: %s | Sent: %d | Last: %s",
                        Config.WebhookEnabled and "ENABLED" or "DISABLED",
                        validUrl and "Valid" or "Not set / Invalid",
                        State.WebhooksSent,
                        State.LastWebhookStatus
                    ))
                end

                if atomStatusPara and type(atomStatusPara.SetDesc) == "function" then
                    local unlocked = MiscController:IsAtomCollectorUnlocked()
                    local effCd = MiscController:GetEffectiveAtomCooldown()
                    atomStatusPara:SetDesc(string.format(
                        "%s | Synced CD: %.2fs | Active Interval: %.2fs | Session Collected: %d",
                        unlocked and "UNLOCKED" or "LOCKED (Asc Button11a / Reboot 1)",
                        effCd,
                        Config.AtomSyncCooldown and effCd or math.clamp(tonumber(Config.AtomCollectInterval) or 0.5, 0.05, 2.0),
                        State.AtomsCollectedSession
                    ))
                end

                if millionStatusPara and type(millionStatusPara.SetDesc) == "function" then
                    local ms = EventsController:GetMillionStatus(snap)
                    local nextUpdTxt = ms.nextUpdateCost and SafeUtils.formatNumber(ms.nextUpdateCost) or "MAXED"
                    local ccuTxt = ms.ccu < 1000 and string.format("%.2f", ms.ccu) or SafeUtils.formatNumber(ms.ccu)
                    local gainTxt = ms.pendingCcuGain < 1000 and string.format("%.2f", ms.pendingCcuGain) or SafeUtils.formatNumber(ms.pendingCcuGain)
                    millionStatusPara:SetDesc(string.format(
                        "Visits: %s (%s/s) | Likes: %s (%s/s)\nUpdates: %d/%d (Next: %s) | CCU: %s (+%s pending) | CCU-Ifies: %d | NewGames: %d\nButtons: %d/%d (Visits %d/%d | Likes %d/%d | CCU %d/%d) | Last: %s",
                        SafeUtils.formatNumber(ms.visits), SafeUtils.formatNumber(ms.visitsPerSec),
                        SafeUtils.formatNumber(ms.likes), SafeUtils.formatNumber(ms.likesPerSec),
                        ms.updates, ms.maxUpdates, nextUpdTxt, ccuTxt, gainTxt, ms.ccuifies, ms.newGames,
                        ms.owned, ms.total,
                        ms.subtrees.Visits.owned, ms.subtrees.Visits.total,
                        ms.subtrees.Likes.owned, ms.subtrees.Likes.total,
                        ms.subtrees.Ccu.owned, ms.subtrees.Ccu.total,
                        State.LastEventAction
                    ))
                end

                if halloweenStatusPara and type(halloweenStatusPara.SetDesc) == "function" then
                    local hs = EventsController:GetHalloweenStatus(snap)
                    halloweenStatusPara:SetDesc(string.format(
                        "Pumpkins: %s (%s/s) | Zombies: %s | Ghosts: %s | HLoop: %d\nButtons: %d/%d (Pumpkins %d/%d | Zombies %d/%d | Ghosts %d/%d)",
                        SafeUtils.formatNumber(hs.pumpkins), SafeUtils.formatNumber(hs.pumpkinsPerSec),
                        SafeUtils.formatNumber(hs.zombies), SafeUtils.formatNumber(hs.ghosts), hs.halloweenLoop,
                        hs.owned, hs.total,
                        hs.subtrees.Pumpkins.owned, hs.subtrees.Pumpkins.total,
                        hs.subtrees.Zombies.owned, hs.subtrees.Zombies.total,
                        hs.subtrees.Ghosts.owned, hs.subtrees.Ghosts.total
                    ))
                end

                if studsStatusPara and type(studsStatusPara.SetDesc) == "function" then
                    local st = StudsController:GetStatus()
                    local studifyCostTxt = st.nextStudifyCost and SafeUtils.formatNumber(st.nextStudifyCost) or "MAXED"
                    studsStatusPara:SetDesc(string.format(
                        "%s | Studs: %s (+%s/click @ %gs) | Level: %d (%s/%s XP)\nBoard: Gain %d/%d (%s) | Mult %d/%d (%s) | CD %d/%d (%s)\nStudify: %d/%d (Next: %s) | Sand: %s (%s/s) | Cactus: %s (+%s)\nSnowstorm: %d | Singularity: %d | Desert: %d/15 | Cactus: %d/8\nSession Clicks: %d | Board Upgrades: %d | Last: %s",
                        st.unlocked and "UNLOCKED" or string.format("LOCKED (Reboot %d/%d)", st.reboot, st.requiredReboot),
                        SafeUtils.formatNumber(st.studs), SafeUtils.formatNumber(st.studsPerClick), st.cooldown,
                        st.studLevel, SafeUtils.formatNumber(st.studXP), SafeUtils.formatNumber(st.xpGoal),
                        st.gainLv, st.gainMax, st.gainCost and SafeUtils.formatNumber(st.gainCost) or "MAX",
                        st.multLv, st.multMax, st.multCost and SafeUtils.formatNumber(st.multCost) or "MAX",
                        st.cdLv, st.cdMax, st.cdCost and SafeUtils.formatNumber(st.cdCost) or "MAX",
                        st.studify, st.maxStudify, studifyCostTxt,
                        SafeUtils.formatNumber(st.sandStuds), SafeUtils.formatNumber(st.sandPerSec),
                        SafeUtils.formatNumber(st.cactus), SafeUtils.formatNumber(st.cactusGain),
                        st.snowstorm, st.singularity, st.desertOwned, st.cactusOwned,
                        State.SessionStudClicks, State.SessionStudUpgrades, State.LastStudAction
                    ))
                end

                if statusTreePara and type(statusTreePara.SetDesc) == "function" then
                    local lines = {}
                    for _, id in ipairs(TREE_ORDER) do
                        local st = snap.treeStats[id]
                        if st then
                            table.insert(lines, string.format("%s: %d/%d owned (%d unlocked)%s",
                                id, st.owned, st.total, st.unlocked, st.gateOpen and "" or " [Gated]"))
                        end
                    end
                    statusTreePara:SetDesc(table.concat(lines, "\n"))
                end

                if statusQueuePara and type(statusQueuePara.SetDesc) == "function" then
                    local q = {}
                    for i = 1, math.min(5, #plan.nearby) do
                        local n = plan.nearby[i]
                        table.insert(q, string.format("%d. [%s] %s (%s %s)", i, n.treeId, n.title, n.price == 0 and "Free" or SafeUtils.formatNumber(n.price), n.currency))
                    end
                    if #q == 0 and #plan.far > 0 then
                        for i = 1, math.min(3, #plan.far) do
                            local n = plan.far[i]
                            table.insert(q, string.format("TP %d. [%s] %s (%dm)", i, n.treeId, n.title, math.floor(n.distance)))
                        end
                    end
                    statusQueuePara:SetDesc(#q > 0 and table.concat(q, "\n") or "No affordable unlocked upgrades in selected trees.")
                end

                if statusLogPara and type(statusLogPara.SetDesc) == "function" then
                    statusLogPara:SetDesc(#State.ActivityLog > 0 and table.concat(State.ActivityLog, "\n") or "Idle")
                end

                if resetStatusPara and type(resetStatusPara.SetDesc) == "function" then
                    local rem = ResetLayerController:GetCountdownRemaining(now)
                    local sinceBuy = math.max(0, now - State.LastUpgradeBoughtAt)
                    local activeCds = {}
                    for _, def in ipairs(RESET_LAYER_DEFS) do
                        if Config.ResetLayers[def.id] then
                            local lRem = ResetLayerController:GetLayerCooldownRemaining(def.id, now)
                            if lRem > 0 then
                                table.insert(activeCds, string.format("%s: %.1fs", def.id, lRem))
                            end
                        end
                    end
                    local cdLine = #activeCds > 0 and ("\nLayer Cooldowns: " .. table.concat(activeCds, " | ")) or ""
                    local gainParts = {}
                    for _, gLayer in ipairs({ "Rebirth", "Sacrifice", "Ascension", "UselessRebirth" }) do
                        local pg = ResetLayerController:GetPendingLayerGain(gLayer)
                        if pg ~= nil then
                            table.insert(gainParts, gLayer .. ": +" .. SafeUtils.formatNumber(pg))
                        end
                    end
                    local gainLine = #gainParts > 0 and ("\nPending Gains: " .. table.concat(gainParts, " | ")) or ""
                    local waitLines = {}
                    for _, def in ipairs(RESET_LAYER_DEFS) do
                        if Config.ResetLayers[def.id] then
                            table.insert(waitLines, def.id .. ": " .. (ResetLayerController.WaitingReasons[def.id] or "Checking..."))
                        end
                    end
                    if ResetLayerController.LastError then table.insert(waitLines, "Error: " .. ResetLayerController.LastError) end
                    local waitLine = #waitLines > 0 and ("\n" .. table.concat(waitLines, "\n")) or ""
                    resetStatusPara:SetDesc(string.format(
                        "Countdown Remaining: %s | Since Last Buy: %s | Last Confirmed Reset: %s%s%s%s",
                        SafeUtils.formatDuration(rem),
                        SafeUtils.formatDuration(sinceBuy),
                        State.LastResetLayer,
                        cdLine,
                        gainLine,
                        waitLine
                    ))
                end

                if diagPara and type(diagPara.SetDesc) == "function" then
                    local pendingCount = 0
                    for _ in pairs(State.NodeAttempts) do
                        pendingCount += 1
                    end
                    diagPara:SetDesc(string.format(
                        "RunSerial: %d | Session Buys: %d | Tick Runs: %d\nStreamed Upgrades: %d | Eligible: %d (Nearby: %d, Far: %d)\nPending/Backoff Entries: %d | Unaffordable Unlocked: %d\nLast Action: %s",
                        State.RunSerial, State.SessionBuys, State.TotalTickRuns,
                        #snap.nodes, plan.totalEligible, #plan.nearby, #plan.far,
                        pendingCount, plan.unaffordableCount,
                        State.LastActionMessage
                    ))
                end
            end)
            task.wait(0.5)
        end
    end)

    return Window
end

--// =========================================================================
--// 12. DESTROY / EXPORT API & BOOTSTRAP
--// =========================================================================

local API = {
    Config = Config,
    State = State,
    GameState = GameState,
    PurchasePolicy = PurchasePolicy,
    UpgradeAutobuyer = UpgradeAutobuyer,
    ResetLayerController = ResetLayerController,
    StudsController = StudsController,
    EventsController = EventsController,
    ExtrasController = ExtrasController,
    MiscController = MiscController,
    ConfigManager = ConfigManager,
}

function API.destroy()
    if not State.Running then
        return
    end
    State.Running = false
    State.RunSerial += 1
    Config.AutoBuyEnabled = false
    Config.AutoBuyUselessTree = false
    Config.AutoStudClick = false
    Config.AutoStudUpgrades = false
    Config.AutoBuyStudTrees = false
    Config.AutoStudify = false
    Config.AutoCactusReset = false
    Config.AutoSnowstorm = false
    Config.AutoSingularity = false
    Config.AutoBuyMillionTree = false
    Config.AutoMillionUpdate = false
    Config.AutoCcuify = false
    Config.AutoNewGame = false
    Config.AutoBuyHalloweenTree = false
    Config.AutoCollectAtoms = false
    Config.AtomCleanVisuals = false
    Config.AntiAfkEnabled = false
    Config.AutoReconnect = false
    Config.AutoQueueOnTeleport = false
    Config.BlockJumpscares = false
    Config.AutoRedeemCodes = false
    Config.AutoEquipNametag = false
    Config.WebhookEnabled = false

    for _, conn in ipairs(State.Connections) do
        pcall(function()
            conn:Disconnect()
        end)
    end
    State.Connections = {}

    pcall(function()
        MiscController:RestoreAll()
    end)

    for _, overlay in ipairs(State.Overlays) do
        pcall(function()
            overlay:Destroy()
        end)
    end
    State.Overlays = {}

    if State.Window then
        pcall(function()
            if type(State.Window.Destroy) == "function" then
                State.Window:Destroy()
            elseif type(State.Window.Close) == "function" then
                State.Window:Close()
            end
        end)
        State.Window = nil
    end

    if GlobalEnv[GLOBAL_KEY] == API then
        GlobalEnv[GLOBAL_KEY] = nil
    end
end

GlobalEnv[GLOBAL_KEY] = API

bindGameEvents()
MiscController:StartLoops()
buildUI()
ConfigManager:TryAutoload()
startEngineLoops()

task.delay(0.1, function()
    if State.Running then
        State.UIReady = true
    end
end)

return API
