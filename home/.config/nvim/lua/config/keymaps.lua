-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here

-- Key descriptions in Korean (which-key popup, F1 list); see config/keymap_ko.lua
require("config.keymap_ko_apply").setup()

-- F1: searchable list of every key mapping (LazyVim's built-in keymaps picker),
-- the same key that shows kitty's and yazi's shortcut lists
vim.keymap.set({ "n", "i", "v" }, "<F1>", function()
  -- list across the full width (descriptions fit), source preview below it
  Snacks.picker.keymaps({ layout = { preset = "vertical" } })
end, { desc = "Shortcut list" })

-- F2: show / hide inferred types next to the code (LSP inlay hints, same as <leader>uh)
Snacks.toggle.inlay_hints():map("<F2>", { mode = { "n", "i" } })

-- x / X delete characters without copying them (black-hole register), so they
-- don't overwrite the clipboard
vim.keymap.set({ "n", "x" }, "x", '"_x', { desc = "Delete char (no copy)" })
vim.keymap.set({ "n", "x" }, "X", '"_X', { desc = "Delete char before (no copy)" })

-- Recent commands with what they do, bottom right (<leader>uk toggles); see config/key_history.lua
require("config.key_history")

-- Ctrl+/: shell in a kitty split on the right instead of a terminal inside nvim; see config/project_terminal.lua
require("config.project_terminal")

-- F5: debug the Rust program (asks for its arguments; continues when already debugging); see config/debug_f5.lua
require("config.debug_f5")

-- Mouse wheel scroll keeps the edit position (VS Code style); see config/scroll_keep_cursor.lua
require("config.scroll_keep_cursor")

-- Save the open state (files, splits, cursor) with <leader>qw and automatically; :KeepRestore loads it; see config/session_keep.lua
require("config.session_keep")

-- w / e / b stop at the line end instead of jumping to the next/previous line; see config/line_word_motion.lua
require("config.line_word_motion").setup()

-- Ctrl+d / Ctrl+u: half-page scroll, then put the cursor line in the middle of the
-- screen (zz) so it is always easy to find (2026-12-21 master)
vim.keymap.set({ "n", "x" }, "<C-d>", "<C-d>zz", { desc = "Half page down (centered)" })
vim.keymap.set({ "n", "x" }, "<C-u>", "<C-u>zz", { desc = "Half page up (centered)" })

-- Visual p: paste over the selection WITHOUT putting the replaced text into the
-- clipboard, so the same text can be pasted again (2026-12-21 master).
-- Neovim's visual P does exactly this; p is mapped to it.
vim.keymap.set("x", "p", "P", { desc = "Paste over selection (keep clipboard)" })

-- <leader>dX: remove every debugger breakpoint in all files at once
-- (next to <leader>db toggle / <leader>dB condition; 2026-12-23 master)
vim.keymap.set("n", "<leader>dX", function()
  require("dap").clear_breakpoints()
  vim.notify("중단점을 모두 지웠어요")
end, { desc = "Clear All Breakpoints" })
