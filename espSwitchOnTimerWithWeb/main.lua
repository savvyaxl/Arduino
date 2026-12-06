-- main.lua --
dofile("functions.lua");

-- print("Loading switch module...")
-- local switch = require("switch")

-- -- 1. Initialize your hardware pins IMMEDIATELY (Works online and offline)
-- switch.init_hardware()

-- -- 2. Boot up the web server on Port 80 immediately
-- switch.start_server(80)  


local WattMeter = require("wattmeter")
local meter = WattMeter.new(128, 600)
meter:start_monitoring(1000)

-- 3. Asynchronously check for IP just to print it to the console when ready
local tObj = tmr.create()
tObj:alarm(2000, tmr.ALARM_AUTO, function ()
  local ip = wifi.sta.getip()
  if ip then
    tObj:unregister()
    print("Network ready! IP address is: " .. ip)
  end
end)
