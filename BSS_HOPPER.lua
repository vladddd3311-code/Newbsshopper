-- Compatibility entry point. Both GitHub paths load the current Hopper build.
if not game:IsLoaded() then game.Loaded:Wait() end
local url = "https://raw.githubusercontent.com/vladddd3311-code/Newbsshopper/main/main.lua?t=" .. tostring(os.time())
local source = game:HttpGet(url)
local run, err = loadstring(source)
assert(run, "[BSS Hopper] " .. tostring(err))
return run()
