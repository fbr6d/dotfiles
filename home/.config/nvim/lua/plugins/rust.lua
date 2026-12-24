-- rust-analyzer 루트 찾기 보정
-- 기본 동작은 Cargo.toml 을 먼저 찾아서, Cargo 크레이트 밖의 단독 .rs 파일
-- (예: ~/rustquest/exercises/*) 은 "not included in any crates" 가 되어 자동완성이 안 된다.
-- rust-project.json 이 더 가까이 있으면 그 폴더를 루트로 쓴다.
return {
  -- 2026-12-25 미쿠: Rust 디버깅은 codelldb 대신 gdb(DAP) — 이유는 config/rust_gdb.lua 맨 위.
  -- LazyVim rust extra의 config가 opts.dap을 codelldb로 덮어쓰지만, 그 뒤 vim.g.rustaceanvim과
  -- "keep"으로 합치므로 init에서 vim.g.rustaceanvim.dap을 먼저 넣어 두면 이쪽이 이긴다.
  {
    "mrcjkb/rustaceanvim",
    init = function()
      local rg = require("config.rust_gdb")
      vim.g.rustaceanvim = vim.tbl_deep_extend("force", vim.g.rustaceanvim or {}, {
        dap = {
          adapter = rg.adapter,
          configuration = rg.config("Rust (gdb)"),
          load_rust_types = false, -- lldb 전용 기능들은 끈다
          add_dynamic_library_paths = false,
          auto_generate_source_map = false,
        },
      })
    end,
  },
  {
    "mrcjkb/rustaceanvim",
    opts = {
      server = {
        root_dir = function(file_name, default_root_dir)
          local project = vim.fs.find("rust-project.json", {
            upward = true,
            path = vim.fs.dirname(file_name),
          })[1]
          if project then
            local project_dir = vim.fs.dirname(project)
            local cargo = vim.fs.find("Cargo.toml", { upward = true, path = vim.fs.dirname(file_name) })[1]
            -- Cargo.toml 이 rust-project.json 보다 더 안쪽에 있으면 Cargo 프로젝트를 따른다
            if not cargo or #vim.fs.dirname(cargo) <= #project_dir then
              return project_dir
            end
          end
          return default_root_dir(file_name)
        end,
        -- 2026-12-21 미쿠: rust-analyzer의 typed-hole 진단(`_`·todo!() 자리 채울 후보를 찾는 term search)이
        -- "failed to unify type owners"로 계속 패닉 → nvim에 -32603 오류가 반복됐다(rust-analyzer 이슈 #22659 계열).
        -- 그 진단 하나만 끈다. `_` 자리 오류 자체는 저장할 때 cargo check가 그대로 알려 준다.
        default_settings = {
          ["rust-analyzer"] = {
            diagnostics = {
              disabled = { "typed-hole" },
            },
          },
        },
      },
    },
  },
  -- 2026-12-21 미쿠: Rust 포맷은 rust-analyzer(stable rustfmt) 대신 conform으로 `rustfmt +nightly`.
  -- 전역 ~/.config/rustfmt/rustfmt.toml의 empty_item_single_line = false(빈 함수·impl을 "{" / "}" 두 줄로)는
  -- 실험용 옵션이라 nightly rustfmt에서만 먹는다. edition은 conform이 Cargo.toml에서 읽는다.
  -- nightly가 없으면(rustup toolchain 삭제 등) rust-analyzer 포맷으로 돌아간다.
  {
    "stevearc/conform.nvim",
    opts = function(_, opts)
      opts.formatters_by_ft = opts.formatters_by_ft or {}
      opts.formatters = opts.formatters or {}
      local has_nightly = vim.fn.isdirectory(vim.fn.expand("~/.rustup/toolchains/nightly-x86_64-unknown-linux-gnu/bin")) == 1
      if has_nightly then
        opts.formatters_by_ft.rust = { "rustfmt" }
        opts.formatters.rustfmt = { options = { nightly = true } }
      end
    end,
  },
}
