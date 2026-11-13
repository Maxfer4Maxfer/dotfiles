-- Linter. golangci-lint is the source of truth for Go linting (gopls only runs
-- the analyzers it ships with). We run golangci-lint on save and on demand,
-- parse its JSON output and show the issues as regular diagnostics.
return {
  {
    "mfussenegger/nvim-lint",
    dependencies = { "nvim-lua/plenary.nvim" },
    event = { "BufReadPost", "BufNewFile" },
    config = function()
      local lint = require("lint")

      -- Directory of the package the current buffer belongs to.
      local function package_dir(bufnr)
        local name = vim.api.nvim_buf_get_name(bufnr)
        if name == "" then
          return nil
        end
        return vim.fs.dirname(name)
      end

      -- Parse golangci-lint JSON output into diagnostics. We lint the whole
      -- package, so every diagnostic is relevant (not only the current file).
      local function parse_golangci(output)
        local ok, decoded = pcall(vim.json.decode, output or "{}")
        if not ok or type(decoded) ~= "table" or type(decoded.Issues) ~= "table" then
          return {}
        end
        local out = {}
        for _, item in ipairs(decoded.Issues) do
          local pos = item.Pos or {}
          local filename = pos.Filename or ""
          if filename ~= "" and not vim.endswith(filename, "/") then
            table.insert(out, {
              lnum = (pos.Line or 1) - 1,
              col = (pos.Column or 1) - 1,
              end_lnum = (pos.Line or 1) - 1,
              end_col = (pos.Column or 1) - 1,
              severity = ({
                error = vim.diagnostic.severity.ERROR,
                warning = vim.diagnostic.severity.WARN,
                refactor = vim.diagnostic.severity.INFO,
                convention = vim.diagnostic.severity.HINT,
              })[item.Severity] or vim.diagnostic.severity.WARN,
              source = item.FromLinter,
              message = item.Text,
            })
          end
        end
        return out
      end

      -- Run golangci-lint for the package of {bufnr} and publish diagnostics.
      local function lint_package(bufnr)
        bufnr = bufnr or 0
        local dir = package_dir(bufnr)
        if not dir then
          return
        end
        -- Run from the repo root (where go.mod lives) so that relative paths
        -- in the JSON output are stable and resolvable.
        local root = vim.fs.find({ "go.mod", "go.work" }, { upward = true, path = dir })[1]
        local cwd = root and vim.fs.dirname(root) or dir
        local cmd = {
          "golangci-lint", "run",
          "--output.json.path=stdout",
          "--output.text.path=",
          "--issues-exit-code=0",
          "--show-stats=false",
          dir,
        }
        local out = vim.fn.system(cmd)
        if vim.v.shell_error ~= 0 then
          -- golangci-lint may exit non-zero for config/build problems;
          -- ignore those and just show what we got.
        end
        local diagnostics = parse_golangci(out)
        vim.diagnostic.set(vim.api.nvim_create_namespace("golangci-lint"), bufnr, diagnostics, {
          virtual_text = false,
          signs = true,
          underline = true,
        })
      end

      -- Lint on save and on first open.
      vim.api.nvim_create_autocmd({ "BufWritePost", "BufReadPost" }, {
        group = vim.api.nvim_create_augroup("golangci-lint", { clear = true }),
        pattern = "*.go",
        callback = function(event)
          lint_package(event.buf)
        end,
      })

      -- Lint the current file manually.
      vim.keymap.set("n", "<leader>gl", function()
        lint_package(0)
      end, { desc = "Lint current file (golangci-lint)", silent = true })
    end,
  },
}
