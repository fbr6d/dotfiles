-- F5: one key to debug a Rust program
--   * no debug session: save all files, ask for the program's arguments
--     (paths relative to the Cargo project root, Tab completes file names,
--     the last arguments are filled in so Enter alone reuses them),
--     then build and start the program's binary under the debugger
--   * debug session running: continue to the next breakpoint
-- Arguments are remembered per project, also after restarting Neovim.
local M = {}

local store = vim.fn.stdpath("data") .. "/debug_f5_args.json"

local function load()
  local ok, data = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(store), "\n"))
  end)
  return ok and type(data) == "table" and data or {}
end

local function save(data)
  pcall(vim.fn.writefile, { vim.json.encode(data) }, store)
end

-- Cargo project root of the current file (where Cargo.toml is)
local function cargo_root()
  local file = vim.api.nvim_buf_get_name(0)
  local found = vim.fs.find("Cargo.toml", { upward = true, path = vim.fs.dirname(file) })[1]
  return found and vim.fs.dirname(found) or vim.fn.getcwd()
end

-- Ask for the arguments; nil when cancelled with Esc
local function ask_args(root)
  local saved = load()
  local prev = vim.fn.getcwd()
  vim.fn.chdir(root) -- file completion starts at the project root
  vim.g.debug_args_prompt = true -- file list pops up while typing (plugins/completion.lua)
  local ok, input = pcall(vim.fn.input, {
    prompt = "Debug args (" .. vim.fn.fnamemodify(root, ":t") .. "): ",
    default = saved[root] or "",
    completion = "file",
    cancelreturn = "\0",
  })
  vim.g.debug_args_prompt = false
  vim.fn.chdir(prev)
  if not ok or input == "\0" then
    return nil
  end
  saved[root] = input
  save(saved)
  return vim.split(vim.trim(input), "%s+", { trimempty = true })
end

-- Start the crate's binary (the "cargo run" target) with the given arguments.
-- The debugger's working directory is the project root, so relative paths work.
local function start_rust(args)
  local fallback = function()
    vim.cmd.RustLsp({ "debuggables", unpack(args) })
  end
  local client = vim.lsp.get_clients({ bufnr = 0, name = "rust-analyzer" })[1]
  if not client then
    vim.notify("rust-analyzer is not running yet", vim.log.levels.WARN)
    return
  end
  local params = { textDocument = vim.lsp.util.make_text_document_params(), position = nil }
  client:request("experimental/runnables", params, function(_, result)
    local ok = pcall(function()
      local bin
      for _, r in ipairs(result or {}) do
        if r.args and r.args.cargoArgs and r.args.cargoArgs[1] == "run" then
          bin = r
          break
        end
      end
      if not bin then
        error("no binary target")
      end
      local a = vim.deepcopy(bin.args)
      require("rustaceanvim.overrides").sanitize_command_for_debugging(a.cargoArgs) -- run -> build
      a.executableArgs = args
      require("rustaceanvim.dap").start(a, true, require("dap").run)
      require("rustaceanvim.cached_commands").set_last_debuggable(a)
    end)
    if not ok then
      fallback() -- pick the target from the list instead
    end
  end, 0)
end

-- Single-file programs without Cargo.toml (RustQuest exercises, ~/rustquest/exercises/*.rs;
-- 2026-12-06 master: "f5되게 해줘"). F5 builds the file the same way `rq check` does but with
-- debug info (rustc --edition 2024 --test -g), lists its tests, and runs the chosen test under
-- codelldb with --exact --test-threads 1 --nocapture, so breakpoints, stepping and variables work.
-- The last chosen test per file is offered first (Enter alone reuses it).
local ALL_TESTS = "(모든 테스트)"

-- Is this file part of a Cargo crate? Only files under the crate's src/, tests/, examples/,
-- benches/ or build.rs are. ~/rustquest has a Cargo.toml (the `rq` tool itself), but the
-- exercises in ~/rustquest/exercises/ are stand-alone files (2026-12-06: the first version only
-- looked for any Cargo.toml above and sent RustQuest files down the Cargo path).
local function has_cargo(file)
  local found = vim.fs.find("Cargo.toml", { upward = true, path = vim.fs.dirname(file) })[1]
  if not found then
    return false
  end
  local root = vim.fs.dirname(found)
  local rel = file:sub(#root + 2)
  local top = rel:match("^([^/]+)/")
  return rel == "build.rs" or top == "src" or top == "tests" or top == "examples" or top == "benches"
end

local function run_single(file, bin, choice)
  local dap = require("dap")
  if not dap.adapters.codelldb then
    dap.adapters.codelldb = require("rustaceanvim.config.internal").dap.adapter
  end
  local args = { "--test-threads", "1", "--nocapture" }
  if choice ~= ALL_TESTS then
    args = { choice, "--exact", "--test-threads", "1", "--nocapture" }
  end
  local sysroot = vim.trim(vim.fn.system({ "rustc", "--print", "sysroot" }))
  dap.run({
    name = "RustQuest: " .. choice,
    type = "codelldb",
    request = "launch",
    program = bin,
    args = args,
    cwd = vim.fs.dirname(file),
    stopOnEntry = false,
    sourceLanguages = { "rust" },
    -- pretty Vec / String / Option in the variables view
    initCommands = { 'command script import "' .. sysroot .. '/lib/rustlib/etc/lldb_lookup.py"' },
  })
end

function M.start_single(file, pick)
  local dir = vim.fn.stdpath("cache") .. "/debug_single"
  vim.fn.mkdir(dir, "p")
  local bin = dir .. "/" .. vim.fn.fnamemodify(file, ":t:r")
  vim.notify("디버그용으로 빌드하는 중… " .. vim.fn.fnamemodify(file, ":t"))
  vim.system({ "rustc", "--edition", "2024", "--test", "-g", "-C", "opt-level=0", file, "-o", bin },
    { text = true }, function(r)
      vim.schedule(function()
        if r.code ~= 0 then
          vim.notify("빌드 실패 (컴파일 오류를 먼저 고쳐 주세요)\n" .. (r.stderr or ""), vim.log.levels.ERROR)
          return
        end
        local list = vim.system({ bin, "--list", "--format", "terse" }, { text = true }):wait()
        local tests = {}
        for line in (list.stdout or ""):gmatch("[^\n]+") do
          local name = line:match("^(.-): test$")
          if name then
            table.insert(tests, name)
          end
        end
        table.sort(tests)
        local saved = load()
        local key = "single:" .. file
        local last = saved[key]
        if last then
          for i, t in ipairs(tests) do
            if t == last then
              table.remove(tests, i)
              table.insert(tests, 1, last)
              break
            end
          end
        end
        table.insert(tests, ALL_TESTS)
        local function go(choice)
          if not choice then
            return
          end
          saved[key] = choice
          save(saved)
          run_single(file, bin, choice)
        end
        if pick then
          go(pick(tests))
        else
          vim.ui.select(tests, { prompt = "디버그할 테스트" }, go)
        end
      end)
    end)
end

function M.f5()
  local dap = require("dap")
  if dap.session() then
    dap.continue()
    return
  end
  vim.cmd("silent! wall") -- breakpoints must match the code that gets built
  if vim.bo.filetype ~= "rust" then
    dap.continue()
    return
  end
  local file = vim.api.nvim_buf_get_name(0)
  if not has_cargo(file) then
    M.start_single(file)
    return
  end
  local args = ask_args(cargo_root())
  if args then
    start_rust(args)
  end
end

vim.keymap.set("n", "<F5>", M.f5, { desc = "Debug: start / continue" })

return M
