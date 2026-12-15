--[[
* xiv1ui - Phantom Sets data (client side).
*
* Stores, per main job, virtual gear "contexts" — Always-On, Precast, Midcast, Weaponskill,
* Job Ability, Ranged — each a slot-id -> item-id map. Edited in ui/win_phantom.lua, saved per
* character via core.store, and in a later step sent to the server, which folds the sets' stats
* onto the player without ever changing the equipped gear.
--]]

local store = require('core.store');

local phantom = {};

phantom.CONTEXTS = {
    { id = 'always',  label = 'Always-On' },
    { id = 'precast', label = 'Precast' },
    { id = 'midcast', label = 'Midcast' },
    { id = 'ws',      label = 'Weaponskill' },
    { id = 'ja',      label = 'Job Ability' },
    { id = 'ranged',  label = 'Ranged Attack' },
};

-- The item currently occupying a real equipment slot (nil when empty).
function phantom.equipped(slot_id)
    local inv = AshitaCore:GetMemoryManager():GetInventory();
    local e = inv:GetEquippedItem(slot_id);
    if e == nil or e.Index == 0 then return nil; end
    local bag, idx = bit.rshift(bit.band(e.Index, 0xFF00), 8), bit.band(e.Index, 0xFF);
    local it = inv:GetContainerItem(bag, idx);
    if it == nil or it.Id == 0 then return nil; end
    return it.Id;
end

-- Per-job table of contexts; creates the intermediate tables on demand.
function phantom.job_sets(job)
    local d = store.data;
    d.phantom = d.phantom or {};
    d.phantom[job] = d.phantom[job] or {};
    return d.phantom[job];
end

-- Slot map for one context of one job (empty table when unused).
function phantom.get(job, ctx)
    local j = phantom.job_sets(job);
    j[ctx] = j[ctx] or {};
    return j[ctx];
end

-- Assign (itemId) or clear (nil) one slot of one context; saves immediately.
function phantom.set(job, ctx, slot, itemId)
    local s = phantom.get(job, ctx);
    if itemId == nil or itemId == 0 then s[slot] = nil; else s[slot] = itemId; end
    store.save();
end

-- Number of filled slots in a context (for the context list).
function phantom.count(job, ctx)
    local n = 0;
    for _ in pairs(phantom.get(job, ctx)) do n = n + 1; end
    return n;
end

-- Copy everything the character is actually wearing into a context.
function phantom.import_equipped(job, ctx)
    for slot = 0, 15 do
        local id = phantom.equipped(slot);
        if id then phantom.get(job, ctx)[slot] = id; end
    end
    store.save();
end

-- Whole per-job snapshot (the payload the server sync will eventually consume).
function phantom.export(job)
    local out = {};
    for _, c in ipairs(phantom.CONTEXTS) do
        local s = {};
        for slot, id in pairs(phantom.get(job, c.id)) do s[slot] = id; end
        out[c.id] = s;
    end
    return out;
end

return phantom;
