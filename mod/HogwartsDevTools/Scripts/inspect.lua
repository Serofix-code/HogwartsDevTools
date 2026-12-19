-- F9: writes everything we can see about the NPC closest to the middle of the screen
-- into UE4SS.log: class chain, properties, UFunctions, and the game's own state objects.
-- This is how the game specific parts (health, AI, names) get found.

local U = require("util")
local freecam = require("freecam")

local M = {}

local INTERESTING = { "health", "stat", "ai", "brain", "behavior", "activity", "schedule",
    "npc", "combat", "damage", "life", "perception", "task", "state", "anim", "mesh", "lod" }

local function interesting(name)
    local n = name:lower()
    for _, k in ipairs(INTERESTING) do
        if n:find(k, 1, true) then return true end
    end
    return false
end

local SIMPLE = { FloatProperty = true, DoubleProperty = true, IntProperty = true, ByteProperty = true,
    BoolProperty = true, NameProperty = true, StrProperty = true, EnumProperty = true, Int8Property = true,
    UInt16Property = true, UInt32Property = true, Int64Property = true, ObjectProperty = true }

local function elem_string(e)
    if type(e) == "userdata" and e.get then e = U.try(function() return e:get() end) end
    local t = type(e)
    if t == "number" or t == "boolean" or t == "string" then return tostring(e) end
    if U.valid(e) then return U.try(function() return e:GetFName():ToString() end) or "?" end
    return "?"
end

local function array_string(obj, pname)
    local arr = U.try(function() return obj[pname] end)
    if arr == nil then return "" end
    local items, n = {}, 0
    if type(arr) == "table" then
        n = #arr
        for i = 1, math.min(n, 16) do items[#items + 1] = elem_string(arr[i]) end
    else
        n = U.try(function() return arr:GetArrayNum() end) or 0
        U.try(function()
            arr:ForEach(function(i, e)
                if #items < 16 then items[#items + 1] = elem_string(e) end
            end)
        end)
    end
    return string.format(" [%d] %s%s", n, table.concat(items, ", "), n > 16 and ", ..." or "")
end

local function value_string(obj, pname, ptype)
    if ptype == "ArrayProperty" then return array_string(obj, pname) end
    if not SIMPLE[ptype] then return "" end
    local v = U.try(function() return obj[pname] end)
    if v == nil then return "" end
    local t = type(v)
    if t == "number" or t == "boolean" then return " = " .. tostring(v) end
    if t == "string" then return " = \"" .. v .. "\"" end
    if ptype == "NameProperty" then return " = " .. (U.try(function() return v:ToString() end) or "?") end
    if ptype == "StrProperty" then return " = \"" .. (U.try(function() return v:ToString() end) or "?") .. "\"" end
    if ptype == "ObjectProperty" then
        if U.valid(v) then return " = " .. (U.try(function() return v:GetFName():ToString() end) or "?") end
        return " = null"
    end
    return ""
end

-- Engine base classes we already know, so the log stays readable.
local STOP = { Object = true, ActorComponent = true, SceneComponent = true, PrimitiveComponent = true,
    MeshComponent = true, SkinnedMeshComponent = true, SkeletalMeshComponent = true,
    Actor = true, Pawn = true, Character = true, Controller = true }

local function dump_props(obj, indent)
    local cls = U.try(function() return obj:GetClass() end)
    while U.valid(cls) do
        local cname = U.try(function() return cls:GetFName():ToString() end) or "?"
        if STOP[cname] then break end
        U.log("%s-- props of %s", indent, cname)
        U.try(function()
            cls:ForEachProperty(function(prop)
                local pname = prop:GetFName():ToString()
                local ptype = U.try(function() return prop:GetClass():GetFName():ToString() end) or "?"
                U.log("%s   %s : %s%s", indent, pname, ptype, value_string(obj, pname, ptype))
            end)
        end)
        cls = U.try(function() return cls:GetSuperStruct() end)
    end
end

local function dump_functions(obj, indent)
    local cls = U.try(function() return obj:GetClass() end)
    while U.valid(cls) do
        local cname = U.try(function() return cls:GetFName():ToString() end) or "?"
        if STOP[cname] then break end
        local names = {}
        U.try(function()
            cls:ForEachFunction(function(f) names[#names + 1] = f:GetFName():ToString() end)
        end)
        if #names > 0 then
            table.sort(names)
            U.log("%s-- functions of %s: %s", indent, cname, table.concat(names, ", "))
        end
        cls = U.try(function() return cls:GetSuperStruct() end)
    end
end

local function class_chain(obj)
    local parts = {}
    local cls = U.try(function() return obj:GetClass() end)
    while U.valid(cls) and #parts < 16 do
        parts[#parts + 1] = U.try(function() return cls:GetFName():ToString() end) or "?"
        cls = U.try(function() return cls:GetSuperStruct() end)
    end
    return table.concat(parts, " > ")
end

-- Object properties on Hogwarts Legacy NPCs that hold their state, AI and identity.
local SUBOBJECTS = { "CachedCharacterStateInfo", "ManagedCharacter", "BTComponent", "BlackboardComp",
    "SocialAgentComponent", "NPCComponent", "CCComponent", "CharacterStateComponent", "ObjectStateComponent",
    "EnemyStateComponent", "CognitionComponent", "AnimationArchitectComponent", "AblAbilityComponent" }

local function components(actor)
    local list = {}
    local comp_class = U.class("/Script/Engine.ActorComponent")
    U.try_logged("K2_GetComponentsByClass", function()
        -- UE4SS hands the returned TArray back as a plain Lua table here.
        local arr = actor:K2_GetComponentsByClass(comp_class)
        for i = 1, #arr do
            local c = arr[i]
            if type(c) == "userdata" and c.get then c = U.try(function() return c:get() end) or c end
            if U.valid(c) then list[#list + 1] = c end
        end
    end)
    return list
end

local function pick_target()
    local pc = U.pc()
    if not pc then return nil end
    local pcm = pc.PlayerCameraManager
    local eye = freecam.location() or U.try(function() return U.to_vec(pcm:GetCameraLocation()) end)
    local rot = freecam.rotation() or U.try(function() return pcm:GetCameraRotation() end)
    if not eye or not rot then return nil end
    local fwd = U.basis(rot)
    local player = U.pawn()
    local best, best_score = nil, -1
    for _, a in ipairs((U.all_characters())) do
        if U.valid(a) and a ~= player then
            local loc = U.try(function() return U.to_vec(a:K2_GetActorLocation()) end)
            if loc then
                local d = U.dist(loc, eye)
                if d > 1 and d < 5000 then
                    local dot = ((loc.X - eye.X) * fwd.X + (loc.Y - eye.Y) * fwd.Y + (loc.Z - eye.Z) * fwd.Z) / d
                    if dot > best_score then best, best_score = a, dot end
                end
            end
        end
    end
    if best_score < 0.9 then return nil end
    return best
end

M.pick_target = pick_target
M.dump_props = dump_props
M.dump_functions = dump_functions
M.class_chain = class_chain

-- Dump any object to the log.
function M.object(obj, label)
    U.log("================ OBJECT %s %s", label or "", obj:GetFullName())
    U.log("class chain: %s", class_chain(obj))
    dump_props(obj, "")
    dump_functions(obj, "")
    U.log("================ END OBJECT")
end

-- F10: dumps the Alohomora lockpick minigame while it's open, plus the lock it belongs to.
-- FindFirstOf walks all objects on this game (slow), which is fine for one key press.
function M.lockpick()
    U.log("================ LOCKPICK PROBE")
    local found = false
    for _, cname in ipairs({ "BP_AlohomoraLock_C", "LockableComponent", "LockableManager" }) do
        local obj = U.try(function() return FindFirstOf(cname) end)
        if U.valid(obj) then
            found = true
            M.object(obj, cname)
            if cname == "BP_AlohomoraLock_C" then
                local owner = U.try(function() return obj:GetOwner() end)
                if U.valid(owner) then U.log("lock owner: %s", owner:GetFullName()) end
                for _, c in ipairs(components(obj)) do
                    U.log("lock component %s : %s", U.name(c), class_chain(c))
                end
            end
        else
            U.log("no %s found", cname)
        end
    end
    if not found then U.log("nothing lock related found, open the minigame first") end
    U.log("================ END LOCKPICK PROBE")
end

-- Also F10: dumps the closest puzzle door (Arithmancy for now) and the actors around it.
function M.puzzle()
    U.log("================ PUZZLE PROBE")
    local pawn = U.pawn()
    local ploc = pawn and U.try(function() return U.to_vec(pawn:K2_GetActorLocation()) end)
    if not ploc then U.log("no player") return end

    -- Everything within 15 m whose class name looks like a puzzle.
    local near = {}
    local actors, how = U.all_actors("/Script/Engine.Actor", "Actor")
    for _, a in ipairs(actors) do
        if U.valid(a) then
            local cname = U.class_name(a)
            local l = cname:lower()
            if l:find("arith", 1, true) or l:find("puzzle", 1, true) or l:find("riddle", 1, true) then
                local loc = U.try(function() return U.to_vec(a:K2_GetActorLocation()) end)
                local d = loc and U.dist(loc, ploc)
                if d and d < 1500 then near[#near + 1] = { a = a, d = d, cname = cname } end
            end
        end
    end
    table.sort(near, function(x, y) return x.d < y.d end)
    U.log("%d actors searched via %s, %d puzzle actors within 15 m", #actors, how, #near)
    for _, n in ipairs(near) do
        U.log("  %.1f m  %s  (%s)", n.d / 100, n.a:GetFullName(), class_chain(n.a))
    end

    local seen = {}
    for _, n in ipairs(near) do
        if not seen[n.cname] then
            seen[n.cname] = true
            M.object(n.a, n.cname)
            for _, c in ipairs(components(n.a)) do
                U.log("component %s : %s", U.name(c), class_chain(c))
                dump_props(c, "   ")
                dump_functions(c, "   ")
                local inst = U.try(function() return c:GetAnimInstance() end)
                if U.valid(inst) then
                    U.log("   anim instance: %s", class_chain(inst))
                    dump_props(inst, "      ")
                end
            end
        end
    end
    if #near == 0 then U.log("no puzzle actor near you, stand at the door and try again") end
    U.log("================ END PUZZLE PROBE")
end

function M.run(target)
    target = target or pick_target()
    if not target then U.log("inspect: no NPC near the middle of the screen") return end

    U.log("================ INSPECT %s", target:GetFullName())
    U.log("class chain: %s", class_chain(target))
    dump_props(target, "")
    dump_functions(target, "")

    for _, pname in ipairs(SUBOBJECTS) do
        local sub = U.try(function() return target[pname] end)
        if U.valid(sub) then
            U.log("---- %s = %s", pname, class_chain(sub))
            dump_props(sub, "   ")
            dump_functions(sub, "   ")
        end
    end

    for _, c in ipairs(components(target)) do
        local cname = U.class_name(c)
        local name = U.name(c)
        U.log("component %s : %s", name, class_chain(c))
        if interesting(cname) or interesting(name) then dump_props(c, "   ") end
    end

    local inst = U.try(function() return target.Mesh:GetAnimInstance() end)
    if U.valid(inst) then U.log("anim instance: %s", class_chain(inst)) end
    U.log("================ END INSPECT")
end

return M
