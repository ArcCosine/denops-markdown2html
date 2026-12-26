-- Run with: nvim --headless -u NONE -c "set rtp+=." -c "luafile tests/run_tests.lua" -c "qa!"
local parser = require("markdown2html.parser")
local m2h = require("markdown2html")

local passed = 0
local failed = 0

local function assert_eq(name, actual, expected)
  if actual == expected then
    passed = passed + 1
  else
    failed = failed + 1
    io.stderr:write(string.format(
      "FAIL [%s]\n  expected:\n%s\n  actual:\n%s\n",
      name,
      tostring(expected),
      tostring(actual)
    ))
  end
end

-- 1. Headings (no headerIds)
assert_eq("headings", parser.to_html("# H1\n## H2\n###### H6"), "<h1>H1</h1>\n<h2>H2</h2>\n<h6>H6</h6>\n")

-- 2. Paragraph and inline formatting
assert_eq(
  "inline formatting",
  parser.to_html("Hello **bold** *italic* _under_ ***both*** ~~del~~ foo_bar_baz"),
  "<p>Hello <strong>bold</strong> <em>italic</em> <em>under</em> <strong><em>both</em></strong> <del>del</del> foo_bar_baz</p>\n"
)

-- 3. Inline code protects inner markdown & escapes HTML
assert_eq(
  "inline code",
  parser.to_html("Use `*not italic*` and `<tag>`"),
  "<p>Use <code>*not italic*</code> and <code>&lt;tag&gt;</code></p>\n"
)

-- 4. Links and images
assert_eq(
  "links and images",
  parser.to_html("[Click **here**](https://example.com) and ![alt text](img.png)"),
  '<p><a href="https://example.com">Click <strong>here</strong></a> and <img src="img.png" alt="alt text"></p>\n'
)

-- 5. Autolinks (no email mangling)
assert_eq(
  "autolinks",
  parser.to_html("<https://example.com> <user@example.com>"),
  '<p><a href="https://example.com">https://example.com</a> <a href="mailto:user@example.com">user@example.com</a></p>\n'
)

-- 6. Fenced code block
assert_eq(
  "fenced code",
  parser.to_html("```lua\nlocal x = 1 < 2\n```"),
  '<pre><code class="language-lua">local x = 1 &lt; 2\n</code></pre>\n'
)

-- 7. Blockquote and HR
assert_eq(
  "blockquote and hr",
  parser.to_html("> Quote line\n\n---"),
  "<blockquote>\n<p>Quote line</p>\n</blockquote>\n<hr>\n"
)

-- 8. Unordered, ordered, nested, and task lists
assert_eq(
  "lists",
  parser.to_html("- item 1\n  - nested\n- [x] done\n- [ ] todo\n\n1. first\n2. second"),
  '<ul>\n<li>item 1\n<ul>\n<li>nested</li>\n</ul>\n</li>\n<li><input type="checkbox" disabled checked> done</li>\n<li><input type="checkbox" disabled> todo</li>\n</ul>\n<ol>\n<li>first</li>\n<li>second</li>\n</ol>\n'
)

-- 9. GFM Table
assert_eq(
  "table",
  parser.to_html("| Name | Score |\n| :--- | ---: |\n| Alice | 100 |"),
  '<table>\n<thead>\n<tr><th align="left">Name</th><th align="right">Score</th></tr>\n</thead>\n<tbody>\n<tr><td align="left">Alice</td><td align="right">100</td></tr>\n</tbody>\n</table>\n'
)

-- 10. Neovim buffer + :DenopsMarkdown2Html command integration
m2h.setup({ register = '"', notify = false })
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "# Title", "", "Body **text**" })
vim.cmd("runtime plugin/markdown2html.lua")
vim.cmd("DenopsMarkdown2Html")
assert_eq("command integration", vim.fn.getreg('"'), "<h1>Title</h1>\n<p>Body <strong>text</strong></p>\n")

-- 11. Range command integration
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "# Skip", "## Keep", "Line" })
vim.cmd("2,3DenopsMarkdown2Html")
assert_eq("range command", vim.fn.getreg('"'), "<h2>Keep</h2>\n<p>Line</p>\n")

print(string.format("Tests finished: %d passed, %d failed", passed, failed))
if failed > 0 then
  vim.cmd("cquit 1")
end
