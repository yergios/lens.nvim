# lens.nvim

[![CI](https://github.com/yergios/lens.nvim/actions/workflows/ci.yml/badge.svg?branch=master)](https://github.com/yergios/lens.nvim/actions/workflows/ci.yml)

For those of you who do this to focus whenever you are reading text:

![Preview](https://i.imgur.com/dugfL83.gif)

Now you get to do this:

![Preview](https://i.imgur.com/TJdl1GW.gif)

## Getting started

### Requirements

- Neovim >= v0.9

### Installation

**lazy.nvim**

```lua
{
  'yergios/lens.nvim',
  event = 'VeryLazy',
  config = function()
    require('lens').setup()
  end,
}
```

## Usage

1. Select text in any visual mode (`v`, `V`, or `<C-v>`).
2. Press `<leader>l` to pin the highlight.
3. Move the cursor onto a highlight and press `<leader>l` to remove it.
4. Press `<leader>L` to clear every highlight in every buffer.

**Selection-mode behavior:**

- `v` (charwise) — highlights exactly the selected range.
- `V` (linewise) — highlights each line from column 0 to its last character.
- `<C-v>` (block) — highlights each line from column 0 to the full visual width of the window, ignoring the block's column bounds. Use `v` for column-precise ranges.

## Configuration

Pass options to `setup()`. All fields are optional.

```lua
require('lens').setup({
  -- Highlight group applied to pinned selections.
  -- Defaults to 'LensHighlight', which is auto-created from your 'Folded' colors
  -- (falling back to 'Visual' if 'Folded' has no background).
  -- Set this to an existing group name to take full control of appearance.
  highlight_group = 'LensHighlight',

  -- Appearance overrides — only used when highlight_group == 'LensHighlight'.
  bg        = nil,     -- hex number, e.g. 0xff0000
  fg        = nil,
  bold      = false,
  italic    = false,
  underline = false,

  -- Set to false to skip keymap registration (manage keys yourself).
  setup_keymaps = true,
  add_key       = '<leader>l',
  remove_key    = '<leader>l',
  clear_all_key = '<leader>L',

  -- When true, suppress INFO-level notifications (duplicate, added, cleared).
  -- WARN-level notifications (e.g. called outside visual mode) are always shown.
  silent = false,
})
```

## Keymaps

| Mode          | Key         | Action                        |
| ------------- | ----------- | ----------------------------- |
| Visual/Select | `<leader>l` | Pin highlight to selection    |
| Normal        | `<leader>l` | Remove highlight under cursor |
| Normal        | `<leader>L` | Clear all highlights          |

## API

```lua
local lens = require('lens')

-- Pin a highlight programmatically (0-indexed lines, 0-indexed cols, end_col exclusive).
-- fill_eol (optional, default true): when end_col is -1, true fills the buffer width
-- past the line text; false stops at the last character of each line.
lens.add_highlight(bufnr, start_line, start_col, end_line, end_col, key, fill_eol)

-- Remove a highlight by the key returned above.
lens.remove_highlight(key)

-- Pin a highlight from the current visual or select selection. Exits visual mode on completion.
lens.add_highlight_from_visual()

-- Remove the highlight that covers the current cursor position.
lens.remove_highlight_at_cursor()

-- Remove every highlight in every buffer.
lens.clear_all()

-- The keymaps as a lazy.nvim `keys` spec, built from the configured keys.
-- lazy.nvim reads it before setup() runs, so it holds the defaults there;
-- setup() rebuilds it.
lens.keys
```
