if vim.g.loaded_markdown2html then
  return
end
vim.g.loaded_markdown2html = true

vim.api.nvim_create_user_command("DenopsMarkdown2Html", function(cmd_opts)
  local convert_opts = {}
  if cmd_opts.range > 0 then
    convert_opts.line1 = cmd_opts.line1
    convert_opts.line2 = cmd_opts.line2
  end
  require("markdown2html").convert(convert_opts)
end, {
  range = true,
  desc = "Convert Markdown buffer or range to HTML and copy to clipboard",
})
