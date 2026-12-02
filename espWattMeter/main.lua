-- main.lua --
dofile("functions.lua");

local WattMeter = require("wattmeter")
local meter = WattMeter.new(128, 600)
-- meter:start_monitoring(1000)

-- MQTTPASS
local myID = wifi.sta.getmac()
myID = myID:gsub(":", "")
local def_sta_config = wifi.sta.getconfig(true)
if not def_sta_config or not def_sta_config.ssid or not credentials[def_sta_config.ssid] then
    print("WiFi not configured or credentials missing. Please configure WiFi and credentials.")
    return
end

local mqtt_client_cfg = {}
mqtt_client_cfg.clientid            = myID        
mqtt_client_cfg.keepalive           = 120             
mqtt_client_cfg.host                = credentials[def_sta_config.ssid].MQTTHOST
mqtt_client_cfg.port                = credentials[def_sta_config.ssid].MQTTPORT
mqtt_client_cfg.user                = credentials[def_sta_config.ssid].MQTTUSER
mqtt_client_cfg.pass                = credentials[def_sta_config.ssid].MQTTPASS
mqtt_client_cfg.topic_subscribe     = 'homeassistant/sensor/'..mqtt_client_cfg.clientid..'/do'
mqtt_client_cfg.topic_state         = 'homeassistant/sensor/'..mqtt_client_cfg.clientid..'/state'
mqtt_client_cfg.topic_test          = 'homeassistant/sensor/'..mqtt_client_cfg.clientid..'/test'

print(mqtt_client_cfg.topic_subscribe)
print(mqtt_client_cfg.topic_state)


c=mqtt.Client(mqtt_client_cfg.clientid,mqtt_client_cfg.keepalive,mqtt_client_cfg.user,mqtt_client_cfg.pass)
c:lwt("/lwt", "offline "..mqtt_client_cfg.clientid, 0, 0)
is_connected = false

--callback on connect and disconnects
c:on("connect", function(conn) 
    print("online")
    conn:subscribe(mqtt_client_cfg.topic_subscribe,0,
        function(conn) print("subscribe success") 
    end)
    is_connected = true
end)

c:on("connfail", function(client, reason) 
    print ("connection failed", reason) 
end)

c:on("offline", function(conn) 
    is_connected = false
    conn:close()
end)

c:on("overflow", function(client, topic, data)
    print(topic .. " partial overflowed message: " .. data )
end)

-- Start of Code
c:on("message", function(conn,topic,data)
    print(topic .. " received message: " .. data )
end)

local publish = function (data)
    if is_connected == false then
        c:connect(mqtt_client_cfg.host,mqtt_client_cfg.port,false,
            function(conn) 
                print("reconnected") 
                c:publish(mqtt_client_cfg.topic_state, data, 0, 0 )
                is_connected = true
            end,
            function(conn, reason)
                print("failed reason publish: " .. reason) 
            end
        ) 
    else
        c:publish(mqtt_client_cfg.topic_state, data, 0, 0 )
    end
end

c:connect(mqtt_client_cfg.host,mqtt_client_cfg.port,false,
    function(conn)
        print("connected")
        conn:subscribe(mqtt_client_cfg.topic_subscribe,0,
            function(conn) print("subscribe success") 
        end)      
    end,
    function(conn, reason)
        print("failed reason connect: " .. reason)
end)

-- ################################################################
-- Publish WattMeter readings every 2 seconds (2000 ms)
local pub_timer = tmr.create()
pub_timer:register(2000, tmr.ALARM_AUTO, function()
    local ma, watts_x10, raw_val = meter:read_watts()
    
    -- Format as JSON using integer math (safe for NodeMCU Integer builds)
    local payload = string.format(
        '{"power":%d.%d,"current":%d.%03d,"raw":%d}',
        watts_x10 / 10, watts_x10 % 10,
        ma / 1000, ma % 1000,
        raw_val
    )
    
    if DEBUG == 1 then print("Publishing: " .. payload) end
    publish(payload)
end)
pub_timer:start()
