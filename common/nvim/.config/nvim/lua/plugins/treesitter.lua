return {
  {
    "nvim-treesitter/nvim-treesitter",
    -- main is the actively maintained rewrite (compatible with Neovim 0.12).
    -- master is archived and breaks on 0.12 (treesitter.highlighter error).
    branch = "main",
    build = ":TSUpdate",
    config = function()
      require("nvim-treesitter").setup()
    end,
  }
}

