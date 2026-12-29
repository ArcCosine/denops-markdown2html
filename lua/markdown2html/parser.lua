local M = {}

--- Escape special HTML characters.
---@param text string
---@return string
local function escape_html(text)
  return (text:gsub("[&<>\"]", {
    ["&"] = "&amp;",
    ["<"] = "&lt;",
    [">"] = "&gt;",
    ['"'] = "&quot;",
  }))
end

--- Trim leading and trailing whitespace.
---@param s string
---@return string
local function trim(s)
  return (s:gsub("^%s*(.-)%s*$", "%1"))
end

--- Store a protected snippet and return a unique placeholder token.
---@param store string[]
---@param html string
---@return string
local function protect(store, html)
  local idx = #store + 1
  store[idx] = html
  return string.format("\001PROT%d\001", idx)
end

--- Restore protected placeholders in text.
---@param text string
---@param store string[]
---@return string
local function restore(text, store)
  return (text:gsub("\001PROT(%d+)\001", function(idx)
    return store[tonumber(idx)] or ""
  end))
end

local BLOCK_HTML_TAGS = {
  address = true, article = true, aside = true, audio = true, base = true,
  basefont = true, blockquote = true, body = true, canvas = true, caption = true,
  center = true, col = true, colgroup = true, dd = true, details = true,
  dialog = true, dir = true, div = true, dl = true, dt = true,
  fieldset = true, figcaption = true, figure = true, footer = true, form = true,
  frame = true, frameset = true, h1 = true, h2 = true, h3 = true,
  h4 = true, h5 = true, h6 = true, head = true, header = true,
  hr = true, html = true, iframe = true, legend = true, li = true,
  link = true, main = true, menu = true, menuitem = true, nav = true,
  noframes = true, noscript = true, ol = true, optgroup = true, option = true,
  p = true, param = true, pre = true, script = true, search = true,
  section = true, style = true, summary = true, svg = true, table = true,
  tbody = true, td = true, template = true, textarea = true, tfoot = true,
  th = true, thead = true, title = true, tr = true, track = true,
  ul = true, video = true,
}

local RAW_CONTENT_TAGS = {
  pre = true,
  script = true,
  style = true,
  textarea = true,
}

--- Check if a line starts a block-level HTML element.
---@param line string
---@return "comment"|"raw"|"block"|nil kind
---@return string|nil tag_name
local function match_html_block(line)
  if line:match("^%s*<!%-%-") then
    return "comment", nil
  end
  if line:match("^%s*<!DOCTYPE") or line:match("^%s*<!doctype") or line:match("^%s*<%?") then
    return "block", nil
  end
  local tag = line:match("^%s*</?([%a][%w%-]*)[%s/>]") or line:match("^%s*</?([%a][%w%-]*)$")
  if tag then
    local lower = tag:lower()
    if RAW_CONTENT_TAGS[lower] and not line:match("^%s*</") then
      return "raw", lower
    end
    if BLOCK_HTML_TAGS[lower] then
      return "block", lower
    end
  end
  return nil, nil
end

--- Parse inline markdown elements into HTML.
---@param text string
---@param opts? { raw_html?: boolean }
---@return string
function M.parse_inline(text, opts)
  local raw_html = not opts or opts.raw_html ~= false
  local store = {}

  -- 1. Protect inline code spans (`...` or ``...``)
  text = text:gsub("(`+)(.-)%1", function(_, code)
    return protect(store, "<code>" .. escape_html(code) .. "</code>")
  end)

  -- 2. Protect backslash-escaped ASCII punctuation
  text = text:gsub("\\([!\"#$%%&'()*+,%-./:;<=>?@%[%\\%]^_`{|}~])", function(ch)
    return protect(store, escape_html(ch))
  end)

  -- 3. Protect autolinks (<https://...> or <mailto:...>)
  text = text:gsub("<(https?://[^%s>]+)>", function(url)
    local safe_url = escape_html(url)
    return protect(store, string.format('<a href="%s">%s</a>', safe_url, safe_url))
  end)
  text = text:gsub("<([%w._%%+-]+@[%w.-]+%.[%a]+)>", function(email)
    local safe_email = escape_html(email)
    return protect(store, string.format('<a href="mailto:%s">%s</a>', safe_email, safe_email))
  end)

  -- 4. Protect raw HTML tags, comments, and entities when raw_html is enabled;
  --    otherwise escape remaining raw HTML characters.
  if raw_html then
    text = text:gsub("(<!%-%-.-%-%->)", function(comment)
      return protect(store, comment)
    end)
    text = text:gsub("(<[/%a!?][^<>]*>)", function(tag)
      return protect(store, tag)
    end)
    text = text:gsub("(&%a[%w]*;)", function(ent)
      return protect(store, ent)
    end)
    text = text:gsub("(&#%d+;)", function(ent)
      return protect(store, ent)
    end)
    text = text:gsub("(&#[xX]%x+;)", function(ent)
      return protect(store, ent)
    end)
  end
  text = escape_html(text)

  -- 5. Images: ![alt](url "title") or ![alt](url)
  text = text:gsub("!%[([^%]]*)%]%(([^%s%)]+)%s+\"([^\"]*)\"%)", function(alt, url, title)
    return protect(store, string.format('<img src="%s" alt="%s" title="%s">', url, alt, title))
  end)
  text = text:gsub("!%[([^%]]*)%]%(([^%)]+)%)", function(alt, url)
    return protect(store, string.format('<img src="%s" alt="%s">', trim(url), alt))
  end)

  -- 6. Links: [label](url "title") or [label](url)
  text = text:gsub("%[([^%]]+)%]%(([^%s%)]+)%s+\"([^\"]*)\"%)", function(label, url, title)
    local inner = restore(M.parse_inline_formatting(label), store)
    return protect(store, string.format('<a href="%s" title="%s">%s</a>', url, title, inner))
  end)
  text = text:gsub("%[([^%]]+)%]%(([^%)]+)%)", function(label, url)
    local inner = restore(M.parse_inline_formatting(label), store)
    return protect(store, string.format('<a href="%s">%s</a>', trim(url), inner))
  end)

  -- 7. Inline formatting (bold, italic, strikethrough, hard line break)
  text = M.parse_inline_formatting(text)

  -- 8. Hard line breaks: two or more trailing spaces before newline
  text = text:gsub("  +\n", "<br>\n")

  return restore(text, store)
end

--- Apply emphasis and strikethrough formatting to already-escaped text.
---@param text string
---@return string
function M.parse_inline_formatting(text)
  -- Strikethrough
  text = text:gsub("~~(.-)~~", "<del>%1</del>")

  -- Bold + Italic
  text = text:gsub("%*%*%*(.-)%*%*%*", "<strong><em>%1</em></strong>")
  text = text:gsub("___(.-)___", "<strong><em>%1</em></strong>")

  -- Bold
  text = text:gsub("%*%*(.-)%*%*", "<strong>%1</strong>")
  text = text:gsub("__(.-)__", "<strong>%1</strong>")

  -- Italic with *
  text = text:gsub("%*(.-)%*", "<em>%1</em>")

  -- Italic with _ (avoid matching underscores inside words like foo_bar_baz)
  text = text:gsub("^_([^_]+)_$", "<em>%1</em>")
  text = text:gsub("^_([^_]+)_([%s%p])", "<em>%1</em>%2")
  text = text:gsub("([%s%p])_([^_]+)_$", "%1<em>%2</em>")
  text = text:gsub("([%s%p])_([^_]+)_([%s%p])", "%1<em>%2</em>%3")

  return text
end

--- Check if a line is blank.
---@param line string
---@return boolean
local function is_blank(line)
  return line:match("^%s*$") ~= nil
end

--- Check if a line is a horizontal rule.
---@param line string
---@return boolean
local function is_hr(line)
  local stripped = line:gsub("%s+", "")
  return stripped:match("^%-%-%-+$") ~= nil
    or stripped:match("^%*%*%*+$") ~= nil
    or stripped:match("^___+$") ~= nil
end

--- Parse ATX heading if matched.
---@param line string
---@return number|nil level
---@return string|nil content
local function match_heading(line)
  local hashes, rest = line:match("^%s*(#+)%s+(.*)$")
  if not hashes or #hashes > 6 then
    return nil, nil
  end
  -- Strip optional trailing hashes preceded by whitespace
  rest = rest:gsub("%s+#+%s*$", "")
  return #hashes, trim(rest)
end

--- Parse fenced code block opener (` ``` ` or `~~~`).
---@param line string
---@return string|nil fence
---@return string|nil lang
local function match_fence(line)
  local fence, info = line:match("^%s*(```+)%s*(.-)%s*$")
  if not fence then
    fence, info = line:match("^%s*(~~~+)%s*(.-)%s*$")
  end
  if not fence then
    return nil, nil
  end
  local lang = info:match("^(%S+)")
  return fence, lang
end

--- Match a list item line (unordered or ordered).
---@param line string
---@return number|nil indent
---@return string|nil kind "ul"|"ol"
---@return string|nil content
local function match_list_item(line)
  local spaces, _, content = line:match("^(%s*)([%-%*%+])%s+(.*)$")
  if spaces then
    return #spaces, "ul", content
  end
  local o_spaces, _, o_content = line:match("^(%s*)(%d+[%.%)])%s+(.*)$")
  if o_spaces then
    return #o_spaces, "ol", o_content
  end
  return nil, nil, nil
end

--- Split a markdown table row into trimmed cell strings.
---@param line string
---@return string[]
local function split_table_row(line)
  local s = trim(line)
  s = s:gsub("^|", ""):gsub("|$", "")
  local cells = {}
  local start = 1
  while true do
    local pos = s:find("|", start, true)
    if not pos then
      table.insert(cells, trim(s:sub(start)))
      break
    end
    table.insert(cells, trim(s:sub(start, pos - 1)))
    start = pos + 1
  end
  return cells
end

--- Parse GFM table alignment separator row. Returns alignments list or nil.
---@param line string
---@return string[]|nil
local function parse_table_alignments(line)
  if not line:find("|", 1, true) then
    return nil
  end
  local cells = split_table_row(line)
  if #cells == 0 then
    return nil
  end
  local alignments = {}
  for _, cell in ipairs(cells) do
    if cell:match("^:%-+:$") then
      table.insert(alignments, "center")
    elseif cell:match("^:%-+$") then
      table.insert(alignments, "left")
    elseif cell:match("^%-+:$") then
      table.insert(alignments, "right")
    elseif cell:match("^%-+$") then
      table.insert(alignments, "")
    else
      return nil
    end
  end
  return alignments
end

--- Format a table cell tag with optional alignment attribute.
---@param tag "th"|"td"
---@param text string
---@param align string|nil
---@param opts? { raw_html?: boolean }
---@return string
local function format_table_cell(tag, text, align, opts)
  local content = M.parse_inline(text, opts)
  if align and align ~= "" then
    return string.format('<%s align="%s">%s</%s>', tag, align, content, tag)
  end
  return string.format("<%s>%s</%s>", tag, content, tag)
end

--- Format a list item, supporting GFM task list checkboxes.
---@param text string
---@param opts? { raw_html?: boolean }
---@return string
local function format_list_item(text, opts)
  local check, rest = text:match("^%[([xX ])%]%s+(.*)$")
  if check then
    local checked_attr = (check:lower() == "x") and " checked" or ""
    return string.format(
      '<li><input type="checkbox" disabled%s> %s</li>',
      checked_attr,
      M.parse_inline(rest, opts)
    )
  end
  return string.format("<li>%s</li>", M.parse_inline(text, opts))
end

--- Parse a sequence of lines into HTML block elements.
---@param lines string[]
---@param opts? { raw_html?: boolean }
---@return string[]
local function parse_blocks(lines, opts)
  local raw_html = not opts or opts.raw_html ~= false
  local out = {}
  local i = 1
  local n = #lines

  while i <= n do
    local line = lines[i]
    local html_kind, html_tag = nil, nil
    if raw_html then
      html_kind, html_tag = match_html_block(line)
    end

    -- 1. Blank line
    if is_blank(line) then
      i = i + 1

    -- 2. Fenced code block
    elseif match_fence(line) then
      local fence, lang = match_fence(line)
      local fence_char = fence:sub(1, 1)
      local fence_len = #fence
      local code_lines = {}
      i = i + 1
      while i <= n do
        local close_fence = lines[i]:match("^%s*(" .. fence_char .. "+)%s*$")
        if close_fence and #close_fence >= fence_len then
          i = i + 1
          break
        end
        table.insert(code_lines, lines[i])
        i = i + 1
      end
      local code_html = escape_html(table.concat(code_lines, "\n"))
      if #code_lines > 0 then
        code_html = code_html .. "\n"
      end
      if lang and lang ~= "" then
        table.insert(out, string.format('<pre><code class="language-%s">%s</code></pre>', escape_html(lang), code_html))
      else
        table.insert(out, string.format("<pre><code>%s</code></pre>", code_html))
      end

    -- 3. Raw HTML block
    elseif html_kind then
      local html_lines = {}
      if html_kind == "comment" then
        while i <= n do
          table.insert(html_lines, lines[i])
          local found_end = lines[i]:find("-->", 1, true)
          i = i + 1
          if found_end then
            break
          end
        end
      elseif html_kind == "raw" then
        local close_pat = "</" .. html_tag .. "%s*>"
        while i <= n do
          table.insert(html_lines, lines[i])
          local found_end = lines[i]:lower():find(close_pat)
          i = i + 1
          if found_end then
            break
          end
        end
      else
        while i <= n and not is_blank(lines[i]) do
          table.insert(html_lines, lines[i])
          i = i + 1
        end
      end
      table.insert(out, table.concat(html_lines, "\n"))

    -- 4. ATX Heading
    elseif match_heading(line) then
      local level, content = match_heading(line)
      table.insert(out, string.format("<h%d>%s</h%d>", level, M.parse_inline(content, opts), level))
      i = i + 1

    -- 5. Horizontal Rule
    elseif is_hr(line) then
      table.insert(out, "<hr>")
      i = i + 1

    -- 6. Blockquote
    elseif line:match("^%s*>") then
      local quote_lines = {}
      while i <= n and lines[i]:match("^%s*>") do
        local stripped = lines[i]:gsub("^%s*>%s?", "", 1)
        table.insert(quote_lines, stripped)
        i = i + 1
      end
      local inner = table.concat(parse_blocks(quote_lines, opts), "\n")
      table.insert(out, string.format("<blockquote>\n%s\n</blockquote>", inner))

    -- 7. GFM Table
    elseif line:find("|", 1, true) and i + 1 <= n and parse_table_alignments(lines[i + 1]) then
      local headers = split_table_row(line)
      local alignments = parse_table_alignments(lines[i + 1])
      local thead_cells = {}
      for col = 1, #headers do
        table.insert(thead_cells, format_table_cell("th", headers[col], alignments[col], opts))
      end
      local tbl = {
        "<table>",
        "<thead>",
        "<tr>" .. table.concat(thead_cells) .. "</tr>",
        "</thead>",
        "<tbody>",
      }
      i = i + 2
      while i <= n and not is_blank(lines[i]) and lines[i]:find("|", 1, true) do
        local row_cells = split_table_row(lines[i])
        local td_cells = {}
        for col = 1, #headers do
          table.insert(td_cells, format_table_cell("td", row_cells[col] or "", alignments[col], opts))
        end
        table.insert(tbl, "<tr>" .. table.concat(td_cells) .. "</tr>")
        i = i + 1
      end
      table.insert(tbl, "</tbody>")
      table.insert(tbl, "</table>")
      table.insert(out, table.concat(tbl, "\n"))

    -- 8. List (supports nesting via indentation)
    elseif match_list_item(line) then
      local base_indent, kind, _ = match_list_item(line)
      local list_lines = { string.format("<%s>", kind) }

      while i <= n do
        local indent, cur_kind, content = match_list_item(lines[i])
        if not indent then
          break
        end
        if indent < base_indent then
          break
        elseif indent == base_indent then
          if cur_kind ~= kind then
            break
          end
          -- Collect nested sub-list lines if any follow
          local sub_lines = {}
          i = i + 1
          while i <= n do
            local sub_indent = match_list_item(lines[i])
            if sub_indent and sub_indent > base_indent then
              table.insert(sub_lines, lines[i])
              i = i + 1
            else
              break
            end
          end
          if #sub_lines > 0 then
            local sub_html = table.concat(parse_blocks(sub_lines, opts), "\n")
            local item_inner = format_list_item(content, opts):gsub("</li>$", "\n" .. sub_html .. "\n</li>")
            table.insert(list_lines, item_inner)
          else
            table.insert(list_lines, format_list_item(content, opts))
          end
        else
          -- Indented further at start; delegate to sub-block
          local sub_lines = {}
          while i <= n do
            local sub_indent = match_list_item(lines[i])
            if sub_indent and sub_indent > base_indent then
              table.insert(sub_lines, lines[i])
              i = i + 1
            else
              break
            end
          end
          table.insert(list_lines, table.concat(parse_blocks(sub_lines, opts), "\n"))
        end
      end

      table.insert(list_lines, string.format("</%s>", kind))
      table.insert(out, table.concat(list_lines, "\n"))

    -- 9. Paragraph
    else
      local para_lines = {}
      while i <= n do
        local cur = lines[i]
        if is_blank(cur)
          or match_fence(cur)
          or (raw_html and match_html_block(cur))
          or match_heading(cur)
          or is_hr(cur)
          or cur:match("^%s*>")
          or match_list_item(cur)
          or (cur:find("|", 1, true) and i + 1 <= n and parse_table_alignments(lines[i + 1]))
        then
          break
        end
        table.insert(para_lines, cur)
        i = i + 1
      end
      local raw_para = table.concat(para_lines, "\n")
      table.insert(out, string.format("<p>%s</p>", M.parse_inline(raw_para, opts)))
    end
  end

  return out
end

--- Convert a Markdown string into an HTML string.
---@param markdown string
---@param opts? { raw_html?: boolean }
---@return string
function M.to_html(markdown, opts)
  if not markdown or markdown == "" then
    return ""
  end

  -- Normalize line endings
  local normalized = markdown:gsub("\r\n", "\n"):gsub("\r", "\n")
  local lines = {}
  for line in (normalized .. "\n"):gmatch("([^\n]*)\n") do
    table.insert(lines, line)
  end
  -- Remove trailing synthetic empty element if input didn't end with newline
  if #lines > 0 and lines[#lines] == "" and normalized:sub(-1) ~= "\n" then
    table.remove(lines)
  end

  local blocks = parse_blocks(lines, opts)
  if #blocks == 0 then
    return ""
  end
  return table.concat(blocks, "\n") .. "\n"
end

return M
