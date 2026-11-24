package.path = "./?.lua;" .. package.path

local origin = require("origin-workspace")

local ENVIRON = table.concat({
  "TERM=alacritty",
  "ALACRITTY_SOCKET=/run/user/1000/Alacritty-wayland-1-7134.sock",
  "HOME=/home/x",
}, "\0")

local function win(address, pid, class, workspace_name, special)
  local workspace = nil
  if workspace_name then
    workspace = { name = workspace_name, special = special or false }
  end
  return { address = address, pid = pid, class = class, workspace = workspace }
end

local function terminal(workspace_name, special)
  return win("0xa", 7134, "Alacritty", workspace_name, special)
end

local tests = {}

function tests.origin_pid_parses_socket()
  assert(origin.origin_pid(ENVIRON) == 7134)
end

function tests.origin_pid_nil_without_var()
  assert(origin.origin_pid("TERM=alacritty\0HOME=/home/x") == nil)
  assert(origin.origin_pid(nil) == nil)
  assert(origin.origin_pid("ALACRITTY_SOCKET=garbage") == nil)
end

function tests.moves_to_origin_workspace()
  local godot = win("0xg", 232799, "Godot", "5")
  assert(origin.target_workspace(godot, { terminal("4"), godot }, ENVIRON) == "4")
end

function tests.ignores_shared_pid()
  local chrome = win("0xc1", 232799, "google-chrome", "5")
  local first = win("0xc2", 232799, "google-chrome", "1")
  assert(origin.target_workspace(chrome, { terminal("4"), first, chrome }, ENVIRON) == nil)
end

function tests.ignores_alacritty_windows()
  local nested = win("0xn", 5555, "Alacritty", "5")
  assert(origin.target_workspace(nested, { terminal("4"), nested }, ENVIRON) == nil)
end

function tests.ignores_missing_origin_window()
  local godot = win("0xg", 232799, "Godot", "5")
  assert(origin.target_workspace(godot, { godot }, ENVIRON) == nil)
end

function tests.ignores_special_origin()
  local godot = win("0xg", 232799, "Godot", "5")
  assert(origin.target_workspace(godot, { terminal("special:scratchpad", true), godot }, ENVIRON) == nil)
end

function tests.ignores_same_workspace()
  local godot = win("0xg", 232799, "Godot", "5")
  assert(origin.target_workspace(godot, { terminal("5"), godot }, ENVIRON) == nil)
end

function tests.ignores_missing_environ()
  local godot = win("0xg", 232799, "Godot", "5")
  assert(origin.target_workspace(godot, { terminal("4"), godot }, nil) == nil)
end

function tests.moves_when_window_workspace_unknown()
  local godot = win("0xg", 232799, "Godot", nil)
  assert(origin.target_workspace(godot, { terminal("4"), godot }, ENVIRON) == "4")
end

local names = {}
for name in pairs(tests) do
  names[#names + 1] = name
end
table.sort(names)

for _, name in ipairs(names) do
  local ok, err = pcall(tests[name])
  if not ok then
    print("FAIL " .. name .. ": " .. tostring(err))
    os.exit(1)
  end
  print("ok " .. name)
end
