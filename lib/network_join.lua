-- Credential state shared by the Wi-Fi drawer: the hidden network name being typed.
-- Passwords stay native (`secure_submit`).
local M = {}

M.hidden_draft = state("network_hidden_draft", "")

-- cancel_connect is a no-op without a parked prompt, so every closing path can call this.
function M.clear_network_prompts()
    M.hidden_draft:set("")
    mantle.network:cancel_connect()
end

-- Cancel also stops a join in flight; closing the panel does not, so a join survives it.
function M.cancel_network_join()
    mantle.network:abort_connect()
    M.clear_network_prompts()
end

return M
