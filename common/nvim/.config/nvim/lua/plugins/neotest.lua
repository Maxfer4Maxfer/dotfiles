-- Test runner. neotest with the Go adapter: it discovers Test* functions in
-- *_test.go files and runs them with "go test".
return {
  {
    "nvim-neotest/neotest",
    dependencies = {
      "nvim-neotest/nvim-nio",
      "nvim-lua/plenary.nvim",
      "nvim-neotest/neotest-go",
    },
    config = function()
      require("neotest").setup({
        adapters = {
          require("neotest-go")({
            -- Run the whole package, not just the single test function.
            recursive_run = true,
            args = { "-count=1" },
          }),
        },
      })

      local neotest = require("neotest")
      local map = function(keys, fn, desc)
        vim.keymap.set("n", keys, fn, { desc = "Neotest: " .. desc, silent = true })
      end

      -- Run the test under the cursor
      map("<leader>tt", function() neotest.run.run() end, "Run test")
      -- Run the whole test file
      map("<leader>tf", function() neotest.run.run(vim.fn.expand("%")) end, "Run file")
      -- Run the whole package/directory
      map("<leader>td", function() neotest.run.run(vim.fn.getcwd()) end, "Run directory")
      -- Run the entire suite
      map("<leader>ts", function() neotest.run.run(vim.fn.getcwd()) end, "Run suite")
      -- Stop a running test
      map("<leader>tS", function() neotest.run.stop() end, "Stop")
      -- Jump to the summary window
      map("<leader>to", function() neotest.summary.open() end, "Open summary")
    end,
  },
}
