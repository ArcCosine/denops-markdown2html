# denops-markdown2html

This Neovim plugin converts Markdown buffers (or selected line ranges) to HTML and yanks them to the clipboard.
Implemented in pure Lua with zero external dependencies (no Deno or `denops.vim` required).

## Requirements

- Neovim >= 0.10

## Installation

### lazy.nvim

```lua
{
  "ArcCosine/denops-markdown2html",
  cmd = "DenopsMarkdown2Html",
  opts = {
    register = "+",
    notify = true,
    raw_html = true,
  },
}
```

### vim-plug

```vim
Plug 'ArcCosine/denops-markdown2html'
```

### dein.vim

```vim
call dein#add('ArcCosine/denops-markdown2html')
```

## Configuration (Optional)

```lua
require("markdown2html").setup({
  register = "+", -- target register for converted HTML
  notify = true,  -- show notification after copying
  raw_html = true, -- keep HTML inside Markdown as-is (set false to escape)
})
```

## Usage

Convert the entire current buffer and copy HTML to the clipboard:

```vim
:DenopsMarkdown2Html
```

Convert a selected range (e.g. Visual mode `'<,'>` or line numbers):

```vim
:'<,'>DenopsMarkdown2Html
```

## Testing

```bash
nvim --headless -u NONE -n -i NONE -c "set rtp+=." -c "luafile tests/run_tests.lua" -c "qa!"
```

## License

MIT

## Author

[ArcCosine](https://social.vivaldi.net/@ArcCosine)
