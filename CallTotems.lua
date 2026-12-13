-- Putting our totem assignments into Call of the Elements.
--
-- Forever's shamans have Call of the Elements (level 20), Call of the
-- Ancestors (30) and Call of the Spirits (40). Each puts down four totems
-- the shaman chose, one of each element. We set the four of Call of the
-- Elements to the totems our assignments give us, at the best rank we know.
-- An element we have no assignment for keeps the totem the shaman chose.
--
-- It never changes their Call on its own unless they asked: the Load into
-- Call button on the You page does it once, and the "Keep Call of the
-- Elements" setting (off by default) does it each time our totems change.
--
-- The game sets a Call's totem with SetMultiCastSpell(action, spell). The
-- action is a slot of the multi-cast bar: (bar - 1) * 12 + (call - 1) * 4 +
-- slot, the bar from C_ActionBar.GetMultiCastBarIndex (12 when it doesn't
-- say), and the slots go fire, earth, water, air (ShamanForever does the
-- same). It may be protected, so we only call it out of combat, and when the
-- game blocks it (ADDON_ACTION_FORBIDDEN or ADDON_ACTION_BLOCKED) we stop
-- trying until a /reload.

local _, NS = ...
local D, Du = NS.Data, NS.Duties
local readable = NS.readable
local format = string.format

local CT = {}
NS.CallTotems = CT

local CALL_OF_THE_ELEMENTS = 66842
local SLOT = { fire = 1, earth = 2, water = 3, air = 4 }
CT.SLOT = SLOT

-- Whether the game blocked SetMultiCastSpell for us.
local refused = false

local function known(spell)
    local fn = (C_SpellBook and C_SpellBook.IsSpellKnown) or _G.IsPlayerSpell or _G.IsSpellKnown
    if not fn then return false end
    local ok, yes = pcall(fn, spell)
    return ok and yes == true
end

-- Whether we're a shaman who knows Call of the Elements.
function CT.available()
    local _, class = UnitClass("player")
    return class == "SHAMAN" and known(CALL_OF_THE_ELEMENTS)
end

-- The totems the game lets a Call take for `slot`, as a set of spells, or
-- nil when it won't say.
local function slotSpells(slot)
    local fn = _G.GetMultiCastTotemSpells
    if not fn then return nil end
    local list = { pcall(fn, slot) }
    if not list[1] then return nil end
    local set, any = {}, false
    for i = 2, #list do
        local id = list[i]
        if readable(id) and type(id) == "number" then
            set[id] = true
            any = true
        end
    end
    return any and set or nil
end

-- The best rank of totem `b` we know: its spell, or nil.
local function bestRank(b, slot)
    local r = b.ranks
    if not r then return nil end
    local set = slotSpells(slot)
    for i = #r / 2, 1, -1 do
        local s = r[2 * i - 1]
        if set and set[s] or not set and known(s) then return s end
    end
    return nil
end

-- What our assignments put in each slot: { { slot, b, spell } }, by slot.
-- A totem we don't know any rank of yet is left out.
function CT.wanted()
    local list, seen = {}, {}
    for _, a in ipairs(Du.mine() or {}) do
        local b = a.buff
        local slot = b and not a.backup and b.element and SLOT[b.element]
        if slot and not seen[slot] then
            seen[slot] = true
            local spell = bestRank(b, slot)
            if spell then list[#list + 1] = { slot = slot, b = b, spell = spell } end
        end
    end
    table.sort(list, function(x, y) return x.slot < y.slot end)
    return list
end

local function action(slot)
    local bar
    if C_ActionBar and C_ActionBar.GetMultiCastBarIndex then
        local ok, v = pcall(C_ActionBar.GetMultiCastBarIndex)
        if ok and readable(v) and type(v) == "number" then bar = v end
    end
    return ((bar or 12) - 1) * 12 + slot
end
CT.action = action

-- The spell action `id` holds, or nil.
local function holds(id)
    if not GetActionInfo then return nil end
    local ok, kind, spell = pcall(GetActionInfo, id)
    if ok and readable(kind) and readable(spell) and kind == "spell" then return spell end
    return nil
end

local function spellName(x)
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(x.spell)
    return readable(name) and name or x.b.ask or x.b.name
end

-- Sets Call of the Elements to our totems. Returns what happened: "done"
-- with the totems' names, "same", "none" (no totems to load), "unknown"
-- (we don't know Call of the Elements), "combat" or "blocked".
function CT.load()
    if refused then return "blocked" end
    if not CT.available() then return "unknown" end
    local list = CT.wanted()
    if #list == 0 then return "none" end
    if InCombatLockdown() then return "combat" end
    if not _G.SetMultiCastSpell then return "blocked" end
    local names = {}
    for _, x in ipairs(list) do
        local id = action(x.slot)
        if holds(id) ~= x.spell then
            pcall(SetMultiCastSpell, id, x.spell)
            if refused then return "blocked" end
            names[#names + 1] = spellName(x)
        end
    end
    if #names == 0 then return "same" end
    return "done", names
end

local SAY = {
    same = "Call of the Elements already has your totems.",
    none = "You have no totems to load.",
    unknown = "You don't know Call of the Elements yet.",
    combat = "Can't change Call of the Elements in combat.",
    blocked = "The game blocked changing Call of the Elements.",
}

local function say(result, names)
    if result == "done" then
        NS.print("Call of the Elements: %s.", table.concat(names, ", "))
    elseif SAY[result] then
        NS.print(SAY[result])
    end
end

-- The You page's button.
function CT.press()
    say(CT.load())
end

-- =============================================================
-- Keeping it up to date
-- =============================================================
-- The totems we last put in with the setting on, so a board change that
-- leaves ours alone doesn't touch a Call they changed by hand since.
local lastAuto = nil
local pending = false

local function signature(list)
    local t = {}
    for _, x in ipairs(list) do t[#t + 1] = x.slot .. ":" .. x.spell end
    return table.concat(t, ",")
end

function CT.auto()
    if refused or NS.mock or not NS.Options.get("callTotems") or not CT.available() then return end
    local list = CT.wanted()
    if #list == 0 then return end
    local sig = signature(list)
    if sig == lastAuto then return end
    if InCombatLockdown() then
        pending = true
        return
    end
    pending = false
    local result, names = CT.load()
    if result == "done" or result == "same" then lastAuto = sig end
    if result == "done" or result == "blocked" then say(result, names) end
end

NS.listen("board", function() NS.soon("callTotems", 1, CT.auto) end)
NS.listen("option", function(key)
    if key ~= "callTotems" then return end
    lastAuto = nil
    NS.soon("callTotems", 0.2, CT.auto)
end)
NS.on("PLAYER_REGEN_ENABLED", function()
    if pending then NS.soon("callTotems", 1, CT.auto) end
end)
-- A new rank of a totem goes in too.
NS.on("SPELLS_CHANGED", function() NS.soon("callTotems", 2, CT.auto) end)

local function blocked(_, addon, fn)
    if not readable(addon) or not readable(fn) or addon ~= NS.name or type(fn) ~= "string" then return end
    if fn:find("SetMultiCastSpell", 1, true) then refused = true end
end
NS.on("ADDON_ACTION_FORBIDDEN", blocked)
NS.on("ADDON_ACTION_BLOCKED", blocked)

function CT.refused() return refused end
