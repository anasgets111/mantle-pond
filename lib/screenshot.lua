-- Recent screenshot preview state: watches the screenshots folder and accepts `screenshot.receive`.
-- Click copies via `wl-copy`; right-click edits in `satty`; auto-dismisses after 30 seconds.
-- ponytail: outbound Wayland drag-and-drop to external apps is excluded (engine issue #18).
local util = require("lib.util")

local M = {}

local DISMISS_MS = 30000
local COPIED_MS = 2000
local EXTENSIONS = { "png", "jpg", "jpeg", "webp" }

local home = os.getenv("HOME") or ""
local fallback_dir = home .. "/Pictures/Screenshots"

local watched_dir = state("pond_screenshot_dir", "")
local baseline_mtime = state("pond_screenshot_baseline", -1)

M.path = state("pond_screenshot_path", "")
M.output = state("pond_screenshot_output", "")
M.copied = state("pond_screenshot_copied", false)

local dismiss_timer = nil
local copied_timer = nil

local function stop_timer(handle)
    if handle then
        handle:cancel()
    end
    return nil
end

local function focused_output()
    local workspaces = mantle.workspaces:get()
    for _, out in ipairs((workspaces and workspaces.outputs) or {}) do
        if out.focused_workspace ~= nil then
            return out.name
        end
    end
    local screens = mantle.screens:get()
    return screens and screens[1] and screens[1].name or ""
end

function M.dismiss()
    dismiss_timer = stop_timer(dismiss_timer)
    copied_timer = stop_timer(copied_timer)
    M.path:set("")
    M.output:set("")
    M.copied:set(false)
end

local function arm_dismiss()
    dismiss_timer = stop_timer(dismiss_timer)
    dismiss_timer = timer(DISMISS_MS, M.dismiss)
end

local function flash_copied()
    M.copied:set(true)
    copied_timer = stop_timer(copied_timer)
    copied_timer = timer(COPIED_MS, function()
        copied_timer = nil
        M.copied:set(false)
    end)
end

---@param file_path string
---@param output_name? string
function M.receive(file_path, output_name)
    file_path = util.trim(file_path)
    if file_path == "" then
        return
    end
    M.path:set(file_path)
    M.output:set((output_name and output_name ~= "") and output_name or focused_output())
    M.copied:set(false)
    arm_dismiss()
end

function M.copy()
    local file_path = M.path:get()
    if file_path == nil or file_path == "" then
        return
    end
    local mime = "image/png"
    local ext = file_path:match("%.([^.]+)$")
    if ext then
        local lower = ext:lower()
        if lower == "jpg" or lower == "jpeg" then
            mime = "image/jpeg"
        elseif lower == "webp" then
            mime = "image/webp"
        end
    end
    -- Detach so `wl-copy`'s selection daemon outlives reloads and never holds open pipes.
    process.detach("sh", { "-c", 'wl-copy --type "$1" < "$2"', "sh", mime, file_path })
    flash_copied()
    arm_dismiss()
end

function M.edit()
    local file_path = M.path:get()
    if file_path == nil or file_path == "" then
        return
    end
    process.detach("satty", { "-f", file_path })
    M.dismiss()
end

local function watch_folder(dir)
    dir = dir:gsub("/$", "")
    if dir == "" then
        return
    end
    watched_dir:set(dir)
    mantle.folders:watch(dir, EXTENSIONS)
end

if watched_dir:get() == "" then
    process.run("xdg-user-dir", { "PICTURES" }, function(line)
        local trimmed = util.trim(line)
        if trimmed ~= "" then
            watch_folder(trimmed .. "/Screenshots")
        end
    end, function(code)
        if code ~= nil and watched_dir:get() == "" then
            watch_folder(fallback_dir)
        end
    end)
else
    watch_folder(watched_dir:get())
end

mantle.folders:on_change(function(folders)
    local dir = watched_dir:get()
    if dir == "" or folders == nil then
        return
    end
    local folder = folders.watched and folders.watched[dir]
    if folder == nil or not folder.ready then
        return
    end
    local newest_entry = nil
    local newest_time = 0
    for _, entry in ipairs(folder.entries or {}) do
        if (entry.modified or 0) > newest_time then
            newest_time = entry.modified or 0
            newest_entry = entry
        end
    end
    local base = baseline_mtime:get()
    if base < 0 then
        baseline_mtime:set(newest_time)
        return
    end
    if newest_entry and newest_time > base then
        baseline_mtime:set(newest_time)
        M.receive(newest_entry.path)
    end
end)

-- Timers die on reload while named state persists; clear transient pill and re-arm auto-dismiss.
M.copied:set(false)
if M.path:get() ~= "" then
    arm_dismiss()
end

action("screenshot.receive", function(file_path, output_name)
    M.receive(file_path, output_name)
end)

action("screenshot.dismiss", M.dismiss)

return M
