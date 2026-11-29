local hunk = require("hunk")

function PLUGIN:PackageInstalled(ctx)
    local requests = hunk.requests(ctx.packages)
    local results = {}
    if #requests > 0 then
        local installed = hunk.inventory()
        for _, pkg in ipairs(requests) do
            results[#results + 1] = {
                name = pkg.source,
                state = installed[pkg.id] and "installed" or "missing",
            }
        end
    end
    return { packages = results }
end
