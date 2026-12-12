--// HYPERGAMY + YAKUB V3
--// ARENA TEXTURE ONLY
--// ADAPTIVE BATCHED REPLACEMENT ENGINE
--// No Skybox | No Sounds | No GUI
--// Cached Assets | Event-Driven Monitoring
--// 8 Assignments / 0.10 Seconds

if not game:IsLoaded() then
    game.Loaded:Wait()
end

local HttpService = game:GetService("HttpService")
local G = (getgenv and getgenv()) or _G

local MASTER_KEY = "HYPERGAMY_ARENA_ADAPTIVE_V3"

--// STOP PREVIOUS VERSION

if G[MASTER_KEY] and G[MASTER_KEY].stop then
    pcall(G[MASTER_KEY].stop)
end

local Running = true
local Connections = {}
local ObjectConnections = {}
local Originals = {}
local Cache = {}

local Queued = setmetatable({}, {__mode = "k"})

local state = {
    running = true,
    stop = nil
}

G[MASTER_KEY] = state

local assetFn = getcustomasset or getsynasset
local requestFn =
    (syn and syn.request)
    or http_request
    or request

--// ONLY REPLACEMENT RULE

local Rules = {
    {
        name = "ARENA TEXTURES",

        url = "https://raw.githubusercontent.com/zky0ta/FLIP-TEXTURE-PACK/84fb0a0f94f5f7d168f9b396d2e871693a619c85/FFblock.png",

        ids = {"7658055825"},

        property = "Texture"
    }
}

local IDMap = {}

for _, rule in ipairs(Rules) do
    for _, id in ipairs(rule.ids) do
        IDMap[id] = rule
    end
end

local function log(message)
    warn("[HYPERGAMY ARENA] " .. tostring(message))
end

local function normalizeId(value)
    local s = tostring(value or "")

    return s:match("[?&]id=(%d+)")
        or s:match("rbxassetid://(%d+)")
        or s:match("/(%d+)")
        or s:match("^(%d+)$")
end

--// DOWNLOAD

local function fetch(url)
    if requestFn then
        local response = requestFn({
            Url = url,
            Method = "GET"
        })

        assert(
            response and
            (response.Success or response.StatusCode == 200),
            "HTTP request failed"
        )

        return response.Body
    end

    return game:HttpGet(url)
end

--// ASSET CACHE

local function getAsset(rule)
    if Cache[rule.url] then
        return Cache[rule.url]
    end

    assert(writefile and assetFn,
        "Custom asset APIs unavailable")

    local filename = "hy_arena_ffblock.png"

    local data = fetch(rule.url)

    assert(
        type(data) == "string" and #data > 0,
        "Empty texture download"
    )

    writefile(filename, data)

    local asset = assetFn(filename)

    assert(
        type(asset) == "string" and #asset > 0,
        "Asset registration failed"
    )

    Cache[rule.url] = asset

    return asset
end

--// LOAD TEXTURE

local Replacements = {}

task.spawn(function()

    for _, rule in ipairs(Rules) do
        if not Running then return end

        local ok, result = pcall(getAsset, rule)

        if ok then
            Replacements[rule] = result
            log(rule.name .. " loaded.")
        else
            log(rule.name .. " failed: " .. tostring(result))
        end
    end

    if not Running then return end

    local queue = {}
    local head = 1

    --// QUEUE

    local function enqueue(obj, property, rule)
        if not Running or not obj or not obj.Parent then
            return
        end

        local replacement = Replacements[rule]

        if not replacement then return end

        local key = property .. ":" .. rule.name

        Queued[obj] = Queued[obj] or {}

        if Queued[obj][key] then return end

        Queued[obj][key] = true

        queue[#queue + 1] = {
            obj = obj,
            property = property,
            rule = rule,
            replacement = replacement,
            key = key
        }
    end

    --// INSPECT

    local function inspect(obj)
        if not Running or not obj or not obj.Parent then
            return
        end

        if not (obj:IsA("Decal") or obj:IsA("Texture")) then
            return
        end

        local ok, current = pcall(function()
            return obj.Texture
        end)

        if not ok then return end

        local id = normalizeId(current)
        local rule = id and IDMap[id]

        if rule and rule.property == "Texture" then
            enqueue(obj, "Texture", rule)
        end
    end

    --// WATCH OBJECT

    local function watch(obj)
        if not Running or not obj then return end

        if not (obj:IsA("Decal") or obj:IsA("Texture")) then
            return
        end

        inspect(obj)

        if ObjectConnections[obj] then return end

        local ok, connection = pcall(function()
            return obj:GetPropertyChangedSignal("Texture")
                :Connect(function()
                    if Running then
                        inspect(obj)
                    end
                end)
        end)

        if ok and connection then
            ObjectConnections[obj] = connection
        end
    end

    --// BATCH PROCESSOR

    local function processQueue()
        local processed = 0

        while Running
        and head <= #queue
        and processed < 8 do

            local item = queue[head]
            head = head + 1
            processed = processed + 1

            local obj = item.obj

            if obj and obj.Parent then
                pcall(function()

                    local current = obj[item.property]

                    if normalizeId(current) then
                        Originals[obj] =
                            Originals[obj] or {}

                        if Originals[obj][item.property] == nil then
                            Originals[obj][item.property] = current
                        end
                    end

                    obj[item.property] = item.replacement

                end)
            end

            if Queued[obj] then
                Queued[obj][item.key] = nil
            end
        end

        --// QUEUE COMPACTION

        if head > 1000 then
            local remaining = {}

            for i = head, #queue do
                remaining[#remaining + 1] = queue[i]
            end

            queue = remaining
            head = 1
        end
    end

    --// INITIAL GRADUAL SCAN

    task.spawn(function()
        local descendants = game:GetDescendants()

        for i, obj in ipairs(descendants) do
            if not Running then return end

            watch(obj)

            if i % 250 == 0 then
                task.wait()
            end
        end

        log("Initial scan completed.")
    end)

    --// NEW OBJECT MONITOR

    Connections[#Connections + 1] =
        game.DescendantAdded:Connect(function(obj)

            task.defer(function()
                if Running then
                    watch(obj)
                end
            end)

        end)

    --// BATCH WORKER

    task.spawn(function()
        while Running do
            processQueue()
            task.wait(0.10)
        end
    end)

    log("Arena texture monitoring enabled.")
    log("8 assignments per 0.10 seconds.")
    log("No periodic full-game scans.")
    log("No skybox or additional replacements.")

end)

--// STOP / RESTORE

local function stop()
    if not Running then return end

    Running = false
    state.running = false

    for _, connection in ipairs(Connections) do
        pcall(function()
            connection:Disconnect()
        end)
    end

    for _, connection in pairs(ObjectConnections) do
        pcall(function()
            connection:Disconnect()
        end)
    end

    Connections = {}
    ObjectConnections = {}

    for obj, properties in pairs(Originals) do
        if obj and obj.Parent then
            for property, value in pairs(properties) do
                pcall(function()
                    obj[property] = value
                end)
            end
        end
    end

    log("Stopped and restored original textures.")
end

state.stop = stop

log("Hypergamy Arena Adaptive V3 started.")
