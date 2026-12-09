-- For `plugins/markview.lua` users.
return {
    "OXY2DEV/markview.nvim",
    lazy = false,

    -- Completion for `blink.cmp`
    dependencies = { "saghen/blink.cmp" },
    keys = {
        { "<leader>M", "", desc = "+Markview" },
        { "<leader>MT", "<cmd>Markview Toggle<cr>",    desc = "Toggles preview globally" },
        { "<leader>Mt", "<cmd>Markview toggle<cr>", desc = "Toggles preview for buffer" },
        { "<leader>Ms", "<cmd>Markview splitToggle<cr>", desc = "Toggles split view" },
        { "<leader>MH", "<cmd>Markview HybridToggle<cr>", desc = "Toggles hybrid mode" },
        { "<leader>Mh", "<cmd>Markview hybridToggle<cr>", desc = "Toggles hybrid mode for buffer" },
        { "<c-m>", "<cmd>Markview hybridToggle<cr>", mode = "i", desc = "Toggles hybrid mode for buffer" },
        { "<leader>Ml", "<cmd>Markview linewiseToggle<cr>", desc = "Toggles linewise hybrid mode" },
    },
};
