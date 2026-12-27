-- Neovim 0.12 changed the predicate/directive handler API: `match` is now keyed
-- by numeric capture id and every value is a list of nodes
-- (table<integer, TSNode[]>). The archived `master` branch of nvim-treesitter
-- still expects `match[capture]` to be a single node, so its custom directives
-- crash on 0.12. The most visible case: `#set-lang-from-info-string!` runs on
-- the Markdown fenced code block inside an LSP hover window (gopls returns
-- Markdown for Go symbols), which breaks treesitter highlighting until restart.
--
-- Re-register the affected handlers with the new shape. This is a stopgap: the
-- long-term fix is nvim-treesitter's `main` branch, which targets 0.12.
local query = require("vim.treesitter.query")

local function first_node(match, id)
  local value = match[id]
  if type(value) == "table" then
    return value[1]
  end
  return value
end

local html_script_type_languages = {
  ["importmap"] = "json",
  ["module"] = "javascript",
  ["application/ecmascript"] = "javascript",
  ["text/ecmascript"] = "javascript",
}

local info_string_aliases = {
  ex = "elixir",
  pl = "perl",
  sh = "bash",
  uxn = "uxntal",
  ts = "typescript",
}

local function parser_from_info_string(alias)
  return vim.filetype.match({ filename = "a." .. alias }) or info_string_aliases[alias] or alias
end

local function setup()
  query.add_predicate("nth?", function(match, _, _, pred)
    local node = first_node(match, pred[2])
    local n = tonumber(pred[3])
    if node and node:parent() and node:parent():named_child_count() > n then
      return node:parent():named_child(n) == node
    end
    return false
  end, { force = true })

  query.add_predicate("is?", function(match, _, bufnr, pred)
    local node = first_node(match, pred[2])
    if not node then
      return true
    end
    local _, _, kind = require("nvim-treesitter.locals").find_definition(node, bufnr)
    return vim.list_contains({ unpack(pred, 3) }, kind)
  end, { force = true })

  query.add_predicate("kind-eq?", function(match, _, _, pred)
    local node = first_node(match, pred[2])
    if not node then
      return true
    end
    return vim.list_contains({ unpack(pred, 3) }, node:type())
  end, { force = true })

  query.add_directive("set-lang-from-mimetype!", function(match, _, bufnr, pred, metadata)
    local node = first_node(match, pred[2])
    if not node then
      return
    end
    local value = vim.treesitter.get_node_text(node, bufnr)
    local parts = vim.split(value, "/")
    metadata["injection.language"] = html_script_type_languages[value] or parts[#parts]
  end, { force = true })

  query.add_directive("set-lang-from-info-string!", function(match, _, bufnr, pred, metadata)
    local node = first_node(match, pred[2])
    if not node then
      return
    end
    local alias = vim.treesitter.get_node_text(node, bufnr):lower()
    metadata["injection.language"] = parser_from_info_string(alias)
  end, { force = true })

  query.add_directive("downcase!", function(match, _, bufnr, pred, metadata)
    local id = pred[2]
    local node = first_node(match, id)
    if not node then
      return
    end
    local text = vim.treesitter.get_node_text(node, bufnr, { metadata = metadata[id] }) or ""
    metadata[id] = metadata[id] or {}
    metadata[id].text = string.lower(text)
  end, { force = true })
end

return { setup = setup }
