-- main.lua --
print("=== MAIN.LUA STARTED ===")

dofile("functions.lua");

DEBUG = 1

local WattMeter = require("wattmeter")
local meter = WattMeter.new(220, 600)
local ha = require("ha_discovery")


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

-- ################################################################

-- u8g2.font_6x10_tf
-- u8g2.font_unifont_t_symbols
-- u8g2.font_timR18_tr
-- u8g2.font_fur20_tf

-- Publish WattMeter readings every 2 seconds (2000 ms)
local HAS_OLED = true -- Set to true when you wire up the SSD1306
local disp = nil

if HAS_OLED then
    local sda, scl = 2, 1 -- D2 (GPIO4), D1 (GPIO5)
    i2c.setup(0, sda, scl, i2c.SLOW)
    local ok, d = pcall(u8g2.ssd1306_i2c_128x64_noname, 0, 0x3C)
    if ok and d then
        disp = d
        disp:setFont(u8g2.font_6x10_tf)
    else
        print("OLED not detected, running headless")
    end
end

local pub_timer = tmr.create()
local pub_counter = 0

pub_timer:register(2000, tmr.ALARM_AUTO, function()
    local ma, watts_x10, raw_val = meter:read_watts()

    -- Runs every 2 seconds if HAS_OLED = true and display initialized
    if disp then
        disp:clearBuffer()
        disp:drawStr(0, 12, string.format("Power:   %d.%d W", watts_x10 / 10, watts_x10 % 10))
        disp:drawStr(0, 28, string.format("Current: %d.%03d A", ma / 1000, ma % 1000))
        disp:drawStr(0, 44, string.format("Raw:     %d", raw_val))
        disp:drawStr(0, 60, is_connected and "MQTT: OK" or "MQTT: OFF")
        disp:sendBuffer()
    end

    -- Increment counter (30 ticks * 2 seconds = 60 seconds)
    pub_counter = pub_counter + 1
    if pub_counter >= 30 then
        pub_counter = 0

        -- Updates Home Assistant once every minute when connected
        if is_connected then
            local payload = string.format(
                '{"power":%d.%d,"current":%d.%03d,"raw":%d}',
                watts_x10 / 10, watts_x10 % 10,
                ma / 1000, ma % 1000,
                raw_val
            )
            if DEBUG == 1 then print("Publishing: " .. payload) end
            -- Pass an empty callback to overwrite NodeMCU's stale PUBACK callback from ha_discovery!
            c:publish(mqtt_client_cfg.topic_state, payload, 0, 0, function() end)
        end
    end
end)

-- ################################################################

local reconnect_tmr = tmr.create()
local RECONNECT_DELAY_MS = 10000 -- 10 seconds (avoids aggressive retry loops)

local function connect_mqtt()
    -- Prevent overlapping connection attempts if Wi-Fi is temporarily down
    if wifi.sta.getip() == nil then
        print("Wi-Fi not ready, retrying MQTT in " .. (RECONNECT_DELAY_MS / 1000) .. "s...")
        reconnect_tmr:alarm(RECONNECT_DELAY_MS, tmr.ALARM_SINGLE, connect_mqtt)
        return
    end

    print("Connecting to MQTT broker...")
    c:connect(mqtt_client_cfg.host, mqtt_client_cfg.port, false,
        function(conn)
            print("connected")
            is_connected = true
            reconnect_tmr:stop()

            ha.publish_all(conn, mqtt_client_cfg.topic_state, function()
                print("discovery published")
                conn:subscribe(mqtt_client_cfg.topic_subscribe, 0,
                    function(conn)
                        print("subscribe success")
                        pub_timer:start()
                    end
                )
            end)
        end,
        function(conn, reason)
            print("failed reason connect: " .. tostring(reason))
            is_connected = false
            pub_timer:stop()
            reconnect_tmr:alarm(RECONNECT_DELAY_MS, tmr.ALARM_SINGLE, connect_mqtt)
        end
    )
end

-- Handle disconnects that happen AFTER a successful connection
c:on("offline", function(conn)
    print("MQTT went offline")
    is_connected = false
    pub_timer:stop()
    reconnect_tmr:alarm(RECONNECT_DELAY_MS, tmr.ALARM_SINGLE, connect_mqtt)
end)

-- Kick off the first connection
connect_mqtt()
