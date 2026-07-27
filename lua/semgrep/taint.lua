local config = require("semgrep.config")
local parser = require("semgrep.parser")
local languages = require("semgrep.languages")

local M = {}

---@type SemgrepFinding[]
M.last_results = {}

---@type string|nil
M.last_source = nil

---@type string|nil
M.last_sink = nil

local function indent_pattern(pattern, spaces)
  local prefix = string.rep(" ", spaces)
  local lines = vim.split(pattern, "\n", { plain = true })
  for i, line in ipairs(lines) do
    lines[i] = prefix .. line
  end
  return table.concat(lines, "\n")
end

---@param source string
---@param sink string
---@param lang string
---@return string
function M.build_rule(source, sink, lang)
  return table.concat({
    "rules:",
    "  - id: semgrep-nvim-taint",
    '    message: "Tainted data flows from source to sink"',
    "    languages:",
    "      - " .. lang,
    "    severity: WARNING",
    "    mode: taint",
    "    pattern-sources:",
    "      - pattern: |",
    indent_pattern(source, 10),
    "    pattern-sinks:",
    "      - pattern: |",
    indent_pattern(sink, 10),
  }, "\n")
end

---@param rule_file string
---@param target string
---@return string[]
function M.build_cmd(rule_file, target)
  local cmd = { config.options.cmd, "scan", "--json", "--quiet", "--config", rule_file, "--pro" }
  vim.list_extend(cmd, config.options.extra_args or {})
  table.insert(cmd, target)
  return cmd
end

---@param source string
---@param sink string
---@param lang string
---@param target string
---@param on_done fun(findings: SemgrepFinding[])
function M.run(source, sink, lang, target, on_done)
  local yaml = M.build_rule(source, sink, lang)
  local tempfile = vim.fn.tempname() .. ".yaml"
  vim.fn.writefile(vim.split(yaml, "\n", { plain = true }), tempfile)

  local cmd = M.build_cmd(tempfile, target)

  local ok, err = pcall(vim.system, cmd, { text = true }, function(obj)
    vim.schedule(function()
      vim.fn.delete(tempfile)

      if obj.code ~= 0 and (obj.stdout == nil or obj.stdout == "") then
        vim.notify("semgrep taint failed: " .. (obj.stderr or "unknown error"), vim.log.levels.ERROR)
        return
      end

      local findings, perr = parser.parse(obj.stdout)
      if not findings then
        vim.notify("semgrep: " .. (perr or "parse error"), vim.log.levels.ERROR)
        return
      end

      on_done(findings)
    end)
  end)

  if not ok then
    vim.fn.delete(tempfile)
    vim.notify("semgrep: could not spawn `" .. config.options.cmd .. "` (" .. tostring(err) .. ")", vim.log.levels.ERROR)
  end
end

---@param opts { source: string|nil, sink: string|nil, lang: string|nil, target: string|nil }|nil
function M.taint(opts)
  opts = opts or {}

  local lang = opts.lang
  if not lang then
    local ft = vim.bo.filetype
    lang = languages.from_filetype(ft)
    if not lang then
      vim.notify(
        ("semgrep: unsupported filetype '%s'. Open a file with a supported language."):format(ft),
        vim.log.levels.ERROR
      )
      return
    end
  end

  local function do_taint(source, sink)
    if not source or source == "" or not sink or sink == "" then
      return
    end

    local target = opts.target or vim.fn.getcwd()
    vim.notify("semgrep: running taint analysis...")

    M.run(source, sink, lang, target, function(findings)
      M.last_results = findings
      M.last_source = source
      M.last_sink = sink
      local label = "taint: " .. source:gsub("\n", " ") .. " -> " .. sink:gsub("\n", " ")
      vim.notify(("semgrep: %d taint finding(s)"):format(#findings))
      vim.schedule(function()
        require("semgrep.pickers").open_search(findings, label)
      end)
    end)
  end

  if opts.source and opts.sink then
    do_taint(opts.source, opts.sink)
  else
    require("semgrep.taint_input").open({ lang = lang }, do_taint)
  end
end

return M
