-- 마우스 휠로 스크롤해도 편집 위치(커서)가 따라 움직이지 않게 (마스터 요청 2026-12-07)
--
-- nvim은 커서가 늘 화면 안에 있어야 해서, 휠로 스크롤하면 커서가 화면 끝에 끌려간다.
-- 그래서 VS Code처럼 동작하게 만든다:
--   1) 휠을 굴리기 시작하면 그 창의 커서 자리를 기억한다.
--   2) 기억한 줄이 다시 화면 안으로 들어오면 커서를 원래 자리로 되돌린다.
--   3) 휠이 아닌 키(타이핑·이동·명령)를 누르면 먼저 원래 자리로 돌아간 뒤 그 키를 처리한다.
--   4) 마우스로 클릭·끌기를 하면 그곳이 새 자리이므로 기억을 버린다.
-- 터미널 창(rq watch 등)은 건드리지 않는다.

local M = {}
local saved = {} -- [win] = { line, col }
local ns = vim.api.nvim_create_namespace("scroll_keep_cursor")

local wheel = {}
for _, k in ipairs({ "<ScrollWheelUp>", "<ScrollWheelDown>", "<ScrollWheelLeft>", "<ScrollWheelRight>" }) do
  wheel[vim.keycode(k)] = true
end

local function usable(win)
  if not (win and win ~= 0 and vim.api.nvim_win_is_valid(win)) then return false end
  local buf = vim.api.nvim_win_get_buf(win)
  return vim.bo[buf].buftype == ""
end

local function restore(win, pos)
  if not usable(win) then return end
  local last = vim.api.nvim_buf_line_count(vim.api.nvim_win_get_buf(win))
  if pos[1] > last then return end
  pcall(vim.api.nvim_win_set_cursor, win, pos)
end

vim.on_key(function(key, typed)
  local k = (typed and typed ~= "") and typed or key
  if wheel[k] then
    local win = vim.fn.getmousepos().winid
    if usable(win) and not saved[win] then
      saved[win] = vim.api.nvim_win_get_cursor(win)
    end
    return
  end
  if next(saved) == nil then return end
  local name = vim.fn.keytrans(k)
  if name:find("Mouse") or name:find("Drag") or name:find("Release") then
    saved = {}
    return
  end
  local win = vim.api.nvim_get_current_win()
  local pos = saved[win]
  saved = {}
  if pos then restore(win, pos) end
end, ns)

vim.api.nvim_create_autocmd("WinScrolled", {
  group = vim.api.nvim_create_augroup("scroll_keep_cursor", { clear = true }),
  callback = function()
    for win, pos in pairs(saved) do
      if not usable(win) then
        saved[win] = nil
      else
        local so = vim.wo[win].scrolloff
        local top = vim.fn.line("w0", win)
        local bot = vim.fn.line("w$", win)
        local cur = vim.api.nvim_win_get_cursor(win)
        -- 원래 줄이 scrolloff 여백 안쪽에 보이면 되돌린다(여백 줄이면 화면이 또 움직여서 피함)
        if cur[1] ~= pos[1] and pos[1] >= math.min(top + so, bot) and pos[1] <= math.max(bot - so, top) then
          restore(win, pos)
        end
      end
    end
  end,
})

M.saved = saved
return M
