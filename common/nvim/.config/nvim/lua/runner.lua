-- Build and run/test the current Go package.
-- <leader>rr runs (and restarts) it, <leader>rb builds it into the quickfix
-- list, <leader>rt runs its tests in a terminal split, <leader>rk stops the
-- running program or tests.
local M = {}

local state = { win = nil, source = nil, build_job = nil, build_seq = 0 }

local function close_term()
  if state.win and vim.api.nvim_win_is_valid(state.win) then
    local buf = vim.api.nvim_win_get_buf(state.win)
    local job = vim.b[buf].terminal_job_id
    if job then
      pcall(vim.fn.jobstop, job)
      -- Give the process a moment to die before the next build overwrites the
      -- binary (Linux refuses to write a running executable).
      pcall(vim.fn.jobwait, { job }, 1000)
    end
    vim.api.nvim_win_close(state.win, true)
  end
  state.win = nil
end

local function open_term(cmd, cwd)
  close_term()
  vim.cmd("botright 12split")
  state.win = vim.api.nvim_get_current_win()

  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_win_set_buf(state.win, buf)
  vim.bo[buf].bufhidden = "wipe"

  -- Keep the terminal output clean.
  vim.wo[state.win].number = false
  vim.wo[state.win].relativenumber = false
  vim.wo[state.win].signcolumn = "no"
  vim.wo[state.win].list = false

  vim.fn.termopen(cmd, { cwd = cwd })
  vim.cmd("startinsert")
end

local function bin_path(dir, kind)
  local bin = vim.fs.joinpath(
    vim.fn.stdpath("cache"),
    "go-run",
    ("%s-%s"):format(vim.fn.sha256(dir):sub(1, 12), kind)
  )
  vim.fn.mkdir(vim.fs.dirname(bin), "p")
  return bin
end

local function current_source()
  local buf = vim.api.nvim_get_current_buf()
  local file = vim.api.nvim_buf_get_name(buf)
  if file == "" then
    return nil
  end

  return {
    buf = buf,
    dir = vim.fs.dirname(file),
    module = vim.fs.root(buf, "go.mod") ~= nil,
  }
end

-- Always build the whole package directory, not just the current file: a file
-- may use symbols defined in sibling files (e.g. a test calls a function from
-- main.go). Outside a module Go needs legacy mode to build a local directory.
local function env_prefix(source)
  return source.module and "" or "GO111MODULE=off "
end

local function job_env(source)
  return source.module and {} or { GO111MODULE = "off" }
end

-- Remember what to build, so the keys keep working while the cursor is in the
-- terminal window.
local function ensure_source()
  local source
  if vim.bo.buftype == "terminal" then
    source = state.source
    if not source then
      vim.notify("runner: no previous Go source", vim.log.levels.WARN)
      return nil
    end
  elseif vim.bo.filetype == "go" then
    source = current_source()
    if not source then
      vim.notify("runner: save the buffer first", vim.log.levels.WARN)
      return nil
    end
    state.source = source
  else
    vim.notify("runner: not a Go buffer", vim.log.levels.WARN)
    return nil
  end

  if vim.api.nvim_buf_is_valid(source.buf) and vim.bo[source.buf].modified then
    vim.api.nvim_buf_call(source.buf, function()
      vim.cmd.update()
    end)
  end

  return source
end

function M.go()
  local source = ensure_source()
  if not source then
    return
  end

  -- Build first and exec the binary, so the terminal job is the program itself.
  -- (With `go run` a SIGTERM stops only the `go run` wrapper and leaves the
  -- compiled program alive, which can keep a port busy.)
  local bin = bin_path(source.dir, "run")
  local cmd = {
    "sh",
    "-c",
    ("%sgo build -o %s . && exec %s"):format(
      env_prefix(source),
      vim.fn.shellescape(bin),
      vim.fn.shellescape(bin)
    ),
  }

  open_term(cmd, source.dir)
end

function M.build()
  local source = ensure_source()
  if not source then
    return
  end

  state.build_seq = state.build_seq + 1
  local seq = state.build_seq
  local output = {}

  local function collect(_, data)
    if not data then
      return
    end
    for _, line in ipairs(data) do
      if line ~= "" then
        output[#output + 1] = line
      end
    end
  end

  if state.build_job then
    pcall(vim.fn.jobstop, state.build_job)
  end

  local job = vim.fn.jobstart({ "go", "build", "-o", bin_path(source.dir, "build"), "." }, {
    cwd = source.dir,
    env = job_env(source),
    stdout_buffered = true,
    stderr_buffered = true,
    on_stdout = collect,
    on_stderr = collect,
    on_exit = function(_, code)
      vim.schedule(function()
        if seq ~= state.build_seq then
          return
        end
        state.build_job = nil

        while #output > 0 and output[#output] == "" do
          table.remove(output)
        end

        vim.fn.setqflist({}, " ", {
          title = "go build",
          lines = output,
          efm = "%f:%l:%c: %m",
        })

        if code == 0 then
          vim.notify("go build: ok")
        else
          vim.cmd("copen")
        end
      end)
    end,
  })

  if job <= 0 then
    state.build_job = nil
    vim.notify("runner: could not start go build", vim.log.levels.ERROR)
  else
    state.build_job = job
  end
end

function M.test()
  local source = ensure_source()
  if not source then
    return
  end

  -- Compile the test binary and exec it, for the same reason as M.go(): a
  -- SIGTERM to `go test` leaves the test binary running.
  local bin = bin_path(source.dir, "test")
  local cmd = {
    "sh",
    "-c",
    ("%sgo test -c -o %s . && { [ -x %s ] && exec %s -test.v || echo 'no test files'; }"):format(
      env_prefix(source),
      vim.fn.shellescape(bin),
      vim.fn.shellescape(bin),
      vim.fn.shellescape(bin)
    ),
  }

  open_term(cmd, source.dir)
end

function M.stop()
  close_term()
end

function M.setup()
  vim.keymap.set({ "n", "t" }, "<leader>rr", M.go, { desc = "Run Go package", silent = true })
  vim.keymap.set({ "n", "t" }, "<leader>rb", M.build, { desc = "Build Go package (quickfix)", silent = true })
  vim.keymap.set({ "n", "t" }, "<leader>rt", M.test, { desc = "Test Go package", silent = true })
  vim.keymap.set({ "n", "t" }, "<leader>rk", M.stop, { desc = "Stop Go runner", silent = true })
end

return M
