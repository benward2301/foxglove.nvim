local registry = require('foxglove._registry')('palette', require('foxglove._derive').validate)

registry.default = 'nightfox'

return registry
