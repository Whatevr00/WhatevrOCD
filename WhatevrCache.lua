local _, core = ...
local Policies = { providers={} }
core.CachePolicies = Policies

-- O(1) hits; sort only a small bounded cache when it reaches capacity.
function Policies:Register(id, entries, limit, pending, removed)
  assert(not self.providers[id], "duplicate cache policy: " .. id)
  local policy = { count=0, peak=0, hits=0, misses=0, evictions=0, serial=0, access={} }
  for key in pairs(entries) do policy.count=policy.count+1; policy.access[key]=0 end
  policy.peak=policy.count
  function policy:Get(key)
    local value=entries[key]
    if value~=nil then
      self.hits=self.hits+1; self.serial=self.serial+1; self.access[key]=self.serial
    else self.misses=self.misses+1 end
    return value
  end
  function policy:Remove(key, evicted)
    local value=entries[key]
    if value==nil then return false end
    entries[key]=nil; self.access[key]=nil; self.count=self.count-1
    if evicted then self.evictions=self.evictions+1 end
    if removed then removed(key,value) end
    return true
  end
  function policy:Set(key,value)
    if value==nil then return self:Remove(key) end
    if entries[key]==nil and self.count>=limit then
      local candidates={}
      for candidate, cached in pairs(entries) do
        if not pending or not pending(cached) then candidates[#candidates+1]={key=candidate,age=self.access[candidate] or 0} end
      end
      table.sort(candidates,function(a,b) return a.age<b.age end)
      if #candidates==0 then return false end -- Retain in-flight metadata.
      for index=1,math.min(#candidates,math.max(1,math.floor(limit/8))) do self:Remove(candidates[index].key,true) end
    end
    if entries[key]==nil then self.count=self.count+1; self.peak=math.max(self.peak,self.count) end
    self.serial=self.serial+1; self.access[key]=self.serial; entries[key]=value
    return true
  end
  function policy:Clear()
    local keys={}; for key in pairs(entries) do keys[#keys+1]=key end
    for _,key in ipairs(keys) do self:Remove(key) end
  end
  function policy:GetStats()
    local inFlight=0
    if pending then for _,value in pairs(entries) do if pending(value) then inFlight=inFlight+1 end end end
    return {id=id,entries=self.count,limit=limit,peak=self.peak,pending=inFlight,hits=self.hits,misses=self.misses,evictions=self.evictions}
  end
  self.providers[id]=function() return policy:GetStats() end
  return policy
end

function Policies:GetStats()
  local result={}
  for _,provider in pairs(self.providers) do result[#result+1]=provider() end
  table.sort(result,function(a,b) return a.id<b.id end)
  return result
end

