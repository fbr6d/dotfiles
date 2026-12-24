-- Rust debugging with gdb (DAP) instead of codelldb
--
-- 2026-12-25 미쿠 (마스터 "여기서 고쳐줘"): codelldb(LLDB)가 Rust enum 값을 잘못 보여 줬다
-- (jcc-as의 RawKind::Ident(".long")이 Punct('\b')로 보임; LLDB 22·23 모두 niche enum을 잘못 읽음).
-- gdb 18은 Rust enum을 정확히 읽고 DAP도 내장(--interpreter=dap)이라, Rust 디버깅 어댑터를
-- `rust-gdb`(rustup의 Rust printer를 불러 주는 gdb 래퍼)로 바꾼다.
--   * ../../gdb/rust_summary.py : 변수 창에 struct·enum 한 줄 요약을 채우는 gdb printer
--   * std/core/alloc 함수 안으로는 step 하지 않는다(codelldb의 step-avoid와 같은 동작)
-- 되돌리기: plugins/rust.lua·config/debug_f5.lua의 .bak-rustgdb-20261225 백업으로 복구하고 이 파일 삭제.
local M = {}

M.adapter_name = "rust-gdb"

local summary = vim.fn.stdpath("config") .. "/gdb/rust_summary.py"

M.adapter = {
  type = "executable",
  command = "rust-gdb",
  args = {
    "--quiet",
    "--interpreter=dap",
    "-iex", "set debuginfod enabled off",
    "-x", summary,
    "--eval-command", "skip -rfu ^(std|core|alloc)::",
  },
  name = M.adapter_name,
}

-- Register the adapter in nvim-dap (nvim-dap is lazy-loaded, so also when it loads later)
function M.register()
  local ok, dap = pcall(require, "dap")
  if ok and dap.adapters[M.adapter_name] == nil then
    dap.adapters[M.adapter_name] = M.adapter
  end
end

-- Launch configuration for a built Rust binary
function M.config(name, program, args, cwd)
  return {
    name = name,
    type = M.adapter_name,
    request = "launch",
    program = program,
    args = args or {},
    cwd = cwd,
    stopAtBeginningOfMainSubprogram = false,
  }
end

if package.loaded["dap"] then
  M.register()
else
  vim.api.nvim_create_autocmd("User", {
    pattern = "LazyLoad",
    group = vim.api.nvim_create_augroup("rust_gdb_register", { clear = true }),
    callback = function(ev)
      if ev.data == "nvim-dap" then
        M.register()
        return true -- once
      end
    end,
  })
end

return M
