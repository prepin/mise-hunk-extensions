local hunk = require("hunk")

function PLUGIN:PackageInstall(ctx)
    local requests = hunk.requests(ctx.packages)
    for _, pkg in ipairs(requests) do
        if pkg.version then
            error("Hunk packages only support latest: " .. pkg.source)
        end
    end
    for _, pkg in ipairs(requests) do
        if ctx.dry_run then
            print("would install Hunk extension from " .. pkg.source)
        else
            hunk.install(pkg)
        end
    end
end
