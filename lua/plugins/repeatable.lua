return {
    -- Ruta local al plugin
    dir = vim.fn.stdpath("config") .. "/lua/local-plugins/repeatable.nvim",
    name = "repeatable.nvim",

    -- Importante: se carga después de flash.nvim para que ; y , convivan sin pisarse
    dependencies = { "folke/flash.nvim" },
    event = "VeryLazy",

    -- Opciones que se pasan automáticamente a require("repeatable").setup(opts)
    opts = {
        -- true (por defecto): carga los pares asimétricos base (<C-a>/<C-x>, zl/zh, zo/zc, etc.)
        -- false: solo usa la auto-detección ([x/]x, +/-, >/<) y tus extra_pairs
        use_defaults = true,

        -- Pares personalizados que NO sigan patrones automáticos (como <A-j>/<A-k> o <Leader>n/<Leader>p)
        extra_pairs = {
            -- { "<A-j>", "<A-k>" },
            -- { "<Leader>n", "<Leader>p" },
        },
    },
}
