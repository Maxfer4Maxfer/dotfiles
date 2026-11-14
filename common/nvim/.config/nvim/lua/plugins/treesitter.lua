return {
  {
    "nvim-treesitter/nvim-treesitter",
    branch = "main",
    build = ":TSUpdate",
    config = function()
      require("nvim-treesitter").setup()

      -- Ветка main не включает подсветку сама: делает это ядро Neovim 0.12.
      -- Запускаем её для языков, у которых есть парсер.
      local langs = { "lua", "go", "python", "bash", "json", "yaml", "markdown", "vim", "toml", "gotmpl" }
      vim.api.nvim_create_autocmd("FileType", {
        pattern = langs,
        callback = function()
          vim.treesitter.start()
        end,
      })
    end,
  }
}

