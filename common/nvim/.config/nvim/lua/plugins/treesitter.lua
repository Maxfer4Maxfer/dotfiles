return {
  {
    "nvim-treesitter/nvim-treesitter",
    branch = "main",
    build = ":TSUpdate",
    config = function()
      require("nvim-treesitter").setup()

      -- Ветка main не включает подсветку сама: делает это ядро Neovim 0.12 через
      -- vim.treesitter.start(). Для Go НЕ включаем treesitter-подсветку: её
      -- highlighter падает на injections при открытии LSP hover (K) — после чего
      -- подсветка пропадает до перезапуска. Для Go используем встроенный vim-синтаксис.
      local langs_with_ts = { "lua", "python", "bash", "json", "yaml", "markdown", "vim", "toml" }

      vim.api.nvim_create_autocmd("FileType", {
        pattern = langs_with_ts,
        callback = function()
          vim.treesitter.start()
        end,
      })
    end,
  }
}

