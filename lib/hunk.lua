local cmd = require("cmd")

local M = {}

function M.requests(packages)
    local requests = {}
    local sources = {}
    for _, pkg in ipairs(packages) do
        local id = pkg.name:match("^[A-Za-z0-9][A-Za-z0-9-]*/([A-Za-z0-9][A-Za-z0-9_-]*)$")
        if not id then
            error("Invalid Hunk package " .. ("%q"):format(pkg.name) .. ": expected <owner>/<repo>")
        end
        if sources[id] and sources[id] ~= pkg.name then
            error("More than one source declared for Hunk extension " .. id)
        end
        sources[id] = pkg.name
        requests[#requests + 1] = { source = pkg.name, id = id, version = pkg.version }
    end
    return requests
end

function M.inventory()
    local output = cmd.exec('exec sh "$MISE_HUNK_DIR/lib/hunk.sh"', {
        env = { MISE_HUNK_DIR = RUNTIME.pluginDirPath },
    })
    local installed = {}
    for name in output:gmatch("%S+") do
        installed[name] = true
    end
    return installed
end

function M.install(pkg)
    cmd.exec('exec sh "$MISE_HUNK_DIR/lib/hunk.sh" "$MISE_HUNK_SOURCE" "$MISE_HUNK_ID"', {
        env = {
            MISE_HUNK_DIR = RUNTIME.pluginDirPath,
            MISE_HUNK_SOURCE = pkg.source,
            MISE_HUNK_ID = pkg.id,
        },
    })
end

return M
