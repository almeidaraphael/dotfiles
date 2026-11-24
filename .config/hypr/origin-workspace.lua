local M = {}

function M.origin_pid(environ)
  if not environ then
    return nil
  end
  local pid = environ:match("ALACRITTY_SOCKET=[^\0]-Alacritty%-[^\0]-%-(%d+)%.sock")
  return pid and tonumber(pid) or nil
end

function M.target_workspace(win, windows, environ)
  if win.class == "Alacritty" then
    return nil
  end

  local origin_pid = M.origin_pid(environ)
  if not origin_pid then
    return nil
  end

  local origin
  for _, other in ipairs(windows) do
    if other.address ~= win.address and other.pid == win.pid then
      return nil
    end
    if other.pid == origin_pid then
      origin = other
    end
  end

  if not origin or not origin.workspace or origin.workspace.special then
    return nil
  end
  if win.workspace and win.workspace.name == origin.workspace.name then
    return nil
  end
  return origin.workspace.name
end

local function read_environ(pid)
  local ok, content = pcall(function()
    local file = assert(io.open("/proc/" .. pid .. "/environ", "rb"))
    local text = file:read("a")
    file:close()
    return text
  end)
  return ok and content or nil
end

local function snapshot(win)
  local workspace = win.workspace
  return {
    address = win.address,
    pid = win.pid,
    class = win.class,
    workspace = workspace and { name = workspace.name, special = workspace.special },
  }
end

function M.setup()
  hl.on("window.open", function(win)
    local windows = {}
    for _, other in ipairs(hl.get_windows()) do
      windows[#windows + 1] = snapshot(other)
    end

    local name = M.target_workspace(snapshot(win), windows, read_environ(win.pid))
    if name then
      hl.dispatch(hl.dsp.window.move({ workspace = name, follow = false, window = win }))
    end
  end)
end

return M
