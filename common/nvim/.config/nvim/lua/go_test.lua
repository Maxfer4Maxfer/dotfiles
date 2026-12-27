-- Generate a table-driven test for the Go function or method under the cursor.
-- <leader>rg appends it to <file>_test.go (creating the file if needed), then
-- leaves the cursor on the first test case so you only have to fill the values.
local M = {}

local function field_nodes(node, name)
  local value = node:field(name)
  if type(value) == "table" then
    return value
  end
  return value and { value } or {}
end

local function field_node(node, name)
  return field_nodes(node, name)[1]
end

local function node_text(node, bufnr)
  return node and vim.treesitter.get_node_text(node, bufnr) or ""
end

local function trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function capitalize(s)
  return s:sub(1, 1):upper() .. s:sub(2)
end

local function is_reserved(name)
  return name == "name" or name:match("^want%d*$") or name:match("^wantErr%d*$")
end

local function zero_value(type_text)
  local t = trim(type_text)
  if t == "string" then
    return '""'
  end
  if t == "bool" then
    return "false"
  end
  if
    t:match("^int")
    or t:match("^uint")
    or t:match("^float")
    or t:match("^complex")
    or t == "byte"
    or t == "rune"
    or t == "uintptr"
  then
    return "0"
  end
  if
    t:match("^%*")
    or t:match("^%[%]")
    or t:match("^map%[")
    or t:match("^chan%s")
    or t:match("^func%(")
    or t == "any"
    or t == "interface{}"
    or t:match("^interface%s*{")
  then
    return "nil"
  end
  return "*new(" .. t .. ")"
end

local function parse_params(fn, bufnr)
  local params = {}
  local list = field_node(fn, "parameters")
  if not list then
    return params
  end

  local used = {}
  local arg_index = 0

  for child in list:iter_children() do
    local kind = child:type()
    if kind == "parameter_declaration" or kind == "variadic_parameter_declaration" then
      local type_text = node_text(field_node(child, "type"), bufnr)
      local names = {}

      for sub, field in child:iter_children() do
        if field == "name" then
          names[#names + 1] = node_text(sub, bufnr)
        end
      end

      if #names == 0 then
        arg_index = arg_index + 1
        names[1] = "arg" .. arg_index
      end

      for _, raw in ipairs(names) do
        local name = raw
        if name == "" or name == "_" then
          arg_index = arg_index + 1
          name = "arg" .. arg_index
        end
        if is_reserved(name) then
          name = name .. "Arg"
        end

        local base = name
        local n = 1
        while used[name] do
          n = n + 1
          name = base .. n
        end
        used[name] = true

        params[#params + 1] = {
          field = name,
          type = kind == "variadic_parameter_declaration" and ("[]" .. type_text) or type_text,
          variadic = kind == "variadic_parameter_declaration",
        }
      end
    end
  end

  return params
end

local function parse_results(fn, bufnr)
  local results = {}

  for _, node in ipairs(field_nodes(fn, "result")) do
    if node:type() == "parameter_list" then
      for child in node:iter_children() do
        if child:type() == "parameter_declaration" then
          local type_text = node_text(field_node(child, "type"), bufnr)
          results[#results + 1] = { type = type_text, is_error = trim(type_text) == "error" }
        end
      end
    else
      local type_text = node_text(node, bufnr)
      results[#results + 1] = { type = type_text, is_error = trim(type_text) == "error" }
    end
  end

  return results
end

local function parse_receiver(fn, bufnr)
  if fn:type() ~= "method_declaration" then
    return nil
  end

  local list = field_node(fn, "receiver")
  if not list then
    return nil
  end

  for child in list:iter_children() do
    if child:type() == "parameter_declaration" then
      return node_text(field_node(child, "type"), bufnr)
    end
  end

  return nil
end

local function get_func_node()
  local node = vim.treesitter.get_node()
  while node do
    local kind = node:type()
    if kind == "function_declaration" or kind == "method_declaration" then
      return node
    end
    node = node:parent()
  end
end

local function package_name(bufnr)
  local ok, parser = pcall(vim.treesitter.get_parser, bufnr, "go")
  if ok and parser then
    local tree = parser:parse()[1]
    for node in tree:root():iter_children() do
      if node:type() == "package_clause" then
        local id = node:named_child(0)
        if id then
          return node_text(id, bufnr)
        end
      end
    end
  end

  for _, line in ipairs(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)) do
    local pkg = line:match("^%s*package%s+([%w_]+)")
    if pkg then
      return pkg
    end
  end
end

local function ensure_imports(buf, imports)
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local text = table.concat(lines, "\n")
  local missing = {}

  for _, path in ipairs(imports) do
    if not text:find('"' .. path .. '"', 1, true) then
      missing[#missing + 1] = path
    end
  end

  if #missing == 0 then
    return
  end

  local block_end
  for i, line in ipairs(lines) do
    if line:match("^%s*import%s*%(") then
      for j = i + 1, #lines do
        if lines[j]:match("^%s*%)") then
          block_end = j
          break
        end
      end
      break
    end
  end

  if block_end then
    local new = {}
    for _, path in ipairs(missing) do
      new[#new + 1] = '\t"' .. path .. '"'
    end
    vim.api.nvim_buf_set_lines(buf, block_end - 1, block_end - 1, false, new)
    return
  end

  local package_line
  for i, line in ipairs(lines) do
    if line:match("^%s*package%s+") then
      package_line = i
      break
    end
  end
  if not package_line then
    return
  end

  local new = { "", "import (" }
  for _, path in ipairs(missing) do
    new[#new + 1] = '\t"' .. path .. '"'
  end
  new[#new + 1] = ")"
  vim.api.nvim_buf_set_lines(buf, package_line, package_line, false, new)
end

local function generate_lines(fn, bufnr)
  local params = parse_params(fn, bufnr)
  local results = parse_results(fn, bufnr)
  local receiver = parse_receiver(fn, bufnr)
  local fn_name = node_text(field_node(fn, "name"), bufnr)

  local recv_base
  local test_name
  if receiver then
    recv_base = receiver:gsub("^%*", ""):gsub("%[.*%]", "")
    recv_base = recv_base:match("([%w_]+)$") or recv_base
    test_name = "Test" .. capitalize(recv_base) .. "_" .. capitalize(fn_name)
  else
    test_name = "Test" .. capitalize(fn_name)
  end

  local display = receiver and (recv_base .. "." .. fn_name) or fn_name

  local got_n, err_n = 0, 0
  for _, result in ipairs(results) do
    if result.is_error then
      err_n = err_n + 1
      result.err_index = err_n
      result.var = err_n == 1 and "err" or ("err" .. err_n)
      result.field = err_n == 1 and "wantErr" or ("wantErr" .. err_n)
    else
      got_n = got_n + 1
      result.var = got_n == 1 and "got" or ("got" .. got_n)
      result.field = got_n == 1 and "want" or ("want" .. got_n)
    end
  end

  local lines = {}
  local function add(line)
    lines[#lines + 1] = line
  end

  if receiver then
    local is_pointer = receiver:match("^%*") ~= nil
    add("sut := " .. (is_pointer and "new(" or "*new(") .. recv_base .. ")")
    add("")
  end

  add("tests := []struct {")
  add("\tname string")
  for _, param in ipairs(params) do
    add(("\t%s %s"):format(param.field, param.type))
  end
  for _, result in ipairs(results) do
    add(("\t%s %s"):format(result.field, result.is_error and "bool" or result.type))
  end
  add("}{")
  add("\t{")
  add('\t\tname: "",')
  for _, param in ipairs(params) do
    add(("\t\t%s: %s,"):format(param.field, zero_value(param.type)))
  end
  for _, result in ipairs(results) do
    add(("\t\t%s: %s,"):format(result.field, result.is_error and "false" or zero_value(result.type)))
  end
  add("\t},")
  add("}")
  add("")

  local args = {}
  for _, param in ipairs(params) do
    args[#args + 1] = "tt." .. param.field .. (param.variadic and "..." or "")
  end
  local call = (receiver and ("sut." .. fn_name) or fn_name) .. "(" .. table.concat(args, ", ") .. ")"

  add("for _, tt := range tests {")
  add("\tt.Run(tt.name, func(t *testing.T) {")

  if #results > 0 then
    local lhs = {}
    for _, result in ipairs(results) do
      lhs[#lhs + 1] = result.var
    end
    add("\t\t" .. table.concat(lhs, ", ") .. " := " .. call)

    for _, result in ipairs(results) do
      if result.is_error then
        add(("\t\tif (%s != nil) != tt.%s {"):format(result.var, result.field))
        local label = result.err_index == 1 and "error" or ("error" .. result.err_index)
        add(('\t\t\tt.Errorf("%s() %s = %%v, wantErr %%v", %s, tt.%s)'):format(display, label, result.var, result.field))
        add("\t\t\treturn")
        add("\t\t}")
      end
    end

    for _, result in ipairs(results) do
      if not result.is_error then
        add(("\t\tif !reflect.DeepEqual(%s, tt.%s) {"):format(result.var, result.field))
        local label = got_n == 1 and (display .. "()") or (display .. "() " .. result.var)
        add(('\t\t\tt.Errorf("%s = %%v, want %%v", %s, tt.%s)'):format(label, result.var, result.field))
        add("\t\t}")
      end
    end
  else
    add("\t\t" .. call)
  end

  add("\t})")
  add("}")

  -- Wrap the body in the test function and indent it one level.
  local body = lines
  lines = { ("func %s(t *testing.T) {"):format(test_name) }
  for _, line in ipairs(body) do
    lines[#lines + 1] = line == "" and "" or ("\t" .. line)
  end
  lines[#lines + 1] = "}"

  return test_name, lines, got_n > 0
end

local function open_target(buf, line, test_name)
  local win = vim.fn.bufwinid(buf)
  if win == -1 then
    vim.cmd("botright vsplit")
    vim.api.nvim_win_set_buf(0, buf)
    win = vim.api.nvim_get_current_win()
  else
    vim.api.nvim_set_current_win(win)
  end

  if line then
    vim.api.nvim_win_set_cursor(win, { line, 0 })
    vim.cmd("normal! zz")
    return
  end

  if not test_name then
    return
  end

  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local pattern = "^%s*func%s+" .. vim.pesc(test_name) .. "%s*%("
  local fn_line
  for i, text in ipairs(lines) do
    if text:match(pattern) then
      fn_line = i
      break
    end
  end

  local cursor_line = fn_line
  if fn_line then
    for i = fn_line, #lines do
      if lines[i]:match("^%s*name:") then
        cursor_line = i
        break
      end
    end
  end

  if cursor_line then
    vim.api.nvim_win_set_cursor(win, { cursor_line, 0 })
    vim.cmd("normal! zz")
  end
end

function M.generate()
  if vim.bo.filetype ~= "go" then
    vim.notify("go test: not a Go buffer", vim.log.levels.WARN)
    return
  end

  local bufnr = vim.api.nvim_get_current_buf()
  local file = vim.api.nvim_buf_get_name(bufnr)
  if file == "" then
    vim.notify("go test: save the buffer first", vim.log.levels.WARN)
    return
  end

  local fn = get_func_node()
  if not fn then
    vim.notify("go test: put the cursor on a function or method", vim.log.levels.WARN)
    return
  end

  if #field_nodes(fn, "type_parameters") > 0 then
    vim.notify("go test: generic functions are not supported yet", vim.log.levels.WARN)
    return
  end

  local receiver = parse_receiver(fn, bufnr)
  if receiver and receiver:find("%[") then
    vim.notify("go test: methods on generic types are not supported yet", vim.log.levels.WARN)
    return
  end

  if vim.bo[bufnr].modified then
    vim.api.nvim_buf_call(bufnr, function()
      vim.cmd.update()
    end)
  end

  local pkg = package_name(bufnr)
  if not pkg then
    vim.notify("go test: could not find the package clause", vim.log.levels.ERROR)
    return
  end

  local test_name, test_lines, needs_reflect = generate_lines(fn, bufnr)

  local dir = vim.fs.dirname(file)
  local base = vim.fs.basename(file)
  local target
  if base:match("_test%.go$") then
    target = file
  else
    target = vim.fs.joinpath(dir, base:gsub("%.go$", "") .. "_test.go")
  end

  local target_buf = vim.fn.bufadd(target)
  vim.fn.bufload(target_buf)

  local existing = vim.api.nvim_buf_get_lines(target_buf, 0, -1, false)
  local pattern = "^%s*func%s+" .. vim.pesc(test_name) .. "%s*%("
  for i, line in ipairs(existing) do
    if line:match(pattern) then
      open_target(target_buf, i)
      vim.notify("go test: " .. test_name .. " already exists")
      return
    end
  end

  local new_file = #existing == 0 or (#existing == 1 and existing[1] == "")

  if new_file then
    local lines = { "package " .. pkg, "", "import (" }
    if needs_reflect then
      lines[#lines + 1] = '\t"reflect"'
    end
    lines[#lines + 1] = '\t"testing"'
    lines[#lines + 1] = ")"
    lines[#lines + 1] = ""
    vim.list_extend(lines, test_lines)
    vim.api.nvim_buf_set_lines(target_buf, 0, -1, false, lines)
  else
    local imports = { "testing" }
    if needs_reflect then
      imports[#imports + 1] = "reflect"
    end
    ensure_imports(target_buf, imports)

    local lines = vim.api.nvim_buf_get_lines(target_buf, 0, -1, false)
    local append = {}
    if #lines > 0 and lines[#lines] ~= "" then
      append[#append + 1] = ""
    end
    vim.list_extend(append, test_lines)
    vim.api.nvim_buf_set_lines(target_buf, #lines, #lines, false, append)
  end

  -- Writing triggers conform (goimports + gofmt), which also adds imports for
  -- parameter/result types such as time.Time or context.Context.
  vim.api.nvim_buf_call(target_buf, function()
    vim.cmd("silent write")
  end)

  open_target(target_buf, nil, test_name)
  vim.notify("go test: generated " .. test_name)
end

function M.setup()
  vim.keymap.set("n", "<leader>rg", M.generate, { desc = "Generate Go table test", silent = true })
  vim.api.nvim_create_user_command("GoTestGenerate", M.generate, {})
end

return M
