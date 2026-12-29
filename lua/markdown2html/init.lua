local parser = require("markdown2html.parser")

local M = {}

local config = {
  register = "+",
  notify = true,
  raw_html = true,
}

--- Configure markdown2html options.
---@param opts? { register?: string, notify?: boolean, raw_html?: boolean }
function M.setup(opts)
  config = vim.tbl_deep_extend("force", config, opts or {})
end

--- Convert buffer lines (or a line range) from Markdown to HTML and copy to register.
---@param opts? { bufnr?: number, line1?: number, line2?: number, register?: string, raw_html?: boolean }
---@return string html
function M.convert(opts)
  opts = opts or {}
  local bufnr = opts.bufnr or 0
  local start_line = opts.line1 and (opts.line1 - 1) or 0
  local end_line = opts.line2 or -1
  local raw_html = opts.raw_html
  if raw_html == nil then
    raw_html = config.raw_html
  end

  local lines = vim.api.nvim_buf_get_lines(bufnr, start_line, end_line, false)
  local html = parser.to_html(table.concat(lines, "\n"), { raw_html = raw_html })

  local reg = opts.register or config.register
  local ok, err = pcall(vim.fn.setreg, reg, html)
  if not ok then
    vim.notify("markdown2html: failed to set register '" .. reg .. "': " .. tostring(err), vim.log.levels.ERROR)
    return html
  end

  if config.notify then
    vim.notify("markdown2html: copied HTML to register '" .. reg .. "'", vim.log.levels.INFO)
  end

  return html
end

return M
