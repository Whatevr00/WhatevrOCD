local _, core = ...

local domains = core.FeatureDomains or {}
core.FeatureDomains = domains

domains.definitions = domains.definitions or {}
domains.controllers = domains.controllers or {}
domains.order = domains.order or {}
domains.active = false
local initializedControllers = {}

local function ReportError(message)
  local handler = geterrorhandler and geterrorhandler()
  if type(handler) == "function" then handler(message) end
end

function domains:RegisterDomain(id, databaseKey, defaults)
  if type(id) ~= "string" or id == "" or type(databaseKey) ~= "string" or databaseKey == "" or type(defaults) ~= "table" then
    ReportError(("WhatevrOCD invalid feature domain registration '%s'"):format(tostring(id)))
    return false
  end
  if self.definitions[id] then
    ReportError(("WhatevrOCD duplicate feature domain registration '%s'"):format(id))
    return false
  end
  for key, value in pairs(defaults) do
    local valueType = type(value)
    if type(key) ~= "string" or (valueType ~= "boolean" and valueType ~= "number" and valueType ~= "string" and valueType ~= "table") then
      ReportError(("WhatevrOCD invalid default in feature domain '%s'"):format(id))
      return false
    end
  end
  if core:RegisterDatabaseRootKey("account", databaseKey) ~= true then return false end
  self.definitions[id] = {
    databaseKey = databaseKey,
    defaults = defaults,
  }
  return true
end

function domains:RegisterController(id, controller)
  if type(id) ~= "string" or id == "" or type(controller) ~= "table" then
    ReportError(("WhatevrOCD invalid feature controller registration '%s'"):format(tostring(id)))
    return false
  end
  for _, method in ipairs({ "Initialize", "Apply", "Disable" }) do
    if controller[method] ~= nil and type(controller[method]) ~= "function" then
      ReportError(("WhatevrOCD invalid feature controller method '%s.%s'"):format(id, method))
      return false
    end
  end
  if self.controllers[id] then
    ReportError(("WhatevrOCD duplicate feature controller registration '%s'"):format(id))
    return false
  end
  self.order[#self.order + 1] = id
  self.controllers[id] = controller
  return true
end

local function StoreSparse(database, key, value, default)
  if type(value) ~= type(default) or value == default then database[key] = nil
  else database[key] = value end
end

function domains:InitializeDatabases()
  WhatevrOCDDB = type(WhatevrOCDDB) == "table" and WhatevrOCDDB or {}
  for id, definition in pairs(self.definitions) do
    local database = type(WhatevrOCDDB[definition.databaseKey]) == "table" and WhatevrOCDDB[definition.databaseKey] or {}
    WhatevrOCDDB[definition.databaseKey] = database
    for key, value in pairs(database) do
      local default = definition.defaults[key]
      if default == nil or type(value) ~= type(default) or value == default then database[key] = nil end
    end
    self[id] = database
  end
end

function domains:Get(domainID, key)
  local definition = self.definitions[domainID]
  local database = self[domainID]
  if not definition then return end
  local value = database and rawget(database, key)
  if value == nil then return definition.defaults[key] end
  return value
end

function domains:Set(domainID, key, value)
  local definition = self.definitions[domainID]
  local database = self[domainID]
  local default = definition and definition.defaults[key]
  if not definition or not database or default == nil or type(value) ~= type(default) then return end
  StoreSparse(database, key, value, default)
end

function domains:IsEnabled(domainID, key)
  return self.active and self:Get(domainID, key) == true
end

local function RunController(id, method, propagate)
  local controller = domains.controllers[id]
  local callback = controller and controller[method]
  if type(callback) ~= "function" then return true end
  local ok, message = xpcall(function() callback(controller) end, function(errorMessage)
    return ("WhatevrOCD feature controller '%s' failed during %s: %s"):format(id, method, tostring(errorMessage))
  end)
  if not ok then
    if propagate then return false, message end
    ReportError(message)
    return false, message
  end
  return true
end

function domains:Apply(domainID)
  if not self.active then return true end
  if domainID then return RunController(domainID, "Apply") end
  local succeeded = true
  for _, id in ipairs(self.order) do
    if not RunController(id, "Apply") then succeeded = false end
  end
  return succeeded
end

local module = {
  id = "featureDomains",
  name = "Feature Domains",
  defaultEnabled = true,
  showInModules = false,
}

function module:OnEnable()
  domains:InitializeDatabases()
  domains.active = true
  wipe(initializedControllers)
  for _, id in ipairs(domains.order) do
    local succeeded, message = RunController(id, "Initialize", true)
    if not succeeded then
      RunController(id, "Disable")
      error(message, 0)
    end
    initializedControllers[#initializedControllers + 1] = id
  end
  if domains.RegisterSettings then
    core:TryOptionalRegistration("settings.featureDomains", function() return domains:RegisterSettings() end, 10)
  end
end

function module:OnDisable()
  domains.active = false
  for index = #initializedControllers, 1, -1 do RunController(initializedControllers[index], "Disable") end
  wipe(initializedControllers)
end

core:RegisterModule(module.id, module)
