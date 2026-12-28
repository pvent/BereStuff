-- Server threat bridge by insuna (CMaNGOS-style SMSG lines in CHAT_MSG_COMBAT_MISC_INFO).
-- 0.0.3: two globals — Details_TinyThreat uses ThreatUnitDetailedThreatSituation (0.0.1 raw % contract);
-- SimpleThreat uses UnitDetailedThreatSituation (pull-threshold scaled % on the 3rd return).
if ThreatAPICompatVersion then return end
ThreatAPICompatVersion = "0.0.3"

local nativeDetailed = UnitDetailedThreatSituation
local nativeSituation = UnitThreatSituation
local f = CreateFrame("Frame")
local messages, creatures, tanks = {}, {}, {}
ThreatAPIDB = type(ThreatAPIDB) == "table" and ThreatAPIDB or {}

local function normalize(unit)
    if not unit then return nil end
    local guid = UnitGUID(unit)
    if not guid then return nil end
    return string.sub(guid, -6)
end

local function finite(v)
    v = tonumber(v)
    if v and v == v and v >= 0 and v < math.huge then return v end
end

local function pullThreshold(unit, mob)
    local mode = ThreatAPIDB.rangeMode
    if mode == "melee" then return 1.1 end
    if mode == "ranged" then return 1.3 end
    if not unit or not mob or not UnitIsUnit(unit, "player") then return 1.1 end
    if type(GetSpellInfo) == "function" and type(IsSpellInRange) == "function" then
        for _, id in ipairs({ 1752, 78, 6807, 17364, 35395 }) do
            local spell = GetSpellInfo(id)
            if spell then
                local ok, r = pcall(IsSpellInRange, spell, mob)
                if ok and r == 1 then return 1.1 end
                if ok and r == 0 then return 1.3 end
            end
        end
    end
    if LibStub then
        local ok, lib = pcall(LibStub, "LibRangeCheck-2.0", true)
        if ok and lib and type(lib.GetRange) == "function" then
            local valid, low, high = pcall(lib.GetRange, lib, mob)
            if valid and high and high <= 5 then return 1.1 end
            if valid and low and low >= 5 then return 1.3 end
        end
    end
    return 1.1
end

-- Lead threat for a mob: current tank if set, otherwise the top value on the table (not fake aggro).
local function leadValue(mobGuid)
    local data = creatures[mobGuid]
    if not data then return end
    local tank = tanks[mobGuid]
    if tank and data[tank] and data[tank] > 0 then return data[tank] end
    local best = 0
    for _, v in pairs(data) do
        if v > best then best = v end
    end
    if best > 0 then return best end
end

-- 0.0.1-style raw % vs tank; placeholders when the tank row is not ready yet (not invented threat values).
local function detailsRawPct(unitGuid, mobGuid)
    local data = creatures[mobGuid]
    if not data then return end
    local unitThreat = data[unitGuid]
    if unitThreat == nil or unitThreat == 0 then return 1 end
    local tank = tanks[mobGuid]
    if not tank then return 1 end
    local highest = data[tank]
    if not highest or highest == 0 then return 1 end
    return ((unitThreat + 0.1) / (highest + 0.1)) * 100
end

local function detailsThreatStatus(unitGuid, mobGuid)
    if not creatures[mobGuid] or creatures[mobGuid][unitGuid] == nil then return end
    local pct = detailsRawPct(unitGuid, mobGuid)
    if not pct then return end
    if pct < 100 then return 0 end
    if tanks[mobGuid] ~= unitGuid then return 1 end
    return 3
end

-- Ignores scaled (like 0.0.1). Used by Details and any legacy callers.
UnitThreatPercentageOfLead = function(unitGuid, mobGuid, scaled)
    return detailsRawPct(unitGuid, mobGuid)
end

-- Details_TinyThreat: whenever status is set, returns 3–5 as numbers; 3rd is raw tank-relative %.
ThreatUnitDetailedThreatSituation = function(unit, mob)
    local u, m = normalize(unit), normalize(mob)
    if not u or not m then return end
    local data = creatures[m]
    if not data then
        if type(nativeDetailed) == "function" then return nativeDetailed(unit, mob) end
        return
    end
    local value = data[u]
    if value == nil then return end
    local status = detailsThreatStatus(u, m)
    if status == nil then return end
    local raw = detailsRawPct(u, m) or 1
    value = tonumber(value) or 0
    local isTanking = tanks[m] == u
    return isTanking, status, raw, raw, value
end

local function simpleThreatStatus(unitGuid, mobGuid, value, raw)
    local tank = tanks[mobGuid]
    local isTanking = tank and tank == unitGuid
    if isTanking then
        local top = 3
        for _, other in pairs(creatures[mobGuid]) do
            if other > value then top = 2 break end
        end
        return top
    end
    if raw and raw >= 100 then return 1 end
    if value and value > 0 then return 0 end
    return 0
end

-- SimpleThreat screen warnings: 3rd return is scaled toward pull threshold (110% / 130%).
UnitDetailedThreatSituation = function(unit, mob)
    local u, m = normalize(unit), normalize(mob)
    if not u or not m then return end
    local data = creatures[m]
    if not data then
        if type(nativeDetailed) == "function" then return nativeDetailed(unit, mob) end
        return
    end
    local value = data[u]
    if value == nil then return end
    value = tonumber(value) or 0
    local lead = leadValue(m)
    local raw
    if lead and lead > 0 then raw = value / lead * 100 else raw = nil end
  local isTanking = tanks[m] == u
    local status = simpleThreatStatus(u, m, value, raw)
    if not raw then return isTanking, status, nil, nil, value end
    local scaled = isTanking and 100 or (raw / pullThreshold(unit, mob))
    return isTanking, status, scaled, raw, value
end

UnitThreatSituation = function(unit, mob)
    if mob then
        local _, status = ThreatUnitDetailedThreatSituation(unit, mob)
        return status
    end
    local u = normalize(unit)
    if not u then return end
    local best
    for mobGuid, data in pairs(creatures) do
        if data[u] ~= nil then
            local st = detailsThreatStatus(u, mobGuid)
            if st ~= nil then best = math.max(best or 0, st) end
        end
    end
    if best ~= nil then return best end
    if type(nativeSituation) == "function" then return nativeSituation(unit) end
end

GetThreatStatusColor = function(status)
    if status == 1 then return 1, 1, 0.47 end
    if status == 2 then return 1, 0.6, 0 end
    if status == 3 then return 1, 0, 0 end
    return 0.69, 0.69, 0.69
end

local function handle(tokens)
    local opcode = tokens[1]
    local guid = type(tokens[2]) == "string" and string.sub(tokens[2], -6)
    if not guid or guid == "" then return end
    if opcode == "SMSG_THREAT_CLEAR" then creatures[guid] = nil tanks[guid] = nil return end
    if opcode == "SMSG_THREAT_REMOVE" then
        local removed = tokens[3] and string.sub(tokens[3], -6)
        if removed and creatures[guid] then
            creatures[guid][removed] = nil
            if tanks[guid] == removed then tanks[guid] = nil end
        end
        return
    end
    local highest = opcode == "SMSG_HIGHEST_THREAT_UPDATE"
    if not highest and opcode ~= "SMSG_THREAT_UPDATE" then return end
    if highest and (type(tokens[3]) ~= "string" or tokens[3] == "") then return end
    local count = finite(tokens[highest and 4 or 3])
    if not count or count > 500 or count ~= math.floor(count) then return end
    local start = highest and 5 or 4
    local changes = {}
    for i = 0, count - 1 do
        local who, val = tokens[start + i * 2], finite(tokens[start + i * 2 + 1])
        if type(who) ~= "string" or who == "" or val == nil then return end
        changes[string.sub(who, -6)] = val
    end
    creatures[guid] = creatures[guid] or {}
    for who, val in pairs(changes) do creatures[guid][who] = val end
    if highest then tanks[guid] = string.sub(tokens[3], -6) end
end

f:RegisterEvent("CHAT_MSG_COMBAT_MISC_INFO")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:SetScript("OnEvent", function(_, event, msg)
    if event == "ADDON_LOADED" then
        if msg == "ThreatAPI" then
            if type(ThreatAPIDB) ~= "table" then ThreatAPIDB = {} end
            local mode = ThreatAPIDB.rangeMode
            if mode ~= "auto" and mode ~= "melee" and mode ~= "ranged" then ThreatAPIDB.rangeMode = "auto" end
        end
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then messages = {} creatures = {} tanks = {} return end
    if type(msg) ~= "string" then return end
    local id, content = msg:match("^(%d+):%s*(.-)%s*$")
    if not id then return end
    content = content:match("^%S+%s+(%S+)$") or content
    local now = GetTime()
    local active = 0
    for key, entry in pairs(messages) do
        if now - entry.time > 30 then messages[key] = nil else active = active + 1 end
    end
    if content == "END" then
        local entry = messages[id]
        messages[id] = nil
        if entry then handle(entry.tokens) end
        return
    end
    if content == "" or content:find("%s") then return end
    if not messages[id] then
        if active >= 128 then return end
        messages[id] = { time = now, tokens = {} }
    end
    local entry = messages[id]
    if #entry.tokens >= 1005 then messages[id] = nil return end
    entry.tokens[#entry.tokens + 1] = content
end)

SLASH_THREATAPICOMPAT1 = "/threatapi"
SlashCmdList.THREATAPICOMPAT = function(msg)
    local mode = (msg or ""):lower():match("^%s*range%s+(%a+)%s*$")
    if mode == "auto" or mode == "melee" or mode == "ranged" then
        ThreatAPIDB.rangeMode = mode
        print("ThreatAPI: range mode " .. mode)
    else
        print("ThreatAPI: /threatapi range auto | melee | ranged")
    end
end