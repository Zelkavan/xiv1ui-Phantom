--[[
* xiv1ui - Phantom Sets window (Gear-swap style, without swapping): virtual gear contexts per main
* job. Main Menu » Phantom Sets, or /xiv1ui phantom.
* Left: contexts (Always-On, Precast, Midcast, Weaponskill, Job Ability, Ranged Attack) with how
* many slots each fills. Centre: the same 4x4 paper doll as Gear, showing what the selected context
* grants — not what's worn. Right: candidates from your bags for the selected slot; Enter puts the
* item into the set, Delete (or right-click on a tile) clears it, "Import equipped" copies what
* you're actually wearing. Sets are saved per character; the server applies them on top of the
* always-worn gear in a later step.
--]]

local ui      = require('core.ui');
local draw    = require('core.draw');
local text    = require('core.text');
local phantom = require('core.phantom');

local M = {};

-- Same 4x4 doll layout as Gear: weapons / head-neck-ears / body-hands-rings / back-waist-legs-feet
local SLOTS = {
    { id = 0,  name = 'main',  label = 'Main Hand' }, { id = 1,  name = 'sub',   label = 'Off Hand' },
    { id = 2,  name = 'range', label = 'Ranged' },    { id = 3,  name = 'ammo',  label = 'Ammo' },
    { id = 4,  name = 'head',  label = 'Head' },      { id = 9,  name = 'neck',  label = 'Neck' },
    { id = 11, name = 'ear1',  label = 'Left Ear' },  { id = 12, name = 'ear2',  label = 'Right Ear' },
    { id = 5,  name = 'body',  label = 'Body' },      { id = 6,  name = 'hands', label = 'Hands' },
    { id = 13, name = 'ring1', label = 'Left Ring' }, { id = 14, name = 'ring2', label = 'Right Ring' },
    { id = 15, name = 'back',  label = 'Back' },      { id = 10, name = 'waist', label = 'Waist' },
    { id = 7,  name = 'legs',  label = 'Legs' },      { id = 8,  name = 'feet',  label = 'Feet' },
};
local BAGS = { 0, 8, 10, 11, 12, 13, 14, 15, 16 };   -- inventory and wardrobes (same as Gear)
local JOBS = {
    [1] = 'Warrior', [2] = 'Monk', [3] = 'White Mage', [4] = 'Black Mage', [5] = 'Red Mage',
    [6] = 'Thief', [7] = 'Paladin', [8] = 'Dark Knight', [9] = 'Beastmaster', [10] = 'Bard',
    [11] = 'Ranger', [12] = 'Samurai', [13] = 'Ninja', [14] = 'Dragoon', [15] = 'Summoner',
    [16] = 'Blue Mage', [17] = 'Corsair', [18] = 'Puppetmaster',
};
local ROWS = 13;

local win = { id = 'phantom', title = 'Phantom Sets', w = 940, h = 560,
              ctx = 1, slot = 1, focus = 'ctx', sel = 1, first = 0 };

local function player_job()
    local p = AshitaCore:GetMemoryManager():GetPlayer();
    return (p and p:GetMainJob() or 1);
end

local function context()
    return phantom.CONTEXTS[win.ctx];
end

local function candidates(slot)
    local inv = AshitaCore:GetMemoryManager():GetInventory();
    local r = AshitaCore:GetResourceManager();
    local player = AshitaCore:GetMemoryManager():GetPlayer();
    local job, lvl = player:GetMainJob(), player:GetMainJobLevel();
    local set = phantom.get(player_job(), context().id);
    local out, seen = {}, {};
    for _, bag in ipairs(BAGS) do
        local max = inv:GetContainerCountMax(bag) or 0;
        for i = 1, max do
            local e = inv:GetContainerItem(bag, i);
            if e and e.Id ~= 0 and e.Id ~= 65535 and not seen[e.Id] then
                local it = r:GetItemById(e.Id);
                if it and it.Slots and bit.band(it.Slots, bit.lshift(1, slot.id)) ~= 0 then
                    seen[e.Id] = true;
                    local ok = bit.band(it.Jobs or 0, bit.lshift(1, job)) ~= 0 and (it.Level or 0) <= lvl;
                    out[#out + 1] = { id = e.Id, name = it.Name[1], usable = ok,
                                      equipped = (e.Id == phantom.equipped(slot.id)),
                                      in_set = (e.Id == set[slot.id]) };
                end
            end
        end
    end
    table.sort(out, function (a, b)
        if a.in_set ~= b.in_set then return a.in_set; end
        if a.equipped ~= b.equipped then return a.equipped; end
        return a.name < b.name;
    end);
    return out;
end

local function refresh(w)
    w.items = candidates(SLOTS[w.slot]);
    w.sel = 1; w.first = 0;
end

local function clear_slot(w)
    phantom.set(player_job(), context().id, SLOTS[w.slot].id, nil);
    refresh(w);
end

local function assign(w)
    local c = (w.items or {})[w.sel];
    if not c then return; end
    phantom.set(player_job(), context().id, SLOTS[w.slot].id, c.id);
    refresh(w);
end

local function import_equipped(w)
    phantom.import_equipped(player_job(), context().id);
    refresh(w);
end

win.on_open = function (w) refresh(w); end;

win.draw = function (w, x, y)
    local job = player_job();
    local ctx = context();
    local set = phantom.get(job, ctx.id);

    -- left: per-job context list
    local jo = ui.label('pjob', 'label', { font_height = 16, font_color = 0xFFF0DCA0 });
    text.draw(jo, JOBS[job] or ('Job ' .. job), x + 26, y + 48, 'baseline');
    ui.header('pctx', 'Contexts', x + 26, y + 72, 200);
    local items = {};
    for i, c in ipairs(phantom.CONTEXTS) do
        items[i] = { label = c.label, right = string.format('%d/16', phantom.count(job, c.id)),
                     color = (c.id == 'always') and 0xFF9BE08C or nil };
    end
    w.ctx_rows = ui.list(w, 'pctx', items, w.ctx, x + 30, y + 80, 210, 26, #items, 0,
                         w.focus == 'ctx' and ui.top() == w);

    -- centre: the paper doll of the selected context
    local dx, dy = x + 260, y + 70;
    ui.header('pdoll', ctx.label, dx - 6, y + 62, 280);
    w.tiles = {};
    for i, s in ipairs(SLOTS) do
        local c, r = (i - 1) % 4, math.floor((i - 1) / 4);
        local tx, ty = dx + c * 54, dy + r * 70;
        w.tiles[i] = { tx, ty, 44, 44 };
        if i == w.slot then
            local rw, rh = require('core.layout').size('row_sel');
            draw.nine('row_sel', tx - 4, ty - 4, 52, 52, 6, rw, rh, w.focus == 'doll' and 0xFFFFFFFF or 0x90FFFFFF);
            if w.focus == 'doll' then draw.image('cursor_gold', tx - 30, ty + 12); end
        end
        draw.image('slot_square', tx, ty);
        if set[s.id] then draw.entry(draw.item_icon(set[s.id]), tx + 6, ty + 6, 32, 32); end
        local o = ui.label('pslot' .. i, 'slotkey', { font_height = 12, font_alignment = text.align.Center });
        text.draw(o, s.label, tx + 22, ty + 60, 'baseline');
    end

    -- right: candidates for the selected slot
    local lx = x + 490;
    ui.header('plist', SLOTS[w.slot].label, lx, y + 62, 420);
    local rows = {};
    for i, c in ipairs(w.items or {}) do
        rows[i] = { label = c.name, indent = 26,
                    right = c.in_set and 'In set' or (c.equipped and 'Equipped' or nil),
                    color = c.in_set and 0xFFF0DCA0 or (c.equipped and 0xFF9BE08C or
                           (c.usable and 0xFFF4F0E6 or 0xFFA07070)) };
    end
    if #rows == 0 then rows[1] = { label = '(nothing for this slot)', disabled = true }; end
    if w.sel > w.first + ROWS then w.first = w.sel - ROWS; end
    if w.sel <= w.first then w.first = w.sel - 1; end
    w.rows = ui.list(w, 'phantom', rows, w.sel, lx + 10, y + 76, 400, 26, ROWS, w.first,
                     w.focus == 'list' and ui.top() == w);
    for r = 1, math.min(ROWS, #(w.items or {}) - w.first) do
        draw.entry(draw.item_icon(w.items[r + w.first].id), lx + 16, y + 78 + (r - 1) * 26, 20, 20);
    end

    -- footer: import button + hints
    w.import_btn = ui.button('pimp', 'Import equipped', x + 26, y + w.h - 52, 150);
    local hint = ui.label('phint', 'small', { font_height = 14, font_color = 0xFFB8C0D8 });
    text.draw(hint, 'Enter: assign   Delete: clear slot   Right-click tile: clear   Import equipped: copy what you wear', lx, y + w.h - 18, 'baseline');
end

win.key = function (w, vk)
    if w.focus == 'ctx' then
        if vk == ui.VK.UP then w.ctx = (w.ctx - 2) % #phantom.CONTEXTS + 1; refresh(w);
        elseif vk == ui.VK.DOWN then w.ctx = w.ctx % #phantom.CONTEXTS + 1; refresh(w);
        elseif vk == ui.VK.RIGHT or vk == ui.VK.RETURN then w.focus = 'doll';
        elseif vk == ui.VK.ESCAPE then return false; end
    elseif w.focus == 'doll' then
        local c, r = (w.slot - 1) % 4, math.floor((w.slot - 1) / 4);
        if vk == ui.VK.LEFT then
            if c == 0 then w.focus = 'ctx'; else c = c - 1; end
        elseif vk == ui.VK.RIGHT then
            if c == 3 then w.focus = 'list'; else c = c + 1; end
        elseif vk == ui.VK.UP then r = (r - 1) % 4;
        elseif vk == ui.VK.DOWN then r = (r + 1) % 4;
        elseif vk == ui.VK.RETURN then w.focus = 'list'; return true;
        elseif vk == ui.VK.DELETE then clear_slot(w);
        elseif vk == ui.VK.ESCAPE then return false; end
        local ns = r * 4 + c + 1;
        if ns ~= w.slot then w.slot = ns; refresh(w); end
    else
        local n = #(w.items or {});
        if vk == ui.VK.UP then w.sel = math.max(1, w.sel - 1);
        elseif vk == ui.VK.DOWN then w.sel = math.min(math.max(1, n), w.sel + 1);
        elseif vk == ui.VK.RETURN then assign(w);
        elseif vk == ui.VK.DELETE then clear_slot(w);
        elseif vk == ui.VK.LEFT or vk == ui.VK.ESCAPE then w.focus = 'doll'; end
    end
    return true;
end

win.click = function (w, mx, my, button)
    -- footer button
    if ui.hit(w.import_btn, mx, my) then import_equipped(w); return true; end
    -- paper doll (right-click clears)
    for i, t in ipairs(w.tiles) do
        if ui.hit(t, mx, my) then
            if button == 2 then w.slot = i; clear_slot(w);
            else w.slot = i; w.focus = 'list'; refresh(w); end
            return true;
        end
    end
    -- context list
    for _, r in ipairs(w.ctx_rows or {}) do
        if ui.hit(r, mx, my) then w.ctx = r[5]; w.focus = 'ctx'; refresh(w); return true; end
    end
    -- candidate list
    for _, r in ipairs(w.rows or {}) do
        if ui.hit(r, mx, my) then
            if w.sel == r[5] and w.focus == 'list' then assign(w);
            else w.sel = r[5]; w.focus = 'list'; end
            return true;
        end
    end
end

function M.open() ui.open(win); end
function M.toggle() ui.toggle(win); end

return M;
