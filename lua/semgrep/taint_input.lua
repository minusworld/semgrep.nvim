local input = require("semgrep.input")

local M = {}

---@param source_lines string[]
---@param sink_lines string[]
---@return string|nil source
---@return string|nil sink
---@return string|nil error
function M.validate_patterns(source_lines, sink_lines)
  local source = input.prepare_pattern(vim.deepcopy(source_lines))
  local sink = input.prepare_pattern(vim.deepcopy(sink_lines))
  if not source or not sink then
    return nil, nil, "both source and sink patterns are required"
  end
  return source, sink, nil
end

---@param opts { lang: string }
---@param on_submit fun(source: string, sink: string)
function M.open(opts, on_submit)
  local panel_width = math.min(38, math.floor((vim.o.columns - 6) / 2))
  local height = 8
  local gap = 2
  local total_width = panel_width * 2 + gap
  local left_col = math.floor((vim.o.columns - total_width) / 2)
  local row = math.floor((vim.o.lines - height) / 2)

  local source_buf = vim.api.nvim_create_buf(false, true)
  vim.bo[source_buf].buftype = "nofile"
  vim.bo[source_buf].filetype = opts.lang or ""

  local sink_buf = vim.api.nvim_create_buf(false, true)
  vim.bo[sink_buf].buftype = "nofile"
  vim.bo[sink_buf].filetype = opts.lang or ""

  local source_win = vim.api.nvim_open_win(source_buf, true, {
    relative = "editor",
    width = panel_width,
    height = height,
    row = row,
    col = left_col,
    border = "rounded",
    title = " Source Pattern ",
    title_pos = "center",
    style = "minimal",
  })

  local sink_win = vim.api.nvim_open_win(sink_buf, false, {
    relative = "editor",
    width = panel_width,
    height = height,
    row = row,
    col = left_col + panel_width + gap,
    border = "rounded",
    title = " Sink Pattern ",
    title_pos = "center",
    style = "minimal",
  })

  vim.cmd("startinsert")

  local closed = false
  local function close()
    if closed then
      return
    end
    closed = true
    for _, w in ipairs({ source_win, sink_win }) do
      if vim.api.nvim_win_is_valid(w) then
        vim.api.nvim_win_close(w, true)
      end
    end
    for _, b in ipairs({ source_buf, sink_buf }) do
      if vim.api.nvim_buf_is_valid(b) then
        vim.api.nvim_buf_delete(b, { force = true })
      end
    end
  end

  local function submit()
    local source_lines = vim.api.nvim_buf_get_lines(source_buf, 0, -1, false)
    local sink_lines = vim.api.nvim_buf_get_lines(sink_buf, 0, -1, false)
    close()
    local source, sink, err = M.validate_patterns(source_lines, sink_lines)
    if err then
      vim.notify("semgrep: " .. err, vim.log.levels.WARN)
      return
    end
    on_submit(source, sink)
  end

  for _, buf in ipairs({ source_buf, sink_buf }) do
    local other_win = buf == source_buf and sink_win or source_win
    vim.keymap.set("n", "<Tab>", function()
      if vim.api.nvim_win_is_valid(other_win) then
        vim.api.nvim_set_current_win(other_win)
      end
    end, { buffer = buf })
    vim.keymap.set("n", "<S-Tab>", function()
      if vim.api.nvim_win_is_valid(other_win) then
        vim.api.nvim_set_current_win(other_win)
      end
    end, { buffer = buf })
    vim.keymap.set("n", "<CR>", submit, { buffer = buf })
    vim.keymap.set("i", "<C-CR>", submit, { buffer = buf })
    vim.keymap.set("n", "<Esc>", close, { buffer = buf })
    vim.keymap.set("n", "q", close, { buffer = buf })
  end

  for _, buf in ipairs({ source_buf, sink_buf }) do
    vim.api.nvim_create_autocmd("WinClosed", {
      buffer = buf,
      once = true,
      callback = close,
    })
  end
end

return M
