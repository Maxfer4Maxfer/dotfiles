return {
  {
    "nvim-treesitter/nvim-treesitter",
    branch = "main",
    build = ":TSUpdate",
    config = function()
      require("nvim-treesitter").setup()

      local langs = { "lua", "go", "python", "bash", "json", "yaml", "markdown", "vim", "toml" }

      -- Ветка main не включает подсветку сама: делает это ядро Neovim 0.12.
      vim.api.nvim_create_autocmd("FileType", {
        pattern = langs,
        callback = function()
          vim.treesitter.start()
        end,
      })

      -- Отключаем injections: они ломают подсветку на Neovim 0.12
      -- (краш в treesitter.highlighter при работе с вложенными языками).
      -- Базовая подсветка Go/Lua/и т.д. от этого не страдает.
      for _, lang in ipairs(langs) do
        pcall(function()
          vim.treesitter.query.set_query(lang, "injections", "")
        end)
      end
    end,
  }
}

