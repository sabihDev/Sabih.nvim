# toodle.nvim

A tiny TODO/FIXME/markdown-checkbox picker for Neovim, with live fuzzy search and preview. No dependencies.

## Features

- Recursively scans your project for `TODO`, `FIXME`, and markdown `- [ ]` checkboxes
- Supported languages: JS, JSX, TS, TSX, HTML, CSS, Rust, C, Lua, Markdown
- Live fuzzy filtering as you type (case-insensitive)
- Side-by-side preview pane
- Filter by tag (`TODO` / `FIXME` / `CHECKBOX`) or by language

## Installation

### Using `vim.pack` (Neovim 0.12+)

```lua
vim.pack.add({
    { src = "https://github.com/<your-username>/toodle.nvim" },
})

require("toodle").setup()
```

### Using `lazy.nvim`

```lua
{
    "<your-username>/toodle.nvim",
    config = function()
        require("toodle").setup()
    end,
}
```

## Usage

Run `:Sabih` from anywhere in your project.

| Key             | Action                          |
|-----------------|----------------------------------|
| Type            | Fuzzy filter results             |
| `<C-j>` / `<Down>` | Move selection down            |
| `<C-k>` / `<Up>`   | Move selection up              |
| `<C-t>`         | Cycle tag filter (all/TODO/FIXME/CHECKBOX) |
| `<C-l>`         | Cycle language filter            |
| `<CR>`          | Jump to selected item            |
| `<Esc>` / `q`   | Close                             |

## License

MIT
