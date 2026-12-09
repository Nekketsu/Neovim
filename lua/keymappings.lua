vim.keymap.set('n', '<Space>', '<Nop>')
vim.keymap.set('x', '<Leader>/', '<Esc>/\\%V', { desc = 'Search inside visual selection' })
vim.keymap.set('x', '<Leader>?', ':s/\\%V', { desc = 'Replace inside visual selection' })

-- Clear multiple cursors using <leader><C-l> while keeping gQ restore functionality
-- vim.keymap.set('n', '<leader><C-l>', '<C-l>', {
--     remap = false,
--     silent = true,
--     desc = 'Clear multiple cursors',
-- })

vim.keymap.set('n', '<leader><C-l>', '<Cmd>nohlsearch|diffupdate|call nvim_buf_clear_namespace(0, nvim_create_namespace("nvim.multicursor"), 0, -1)|normal! <C-L><CR>', {
    remap = false,
    silent = true,
    desc = 'Clear multiple cursors',
})
