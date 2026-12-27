vim.g.mapleader = "\\"
vim.g.maplocalleader = "\\"
vim.g.have_nerd_font = false
vim.o.breakindent = true
vim.opt.number = true
vim.opt.relativenumber = true
vim.opt.mouse = "a"
vim.opt.ruler = true
vim.opt.wrap = false
vim.opt.tabstop = 4
vim.opt.softtabstop = 4
vim.opt.shiftwidth = 2
vim.opt.expandtab = true
vim.opt.splitright = true
vim.opt.splitbelow = true
vim.opt.hlsearch = true
vim.opt.ignorecase = true
vim.opt.smartcase = true
vim.opt.termguicolors = true
vim.opt.updatetime = 100
vim.opt.swapfile = false
vim.opt.laststatus = 2
vim.opt.undofile = false
vim.o.signcolumn = 'yes'
-- 'exrc' loads project-local .nvim.lua/.exrc from the current directory. In Nvim it is
-- gated by the trust list (:trust), so 'secure' is not needed here and only gets in the way
-- of the project config actually being applied.
vim.o.exrc = true

vim.o.list = true
vim.opt.listchars = {
    tab = '  ',
    trail = '·',
    extends = '⟩',
    precedes = '⟨',
    nbsp = '␣',
}
vim.api.nvim_create_autocmd("InsertEnter", {
    pattern = "*",
    callback = function()
        vim.opt_local.list = false
    end,
})

vim.api.nvim_create_autocmd("InsertLeave", {
    pattern = "*",
    callback = function()
        if vim.bo.buftype ~= "terminal" then
            vim.opt_local.list = true
        end
    end,
})

vim.o.scrolloff = 4

-- Go uses tabs with a tab width of 8 (gofmt/gopls write one tab per indent level).
-- Without this the editor writes spaces and every format-on-save turns them back
-- into tabs, so the buffer and the file on disk keep disagreeing.
vim.api.nvim_create_autocmd("FileType", {
    pattern = { "go", "gomod", "gowork", "gotmpl" },
    callback = function()
        vim.opt_local.expandtab = false
        vim.opt_local.tabstop = 8
        vim.opt_local.shiftwidth = 8
        vim.opt_local.softtabstop = 0
    end,
})

-- gopls serves Go templates as their own filetype; register it so the file type
-- is known to Neovim (otherwise :checkhealth warns about an unknown filetype)
-- and the treesitter parser can be picked up for them.
vim.filetype.add({
    extension = { gotmpl = "gotmpl" },
})

-- Folding (nvim-ufo)
vim.opt.foldcolumn = "0"
vim.opt.foldlevel = 99
vim.opt.foldlevelstart = 99
vim.opt.foldenable = true

vim.api.nvim_set_hl(0, 'TabLineFill', { underline = true })
vim.api.nvim_create_autocmd({ "CursorHold", "TextChanged", "TextChangedI" }, {
    pattern = "*",
    command = "silent! update",
})

vim.api.nvim_create_autocmd('TextYankPost', {
    desc = 'Highlight when yanking (copying) text',
    group = vim.api.nvim_create_augroup('kickstart-highlight-yank', { clear = true }),
    callback = function()
        vim.hl.on_yank()
    end,
})

-- A plain `y` also goes to the system clipboard over OSC 52: through tmux (set-clipboard on) and ssh to iTerm2.
-- Neovim's own OSC 52, not a clipboard tool, so a yank in the dev VM lands on the Mac too.
vim.api.nvim_create_autocmd('TextYankPost', {
    desc = 'Copy yanks to the system clipboard',
    callback = function()
        if vim.v.event.operator == 'y' and vim.v.event.regname == '' then
            require('vim.ui.clipboard.osc52').copy('+')(vim.v.event.regcontents)
        end
    end,
})
