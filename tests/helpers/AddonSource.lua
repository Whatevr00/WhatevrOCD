-- Test-only source reader. Production loads static feature bundles directly.
local moduleName="tests.helpers.AddonSource"
if package.loaded[moduleName] then return package.loaded[moduleName] end
local NativeLoadFile=loadfile
local Source={Features={},Order={},Bundles={}}
local function Read(path)
  local file,message=io.open(path,"rb")
  assert(file,message)
  local text=file:read("*a");file:close()
  return (text:gsub("\r\n","\n"))
end
for line in Read("WhatevrOCD.toc"):gmatch("[^\n]+") do
  local filename=line:match("^%s*(.-)%s*$")
  if filename~="" and filename:sub(1,1)~="#" then
    Source.Bundles[#Source.Bundles+1]=filename
    local text=Read(filename)
    local cursor,found=1,false
    while true do
      local first,last,name=text:find("%-%- BEGIN FEATURE: ([^\n]+)\n",cursor)
      if not first then break end
      local finish,ending=text:find("-- END FEATURE: "..name,last+1,true)
      assert(finish,"Missing feature boundary: "..name)
      assert(not Source.Features[name],"Duplicate feature: "..name)
      Source.Features[name]={bundle=filename,text=text:sub(last+1,finish-1)}
      Source.Order[#Source.Order+1]=name
      cursor=ending+1;found=true
    end
    if not found then
      Source.Features[filename]={bundle=filename,text=text}
      Source.Order[#Source.Order+1]=filename
    end
  end
end
function Source.LoadFile(path)
  local normalized=path:gsub("\\","/"):gsub("^%./","")
  local feature=Source.Features[normalized]
  if not feature then return NativeLoadFile(path) end
  return loadstring(feature.text,"@"..feature.bundle.." ["..normalized.."]")
end
function Source.ReadFeature(name) return assert(Source.Features[name],name).text end
Source.Read=Read
package.loaded[moduleName]=Source
return Source
