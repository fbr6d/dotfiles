-- 지금 열려 있는 nvim 상태(열린 파일·창 나누기·커서 위치·접기·탭)를 저장하기 (마스터 요청 2026-12-08)
--
-- LazyVim의 persistence.nvim은 nvim을 정상 종료할 때만 세션을 저장한다.
-- 그래서 창을 그냥 닫거나 PC가 멈추면 마지막 상태를 잃는다. 여기서 더하는 것:
--   1) <leader>qw : 지금 상태를 바로 저장 (알림으로 알려 줌)
--   2) 자동 저장 : 파일을 저장(:w)할 때, nvim 창에서 포커스가 나갈 때, 그리고 5분마다
--   3) 파일 탐색기(snacks explorer)가 열려 있었으면 복원할 때 다시 연다
-- 복원은 원래대로: 같은 폴더에서 nvim을 열고 <leader>qs (또는 시작 화면의 s)
--   :KeepRestore 도 같은 일을 한다. kitty 세션(Ctrl+Alt+S로 저장, Ctrl+Alt+O로 열기)은 nvim을
--   `NVIM_KEEP_RESTORE=1 nvim`으로 다시 띄워서, 열면 nvim 안의 창·파일까지 돌아온다(~/.local/bin/kitty-session-nvim).
--   (`nvim +KeepRestore`는 안 된다: LazyVim이 이 파일을 nvim이 다 켜진 뒤(VeryLazy)에 불러와서 그때는 명령이 없음)
-- 저장하지 않게 하려면 원래대로 <leader>qd (이 nvim에서는 자동 저장도 멈춤)
-- 저장 위치: ~/.local/state/nvim/sessions/ (폴더 이름 + git 브랜치가 파일 이름)

local M = {}
local INTERVAL = 5 * 60 * 1000 -- 자동 저장 간격(ms)

local function persistence()
  local ok, p = pcall(require, "persistence")
  return ok and p or nil
end

-- 진짜 파일 버퍼가 하나라도 있어야 저장한다(빈 nvim·도움말만 열린 상태는 저장 안 함)
local function has_files()
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[b].buflisted and vim.bo[b].buftype == "" and vim.api.nvim_buf_get_name(b) ~= "" then
      local ft = vim.bo[b].filetype
      if ft ~= "gitcommit" and ft ~= "gitrebase" then
        return true
      end
    end
  end
  return false
end

local function explorer_open()
  for _, w in ipairs(vim.api.nvim_list_wins()) do
    local ft = vim.bo[vim.api.nvim_win_get_buf(w)].filetype
    if ft == "snacks_picker_list" or ft == "snacks_layout_box" then
      return true
    end
  end
  return false
end

--- 지금 상태를 저장한다. quiet면 알림 없이(자동 저장)
---@param quiet? boolean
---@return boolean saved
function M.save(quiet)
  local p = persistence()
  if not p then
    if not quiet then
      vim.notify("세션 기능(persistence.nvim)을 못 불러왔어요", vim.log.levels.WARN)
    end
    return false
  end
  if not p.active() then
    if not quiet then
      vim.notify("이 nvim은 세션 저장을 껐어요(<leader>qd). nvim을 다시 열면 켜져요", vim.log.levels.WARN)
    end
    return false
  end
  if not has_files() then
    if not quiet then
      vim.notify("저장할 파일이 없어요", vim.log.levels.WARN)
    end
    return false
  end
  -- 세션 파일은 g:대문자 변수도 저장한다(sessionoptions의 globals)
  vim.g.KeepExplorerOpen = explorer_open() and 1 or 0
  p.fire("SavePre")
  local ok, err = pcall(p.save)
  p.fire("SavePost")
  if not ok then
    vim.notify("세션 저장 실패: " .. tostring(err), vim.log.levels.ERROR)
    return false
  end
  if not quiet then
    vim.notify("지금 상태를 저장했어요 · " .. vim.fn.fnamemodify(vim.fn.getcwd(), ":~"), vim.log.levels.INFO)
  end
  return true
end

-- 자동 저장: 입력 중·명령 줄·다른 키를 기다리는 중에는 건너뛴다(다음 기회에)
local function autosave()
  if vim.api.nvim_get_mode().mode ~= "n" or vim.fn.state("moa") ~= "" then
    return
  end
  M.save(true)
end

vim.keymap.set("n", "<leader>qw", function()
  M.save(false)
end, { desc = "지금 상태 저장 (Session)" })

local group = vim.api.nvim_create_augroup("session_keep", { clear = true })

vim.api.nvim_create_autocmd({ "BufWritePost", "FocusLost" }, {
  group = group,
  callback = function()
    vim.schedule(autosave)
  end,
})

local timer = vim.uv.new_timer()
timer:start(INTERVAL, INTERVAL, vim.schedule_wrap(autosave))
vim.api.nvim_create_autocmd("VimLeavePre", {
  group = group,
  callback = function()
    timer:stop()
    -- 끌 때 저장은 persistence가 원래 한다. 탐색기 표시만 맞춰 둔다
    vim.g.KeepExplorerOpen = explorer_open() and 1 or 0
  end,
})

-- 복원한 뒤: 탐색기가 열려 있던 세션이면 다시 연다
vim.api.nvim_create_autocmd("User", {
  group = group,
  pattern = "PersistenceLoadPost",
  callback = function()
    if vim.g.KeepExplorerOpen == 1 and not explorer_open() then
      local cur = vim.api.nvim_get_current_win()
      vim.schedule(function()
        pcall(function()
          Snacks.explorer()
        end)
        -- 탐색기는 조금 늦게 떠서 커서를 가져가므로, 뜬 뒤에 보던 파일 창으로 되돌린다
        vim.defer_fn(function()
          if vim.api.nvim_win_is_valid(cur) then
            vim.api.nvim_set_current_win(cur)
          end
        end, 300)
      end)
    end
  end,
})

--- 이 폴더의 저장된 상태를 불러온다(없으면 아무것도 안 함). nvim이 막 켜지는 중이면 다 켜진 뒤에
function M.restore()
  local function load()
    local p = persistence()
    if not p then
      return
    end
    local file = p.current()
    if vim.fn.filereadable(file) == 0 then
      file = p.current({ branch = false })
    end
    if vim.fn.filereadable(file) == 0 then
      vim.notify("이 폴더에 저장된 nvim 상태가 없어요", vim.log.levels.INFO)
      return
    end
    p.load()
  end
  if vim.v.vim_did_enter == 1 then
    load()
  else
    vim.api.nvim_create_autocmd("VimEnter", { once = true, callback = function() vim.schedule(load) end })
  end
end

vim.api.nvim_create_user_command("KeepRestore", function()
  M.restore()
end, { desc = "이 폴더에 저장된 nvim 상태 불러오기" })

-- kitty 세션이 다시 띄운 nvim이면 바로 되살린다. 표시는 지워서 이 nvim 안 터미널로 물려주지 않는다
if vim.env.NVIM_KEEP_RESTORE == "1" then
  vim.env.NVIM_KEEP_RESTORE = nil
  if vim.fn.argc() == 0 then
    vim.schedule(M.restore)
  end
end

return M
