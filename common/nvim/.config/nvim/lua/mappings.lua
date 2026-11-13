local keymap = vim.keymap.set
local opts = { noremap = true, silent = true }

-- General
keymap("n", "<leader><space>", "<cmd>nohlsearch<CR>", opts)

-- Folding
keymap("n", "zR", function() require("ufo").openAllFolds() end, opts)
keymap("n", "zM", function() require("ufo").closeAllFolds() end, opts)

-- Buffers
keymap("n", "<leader>bn", "<cmd>bnext<CR>", opts)
keymap("n", "<leader>bp", "<cmd>bprevious<CR>", opts)
keymap("n", "<leader>bd", "<cmd>bd<CR>", opts)

-- Reload config. The config is split into modules, and require() caches them, so
-- sourcing init.lua alone would not re-apply settings/mappings. Reload the plugins
-- through lazy, then re-source the two local modules explicitly.
keymap("n", "<leader>sv", function()
    vim.cmd("Lazy! reload")
    for _, mod in ipairs({ "settings", "mappings" }) do
        package.loaded[mod] = nil
        require(mod)
    end
end, opts)

-- Copy full path
keymap("n", "<leader>cp", function() vim.fn.setreg("+", vim.fn.expand("%:p")) end, opts)
