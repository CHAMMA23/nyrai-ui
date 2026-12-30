-- Only these destinations are exposed by the K-menu. Match maps remain in core.
local locations = require '@core.data.locations'
return {
    spawn = locations.spawn,
    bloodfx_tester = locations.bloodfx_tester,
}
