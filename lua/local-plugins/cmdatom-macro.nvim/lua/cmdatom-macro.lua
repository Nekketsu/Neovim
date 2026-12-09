local M = {}

---@type vim.event.cmdatom.data[]
local atom_ring = {}
local saved_macro = nil
local selected_count = 0
local macro_win_active = false
local target_reg = '"'
local max_atoms = 20

local defaults = {
    max_atoms = 20,
    mappings = {
        open = '+',
        add = '+',
        remove = '-',
        run = '<CR>',
        yank = '<leader>ym',
    },
}

-- Helper to write steps into a Vim register
local function copy_steps_to_reg(steps, reg)
    reg = (reg and reg ~= '') and reg or '"'
    local raw_keys = {}
    for _, step in ipairs(steps) do
        raw_keys[#raw_keys + 1] = vim.keycode(step.keys or step.lhs)
    end
    -- Save as characterwise ('c') macro in the target register
    vim.fn.setreg(reg, table.concat(raw_keys), 'c')
    vim.notify(('Macro saved to register %s'):format(reg), vim.log.levels.INFO)
end

-- Build the native Ex command calling M.save()
local function build_macro_cmd(count)
    local parts = {}
    local start_idx = math.max(1, #atom_ring - count + 1)
    for i = start_idx, #atom_ring do
        local a = atom_ring[i]
        local keys = a.keys or ('%s%s'):format(a.count or '', a.lhs)
        local field = a.keys and 'keys' or 'lhs'
        parts[#parts + 1] = ('{%s=%q},'):format(field, vim.fn.keytrans(keys))
    end
    return ('lua require("cmdatom-macro").save({ %s }, %q)'):format(table.concat(parts, ' '), target_reg)
end

-- Update the current line live inside cmdwin
local function update_cmdwin_line()
    if vim.fn.getcmdwintype() == ':' then
        vim.api.nvim_set_current_line(build_macro_cmd(selected_count))
        vim.cmd('normal! $')
    end
end

-- Add `count` atoms to the live cmdwin line
local function add_atoms()
    local c = vim.v.count1
    selected_count = math.min(#atom_ring, selected_count + c)
    update_cmdwin_line()
end

-- Remove `count` atoms from the live cmdwin line
local function remove_atoms()
    local c = vim.v.count1
    selected_count = math.max(0, selected_count - c)
    update_cmdwin_line()
end

-- Open cmdwin pre-populated with `count` atoms targeting `reg`
local function open_macro_win()
    local c = vim.v.count1
    local r = vim.v.register
    vim.schedule(function()
        if #atom_ring == 0 then
            vim.notify('No CmdAtoms recorded yet', vim.log.levels.WARN)
            return
        end
        target_reg = r
        selected_count = math.min(c, #atom_ring)
        macro_win_active = true
        local cmd = build_macro_cmd(selected_count)
        -- Open command-line and enter cmdwin via <C-f>
        vim.api.nvim_feedkeys((':%s%s'):format(cmd, vim.keycode('<C-f>')), 'n', false)
    end)
end

-- Copy the currently saved macro directly to `reg`
local function yank_macro()
    if not saved_macro or #saved_macro == 0 then
        vim.notify('No saved atom macro to copy', vim.log.levels.WARN)
        return
    end
    copy_steps_to_reg(saved_macro, vim.v.register)
end

-- Execute the saved macro `count` times
local function run_macro(run_key)
    -- Preserve native behavior in quickfix, location list, or cmdwin
    if vim.fn.getcmdwintype() ~= '' or vim.bo.buftype == 'quickfix' then
        vim.api.nvim_feedkeys(vim.keycode(run_key), 'n', false)
        return
    end

    if not saved_macro or #saved_macro == 0 then
        vim.api.nvim_feedkeys(vim.keycode(run_key), 'n', false)
        return
    end

    local c = vim.v.count1
    vim.schedule(function()
        for _ = 1, c do
            for _, step in ipairs(saved_macro) do
                vim.api.nvim_feedkeys(vim.keycode(step.keys or step.lhs), step.keys and 'n' or 'm', false)
            end
        end
    end)
end

--- Called natively when pressing <CR> inside cmdwin
---@param steps table[]
---@param reg? string
function M.save(steps, reg)
    saved_macro = steps
    copy_steps_to_reg(steps, reg)
end

--- Setup plugin options and mappings
---@param opts? { max_atoms?: integer, mappings?: false|{ open?: string|false, add?: string|false, remove?: string|false, run?: string|false, yank?: string|false } }
function M.setup(opts)
    local config = vim.tbl_deep_extend('force', defaults, opts or {})
    max_atoms = config.max_atoms

    -- If mappings == false, resolve to an empty table so all keymaps are skipped
    local mappings = config.mappings == false and {} or config.mappings

    -- Automatically ignore all configured mapping keys so they aren't recorded as atoms
    local ignored = {}
    for _, key in pairs(mappings) do
        if type(key) == 'string' and key ~= '' then
            ignored[vim.keycode(key)] = true
        end
    end

    if mappings.open then
        vim.keymap.set('n', mappings.open, open_macro_win, { desc = 'Build CmdAtom macro' })
    end

    if mappings.run then
        vim.keymap.set('n', mappings.run, function()
            run_macro(mappings.run)
        end, { desc = 'Run saved CmdAtom macro' })
    end

    if mappings.yank then
        vim.keymap.set('n', mappings.yank, yank_macro, { desc = 'Yank CmdAtom macro to register' })
    end

    local group = vim.api.nvim_create_augroup('CmdAtomMacro', { clear = true })

    vim.api.nvim_create_autocmd('CmdAtom', {
        group = group,
        callback = function(ev)
            if not ignored[ev.data.lhs] and vim.fn.getcmdwintype() == '' then
                atom_ring[#atom_ring + 1] = ev.data
                if #atom_ring > max_atoms then
                    table.remove(atom_ring, 1)
                end
            end
        end,
    })

    vim.api.nvim_create_autocmd('CmdwinEnter', {
        group = group,
        callback = function(ev)
            if not macro_win_active then
                return
            end
            -- Buffer-local mappings inside cmdwin; <CR> remains completely native
            if mappings.add then
                vim.keymap.set('n', mappings.add, add_atoms, { buffer = ev.buf, desc = 'Add CmdAtoms to macro' })
            end
            if mappings.remove then
                vim.keymap.set('n', mappings.remove, remove_atoms,
                    { buffer = ev.buf, desc = 'Remove CmdAtoms from macro' })
            end
        end,
    })

    vim.api.nvim_create_autocmd('CmdwinLeave', {
        group = group,
        callback = function()
            macro_win_active = false
            selected_count = 0
        end,
    })
end

return M
