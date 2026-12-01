--!strict
-- Client entry point: loads every module in Controllers, calls Init, then Start.
local controllers = {}
for _, module in script.Controllers:GetChildren() do
	if module:IsA("ModuleScript") then
		controllers[module.Name] = require(module) :: any
	end
end

for _, controller in controllers do
	if controller.Init then
		controller:Init(controllers)
	end
end

for _, controller in controllers do
	if controller.Start then
		task.spawn(controller.Start, controller)
	end
end
