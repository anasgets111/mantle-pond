-- Developer tools the Updates popup can update after the package manager. An example list: edit it.
-- Each entry has a name (shown as written, and its key in `updates_dev_tools`), the binary that must exist,
-- and argv commands run in order until the first non-zero exit. Commands resolve against the `PATH` the
-- shell started with, a tool the session cannot see hides its row, and each runs only once ticked.
-- Everything runs as the user, never under `pkexec`.
return {
    { name = "Rust toolchain", requires = "rustup", run = { { "rustup", "update" } } },
    { name = "uv tools",       requires = "uv",     run = { { "uv", "tool", "upgrade", "--all" } } },
    { name = "tldr pages",     requires = "tldr",   run = { { "tldr", "--update" } } },
}
