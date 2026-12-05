-- Rex keys that match Herdr on the captain's Macs: config/herdr/config.toml plus the Herdr
-- defaults that file keeps. Herdr's prefix is ctrl+b, so every key below starts with ctrl+b.
-- install.sh copies this file to ~/.config/rex/init.lua and runs `rex config reload`.
-- Check a change with `rex config check`, then see the result with `rex keymap`.
-- docs/REX-T3.md has the table of Herdr keys and their Rex actions.

-- Panes ---------------------------------------------------------------------------------------

-- Herdr: focus_pane_left, down, up, right = prefix+h, j, k, l
rex.bind("ctrl+b>h", "pane.focus.left")
rex.bind("ctrl+b>j", "pane.focus.down")
rex.bind("ctrl+b>k", "pane.focus.up")
rex.bind("ctrl+b>l", "pane.focus.right")

-- Herdr: cycle_pane_next = prefix+tab, cycle_pane_previous = prefix+shift+tab
rex.bind("ctrl+b>tab", "pane.focus_next")
rex.bind("ctrl+b>shift+tab", "pane.focus_previous")

-- Herdr: swap_pane_left, down, up, right = prefix+shift+h, j, k, l.
-- Rex moves the pane past its neighbor in that direction.
rex.bind("ctrl+b>shift+h", "pane.move.left")
rex.bind("ctrl+b>shift+j", "pane.move.down")
rex.bind("ctrl+b>shift+k", "pane.move.up")
rex.bind("ctrl+b>shift+l", "pane.move.right")

-- Herdr: split_horizontal = prefix+double_quote, split_vertical = prefix+percent.
-- shift+' and shift+5 are the US-layout keys for " and %. Rex names the side of the new pane.
rex.bind("ctrl+b>shift+'", "pane.split", { direction = "down" })
rex.bind("ctrl+b>shift+5", "pane.split", { direction = "right" })

-- Herdr: zoom = prefix+z, close_pane = prefix+x, rename_pane = prefix+shift+p
rex.bind("ctrl+b>z", "pane.zoom")
rex.bind("ctrl+b>x", "pane.close")
rex.bind("ctrl+b>shift+p", "pane.rename")

-- Herdr: resize_mode = prefix+r. h, j, k, l or the arrows move the divider. Esc or Enter leaves.
rex.mode("resize", { exclusive = true })
rex.bind("ctrl+b>r", "client.mode.enter", { name = "resize" })
rex.bind("resize/h", "pane.resize", { direction = "left" })
rex.bind("resize/j", "pane.resize", { direction = "down" })
rex.bind("resize/k", "pane.resize", { direction = "up" })
rex.bind("resize/l", "pane.resize", { direction = "right" })
rex.bind("resize/left", "pane.resize", { direction = "left" })
rex.bind("resize/down", "pane.resize", { direction = "down" })
rex.bind("resize/up", "pane.resize", { direction = "up" })
rex.bind("resize/right", "pane.resize", { direction = "right" })
rex.bind("resize/=", "pane.balance")
rex.bind("resize/enter", "client.mode.exit")

-- Herdr: copy_mode = prefix+y
rex.bind("ctrl+b>y", "pane.copy_mode.enter")

-- Tabs ----------------------------------------------------------------------------------------

-- Herdr: new_tab = prefix+c, close_tab = prefix+ampersand, which is shift+7 on a US layout
rex.bind("ctrl+b>c", "client.tab.new")
rex.bind("ctrl+b>shift+7", "client.tab.close")

-- Herdr: next_tab = prefix+n, previous_tab = prefix+p, rename_tab = prefix+shift+t
rex.bind("ctrl+b>n", "client.tab.next")
rex.bind("ctrl+b>p", "client.tab.previous")
rex.bind("ctrl+b>shift+t", "client.tab.rename")

-- Herdr: switch_tab = prefix+1..9
for index = 1, 9 do
  rex.bind("ctrl+b>" .. index, "client.tab.goto", { index = index })
end

-- Workspaces. A Herdr workspace is a Rex session. -----------------------------------------------

-- Herdr: workspace_picker = prefix+w, goto = prefix+g
rex.bind("ctrl+b>w", "session.switch")
rex.bind("ctrl+b>g", "pane.go_to")

-- Herdr: new_workspace = prefix+shift+n, rename_workspace = prefix+shift+w,
-- close_workspace = prefix+shift+d
rex.bind("ctrl+b>shift+n", "session.new")
rex.bind("ctrl+b>shift+w", "session.rename")
rex.bind("ctrl+b>shift+d", "session.close")

-- Herdr: open_notification_target = prefix+o. Rex lists the agents that want attention.
rex.bind("ctrl+b>o", "pane.view_activity")

-- App -----------------------------------------------------------------------------------------

-- Herdr: toggle_sidebar = prefix+b, settings = prefix+s, reload_config = prefix+shift+r
rex.bind("ctrl+b>b", "client.sidebar.toggle")
-- Herdr shows its agents list under the workspaces. Rex's sidebar shows one list at a time:
-- ctrl+b a switches between the sessions list and the agents list, which Rex calls Activity.
rex.bind("ctrl+b>a", "client.sidebar.activity.toggle")
rex.bind("ctrl+b>s", "client.settings")
rex.bind("ctrl+b>shift+r", "client.config.reload")

-- Herdr: help = prefix+?. Rex 1.0.0 has no key-help action. look.txt turns on Show Key Sequence
-- Hints, so Rex lists the keys that can follow ctrl+b as soon as you press it. ctrl+b ? opens the
-- command palette, which lists every action and its key.
rex.bind("ctrl+b>shift+/", "client.palette.toggle")

-- Herdr: detach = prefix+q. Closing a Rex window also leaves its sessions running.
rex.bind("ctrl+b>q", "client.window.close")

-- Rex keeps ctrl+b once it starts a sequence. Press it twice to send one ctrl+b to the program.
rex.bind("ctrl+b>ctrl+b", "pane.send_key", { key = "ctrl+b" })

-- Launchers ------------------------------------------------------------------------------------

-- Open a new tab in the current session that runs one command and stays open after it ends.
local function open_tab(label, command, cwd)
  local result, err = rex.session.new_window{
    label = label,
    layout = rex.layout.block{
      flavor = "com.superlogical.terminal.shell",
      options = {
        shell = "none",
        command = command,
        cwd = cwd,
        exit = { on_completion = false },
      },
    },
  }
  if not result then error(err) end
end

-- ctrl+b f starts Firstmate in a new tab with the Rex backend.
rex.action{
  name = "firstmate_rex",
  title = "FirstMate: Launch with Rex Backend",
  run = function()
    open_tab("FirstMate", { "/bin/zsh", "-lic", "FM_BACKEND=rex fm" })
  end,
}
rex.bind("ctrl+b>f", "firstmate_rex")

-- ctrl+b d asks for a Devin model, then starts Devin in a new tab in the current folder.
rex.action{
  name = "devin_model",
  title = "Devin: Pick a Model",
  run = function()
    local devin = os.getenv("HOME") .. "/.local/bin/devin"
    local models = rex.exec({ devin, "models" }, { timeout = 5 })
    if not models or not models.ok then
      error("Could not run devin models. Check ~/.local/bin/devin and Devin login.")
    end

    local items = { { id = "default", title = "default (Devin picks the model)" } }
    local seen = { default = true }
    for line in models.stdout:gmatch("[^\n]+") do
      local id, description = line:match("^  ([%w][%w%.%-]+)%s%s%s+(.*)$")
      if id and not seen[id] then
        seen[id] = true
        items[#items + 1] = { id = id, subtitle = description }
      end
    end

    local model, reason = rex.ui.pick{ title = "Devin model", items = items }
    if reason == "cancelled" then return end
    if not model then error("Could not open the Devin model picker: " .. reason) end

    local command = { "/bin/zsh", "-lic", 'exec "$@"', "devin", devin }
    if model ~= "default" then
      command[#command + 1] = "--model"
      command[#command + 1] = model
    end
    local directory = rex.block.call("com.superlogical.terminal", "pwd", {})
    local reported_path = directory and directory.pwd or ""
    local cwd = reported_path:match("^file://[^/]*(/.*)$")
    if cwd then
      cwd = cwd:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end)
    else
      cwd = reported_path:match("^/.*$")
    end
    open_tab("Devin", command, cwd)
  end,
}
rex.bind("ctrl+b>d", "devin_model")
