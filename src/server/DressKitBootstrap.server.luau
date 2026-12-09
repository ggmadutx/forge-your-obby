--!strict
-- Runs early (alphabetically before ObbyService / WorldBuilder) so kits exist before pieces spawn.
local DressKitBuilder = require(script.Parent:WaitForChild("DressKitBuilder"))
DressKitBuilder.EnsureAll()
