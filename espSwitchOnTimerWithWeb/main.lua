-- main.lua --
dofile("functions.lua");

----------------------------------
-- WiFi Connection Verification --
----------------------------------

-- create a timer object
local tObj = tmr.create()
-- register an alarm
tObj:alarm(2000, tmr.ALARM_AUTO, function ()
  if wifi.sta.getip() then
    tObj:unregister()
    print("Config done, IP is " .. wifi.sta.getip())
    print("Loading switch module...")
    local switch = require("switch")

    -- Initialize your hardware pins
    switch.init_hardware()

    -- Boot up the web server on Port 80
    switch.start_server(80)  
  end
end)
 
