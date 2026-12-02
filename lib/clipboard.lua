-- `cliphist` history: list, decode, copy, delete, wipe. Contents stay out of `log`, `state.json` and
-- named state while the modal is closed; only ids and first-seen times are kept. Every id reaches `sh` as `$1`, never spliced into the script.
--
-- ponytail: `cliphist list` prints `id<TAB>preview` with no time, so Today/Yesterday/Earlier is when
-- this shell first listed an id (refreshed on every write to cliphist's db while the shell runs).
-- Upgrade: an engine clipboard capability with per-entry timestamps.
local store = require("lib.store")
local util = require("lib.util")
local ui_state = require("lib.ui_state")

local M = {}

-- A Wayland client cannot connect without it, so no world-readable fallback.
local PREVIEW_DIR = assert(os.getenv("XDG_RUNTIME_DIR"), "XDG_RUNTIME_DIR is unset") .. "/mantle-pond-clipboard"
local CACHE = os.getenv("XDG_CACHE_HOME") or ((os.getenv("HOME") or "") .. "/.cache")
local DB_DIR = CACHE .. "/cliphist"
local PREVIEW_BYTES = 8192
local showing = ui_state.modal_showing("clipboard")

---@class ClipEntry
---@field id string
---@field preview string cliphist's one-line preview (truncated by cliphist).
---@field kind "text"|"link"|"image"
---@field label string What the list shows.
---@field seen integer First-seen Unix time, `0` when it predates the first listing.

-- Filled only while the modal shows.
---@type StateSignal<ClipEntry[]>
M.entries = state("pond_clip_entries", {})
-- "idle" before the first listing, then "ready", "missing" (cliphist not on PATH) or "error".
M.status = state("pond_clip_status", "idle")
-- Full text or the decoded image path for one id: `{ id, text?, path? }`.
M.preview = state("pond_clip_preview", {})

local function kind_of(preview)
    if preview:match("^%[%[ binary data") then
        return "image"
    end
    if preview:match("^%a[%w+.-]*://%S+$") or preview:match("^www%.%S+$") then
        return "link"
    end
    return "text"
end

-- `[[ binary data 1.2 MiB png 1920x1080 ]]` -> `PNG image · 1920x1080`.
local function label_of(preview, kind)
    if kind ~= "image" then
        return preview
    end
    local format, size = preview:match("(%a+) (%d+x%d+) %]%]$")
    return format and string.format("%s image · %s", format:upper(), size) or "Image"
end

-- Before storage hydrates every entry reads as old, and nothing is written over the stored stamps.
local function stamp(entries)
    local hydrated = mantle.storage:get() ~= nil
    local seen = hydrated and store.clipboard_seen:get() or {}
    local first = seen._ == nil
    local now = os.time()
    local next_seen = { _ = true }
    for _, entry in ipairs(entries) do
        local at = tonumber(seen[entry.id]) or (first and 0 or now)
        next_seen[entry.id] = at
        entry.seen = at
    end
    if hydrated then
        store:set("clipboard_seen", next_seen)
    end
end

-- `nil` before the db folder lists, `false` once it lists without a `db`.
local function db_file(files)
    local folder = files and files.watched and files.watched[DB_DIR]
    if not (folder and folder.ready) then
        return nil
    end
    return util.find(folder.entries or {}, function(entry) return entry.name == "db" end) or false
end

-- `env --` so a missing cliphist exits 127 instead of reading as a reload's kill.
function M.refresh()
    process.capture("env", { "--", "cliphist", "list" }, function(out, code)
        if code == nil then
            return
        end
        if code ~= 0 then
            if showing:get() then
                M.entries:set({})
                -- Before the first copy cliphist has no db and exits 1: an empty history, not a failure.
                local empty = code ~= 127 and db_file(mantle.folders:get()) == false
                M.status:set(empty and "ready" or code == 127 and "missing" or "error")
            end
            return
        end
        local entries = {}
        for line in out:gmatch("[^\n]+") do
            local id, preview = line:match("^(%d+)\t(.*)$")
            if id then
                local kind = kind_of(preview)
                entries[#entries + 1] = { id = id, preview = preview, kind = kind, label = label_of(preview, kind) }
            end
        end
        stamp(entries)
        if showing:get() then
            M.entries:set(entries)
            M.status:set("ready")
        end
    end)
end

---Midnight today and yesterday for `util.today`'s noon stamp, so grouping compares numbers.
---@param today integer
---@return { today: integer, yesterday: integer }
function M.day_bounds(today)
    local day = os.date("*t", today)
    local start = os.time({ year = day.year, month = day.month, day = day.day, hour = 0 })
    return { today = start, yesterday = os.time({ year = day.year, month = day.month, day = day.day - 1, hour = 0 }) }
end

---@param at integer
---@param bounds { today: integer, yesterday: integer }
---@return string
function M.group_of(at, bounds)
    if at >= bounds.today then
        return "Today"
    end
    return at > 0 and at >= bounds.yesterday and "Yesterday" or "Earlier"
end

-- Only the last request lands: decodes can finish out of order.
local requested = ""

-- Text decodes into memory; an image into a per-id file under the runtime dir.
---@param entry ClipEntry?
function M.load_preview(entry)
    requested = entry and entry.id or ""
    if not entry then
        return M.preview:set({})
    end
    if entry.kind == "image" then
        -- The extension cliphist names, so the decoder needs no sniffing.
        local file = entry.id .. "." .. (entry.preview:match("(%a+) %d+x%d+ %]%]$") or "png"):lower()
        local path = PREVIEW_DIR .. "/" .. file
        process.capture("sh", { "-c", 'mkdir -p "$2" && printf "%s\\t" "$1" | cliphist decode > "$2/$3"',
            "sh", entry.id, PREVIEW_DIR, file }, function(_, code)
            if code == 0 and requested == entry.id then
                M.preview:set({ id = entry.id, path = path })
            elseif code ~= nil then
                -- Superseded, or landed after close: drop the file the decode wrote.
                process.capture("rm", { "-f", path }, function() end)
            end
        end)
        return
    end
    process.capture("sh", { "-c", 'printf "%s\\t" "$1" | cliphist decode', "sh", entry.id }, function(out, code)
        if code == 0 and out and requested == entry.id then
            local text = util.trim(out):sub(1, PREVIEW_BYTES)
            -- The byte cut can split a character; end before the first broken sequence.
            local _, bad = utf8.len(text)
            M.preview:set({ id = entry.id, text = bad and text:sub(1, bad - 1) or text })
        end
    end)
end

-- Detached: `wl-copy` forks a daemon that owns the selection, which a reload must not reap.
---@param id string
function M.copy(id)
    process.detach("sh", { "-c", 'printf "%s\\t" "$1" | cliphist decode | wl-copy', "sh", id })
end

---@param id string
function M.delete(id)
    process.capture("sh", { "-c", 'printf "%s\\t" "$1" | cliphist delete', "sh", id }, function(_, code)
        if code ~= nil then
            M.refresh()
        end
    end)
end

function M.wipe()
    process.capture("env", { "--", "cliphist", "wipe" }, function(_, code)
        if code ~= nil then
            M.refresh()
        end
    end)
end

-- Listed on open; on close the history, previews and decoded images go.
showing:on_change(function(on)
    if on then
        return M.refresh()
    end
    requested = ""
    M.entries:set({})
    M.status:set("idle")
    M.preview:set({})
    process.capture("rm", { "-rf", PREVIEW_DIR }, function() end)
end)

-- Every cliphist write touches its db; relist so first-seen stamps track copies made while closed.
local db_modified = 0
mantle.folders:watch(DB_DIR)
mantle.folders:on_change(function(files)
    local db = db_file(files)
    if db and db.modified ~= db_modified then
        db_modified = db.modified
        M.refresh()
    end
end)

return M
