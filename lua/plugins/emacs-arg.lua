return {
    dir = vim.fn.stdpath("config") .. "/lua/local-plugins/emacs-arg.nvim",
    opts = {
        enable_meta = false,
        enable_ctrl = false,
        universal_key = '<M-u>',
        modes = { 'i' },
    }
}
