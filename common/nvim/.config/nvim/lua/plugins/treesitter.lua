return {
  {
    "nvim-treesitter/nvim-treesitter",
    -- master: стабильная ветка, совместимая с Neovim 0.12.
    -- main — новая архитектура, ломает highlighter при hover (K).
    branch = "master",
    build = ":TSUpdate",
    config = function()
      require("nvim-treesitter.configs").setup({
        ensure_installed = {
          "lua",
          "go",
          "python",
          "bash",
          "json",
          "yaml",
          "markdown",
          "vim",
          "toml",
        },
        sync_install = false,
        auto_install = true,
        highlight = {
          enable = true,
          additional_vim_regex_highlighting = false,
        },
        indent = {
          enable = true,
        },
      })

      -- Отключаем treesitter-подсветку для плавающих окон (hover, сигнатуры и т.д.).
      -- Они создаются с пустым именем и buftype "nofile"; без этого highlighter
      -- падает на injections при показе подсказки (K), и подсветка пропадает.
      vim.api.nvim_create_autocmd("BufWinEnter", {
        callback = function()
          local buf = vim.api.nvim_get_current_buf()
          if vim.api.nvim_buf_get_name(buf) == "" and vim.bo[buf].buftype == "nofile" then
            pcall(vim.treesitter.stop, buf)
          end
        end,
      })
    end,
  }
}
