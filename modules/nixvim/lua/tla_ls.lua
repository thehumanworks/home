-- TLA+ language server that runs inside Neovim: no usable one is packaged.
-- Completion, go to definition, hover and symbols come from the tree-sitter
-- grammar; diagnostics come from SANY, the official TLA+ parser, on open and save.
--
-- Modules are looked up beside the file, then in the standard modules.
local M = {}

local uv = vim.uv
local Kind = vim.lsp.protocol.CompletionItemKind
local SymbolKind = vim.lsp.protocol.SymbolKind

-- Set by cmd(): { stdlib = <dir of the standard modules>, sany = <command> }
local opts

local KEYWORDS = vim.split(
  'ACTION ASSUME ASSUMPTION AXIOM BOOLEAN BY CASE CHOOSE CONSTANT CONSTANTS COROLLARY DEF DEFINE DEFS '
    .. 'DOMAIN ELSE ENABLED EXCEPT EXTENDS FALSE HAVE HIDE IF IN INSTANCE LAMBDA LEMMA LET LOCAL MODULE NEW '
    .. 'OBVIOUS OMITTED ONLY OTHER PICK PROOF PROPOSITION PROVE QED RECURSIVE SF_ STATE STRING SUBSET SUFFICES '
    .. 'TAKE TEMPORAL THEN THEOREM TRUE UNCHANGED UNION USE VARIABLE VARIABLES WF_ WITH WITNESS',
  ' '
)
local PLUSCAL = vim.split(
  'algorithm assert await begin call define do either else elsif end fair goto if macro or print procedure '
    .. 'process return self skip then variable variables when while with',
  ' '
)
local OPERATORS = vim.split(
  [[\A \E \AA \EE \in \notin \cup \cap \union \intersect \subseteq \subset \supseteq \supset \X \times \o \circ ]]
    .. [[\/ \div \leq \geq \lnot \land \lor \equiv \prec \succ \preceq \succeq \sqsubseteq \sqsupseteq \approx ]]
    .. [[\cong \sim \simeq \doteq \propto \oplus \ominus \otimes \odot \oslash \uplus \sqcap \sqcup \bullet \star]],
  ' '
)

local DEFINITIONS = [[
  (constant_declaration (identifier) @constant)
  (constant_declaration (operator_declaration name: (_) @constant))
  (variable_declaration (identifier) @variable)
  (operator_definition name: (_) @operator)
  (function_definition name: (identifier) @operator)
  (module_definition name: (_) @instance)
  (theorem name: (identifier) @theorem)
  (assumption name: (identifier) @theorem)
  (pcal_macro_decl name: (_) @operator)
  (pcal_proc_decl name: (_) @operator)
  (pcal_var_decl (identifier) @variable)
  (pcal_proc_var_decl (identifier) @variable)

  (operator_definition parameter: (identifier) @local)
  (operator_definition parameter: (operator_declaration name: (_) @local))
  (module_definition parameter: (identifier) @local)
  (choose (identifier) @local)
  (lambda (identifier) @local)
  (quantifier_bound (identifier) @local)
  (quantifier_bound (tuple_of_identifiers (identifier) @local))
  (unbounded_quantification (identifier) @local)
  (pcal_macro_decl parameter: (identifier) @local)
  (pcal_with (identifier) @local)
]]

local COMPLETION_KIND = {
  constant = Kind.Constant, variable = Kind.Variable, operator = Kind.Function,
  instance = Kind.Module, theorem = Kind.Reference, ['local'] = Kind.Variable,
}
local SYMBOL_KIND = {
  constant = SymbolKind.Constant, variable = SymbolKind.Variable, operator = SymbolKind.Function,
  instance = SymbolKind.Module, theorem = SymbolKind.Property,
}

-- Nodes that limit where the names defined inside them can be used.
local SCOPES = {}
for _, t in ipairs({
  'bounded_quantification', 'choose', 'function_definition', 'function_literal', 'lambda', 'let_in',
  'module_definition', 'operator_definition', 'set_filter', 'set_map', 'unbounded_quantification',
  'pcal_macro', 'pcal_procedure', 'pcal_with',
}) do
  SCOPES[t] = true
end

local query

-- Comment lines right above a definition or, as the standard modules have them, right below it.
local function doc_comment(lines, first, last)
  local function text(from, to)
    local out = {}
    for i = from, to do
      local s = lines[i]:gsub('^%s*%(%*+%)%s*$', ''):gsub('^%s*\\%*+', ''):gsub('^%s*%(%*+', ''):gsub('%*+%)%s*$', '')
      out[#out + 1] = vim.trim(s)
    end
    return vim.trim(table.concat(out, '\n'))
  end
  local function is_comment(i)
    local s = lines[i]
    return s and (s:match('^%s*\\%*') or s:match('^%s*%(%*.*%*%)%s*$')) ~= nil
  end
  local from = first
  while is_comment(from - 1) do from = from - 1 end
  if from < first then return text(from, first - 1) end
  local to = last
  while is_comment(to + 1) do to = to + 1 end
  if to > last then return text(last + 1, to) end
  return ''
end

-- { defs, imports, instances } of a module's source text.
local function analyse(text, path)
  local ok, parser = pcall(vim.treesitter.get_string_parser, text, 'tlaplus')
  local result = { defs = {}, imports = {}, instances = {} }
  if not ok or not parser then return result end
  query = query or vim.treesitter.query.parse('tlaplus', DEFINITIONS)
  local lines = vim.split(text, '\n')
  local root = parser:parse()[1]:root()

  for id, node in query:iter_captures(root, text) do
    local kind = query.captures[id]
    local def = node:parent()
    -- A definition's own name belongs to the scope around it, its parameters to it.
    local scope = kind == 'local' and def or def:parent()
    local exported, instance = true, nil
    while scope and not SCOPES[scope:type()] do
      if scope:type() == 'local_definition' then exported = false end
      scope = scope:parent()
    end
    if kind == 'instance' then
      for child in def:iter_children() do
        if child:type() == 'instance' then
          for ref in child:iter_children() do
            if ref:type() == 'identifier_ref' and not instance then
              instance = vim.treesitter.get_node_text(ref, text)
            end
          end
        end
      end
    end
    local row, col, end_row, end_col = node:range()
    local first, _, last, last_col = def:range()
    if last_col == 0 and last > first then last = last - 1 end
    result.defs[#result.defs + 1] = {
      name = vim.treesitter.get_node_text(node, text),
      kind = kind,
      path = path,
      range = { start = { line = row, character = col }, ['end'] = { line = end_row, character = end_col } },
      scope = scope and { scope:range() } or nil,
      exported = exported and not scope and kind ~= 'local',
      signature = vim.trim(lines[first + 1]),
      doc = function() return doc_comment(lines, first + 1, last + 1) end,
      instance = instance,
    }
  end

  -- By pattern, not from the tree, so that imports survive a half-typed line.
  local code = text:gsub('\\%*[^\n]*', '')
  local name, at = code:match('%f[%w_]EXTENDS%s+([%w_]+)()')
  while name do
    result.imports[#result.imports + 1] = { name = name }
    name, at = code:match('^%s*,%s*([%w_]+)()', at)
  end
  for line in code:gmatch('[^\n]+') do
    local private, module = line:match('^%s*(L?O?C?A?L?)%s*INSTANCE%s+([%w_]+)')
    if module then result.imports[#result.imports + 1] = { name = module, private = private == 'LOCAL' } end
  end
  return result
end

local stdlib_cache = {}

local function load_module(name, dir)
  for _, d in ipairs({ dir, opts.stdlib }) do
    local path = vim.fs.joinpath(d, name .. '.tla')
    if stdlib_cache[path] then return stdlib_cache[path] end
    if uv.fs_stat(path) then
      local buf = vim.fn.bufnr(path)
      local lines = buf ~= -1 and vim.api.nvim_buf_is_loaded(buf) and vim.api.nvim_buf_get_lines(buf, 0, -1, false)
        or vim.fn.readfile(path)
      local module = analyse(table.concat(lines, '\n'), path)
      if d == opts.stdlib then stdlib_cache[path] = module end
      return module
    end
  end
end

-- Names that a module makes available to a module that extends or instantiates it.
local function exports(name, dir, seen, out)
  if seen[name] then return out end
  seen[name] = true
  local module = load_module(name, dir)
  if not module then return out end
  for _, def in ipairs(module.defs) do
    if def.exported then
      def.module = name
      out[#out + 1] = def
    end
  end
  for _, import in ipairs(module.imports) do
    if not import.private then exports(import.name, dir, seen, out) end
  end
  return out
end

local function contains(scope, pos)
  local after = pos.line > scope[1] or (pos.line == scope[1] and pos.character >= scope[2])
  local before = pos.line < scope[3] or (pos.line == scope[3] and pos.character <= scope[4])
  return after and before
end

local function document(params)
  local buf = vim.uri_to_bufnr(params.textDocument.uri)
  local path = vim.uri_to_fname(params.textDocument.uri)
  local text = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), '\n')
  return { buf = buf, text = text, dir = vim.fs.dirname(path), module = analyse(text, path) }
end

-- Definitions usable at a position, innermost first; those of `prefix!` if given.
local function visible(doc, pos, prefix)
  local out = {}
  if prefix then
    for _, def in ipairs(doc.module.defs) do
      if def.instance and def.name == prefix then return exports(def.instance, doc.dir, {}, {}) end
    end
    return out
  end
  for _, def in ipairs(doc.module.defs) do
    if not def.scope or contains(def.scope, pos) then out[#out + 1] = def end
  end
  local function depth(def) return def.scope and def.scope[1] * 10000 + def.scope[2] or -1 end
  table.sort(out, function(a, b)
    if depth(a) ~= depth(b) then return depth(a) > depth(b) end
    return a.range.start.line < b.range.start.line
  end)
  local seen = {}
  for _, import in ipairs(doc.module.imports) do exports(import.name, doc.dir, seen, out) end
  return out
end

local function markdown(def)
  local value = '```tla\n' .. def.signature .. '\n```'
  local doc = def.doc()
  if doc ~= '' then value = value .. '\n' .. doc end
  return { kind = 'markdown', value = value }
end

local function line_at(doc, pos)
  return vim.api.nvim_buf_get_lines(doc.buf, pos.line, pos.line + 1, false)[1] or ''
end

local function completion(params)
  local doc, pos = document(params), params.position
  local before = line_at(doc, pos):sub(1, pos.character)
  local items, seen = {}, {}
  local function add(label, kind, extra)
    if not seen[label] then
      seen[label] = true
      items[#items + 1] = vim.tbl_extend('force', { label = label, kind = kind }, extra or {})
    end
  end

  local operator = before:match('\\%a*$')
  if operator then
    local range = { start = { line = pos.line, character = pos.character - #operator }, ['end'] = pos }
    for _, op in ipairs(OPERATORS) do
      add(op, Kind.Operator, { textEdit = { range = range, newText = op } })
    end
    return items
  end

  if before:match('^%s*EXTENDS%s') or before:match('INSTANCE%s+[%w_]*$') then
    for _, dir in ipairs({ doc.dir, opts.stdlib }) do
      for name in vim.fs.dir(dir) do
        local module = name:match('^([%w_]+)%.tla$')
        -- Leading underscores mark the internal modules of the TLA+ tools.
        if module and not (dir == opts.stdlib and module:match('^_')) then add(module, Kind.Module) end
      end
    end
    return items
  end

  local prefix = before:match('([%w_]+)![%w_]*$')
  for _, def in ipairs(visible(doc, pos, prefix)) do
    if def.name:match('^[%w_]+$') then
      add(def.name, COMPLETION_KIND[def.kind], {
        labelDetails = def.module and { description = def.module } or nil,
        documentation = markdown(def),
      })
    end
  end
  if not prefix then
    for _, word in ipairs(KEYWORDS) do add(word, Kind.Keyword) end
    if doc.text:match('%-%-%s*algorithm') or doc.text:match('%-%-%s*fair%s+algorithm') then
      for _, word in ipairs(PLUSCAL) do add(word, Kind.Keyword) end
    end
  end
  return items
end

local function find(params)
  local doc, pos = document(params), params.position
  local line = line_at(doc, pos)
  local from, to = pos.character, pos.character
  while from > 0 and line:sub(from, from):match('[%w_]') do from = from - 1 end
  while line:sub(to + 1, to + 1):match('[%w_]') do to = to + 1 end
  local word = line:sub(from + 1, to)
  if word == '' then return end
  for _, def in ipairs(visible(doc, pos, line:sub(1, from):match('([%w_]+)!$'))) do
    if def.name == word then return def end
  end
  local module = load_module(word, doc.dir)
  return nil, module and (function()
    for _, dir in ipairs({ doc.dir, opts.stdlib }) do
      local path = vim.fs.joinpath(dir, word .. '.tla')
      if uv.fs_stat(path) then return path end
    end
  end)()
end

local function definition(params)
  local def, module_path = find(params)
  if def then return { uri = vim.uri_from_fname(def.path), range = def.range } end
  if module_path then
    local top = { line = 0, character = 0 }
    return { uri = vim.uri_from_fname(module_path), range = { start = top, ['end'] = top } }
  end
end

local function hover(params)
  local def = find(params)
  return def and { contents = markdown(def) } or nil
end

local function symbols(params)
  local out = {}
  for _, def in ipairs(document(params).module.defs) do
    if not def.scope and SYMBOL_KIND[def.kind] then
      out[#out + 1] = { name = def.name, kind = SYMBOL_KIND[def.kind], range = def.range, selectionRange = def.range }
    end
  end
  return out
end

-- SANY output -> LSP diagnostics. `name` is the module that was checked.
function M.parse_sany(output, name)
  local diagnostics = {}
  local function add(severity, message, l1, c1, l2, c2)
    l1, c1 = tonumber(l1) or 1, tonumber(c1) or 1
    diagnostics[#diagnostics + 1] = {
      source = 'SANY',
      severity = severity,
      message = message,
      range = {
        start = { line = l1 - 1, character = math.max(c1 - 1, 0) },
        ['end'] = { line = (tonumber(l2) or l1) - 1, character = tonumber(c2) or c1 },
      },
    }
  end

  local current, severity, item = name, 1, nil
  local syntax_error = false
  local function flush()
    if item then
      local message = vim.trim(table.concat(item.text, '\n'))
      if item.module == name then
        add(item.severity, message, unpack(item.range))
      else
        add(item.severity, ('%s.tla:%s: %s'):format(item.module, item.range[1], message))
      end
    end
    item = nil
  end

  local lines = vim.split(output, '\n')
  for i, line in ipairs(lines) do
    local parsing = line:match('^Parsing file .-([%w_]+)%.tla')
    local l1, c1, l2, c2, module = line:match('^line (%d+), col (%d+) to line (%d+), col (%d+) of module ([%w_]+)$')
    local lex_line, lex_col, lex_rest = line:match('^%s*Lexical error at line (%d+), column (%d+)%.%s*(.*)$')
    if parsing then
      current = parsing
    elseif line:match('^%*%*%* Errors:') or line:match('^%*%*%* Abort messages:') then
      flush()
      severity = 1
    elseif line:match('^%*%*%* Warnings:') then
      flush()
      severity = 2
    elseif l1 then
      flush()
      item = { module = module, severity = severity, range = { l1, c1, l2, c2 }, text = {} }
    elseif line:match('^%*%*%*%s*Parse Error') then
      local text = {}
      for j = i + 1, #lines do
        if lines[j]:match('^%s*$') or lines[j]:match('^Residual stack trace') then break end
        text[#text + 1] = lines[j]
      end
      local message = table.concat(text, '\n')
      item = {
        module = current,
        severity = 1,
        range = { message:match('line (%d+)') or 1, message:match('column (%d+)') or 1 },
        text = { message },
      }
      flush()
      syntax_error = true
    elseif lex_line then
      item = { module = current, severity = 1, range = { lex_line, lex_col }, text = { 'Lexical error: ' .. lex_rest } }
      flush()
      syntax_error = true
    elseif line:match('^Unknown location') then
      flush()
      item = { module = name, severity = severity, range = { 1, 1 }, text = {} }
    elseif item then
      item.text[#item.text + 1] = line
    end
  end
  flush()

  if #diagnostics == 0 and not syntax_error and output:match('Fatal errors') then
    add(1, vim.trim(output:match('Fatal errors.*')))
  end
  return diagnostics
end

local function lint(uri, publish)
  local path = vim.uri_to_fname(uri)
  if not uv.fs_stat(path) then return end
  local dir, name = vim.fs.dirname(path), vim.fs.basename(path):gsub('%.tla$', '')
  local cmd = vim.list_extend(vim.deepcopy(opts.sany), { path })
  vim.system(cmd, { cwd = dir, text = true, timeout = 30000 }, vim.schedule_wrap(function(result)
    local diagnostics = M.parse_sany((result.stdout or '') .. '\n' .. (result.stderr or ''), name)
    if result.code ~= 0 and #diagnostics == 0 then
      vim.notify('SANY failed on ' .. path, vim.log.levels.WARN)
    end
    publish(diagnostics)
  end))
end

local HANDLERS = {
  ['textDocument/completion'] = completion,
  ['textDocument/definition'] = definition,
  ['textDocument/hover'] = hover,
  ['textDocument/documentSymbol'] = symbols,
}

-- `cmd` for vim.lsp.config: an in-process server instead of a child process.
function M.cmd(options)
  opts = options
  return function(dispatchers)
    local closing, id = false, 0
    local latest = {} -- uri -> number of the newest check, so a slow old one is dropped
    local server = {}

    function server.request(method, params, callback, notify_reply)
      id = id + 1
      local this = id
      local err, result
      if method == 'initialize' then
        result = {
          serverInfo = { name = 'tla_ls' },
          capabilities = {
            positionEncoding = 'utf-8',
            textDocumentSync = { openClose = true, change = 0, save = true },
            completionProvider = { triggerCharacters = { '\\', '!' } },
            definitionProvider = true,
            hoverProvider = true,
            documentSymbolProvider = true,
          },
        }
      elseif HANDLERS[method] then
        local ok, value = pcall(HANDLERS[method], params)
        if ok then
          result = value
        else
          err = { code = -32603, message = tostring(value) }
        end
      end
      vim.schedule(function()
        callback(err, result)
        if notify_reply then notify_reply(this) end
      end)
      return true, this
    end

    function server.notify(method, params)
      if method == 'textDocument/didOpen' or method == 'textDocument/didSave' then
        local uri = params.textDocument.uri
        latest[uri] = (latest[uri] or 0) + 1
        local run = latest[uri]
        lint(uri, function(diagnostics)
          if closing or latest[uri] ~= run then return end
          dispatchers.notification('textDocument/publishDiagnostics', { uri = uri, diagnostics = diagnostics })
        end)
      elseif method == 'textDocument/didClose' then
        latest[params.textDocument.uri] = (latest[params.textDocument.uri] or 0) + 1
      elseif method == 'exit' then
        server.terminate()
      end
      return true
    end

    function server.is_closing() return closing end

    function server.terminate()
      if closing then return end
      closing = true
      dispatchers.on_exit(0, 15)
    end

    return server
  end
end

return M
