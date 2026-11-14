return {
  {
    "nvim-treesitter/nvim-treesitter",
    branch = "main",
    build = ":TSUpdate",
    config = function()
      require("nvim-treesitter").setup()

      -- Ветка main не включает подсветку сама: делает это ядро Neovim 0.12 через
      -- vim.treesitter.start(). Для остальных языков включаем явно.
      local langs_with_ts = { "lua", "python", "bash", "json", "yaml", "markdown", "vim", "toml" }

      vim.api.nvim_create_autocmd("FileType", {
        pattern = langs_with_ts,
        callback = function()
          vim.treesitter.start()
        end,
      })

      -- Go: НЕ используем treesitter-подсветку. Её highlighter в Neovim 0.12
      -- крашится при показе hover (K) на injections — после чего подсветка
      -- пропадает до перезапуска. Включаем встроенный vim-синтаксис для Go.
      vim.api.nvim_create_autocmd("FileType", {
        pattern = "go",
        callback = function()
          pcall(vim.treesitter.stop)
          vim.bo.syntax = "go"
        end,
      })
    end,
  }
}
