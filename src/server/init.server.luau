--!strict
-- Server entry point: loads every module in Services, calls Init on all of them, then Start.
local services = {}
for _, module in script.Services:GetChildren() do
	if module:IsA("ModuleScript") then
		services[module.Name] = require(module) :: any
	end
end

for name, service in services do
	if service.Init then
		service:Init(services)
	end
	print(`[Nexus9] {name} ready`)
end

for _, service in services do
	if service.Start then
		task.spawn(service.Start, service)
	end
end
