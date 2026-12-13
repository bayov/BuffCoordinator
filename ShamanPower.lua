-- Shamans who run ShamanPower instead of us.
--
-- Many shamans run ShamanPower, and it has its own way of sharing totems over
-- addon messages (prefix "SHPWR"). We speak enough of it that such a shaman
-- shows up on our board as if they ran Buff Coordinator: with the totems they
-- really know and their spec. When our Assignments Leader gives them a totem,
-- we tell their ShamanPower, so its bars show the totem we gave them.
--
-- WHAT WE READ. ShamanPower's messages aren't versioned. Each is one line,
-- its first word the kind:
--   SELF <earth>|<fire>|<water>|<air>|@<e><f><w><a>#<es>:<target>$<free>
--            a shaman's known totems and the totem each element is set to.
--            Each element's field is the indexes of the totems they know
--            ("125"), or "n" for none. The four after "@" are one index per
--            element, "n" for none. `free` is "1" when they let anyone set
--            their totems (ShamanPower's Free Assign).
--   SPEC ele|enh|resto|none[ gt]
--            their spec, guessed from their talents.
--   ASSIGN <name> <element> <index>
--            sets one element of a shaman's totems, 0 for none. A shaman
--            sends it for themselves when they change their own.
--   PASSIGN <name>@<e><f><w><a>, MASSIGN <name> <index>
--            set all four at once.
--   CLEAR    clears everyone's totems (from a leader or an assistant).
--   REQ      asks every shaman for their SELF. ShamanPower answers with one
--            message to the whole group, however many ask.
-- ShamanPower takes an ASSIGN for someone else only from the leader or an
-- assistant (not in an instance group like a battleground), or when that
-- shaman has Free Assign on.
--
-- Index numbers are ShamanPower's (ShamanPowerValues.lua), one digit each,
-- and stay the same where Forever drops a totem, like Tranquil Air. We map
-- only the totems we handle (INDEX below), and the elements go Earth, Fire,
-- Water, Air.
--
-- NAMES. On Forever, ShamanPower names a player "First Last" without a
-- realm, the same as our roster does, so an ASSIGN names them by our roster
-- name.
--
-- WHO COUNTS. A shaman counts as "with ShamanPower" once their SELF came,
-- and only while they don't run Buff Coordinator. A shaman who runs both
-- goes by our own messages, exactly as before.
--
-- THE BOARD. Every client with Buff Coordinator hears the same group
-- messages, so every board goes by the same:
--   - the totems a ShamanPower shaman knows decide what they can put down
--     (Du.canGive), instead of their level
--   - their spec comes from SPEC (Roster.lua)
--   - when a ShamanPower leader assigns totems (below), each ShamanPower
--     shaman puts down what ShamanPower says, and auto works around them
--
-- SENDING. Only our Assignments Leader sends, and only when ShamanPower would
-- take it from us: we're the leader or an assistant, or the shaman has Free
-- Assign on. We send an ASSIGN for an element only when the board changed
-- what it gives them, never to undo a change the shaman made themselves.
-- They go through a small queue, a few at once and then one a second.
--
-- A SHAMANPOWER LEADER. A leader or assistant without Buff Coordinator who
-- sets another shaman's totems in ShamanPower runs the totems. From then on,
-- for as long as they're in the group with their rank, we send nothing, and
-- the board shows each ShamanPower shaman the totems ShamanPower gave them.
-- So two leaders never fight over a shaman's bar.

local _, NS = ...
local D, R = NS.Data, NS.Roster.real
local secret, readable = NS.secret, NS.readable
local format = string.format

local SP = {}
NS.ShamanPower = SP

local PREFIX = "SHPWR"
SP.PREFIX = PREFIX

local ELEMENTS = D.ELEMENTS
-- ShamanPower's index of each totem we handle, by element.
local INDEX = {
    earth = { strengthofearth = 1, stoneskin = 2 },
    fire = { flametongue = 5, frostres = 6 },
    water = { manaspring = 1, healingstream = 2, fireres = 6 },
    air = { windfury = 1, graceofair = 2, natureres = 6, windwall = 7 },
}
SP.INDEX = INDEX
-- The other way: { [element] = { [index] = buff id } }.
local BY_INDEX = {}
for element, t in pairs(INDEX) do
    BY_INDEX[element] = {}
    for id, i in pairs(t) do BY_INDEX[element][i] = id end
end

local SPEC_KEY = { ele = "elemental", enh = "enhancement", resto = "restoration" }

-- What each shaman with ShamanPower told us, by roster name:
--   known   { [buff id] = true } of the totems we handle that they know, or
--           nil when their SELF listed none at all
--   assign  { [element] = index }, 0 for none
--   free    whether they have Free Assign on
--   spec    a spec key, like "enhancement", or nil
local shamans = {}
SP.shamans = shamans
-- The ShamanPower leader's name, once one set someone else's totems.
local leaderName = nil
-- What we last sent or saw each shaman have: { [name] = { [element] = index } }.
local sent = {}
-- The shamans we asked about with a REQ in this group.
local asked = {}

-- =============================================================
-- Who is who
-- =============================================================
-- Whether player `name` counts as running ShamanPower: their SELF came, and
-- they don't run Buff Coordinator.
function SP.runs(name)
    if not name or not shamans[name] then return false end
    local S = NS.Sync
    return not (S and S.hasAddon(name))
end

-- Whether ShamanPower ranks member `m` as a leader: the leader or an
-- assistant, but not in an instance group like a battleground's, where
-- ShamanPower ranks nobody.
local function instanceGroup()
    local cat = _G.LE_PARTY_CATEGORY_INSTANCE
    if not (cat and IsInGroup and IsInGroup(cat)) then return false end
    return IsInInstance and IsInInstance() and true or false
end

local function ranked(m)
    return m ~= nil and (m.rank or 0) > 0 and not instanceGroup()
end

-- The ShamanPower leader's member while they still lead, or nil.
function SP.leader()
    if NS.mock or not leaderName then return nil end
    local m = R.byName(leaderName)
    if m and ranked(m) and not (NS.Sync and NS.Sync.hasAddon(m.name)) then return m end
    return nil
end

-- Whether ShamanPower would take an ASSIGN from us for shaman `name`.
local function mayAssign(name)
    local s = shamans[name]
    if not s then return false end
    return ranked(R.me()) or s.free == true
end

-- Whether shaman `name` gets their totems through ShamanPower rather than a
-- whisper: they run it, and a ShamanPower leader runs the totems or we may
-- tell it.
function SP.covers(name)
    if not SP.runs(name) then return false end
    return SP.leader() ~= nil or mayAssign(name)
end

-- =============================================================
-- What the board reads
-- =============================================================
-- Whether ShamanPower shaman `name` knows totem `b`: true or false, or nil
-- when we don't know (not a ShamanPower shaman, or not a totem of ours).
function SP.knows(name, b)
    if not b.element or not SP.runs(name) then return nil end
    local known = shamans[name].known
    if not known then return nil end
    return known[b.id] == true
end

-- The spec ShamanPower says player `name` is: a spec key, or nil.
function SP.spec(name)
    local s = SP.runs(name) and shamans[name]
    return s and s.spec or nil
end

-- The totems a ShamanPower leader gave member `m`, which the board keeps:
-- { [element] = buff id, or false for none or a totem we don't handle }.
-- nil when no ShamanPower leader runs the totems, or `m` doesn't run it.
function SP.fixed(m)
    if not SP.runs(m.name) or not SP.leader() then return nil end
    local t = {}
    local assign = shamans[m.name].assign
    for _, element in ipairs(ELEMENTS) do
        local i = assign[element] or 0
        t[element] = BY_INDEX[element][i] or false
    end
    return t
end

-- What the board gives shaman `name`: { [element] = index }, the first
-- totem of each element in the order of the jobs.
local function wanted(name)
    local t = {}
    local board = NS.Duties.board() or {}
    for _, job in ipairs(D.JOBS) do
        local plan = board[job.id]
        for _, a in ipairs(plan and plan.active and plan.list or {}) do
            local b = a.buff
            local el = b and b.element
            if a.giver.name == name and el and not t[el] and INDEX[el][b.id] then
                t[el] = INDEX[el][b.id]
            end
        end
    end
    return t
end
SP.wanted = wanted

-- =============================================================
-- Sending
-- =============================================================
-- The game lets a client send 10 messages of a prefix at once, then 1 a
-- second. ShamanPower shares the prefix, so we keep to less.
local queue = {}
local tokens, refilled = 4, nil
local BURST = 4
local pumping = false

local function locked()
    local ci = _G.C_ChatInfo
    if ci and ci.InChatMessagingLockdown then
        local ok, yes = pcall(ci.InChatMessagingLockdown)
        if ok and readable(yes) and yes then return true end
    end
    return false
end

local pump

local function later()
    if pumping then return end
    pumping = true
    C_Timer.After(1, function()
        pumping = false
        pump()
    end)
end

pump = function()
    local now = GetTime()
    refilled = refilled or now
    tokens = math.min(BURST, tokens + (now - refilled))
    refilled = now
    if #queue == 0 then return end
    local channel = NS.Sync.channel()
    if not channel then
        for i = #queue, 1, -1 do queue[i] = nil end
        return
    end
    local send = C_ChatInfo and C_ChatInfo.SendAddonMessage
    if not send then return end
    if locked() then return later() end
    while #queue > 0 and tokens >= 1 do
        local ok, result = pcall(send, PREFIX, queue[1], channel)
        -- 3, 8 and 11 mean "not now": too many, or chat blocked.
        if ok and (result == 3 or result == 8 or result == 11) then
            tokens = 0
            break
        end
        table.remove(queue, 1)
        tokens = tokens - 1
    end
    if #queue > 0 then later() end
end

local function send(text)
    queue[#queue + 1] = text
    pump()
end
SP.send = send

-- Whether we tell ShamanPower shamans what the board gives them: we run the
-- board in a real group, and no ShamanPower leader runs the totems.
local function sending()
    local S = NS.Sync
    return not NS.mock and R.grouped() and S.isHost() and SP.leader() == nil
end

-- Tells each ShamanPower shaman's ShamanPower the totems the board changed
-- for them. An element the board no longer gives them goes to none, but
-- only when it was us who set it.
function SP.push()
    if not sending() then return 0 end
    local n = 0
    local names = {}
    for name in pairs(shamans) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
        local m = R.byName(name)
        if m and m.online and SP.runs(name) and mayAssign(name) then
            local want = wanted(name)
            local had = sent[name] or {}
            sent[name] = had
            for i, element in ipairs(ELEMENTS) do
                local idx = want[element]
                if not idx and had[element] and had[element] ~= 0 then idx = 0 end
                if idx and had[element] ~= idx then
                    had[element] = idx
                    if (shamans[name].assign[element] or 0) ~= idx then
                        send(format("ASSIGN %s %d %d", name, i, idx))
                        n = n + 1
                    end
                end
            end
        end
    end
    return n
end

-- Asks the shamans we know nothing about for their SELF. Each shaman once a
-- group, a few seconds after they show up, so a raid forming asks once.
local lastAsk = -100
local ASK_GAP = 10

local function ask()
    if NS.mock or not R.grouped() then return end
    local S = NS.Sync
    local fresh = {}
    for _, m in ipairs(R.list()) do
        if m.class == "SHAMAN" and not m.me and m.online and not shamans[m.name] and not asked[m.name]
           and not S.hasAddon(m.name) then
            fresh[#fresh + 1] = m.name
        end
    end
    if #fresh == 0 then return end
    local wait = ASK_GAP - (GetTime() - lastAsk)
    if wait > 0 then
        NS.soon("spAsk", wait, ask)
        return
    end
    for _, name in ipairs(fresh) do asked[name] = true end
    lastAsk = GetTime()
    send("REQ")
end
SP.ask = ask

-- =============================================================
-- Reading
-- =============================================================
local GROUP_CHANNELS = { RAID = true, PARTY = true, INSTANCE_CHAT = true }

local function record(name)
    local s = shamans[name]
    if not s then
        s = { assign = {} }
        shamans[name] = s
    end
    return s
end

-- The board may change: what a shaman knows, their spec, or a ShamanPower
-- leader's totems. Talents and these aren't part of what makes a scan count
-- as a change, so we force it, like a hello does (Sync.lua).
local function changed()
    NS.Roster.scanSoon(0.3, true)
end

local function readSelf(m, body)
    local totems, assign, rest = body:match("^([^@]*)@([^#$]*)(.*)$")
    if not totems then return end
    local s = record(m.name)
    local known, any = {}, false
    local element = 0
    for field in (totems .. "|"):gmatch("([^|]*)|") do
        element = element + 1
        local el = ELEMENTS[element]
        if not el then break end
        if field ~= "" and field ~= "n" then
            for i = 1, #field do
                local id = BY_INDEX[el][tonumber(field:sub(i, i)) or -1]
                any = true
                if id then known[id] = true end
            end
        end
    end
    s.known = any and known or nil
    for i, el in ipairs(ELEMENTS) do
        s.assign[el] = tonumber(assign:sub(i, i)) or 0
    end
    s.free = rest:match("%$1") ~= nil
    changed()
end

local function readSpec(m, body)
    local word = body:match("^(%l+)")
    local s = record(m.name)
    s.spec = SPEC_KEY[word]
    changed()
end

-- The roster member a message names, by our roster name or the ways a
-- sender's name comes.
local function named(name)
    return R.byName(name) or NS.Sync.member(name)
end

-- Someone set `target`'s totems. A leader or assistant without our addon
-- who sets another shaman's takes over the totems.
local function assigned(from, target)
    if target.name == from.name then return end
    if NS.Sync.hasAddon(from.name) then return end
    if not ranked(from) or leaderName == from.name then return end
    leaderName = from.name
    if NS.Sync.isHost() and ranked(R.me()) then
        NS.print("%s sets totems in ShamanPower, so ShamanPower shamans keep theirs.", NS.who(from))
    end
end

local function setAssign(from, target, element, idx)
    local s = shamans[target.name]
    if not s or not element then return end
    s.assign[element] = idx
    assigned(from, target)
    changed()
end

local function readAssign(from, body)
    local name, el, idx = body:match("^(.+) (%d+) (%d+)$")
    local target = name and named(name)
    if not target then return end
    setAssign(from, target, ELEMENTS[tonumber(el)], tonumber(idx))
end

local function readAll(from, name, four)
    local target = named(name)
    local s = target and shamans[target.name]
    if not s then return end
    for i, el in ipairs(ELEMENTS) do s.assign[el] = tonumber(four:sub(i, i)) or 0 end
    assigned(from, target)
    changed()
end

local function readClear(from)
    if NS.Sync.hasAddon(from.name) then return end
    local any = false
    for name, s in pairs(shamans) do
        if ranked(from) or s.free then
            for _, el in ipairs(ELEMENTS) do s.assign[el] = 0 end
            any = true
        end
    end
    if ranked(from) then leaderName = from.name end
    if any then changed() end
end

function SP.receive(prefix, msg, channel, sender)
    if secret(prefix) or prefix ~= PREFIX or secret(msg) or type(msg) ~= "string" then return end
    if secret(channel) or not (GROUP_CHANNELS[channel] or channel == "WHISPER") then return end
    local m = NS.Sync.member(sender)
    if not m or m.me then return end
    local kind, body = msg:match("^(%u+)%s?(.*)$")
    if kind == "SELF" and m.class == "SHAMAN" then
        readSelf(m, body)
    elseif kind == "SPEC" and m.class == "SHAMAN" then
        readSpec(m, body)
    elseif not GROUP_CHANNELS[channel] then
        -- Only a shaman's own news comes by whisper. Settings for others
        -- come to the whole group.
        return
    elseif kind == "ASSIGN" then
        readAssign(m, body)
    elseif kind == "PASSIGN" then
        local name, four = body:match("^(.+)@([0-9n]*)$")
        if name then readAll(m, name, four) end
    elseif kind == "MASSIGN" then
        local name, idx = body:match("^(.+) (%d)$")
        if name then readAll(m, name, idx:rep(4)) end
    elseif kind == "CLEAR" then
        readClear(m)
    end
end

-- =============================================================
-- Events
-- =============================================================
local function reset()
    for _, t in ipairs({ shamans, sent, asked }) do
        for k in pairs(t) do t[k] = nil end
    end
    for i = #queue, 1, -1 do queue[i] = nil end
    leaderName = nil
end

NS.listen("loaded", function()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
    end
end)

NS.on("CHAT_MSG_ADDON", function(_, ...) SP.receive(...) end)

NS.listen("roster", function()
    if not R.grouped() then
        if next(shamans) or leaderName then reset() end
        return
    end
    -- Who left is forgotten, so they're asked again when they come back.
    for name in pairs(shamans) do
        if not R.byName(name) then shamans[name], sent[name] = nil, nil end
    end
    for name in pairs(asked) do
        if not R.byName(name) then asked[name] = nil end
    end
    if leaderName and not R.byName(leaderName) then leaderName = nil end
    NS.soon("spAsk", 3, ask)
end)

NS.listen("board", function()
    if next(shamans) then NS.soon("spPush", 2, SP.push) end
end)

NS.on("GROUP_LEFT", reset)
