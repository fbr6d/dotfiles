-- Assembly (.s) support for the rcc C-compiler project (2026-12-08, master's request):
--   * Tree-sitter "asm" parser: colors mnemonics, registers, labels, directives, comments
--   * asm-lsp (installed by Mason): K on an instruction/register shows its manual entry,
--     completion of instructions/registers/directives
--     (settings: ~/.config/asm-lsp/.asm-lsp.toml — its own diagnostics are off, see below)
--   * linter "gas": runs the real GNU assembler (`as`) on the buffer and shows its
--     errors/warnings. Unlike asm-lsp (only on save) it also runs when leaving insert
--     mode, without saving (LazyVim nvim-lint events: BufReadPost, BufWritePost, InsertLeave).
--   * formatter: OFF (2026-12-22 master: "nvim 어셈블리 포맷터 꺼줘").
--     asmfmt is no longer used and asm buffers are not auto-formatted on save
--     (also no LSP fallback). asmfmt stays installed by Mason; to turn it back on,
--     restore asm.lua.bak-nofmt-20261222.
local function gas_linter()
  local severities = {
    Error = vim.diagnostic.severity.ERROR,
    Warning = vim.diagnostic.severity.WARN,
  }
  return {
    cmd = "as",
    stdin = true,
    -- read the buffer from stdin, check only (object goes nowhere)
    args = { "--64", "-o", "/dev/null", "-" },
    stream = "stderr",
    ignore_exitcode = true,
    -- "{standard input}:4: Error: no such instruction: `mvo rax,42'"
    parser = require("lint.parser").from_pattern(
      "^[^:]+:(%d+): (%a+): (.*)$",
      { "lnum", "severity", "message" },
      severities,
      { source = "gas" }
    ),
  }
end

return {
  {
    "nvim-treesitter/nvim-treesitter",
    opts = { ensure_installed = { "asm" } },
  },
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        asm_lsp = {},
      },
    },
  },
  {
    "mfussenegger/nvim-lint",
    opts = function(_, opts)
      opts.linters_by_ft = opts.linters_by_ft or {}
      opts.linters_by_ft.asm = { "gas" }
      opts.linters = opts.linters or {}
      opts.linters.gas = gas_linter()
    end,
  },
  {
    "stevearc/conform.nvim",
    opts = function(_, opts)
      opts.formatters_by_ft = opts.formatters_by_ft or {}
      opts.formatters_by_ft.asm = {} -- no formatter for assembly
    end,
    init = function()
      -- no format on save for assembly buffers (LazyVim autoformat is per-buffer via vim.b.autoformat)
      vim.api.nvim_create_autocmd("FileType", {
        pattern = "asm",
        callback = function()
          vim.b.autoformat = false
        end,
      })
    end,
  },
  {
    "mason-org/mason.nvim",
    opts = { ensure_installed = { "asmfmt" } },
  },
}
