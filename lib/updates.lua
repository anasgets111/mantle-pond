-- The update service around `mantle.updates`: run record, toasts, and persistence.
-- `lib/update_model.lua` holds the pure rules; sidebar `status_strip` and Settings System read `phase` and `look`.
local util = require("lib.util")
local store = require("lib.store")
local ui = require("lib.ui_state")
local disclosure = require("lib.disclosure")
local theme = require("config.theme")
local icons = require("config.icons")
local dev_tools = require("config.dev_tools")
local model = require("lib.update_model")

local APP = "System Updates"
-- Hourly, since each check is a real `-Sy` against a mirror.
local CHECK_INTERVAL = 3600
-- As many as the Supervisor's `install_log` tail.
local LOG_LINES = 200
local TONE = {
    dim = theme.status_dim,
    accent = theme.update_accent,
    green = theme.update_complete,
    peach = theme.status_peach,
    red = theme.status_red,
}
local CHECK_FAILED = "Couldn't check for updates"

local panel_showing = ui.settings_showing

-- The current or last run; see `lib/update_model.lua`.
local run = state("updates_run", {})
-- The developer tools' output, apart from `run` so a line does not rerun every map of it.
local tool_log = state("updates_tool_log", {})
-- `.pacnew` and `.pacsave` files waiting for a merge, found on disk: they outlive the run that made them.
local pacnew = state("updates_pacnew", {})
-- Which `requires` binaries are on `PATH`; named state keeps the last answer while a reload re-probes.
local tools_present = state("updates_tools_present", {})
local restart_asked = disclosure.state("updates_restart_asked", false)
-- `updates/State.qml` `after`: a session action queued for when the running update ends, failed or not.
local after_action = state("updates_after", "")
local AFTER = { reboot = true, poweroff = true }

local polkit = mantle.polkit:map(function(agent) return agent.active end, false)

local function look_of(phase, updates, current, at, files, agent)
    local look = model.look(phase, updates, current,
        { now = at * 60, pacnew = #files, polkit = agent, bytes = util.bytes })
    look.icon, look.color = icons[look.glyph], TONE[look.tone]
    return look
end

local phase = computed({ mantle.updates, run }, model.phase, "loading")
local look = computed({ phase, mantle.updates, run, util.minute, pacnew, polkit }, look_of,
    look_of("loading", nil, {}, 0, {}, false))

local function is_busy(updates, current)
    return updates.checking or model.phase(updates, current) == "running"
end
local busy = computed({ mantle.updates, run }, is_busy, true)

-- The badge (`updates/Badge.qml`): what it shows and what a click does. Sidebar and Settings hub read it.
local HIDDEN = { visible = false, kind = "", label = "", accent = theme.update_accent }
local badge = computed({ phase, mantle.updates }, function(name, raw)
    if raw == nil or raw.package_manager == nil then
        return HIDDEN
    elseif name == "running" then
        return { visible = true, kind = "updating", label = "Updating", accent = theme.update_accent }
    elseif name == "failed" or name == "issues" then
        return {
            visible = true,
            kind = "failed",
            label = name == "failed" and "Update failed" or "Tool issues",
            accent = name == "failed" and theme.status_red or theme.status_peach,
        }
    elseif name == "pending" then
        return {
            visible = true,
            kind = "available",
            label = model.plural(#raw.packages, "update"),
            accent = theme
                .update_accent
        }
    elseif raw.reboot_required then
        return { visible = true, kind = "restart", label = "Restart", accent = theme.update_accent }
    elseif name == "done" then
        return { visible = true, kind = "complete", label = "Update complete", accent = theme.update_complete }
    end
    return HIDDEN
end, HIDDEN)

local pacman_log = mantle.updates:map(function(updates)
    local own = {}
    for index, line in ipairs(updates.install_log or {}) do
        own[index] = model.strip_ansi(line)
    end
    return own
end, {})

-- Pacman's output unless the run was tools only, then the tools'. yay colours even without a tty.
local log_lines = computed({ pacman_log, run, tool_log }, function(own, current, lines)
    return current.kind ~= "tools" and util.concat(own, lines) or lines
end, {})

-- Ticked (absent counts as ticked) and on `PATH`; with `only`, the tools it names, ticked or not.
local function runnable_names(flags, present, only)
    local names = {}
    for _, tool in ipairs(dev_tools) do
        if present[tool.requires] and (only and only[tool.name] or not only and flags[tool.name] ~= false) then
            names[#names + 1] = tool.name
        end
    end
    return names
end

local function dismiss_toasts(summary)
    local notifications = mantle.notifications:get()
    for _, notification in ipairs((notifications and notifications.feed) or {}) do
        if notification.app_name == APP and (summary == nil or notification.summary == summary) then
            mantle.notifications:dismiss(notification.id)
        end
    end
end

-- Each opens Settings; no toast starts work.
local ACTIONS = { review = "Review updates", details = "Show details", restart = "Restart…" }

-- One slot: replaces any earlier toast. Skipped while Settings is open.
local function toast(urgency, title, body, keys)
    if panel_showing:get() then
        return
    end
    dismiss_toasts()
    local updates = mantle.updates:get()
    if updates and updates.reboot_required and title ~= "Restart to finish updating" then
        body = body .. "\nRestart to finish updating."
    end
    local args = { "-u", urgency, "-a", APP, "-i", "system-software-update" }
    for _, key in ipairs(keys) do
        args[#args + 1], args[#args + 2] = "-A", key .. "=" .. ACTIONS[key]
    end
    process.detach("notify-send", util.concat(args, { title, body }))
end

local tool_buf = util.concat(tool_log:get())
local tool_flush_timer

local function flush_tool_log()
    if not tool_flush_timer then
        return
    end
    tool_flush_timer:cancel()
    tool_flush_timer = nil
    tool_log:set(util.concat(tool_buf))
end

local function append_log(line)
    tool_buf[#tool_buf + 1] = model.strip_ansi(line)
    if #tool_buf > LOG_LINES then
        table.remove(tool_buf, 1)
    end
    if not tool_flush_timer then
        tool_flush_timer = timer(100, flush_tool_log)
    end
end

local function collect(command, args, done)
    process.capture(command, args, function(body, code)
        if code == nil then
            return
        end
        local found = {}
        for line in body:gmatch("[^\n]+") do
            found[#found + 1] = line
        end
        done(found)
    end)
end

-- ponytail: `/etc` only, where pacman's backup files live; unreadable directories are skipped.
local function scan_pacnew()
    collect("find", { "/etc", "(", "-name", "*.pacnew", "-o", "-name", "*.pacsave", ")" }, function(found)
        table.sort(found)
        pacnew:set(found)
    end)
end

local function probe_tools()
    local args = { "-c", 'for n; do command -v "$n" >/dev/null && echo "$n"; done', "sh" }
    for _, tool in ipairs(dev_tools) do
        args[#args + 1] = tool.requires
    end
    collect("sh", args, function(found)
        local present = {}
        for _, name in ipairs(found) do present[name] = true end
        tools_present:set(present)
    end)
end

local advance

-- `State.qml`: "complete" clears after an hour. Re-armed at load, since a reload drops timers.
local function expire(current)
    if model.outcome(current) ~= "done" or current.read then
        return
    end
    timer(math.max(1, (current.finished_at + 3600 - os.time()) * 1000), function()
        if run:get().started_at == current.started_at then
            advance(model.read(run:get()))
        end
    end)
end

-- A toast never carries the `.pacnew` count, so it need not wait for the rescan.
local function finished(current)
    local queued = after_action:get()
    after_action:set("")
    if AFTER[queued] then
        process.detach("systemctl", { queued })
    end
    expire(current)
    scan_pacnew()
    probe_tools()
    local outcome, updates = model.outcome(current), mantle.updates:get()
    local current_look = look_of(outcome, updates, current, 0, {}, false)
    local restart = outcome == "done" and updates and updates.reboot_required
    toast(outcome == "failed" and "critical" or "normal", current_look.title, current_look.detail,
        restart and { "details", "restart" } or { "details" })
end


-- Stops at the first non-zero exit. `env` turns a command missing from `PATH` into exit 127, so
-- `nil` is a signal or a reload's kill.
local function run_commands(commands, index, done)
    local command = commands[index]
    if command == nil then
        return done(0)
    end
    process.run("env", util.concat({ "--" }, command), append_log, function(code)
        if code ~= 0 then
            return done(code, command)
        end
        run_commands(commands, index + 1, done)
    end)
end

-- ponytail: `process.run` dies with every reload, which ends the run at that tool. `session_process`
-- survives reloads but captures no output; needs one that does.
local function start_tool(current)
    local name = current.plan[current.tool]
    local tool = util.find(dev_tools, function(entry) return entry.name == name end)
    append_log("▶ " .. name)
    flush_tool_log()
    run_commands(tool and tool.run or {}, 1, function(code, command)
        local reason = code and code ~= 0 and model.tool_reason(code, command, tool_buf) or nil
        append_log((code == 0 and "[ OK ] " or "[FAIL] ") .. name)
        flush_tool_log()
        advance(model.tool_exit(run:get(), current.started_at, current.tool, code, reason, os.time()))
    end)
end

function advance(new)
    if new == nil then
        return
    end
    local old = run:get()
    run:set(new)
    -- `packages` is stale after any install, failed or not; the capability does not recheck.
    if old.stage == "packages" and new.stage ~= "packages" then
        mantle.updates:check()
    end
    if new.finished_at and not old.finished_at then
        finished(new)
    elseif new.stage == "tools" and (new.started_at ~= old.started_at or new.tool ~= old.tool) then
        start_tool(new)
    end
end

local function reconcile()
    advance(model.on_push(run:get(), mantle.updates:get(), os.time()))
end

local function begin(kind, names)
    local updates = mantle.updates:get()
    if updates == nil or is_busy(updates, run:get()) or (kind == "tools" and #names == 0) then
        return
    end
    if tool_flush_timer then
        tool_flush_timer:cancel()
        tool_flush_timer = nil
    end
    tool_buf = {}
    tool_log:set({})
    after_action:set("")
    dismiss_toasts()
    advance(model.start(kind, names, os.time(), updates))
    if kind == "system" then
        mantle.updates:install()
        timer(model.WATCHDOG * 1000, reconcile)
    end
end

-- Everything pending, then the ticked tools. A failed install reruns even with nothing pending.
local function install()
    local updates = mantle.updates:get()
    local names = runnable_names(store.updates_dev_tools:get(), tools_present:get())
    local system = updates and (#updates.packages > 0 or model.phase(updates, run:get()) == "failed")
    begin(system and "system" or "tools", names)
end
action("updates.install", install)

local function retry_tools()
    local only = {}
    for _, failure in ipairs(run:get().failures or {}) do
        only[failure.name] = true
    end
    begin("tools", runnable_names({}, tools_present:get(), only))
end

local function read()
    advance(model.read(run:get()))
end

local function dismiss()
    read()
    if panel_showing:get() then
        ui.active_modal:set("")
    end
end

local function notification_action(notification, key)
    if notification.app_name ~= APP or ACTIONS[key] == nil then
        return false
    end
    mantle.notifications:dismiss(notification.id)
    ui.open_settings("system")
    restart_asked:set(key == "restart")
    return true
end

panel_showing:on_change(function(showing)
    if showing then
        dismiss_toasts()
        return scan_pacnew()
    end
    timer(theme.panel.collapse_all_duration, function()
        local current = run:get()
        if not panel_showing:get() and model.outcome(current) ~= "failed" then
            advance(model.read(current))
        end
    end)
end)

-- Updates stay dormant until configured; the stored answer lets a restart within the hour skip the check.
mantle.storage:on_change(function(_, previous)
    if previous == nil then
        mantle.updates:configure({
            interval = CHECK_INTERVAL,
            checked_at = store.updates_checked_at:get(),
            packages = store.updates_packages:get(),
            aur = store.updates_aur:get(),
        })
    end
end)

-- Announces names not announced before, even across a restart.
local function announce(updates)
    local names = {}
    for index, package in ipairs(updates.packages) do
        names[index] = package.name
    end
    table.sort(names)
    local seen = {}
    for name in store.updates_notified:get():gmatch("[^\n]+") do
        seen[name] = true
    end
    store:set("updates_notified", table.concat(names, "\n"))
    local fresh = 0
    for _, name in ipairs(names) do
        if not seen[name] then
            fresh = fresh + 1
        end
    end
    if #names == 0 then
        dismiss_toasts("Updates available")
    elseif fresh > 0 then
        toast("normal", "Updates available", fresh == #names and model.plural(fresh, "package")
            or string.format("%d new · %d in all", fresh, #names), { "review" })
    end
end

mantle.updates:on_change(function(updates, previous)
    if updates == nil then
        return
    end
    if updates.last_successful_check and updates.last_successful_check ~= store.updates_checked_at:get() then
        store:set("updates_checked_at", updates.last_successful_check)
        store:set("updates_packages", updates.packages)
    end
    local current = run:get()
    if updates.installing and (current.started_at == nil or current.finished_at) then
        advance(model.start("system", {}, os.time(), updates))
    end
    reconcile()
    local failures = updates.consecutive_check_failures or 0
    if failures > 0 and failures % 5 == 0 and previous and previous.consecutive_check_failures ~= failures then
        toast("normal", CHECK_FAILED, model.plain(updates.check_error) .. " · "
            .. model.plural(failures, "failed check") .. " in a row", { "details" })
    end
    if previous and previous.checking and not updates.checking then
        if updates.check_error == nil then
            dismiss_toasts(CHECK_FAILED)
        end
        advance(model.check_ended(run:get(), updates))
        announce(updates)
    end
end)

-- A reload killed the last evaluation's tool, if one ran; pacman lives in the Supervisor.
probe_tools()
scan_pacnew()
local current = run:get()
-- A reload killed the tool: the update did not finish, so nothing queued may restart the machine.
if current.stage == "tools" then
    after_action:set("")
end
if current.finished_at then
    expire(current)
end
advance(model.tool_exit(current, current.started_at, current.tool, nil, nil, os.time()))
reconcile()

return {
    CHECK_INTERVAL = CHECK_INTERVAL,
    run = run,
    pacnew = pacnew,
    tools_present = tools_present,
    restart_asked = restart_asked,
    phase = phase,
    view = phase:map(function(name) return model.VIEW[name] or "idle" end),
    look = look,
    busy = busy,
    badge = badge,
    after_action = after_action,
    -- Toggles, as Pond's does.
    after = function(action)
        after_action:set(after_action:get() == action and "" or action)
    end,
    progress = computed({ mantle.updates, run }, model.progress, model.progress(nil, {})),
    log_lines = log_lines,
    runnable_names = runnable_names,
    install = install,
    update_tools = function(names) begin("tools", names) end,
    retry_tools = retry_tools,
    read = read,
    dismiss = dismiss,
    notification_action = notification_action,
}
