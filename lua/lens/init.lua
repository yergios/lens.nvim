-- lua/lens/init.lua
local M = {}

local VISUAL_BLOCK = "\22"
local SELECT_BLOCK = "\19"
-- Mouse selections (and any 'selectmode' mappings) can land in Select mode
-- instead of Visual. Treat each select mode as its visual counterpart.
local SELECT_TO_VISUAL = { s = "v", S = "V", [SELECT_BLOCK] = VISUAL_BLOCK }
local namespace_id = vim.api.nvim_create_namespace("lens")
local highlights = {}

local config = {
  highlight_group = "LensHighlight",
  -- Appearance overrides (only applied when highlight_group == 'LensHighlight'):
  --   bg, fg, bold, italic, underline
  setup_keymaps = true,
  add_key = "<leader>l",
  remove_key = "<leader>l",
  clear_all_key = "<leader>L",
  silent = false, -- when true, suppress INFO-level notifications
}

local function notify(msg, level)
  if config.silent and level == vim.log.levels.INFO then
    return
  end
  vim.notify(msg, level)
end

-- Only auto-creates the group when using the default name.
-- If the user sets a custom highlight_group, they are responsible for defining it.
local function setup_hl()
  if config.highlight_group ~= "LensHighlight" then
    return
  end
  local folded = vim.api.nvim_get_hl(0, { name = "Folded", link = false })
  local visual = vim.api.nvim_get_hl(0, { name = "Visual", link = false })
  vim.api.nvim_set_hl(0, "LensHighlight", {
    bg = config.bg or folded.bg or visual.bg or 0x3e4451,
    fg = config.fg,
    bold = config.bold,
    italic = config.italic,
    underline = config.underline,
  })
end

-- Byte index just past the character starting at byte `idx` (0-indexed) of `line`.
-- Composing characters count as part of their base character, as in visual mode.
local function char_end(line, idx)
  if idx >= #line then
    return idx + 1 -- empty line or caret past the end; add_highlight clamps it
  end
  return vim.fn.byteidx(line, vim.fn.charidx(line, idx) + 1)
end

function M.add_highlight_from_visual()
  local mode = vim.fn.mode()
  mode = SELECT_TO_VISUAL[mode] or mode

  if mode ~= "v" and mode ~= "V" and mode ~= VISUAL_BLOCK then
    notify("Must be called from visual mode", vim.log.levels.WARN)
    return
  end

  local start_pos = vim.fn.getpos("v")
  local end_pos = vim.fn.getpos(".")
  local bufnr = vim.api.nvim_get_current_buf()

  -- Ensure start comes before end
  if start_pos[2] > end_pos[2] or (start_pos[2] == end_pos[2] and start_pos[3] > end_pos[3]) then
    start_pos, end_pos = end_pos, start_pos
  end

  local start_line = start_pos[2] - 1
  local end_line = end_pos[2] - 1
  local start_col, end_col

  if mode == "V" or mode == VISUAL_BLOCK then
    start_col = 0
    end_col = -1
  else
    start_col = start_pos[3] - 1
    -- getpos() points at the first byte of the last selected character, so the
    -- exclusive end must skip all of that character's bytes.
    local line = vim.api.nvim_buf_get_lines(bufnr, end_line, end_line + 1, false)[1] or ""
    end_col = char_end(line, end_pos[3] - 1)
  end

  -- V-line stops at the actual line text; visual block fills the buffer width.
  local fill_eol = mode ~= "V"

  -- Mode is part of the key by design: a `v` selection (col 0 to last char) and
  -- a `V` selection of the same line express different intent and remain distinct.
  -- For V-line and block mode, start_col/end_col are constants (0 / -1) so we
  -- omit them; for v-mode the columns identify the selection.
  local key
  if mode == "V" or mode == VISUAL_BLOCK then
    key = string.format("%d:%s:%d:%d", bufnr, mode, start_line, end_line)
  else
    key = string.format("%d:%s:%d:%d:%d:%d", bufnr, mode, start_line, start_col, end_line, end_col)
  end

  if highlights[key] then
    notify("Selection already highlighted", vim.log.levels.INFO)
  else
    M.add_highlight(bufnr, start_line, start_col, end_line, end_col, key, fill_eol)
    notify("Highlight added", vim.log.levels.INFO)
  end

  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "n", false)
end

function M.remove_highlight_at_cursor()
  local bufnr = vim.api.nvim_get_current_buf()
  local cursor = vim.api.nvim_win_get_cursor(0)
  local cur_line = cursor[1] - 1
  local cur_col = cursor[2]

  -- Read positions from the extmarks themselves: they move with buffer edits,
  -- while coordinates captured at creation time would go stale.
  for key, hl in pairs(highlights) do
    if hl.bufnr == bufnr then
      for i, id in ipairs(hl.ids) do
        local mark = vim.api.nvim_buf_get_extmark_by_id(bufnr, namespace_id, id, { details = true })
        local row, col, details = mark[1], mark[2], mark[3]
        -- to_eol marks cover the rest of their line no matter how its text has changed.
        if
          row == cur_line
          and cur_col >= col
          and (hl.to_eol[i] or details.end_row > row or cur_col < details.end_col)
        then
          M.remove_highlight(key)
          notify("Highlight removed", vim.log.levels.INFO)
          return
        end
      end
    end
  end

  notify("No highlight found at cursor", vim.log.levels.WARN)
end

function M.add_highlight(bufnr, start_line, start_col, end_line, end_col, key, fill_eol)
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return -- silently drop; the caller handed us a stale bufnr
  end
  if fill_eol == nil then
    fill_eol = true
  end
  local ids = {}
  local to_eol = {}

  -- nvim_buf_set_extmark returns the actual extmark id (unlike nvim_buf_add_highlight,
  -- which returns the namespace id and cannot be used with nvim_buf_del_extmark).
  local function add(line, sc, ec)
    local opts = { hl_group = config.highlight_group }
    if ec == -1 then
      if fill_eol then
        -- Highlight to end of line: range [line, sc] → [line+1, 0].
        -- hl_eol fills the visual line to the window edge past the last character.
        opts.end_line = line + 1
        opts.end_col = 0
        opts.hl_eol = true
      else
        -- Stop at the actual line length so the highlight does not extend past text.
        local lines = vim.api.nvim_buf_get_lines(bufnr, line, line + 1, false)
        opts.end_line = line
        opts.end_col = lines[1] and #lines[1] or 0
      end
    else
      -- Clamp to the actual line length; a mouse selection can place the caret
      -- one past the last valid character, which nvim_buf_set_extmark rejects.
      local lines = vim.api.nvim_buf_get_lines(bufnr, line, line + 1, false)
      local line_len = lines[1] and #lines[1] or 0
      opts.end_line = line
      opts.end_col = math.min(ec, line_len)
    end
    ids[#ids + 1] = vim.api.nvim_buf_set_extmark(bufnr, namespace_id, line, sc, opts)
    to_eol[#to_eol + 1] = ec == -1
  end

  if start_line == end_line then
    add(start_line, start_col, end_col)
  else
    add(start_line, start_col, -1)
    for line = start_line + 1, end_line - 1 do
      add(line, 0, -1)
    end
    add(end_line, 0, end_col)
  end

  highlights[key] = { bufnr = bufnr, ids = ids, to_eol = to_eol }
end

function M.remove_highlight(key)
  local hl = highlights[key]
  if not hl then
    return
  end
  for _, id in ipairs(hl.ids) do
    vim.api.nvim_buf_del_extmark(hl.bufnr, namespace_id, id)
  end
  highlights[key] = nil
end

function M.clear_all()
  if next(highlights) == nil then
    return -- nothing to do; stay silent so accidental presses don't notify
  end
  local seen = {}
  for _, hl in pairs(highlights) do
    if not seen[hl.bufnr] and vim.api.nvim_buf_is_valid(hl.bufnr) then
      vim.api.nvim_buf_clear_namespace(hl.bufnr, namespace_id, 0, -1)
      seen[hl.bufnr] = true
    end
  end
  highlights = {}
  notify("All highlights cleared", vim.log.levels.INFO)
end

-- Tracks keys we've bound so a second setup() call can release them before
-- registering new ones. Otherwise reconfiguring add_key would leave both old
-- and new keys bound.
local registered_keys = {}

local function unbind_keymaps()
  for _, item in ipairs(registered_keys) do
    pcall(vim.keymap.del, item.modes, item.lhs)
  end
  registered_keys = {}
end

-- Keymap spec in lazy.nvim format, built from the current config. setup()
-- binds from the same list so the two never disagree.
local function build_keys()
  return {
    {
      config.add_key,
      M.add_highlight_from_visual,
      mode = { "x", "s" },
      desc = "Add highlight to visual selection",
    },
    {
      config.remove_key,
      M.remove_highlight_at_cursor,
      mode = "n",
      desc = "Remove highlight at cursor",
    },
    { config.clear_all_key, M.clear_all, mode = "n", desc = "Clear all highlights" },
  }
end

local function setup_keymaps()
  unbind_keymaps()
  if not config.setup_keymaps then
    return
  end
  for _, spec in ipairs(M.keys) do
    vim.keymap.set(spec.mode, spec[1], spec[2], { desc = spec.desc })
    registered_keys[#registered_keys + 1] = { modes = spec.mode, lhs = spec[1] }
  end
end

function M.setup(opts)
  config = vim.tbl_deep_extend("force", config, opts or {})
  M.keys = build_keys()
  setup_hl()
  setup_keymaps()
end

-- lazy.nvim reads `keys` before setup() runs, so at that point this holds the
-- defaults. setup() rebuilds it with the configured keys.
M.keys = build_keys()

setup_hl() -- create highlight group at load; keymaps wait for M.setup()

-- Referesh LensHighlight on colorscheme change and drop cached entries for buffers that get wiped so highlights{} doesn't grow
local augroup = vim.api.nvim_create_augroup("Lens", { clear = true })
vim.api.nvim_create_autocmd("ColorScheme", { group = augroup, callback = setup_hl })
vim.api.nvim_create_autocmd("BufWipeout", {
  group = augroup,
  callback = function(args)
    for key, hl in pairs(highlights) do
      if hl.bufnr == args.buf then
        highlights[key] = nil
      end
    end
  end,
})

return M
