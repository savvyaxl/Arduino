-- init.lua
-- load credentials, 'SSID' and 'PASSWORD' declared and initialize in there
dofile("credentials.lua")

local startup_called = false -- Flag to prevent duplicate execution

-- Function to completely tear down all WiFi background event systems
local function stop_wifi_events()
    print("Silencing and tearing down WiFi event loops...")
    wifi.eventmon.unregister(wifi.eventmon.STA_CONNECTED)
    wifi.eventmon.unregister(wifi.eventmon.STA_GOT_IP)
    wifi.eventmon.unregister(wifi.eventmon.STA_DISCONNECTED)
    wifi.sta.disconnect()
    wifi.sta.config({ssid="", pwd="", save=true}) -- Wipe profile from system flash
end

function startup()
    if startup_called then return end -- Avoid double-execution
    startup_called = true

    if file.open("init.lua") == nil then
        print("init.lua deleted or renamed")
    else
        print("Running application...")
        file.close("init.lua")
        -- the actual application is stored in 'main.lua'
        dofile("main.lua")
    end
end

-- Define WiFi station event callbacks
wifi_connect_event = function(T)
  print("Connection to AP("..T.SSID..") established!")
  print("Waiting for IP address...")
  if disconnect_ct ~= nil then disconnect_ct = nil end
end

wifi_got_ip_event = function(T)
  print("Wifi connection is ready! IP address is: "..T.IP)
  print("Startup will resume momentarily, you have 3 seconds to abort.")
  print("Waiting...")
  tmr.create():alarm(3000, tmr.ALARM_SINGLE, startup)
end

wifi_disconnect_event = function(T)
  if T.reason == wifi.eventmon.reason.ASSOC_LEAVE then
    return
  end
  local total_tries = 10
  print("\nWiFi connection to AP("..T.SSID..") has failed!")

  for key,val in pairs(wifi.eventmon.reason) do
    if val == T.reason then
      print("Disconnect reason: "..val.."("..key..")")
      break
    end
  end

  if disconnect_ct == nil then
    disconnect_ct = 1
  else
    disconnect_ct = disconnect_ct + 1
  end
  
  if disconnect_ct < total_tries then
    print("Retrying connection...(attempt "..(disconnect_ct+1).." of "..total_tries..")")
  else
    print("Aborting connection to AP! Moving forward offline...")
    disconnect_ct = nil
    
    -- --- THE FIX: WIPE EVENTS TO PREVENT SELF-TRIGGERING ---
    stop_wifi_events()
    
    -- Launch application securely offline without terminal pollution
    startup()
  end
end

-- Register WiFi Station event callbacks
wifi.eventmon.register(wifi.eventmon.STA_CONNECTED, wifi_connect_event)
wifi.eventmon.register(wifi.eventmon.STA_GOT_IP, wifi_got_ip_event)
wifi.eventmon.register(wifi.eventmon.STA_DISCONNECTED, wifi_disconnect_event)

function listap(t) -- (SSID : Authmode, RSSI, BSSID, Channel)
  if type(t) ~= "table" then
    print("Not A Table")
    startup()
    return
  end
  
  print("\n\t\t\tSSID\t\t\t\t\tBSSID\t\t\t  RSSI\t\tAUTHMODE\t\tCHANNEL")
  local found_match = false
  
  for bssid,v in pairs(t) do
      local ssid, rssi, authmode, channel = string.match(v, "([^,]+),([^,]+),([^,]+),([^,]*)")
      print(string.format("%32s",ssid).."\t"..bssid.."\t  "..rssi.."\t\t"..authmode.."\t\t\t"..channel)
      
      for mybssid,d in pairs(credentials) do
        if mybssid == bssid then
          print("Matching network configuration found!")
          station_cfg={}
          station_cfg.ssid=mybssid
          station_cfg.pwd=credentials[mybssid].PASSWORD
          station_cfg.save=true  -- Save the working credentials to system memory
          
          wifi.sta.config(station_cfg)
          found_match = true
          break
        end
      end
      if found_match then break end
  end
  
  if not found_match then
     print("No matching WiFi networks found in area. Wiping profile and starting offline.")
     stop_wifi_events()
     startup()
  end
end

wifi.setmode(wifi.STATION)
wifi.sta.getap(listap)
