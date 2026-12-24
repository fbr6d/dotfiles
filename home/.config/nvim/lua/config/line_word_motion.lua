-- w / e / b stay on the current line (2026-12-21 master: "w, e, b로 움직일 때 줄 안 넘어가게")
-- Vim's own w/e/b jump to the next/previous line when there is no word left
-- ('whichwrap' does not cover them). These wrappers run the real motion one
-- step at a time; when a step would leave the line:
--   w / e -> stop on the last character of the line
--   b     -> stay where you are (already at the line's first word)
-- Normal and Visual mode only. Operator-pending (dw, cw, de, ...) keeps Vim's
-- behaviour, which already stops at the line end for dw/cw.
local M = {}

local function last_char_col(line)
  if #line == 0 then
    return 0
  end
  -- byte column (0-based) where the last (possibly multibyte, e.g. Korean) character starts
  return #line - 1 + vim.str_utf_start(line, #line)
end

local function bounded(key)
  return function()
    for _ = 1, vim.v.count1 do
      local row, col = unpack(vim.api.nvim_win_get_cursor(0))
      vim.cmd("normal! " .. key)
      if vim.api.nvim_win_get_cursor(0)[1] ~= row then
        if key == "b" then
          vim.api.nvim_win_set_cursor(0, { row, col })
        else
          local line = vim.api.nvim_buf_get_lines(0, row - 1, row, false)[1] or ""
          vim.api.nvim_win_set_cursor(0, { row, last_char_col(line) })
        end
        break
      end
    end
  end
end

function M.setup()
  local descs = {
    w = "Next word (stay on line)",
    e = "End of word (stay on line)",
    b = "Previous word (stay on line)",
  }
  for key, desc in pairs(descs) do
    vim.keymap.set({ "n", "x" }, key, bounded(key), { desc = desc })
  end
end

return M
