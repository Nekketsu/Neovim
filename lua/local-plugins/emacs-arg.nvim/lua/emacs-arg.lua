local M = {}

local default_opts = {
    enable_meta = true,    -- Enable Alt+0 .. Alt+9 (<M-0>..<M-9>)
    enable_ctrl = true,    -- Enable Ctrl+0 .. Ctrl+9 (<C-0>..<C-9>)
    universal_key = '<C-u>', -- Key for universal-argument & separator (set to false to disable global map)
    modes = { 'i' },       -- Modes where keymaps will be active (e.g., { 'i', 'c' })
}

-- Normalize a key string (e.g. '<C-u>' -> internal termcode) for comparison with getchar()
local function normalize_key(key)
    if not key or key == '' then
        return nil
    end
    return vim.api.nvim_replace_termcodes(key, true, false, true)
end

-- Extract a single digit (0-9) from plain numbers, <M-n>, <C-n>, or <Nul>
local function extract_digit(char_code, char)
    -- 1. Plain digit ('0'..'9')
    if type(char) == 'string' and char:match('^%d$') then
        return char
    end

    -- 2. Some terminals send Ctrl+0 as ASCII NUL (0)
    if char_code == 0 then
        return '0'
    end

    -- 3. Meta + digit in legacy terminals using the high bit (176..185)
    if type(char_code) == 'number' and char_code >= 176 and char_code <= 185 then
        return tostring(char_code - 176)
    end

    -- 4. Translate Neovim internal keycodes into human-readable form (<C-1>, <M-1>, <Nul>, etc.)
    if type(char) == 'string' then
        local trans = vim.fn.keytrans(char)
        if trans == '<Nul>' then
            return '0'
        end
        local mod_digit = trans:match('^<[MC]%-(%d)>$')
        if mod_digit then
            return mod_digit
        end
    end

    return nil
end

local function start_universal_arg(initial_digits, initial_count, opts)
    local digits = initial_digits or ''
    local count = initial_count or 4
    local reading_digits = true

    local has_universal_map = type(opts.universal_key) == 'string' and opts.universal_key ~= ''
    local active_key = has_universal_map and opts.universal_key or '<C-u>'
    local active_term = normalize_key(active_key)

    while true do
        local display = (digits ~= '' and digits or tostring(count))
        vim.api.nvim_echo({ { active_key .. ' ' .. display, 'ModeMsg' } }, false, {})

        local ok, char_code = pcall(vim.fn.getchar)
        -- Cancel universal argument on <Esc> (27) or <C-g> (7)
        if not ok or char_code == 27 or char_code == 7 then
            vim.api.nvim_echo({ { '' } }, false, {})
            return
        end

        local char = type(char_code) == 'number' and vim.fn.nr2char(char_code) or char_code
        local digit = reading_digits and extract_digit(char_code, char) or nil

        if active_term and char == active_term then
            if digits ~= '' or not reading_digits then
                -- Stop reading digits when pressed after digits (e.g., M-1 0 <key> 1)
                reading_digits = false
            elseif has_universal_map then
                -- Multiply by 4 when pressed consecutively without digits (e.g., <key> <key>)
                count = count * 4
            end
        elseif digit then
            digits = digits .. digit
            count = tonumber(digits)
        else
            vim.api.nvim_echo({ { '' } }, false, {})
            local final_count = (digits ~= '' and tonumber(digits)) or count
            local keys = vim.api.nvim_replace_termcodes(char, true, false, true)
            vim.api.nvim_feedkeys(string.rep(keys, final_count), 'm', false)
            break
        end
    end
end

function M.setup(user_opts)
    local opts = vim.tbl_deep_extend('force', default_opts, user_opts or {})

    if type(opts.universal_key) == 'string' and opts.universal_key ~= '' then
        vim.keymap.set(opts.modes, opts.universal_key, function()
            start_universal_arg('', 4, opts)
        end, { noremap = true, silent = true, desc = 'Emacs universal-argument' })
    end

    for i = 0, 9 do
        if opts.enable_meta then
            vim.keymap.set(opts.modes, '<M-' .. i .. '>', function()
                start_universal_arg(tostring(i), i, opts)
            end, { noremap = true, silent = true, desc = 'Emacs meta-digit-argument ' .. i })
        end

        if opts.enable_ctrl then
            vim.keymap.set(opts.modes, '<C-' .. i .. '>', function()
                start_universal_arg(tostring(i), i, opts)
            end, { noremap = true, silent = true, desc = 'Emacs ctrl-digit-argument ' .. i })

            if i == 0 then
                vim.keymap.set(opts.modes, '<Nul>', function()
                    start_universal_arg('0', 0, opts)
                end, { noremap = true, silent = true, desc = 'Emacs ctrl-digit-argument 0 (Nul fallback)' })
            end
        end
    end
end

return M
