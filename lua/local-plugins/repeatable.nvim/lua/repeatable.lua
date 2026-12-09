local M = {}

M.last_action = nil

M.config = {
    use_defaults = true,
    extra_pairs = {},
    disabled_pairs = {},
    directional = false,
    modes = { "n", "x", "o" },
}

local ignore_next_atoms = 0
local last_was_operator = false

local flash_callbacks = {
    n = { [";"] = nil, [","] = nil },
    x = { [";"] = nil, [","] = nil },
    o = { [";"] = nil, [","] = nil },
}

M.explicit_pairs = {
    { "<C-a>", "<C-x>" },
    { "gt",    "gT" },
    { "zl",    "zh" },
    { "zL",    "zH" },
    { "<C-e>", "<C-y>" },
    { "<C-d>", "<C-u>" },
    { "zr",    "zm" },
    { "zo",    "zc" },
    { "g;",    "g," },
    { "<C-i>", "<C-o>" },
}

local lookup = {}
local invalid_lookup = {}
local disabled_lookup = {}

--- Convert human-readable key notation into Neovim internal termcodes
---@param seq string
---@return string
local function to_termcodes(seq)
    local normalized = seq:gsub("<$", "<lt>")
    return vim.api.nvim_replace_termcodes(normalized, true, true, true)
end

--- Convert raw termcodes to normalized keytrans string
---@param raw string
---@return string
local function to_norm_keytrans(raw)
    return (vim.fn.keytrans(raw):gsub("<lt>", "<"))
end

local function is_disabled(raw_lhs)
    return disabled_lookup[raw_lhs] == true
end

function M.register_pair(forward, backward)
    local fwd_raw = to_termcodes(forward)
    local bwd_raw = to_termcodes(backward)

    if is_disabled(fwd_raw) or is_disabled(bwd_raw) then
        return
    end

    lookup[fwd_raw] = { forward = fwd_raw, backward = bwd_raw, dir = 1 }
    lookup[bwd_raw] = { forward = fwd_raw, backward = bwd_raw, dir = -1 }
    invalid_lookup[fwd_raw] = nil
    invalid_lookup[bwd_raw] = nil
end

local function is_valid_command(lhs_raw, mode)
    local trans = vim.fn.keytrans(lhs_raw)
    local norm_trans = to_norm_keytrans(lhs_raw)

    if vim.fn.maparg(trans, mode) ~= "" or vim.fn.maparg(norm_trans, mode) ~= "" then
        return true
    end

    local native_patterns = {
        "^[%[%]][%[%]mMsSpP{}()%*%#/]",
        "^<[Cc]%-[Ww]>[<>%+%-]",
    }
    for _, pat in ipairs(native_patterns) do
        if norm_trans:match(pat) then
            return true
        end
    end
    return false
end

local function infer_reversible_pair(clean_lhs, mode)
    if is_disabled(clean_lhs) or invalid_lookup[clean_lhs] then
        return nil
    end

    if lookup[clean_lhs] then
        return lookup[clean_lhs]
    end

    local trans = to_norm_keytrans(clean_lhs)
    local opposite_trans = nil
    local dir = 1

    if trans:match("^%].+") then
        opposite_trans = "[" .. trans:sub(2)
        dir = 1
    elseif trans:match("^%[.+") then
        opposite_trans = "]" .. trans:sub(2)
        dir = -1
    elseif trans:match("[%+>]$") then
        opposite_trans = trans:gsub("%+$", "-"):gsub(">$", "<")
        dir = 1
    elseif trans:match("[%-<]$") then
        opposite_trans = trans:gsub("%-$", "+"):gsub("<$", ">")
        dir = -1
    end

    if not opposite_trans then
        invalid_lookup[clean_lhs] = true
        return nil
    end

    local opp_raw = to_termcodes(opposite_trans)

    if is_disabled(opp_raw) then
        invalid_lookup[clean_lhs] = true
        return nil
    end

    if is_valid_command(opp_raw, mode) then
        local fwd = (dir == 1) and clean_lhs or opp_raw
        local bwd = (dir == 1) and opp_raw or clean_lhs
        lookup[fwd] = { forward = fwd, backward = bwd, dir = 1 }
        lookup[bwd] = { forward = fwd, backward = bwd, dir = -1 }
        invalid_lookup[fwd] = nil
        invalid_lookup[bwd] = nil
        return lookup[clean_lhs]
    end

    invalid_lookup[clean_lhs] = true
    return nil
end

--- Hide flash.nvim char highlights only if the module is already loaded and active
local function hide_flash_char_highlights()
    local flash_char = package.loaded["flash.plugins.char"]
    if flash_char and flash_char.state then
        pcall(function()
            flash_char.state:hide()
        end)
    end
end

local function delegate_to_flash(is_comma, mode)
    local key = is_comma and "," or ";"
    local mode_cbs = flash_callbacks[mode] or flash_callbacks.n
    local cb = mode_cbs and mode_cbs[key]

    if type(cb) == "function" then
        cb()
        return
    end

    local ok, flash_char = pcall(require, "flash.plugins.char")
    if ok and flash_char.jump then
        flash_char.jump(key)
        return
    end

    vim.api.nvim_feedkeys(key, "n", false)
end

function M.repeat_action(is_comma)
    local mode = vim.fn.mode(1):sub(1, 1)
    if mode == "v" or mode == "V" or mode == "\22" then
        mode = "x"
    end

    if not M.last_action then
        delegate_to_flash(is_comma, mode)
        return
    end

    local action = M.last_action
    local keys_to_send

    if M.config.directional then
        keys_to_send = is_comma and action.backward or action.forward
    else
        if not is_comma then
            keys_to_send = (action.dir == 1) and action.forward or action.backward
        else
            keys_to_send = (action.dir == 1) and action.backward or action.forward
        end
    end

    local count = vim.v.count1
    local trans = vim.fn.keytrans(keys_to_send)
    local norm_trans = to_norm_keytrans(keys_to_send)

    local win_op = norm_trans:match("^<[Cc]%-[Ww]>([%+%-<>])$")
    if win_op and vim.fn.maparg(trans, mode) == "" and vim.fn.maparg(norm_trans, mode) == "" then
        vim.cmd(string.format("%dwincmd %s", count, win_op))
        return
    end

    if count == 1 then
        local map_info = vim.fn.maparg(trans, mode, false, true)
        if (not map_info or vim.tbl_isempty(map_info)) and norm_trans ~= trans then
            map_info = vim.fn.maparg(norm_trans, mode, false, true)
        end
        if map_info and type(map_info.callback) == "function" then
            map_info.callback()
            return
        end
    end

    local prefix = count > 1 and tostring(count) or ""
    ignore_next_atoms = ignore_next_atoms + 1
    vim.api.nvim_feedkeys(prefix .. keys_to_send, "m", false)
end

local function bind_repeat_keymaps()
    for _, mode in ipairs(M.config.modes) do
        flash_callbacks[mode] = flash_callbacks[mode] or {}
        for _, key in ipairs({ ";", "," }) do
            local map = vim.fn.maparg(key, mode, false, true)
            if map and type(map.callback) == "function" and not (map.desc and map.desc:match("^Repeat ")) then
                flash_callbacks[mode][key] = map.callback
            end
        end
    end

    vim.keymap.set(M.config.modes, ";", function()
        M.repeat_action(false)
    end, { desc = "Repeat reversible action or flash jump" })

    vim.keymap.set(M.config.modes, ",", function()
        M.repeat_action(true)
    end, { desc = "Repeat reverse action or flash jump" })
end

function M.setup(opts)
    M.config = vim.tbl_deep_extend("force", M.config, opts or {})

    lookup = {}
    invalid_lookup = {}
    disabled_lookup = {}

    if M.config.disabled_pairs then
        for _, key in ipairs(M.config.disabled_pairs) do
            disabled_lookup[to_termcodes(key)] = true
        end
    end

    local pairs_to_load = M.config.use_defaults and vim.deepcopy(M.explicit_pairs) or {}

    if M.config.extra_pairs then
        vim.list_extend(pairs_to_load, M.config.extra_pairs)
    end

    local unpack_fn = table.unpack or unpack
    for _, pair in ipairs(pairs_to_load) do
        M.register_pair(unpack_fn(pair))
    end

    bind_repeat_keymaps()

    local group = vim.api.nvim_create_augroup("RepeatableCmdAtom", { clear = true })

    vim.api.nvim_create_autocmd("ModeChanged", {
        group = group,
        pattern = "no*:*",
        callback = function()
            last_was_operator = true
            vim.schedule(function()
                last_was_operator = false
            end)
        end,
    })

    vim.api.nvim_create_autocmd("TextYankPost", {
        group = group,
        callback = function()
            vim.schedule(hide_flash_char_highlights)
        end,
    })

    vim.api.nvim_create_autocmd("User", {
        group = group,
        pattern = "LazyLoad",
        callback = function(ev)
            if ev.data == "flash.nvim" then
                vim.schedule(bind_repeat_keymaps)
            end
        end,
    })

    vim.api.nvim_create_autocmd("BufEnter", {
        group = group,
        callback = function()
            invalid_lookup = {}
        end,
    })

    vim.api.nvim_create_autocmd("CmdAtom", {
        group = group,
        callback = function(ev)
            local data = ev.data
            if not data or not data.lhs then
                return
            end

            if data.lhs == ";" or data.lhs == "," then
                return
            end

            if ignore_next_atoms > 0 then
                ignore_next_atoms = ignore_next_atoms - 1
                return
            end

            local raw_mode = vim.fn.mode(1)
            local mode = raw_mode:sub(1, 1)
            if mode == "v" or mode == "V" or mode == "\22" then
                mode = "x"
            end

            local clean_lhs = data.lhs:gsub("^%d+", "")

            local pair = infer_reversible_pair(clean_lhs, mode)
            if pair then
                M.last_action = pair
                last_was_operator = false
                return
            end

            local is_operator_atom = last_was_operator or data.type == "operator"
            if not is_operator_atom and clean_lhs:match("^[fFtT]") then
                M.last_action = nil
            end

            last_was_operator = false
        end,
    })

    vim.api.nvim_create_user_command("RepeatableDebug", function()
        vim.print({
            config = M.config,
            last_action = M.last_action and {
                forward = to_norm_keytrans(M.last_action.forward),
                backward = to_norm_keytrans(M.last_action.backward),
                dir = M.last_action.dir,
            } or nil,
            cached_pairs_count = vim.tbl_count(lookup) / 2,
            invalid_cache_count = vim.tbl_count(invalid_lookup),
            ignore_next_atoms = ignore_next_atoms,
            captured_flash_modes = vim.tbl_map(function(m)
                return { semicolon = m[";"] ~= nil, comma = m[","] ~= nil }
            end, flash_callbacks),
        })
    end, { desc = "Inspect repeatable.nvim state and keymaps" })
end

return M
