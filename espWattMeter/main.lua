-- main.lua -- ESP8266 Wattmeter with configurable parameters and OTA support

print("=== MAIN.LUA STARTED ===")

-- dofile("functions.lua");  -- functions.lua may be created separately or this can be commented out if not needed

DEBUG = 1  -- Set to 1 for debug output, 0 to silence

-- Load settings module for configurable parameters
local settings = require("settings")

-- Apply any command-line overrides from serial terminal commands
if _G.settings_override then
    apply_overrides()
end

-- ============================================================
-- LOAD DEPENDENCIES
-- ============================================================

local WattMeter = require("wattmeter")
local meter = WattMeter.new()  -- Instantiate with settings (can pass custom voltage/ADC_ref if needed)

local ha = require("ha_discovery")

-- ============================================================
-- CONFIGURE MQTT CLIENT
-- ============================================================

local mqtt_client_cfg = {}

-- Get SSID from WiFi config and credentials
local myID = wifi.sta.getmac()
myID = myID:gsub(":", "")
local def_sta_config = wifi.sta.getconfig(true)
if not def_sta_config or not def_sta_config.ssid or not settings.credentials[def_sta_config.ssid] then
    print("WiFi not configured or credentials missing. Please configure WiFi and credentials.")
    return
end

mqtt_client_cfg.clientid            = myID
mqtt_client_cfg.keepalive           = settings.MQTT.KEEPALIVE_SECONDS
mqtt_client_cfg.host                = settings.credentials[def_sta_config.ssid].MQTTHOST
mqtt_client_cfg.port                = settings.credentials[def_sta_config.ssid].MQTTPORT
mqtt_client_cfg.user                = settings.credentials[def_sta_config.ssid].MQTTUSER
mqtt_client_cfg.pass                = settings.credentials[def_sta_config.ssid].MQTTPASS
mqtt_client_cfg.topic_subscribe     = 'homeassistant/sensor/'..mqtt_client_cfg.clientid..'/subscribe'
mqtt_client_cfg.topic_state         = 'homeassistant/sensor/'..mqtt_client_cfg.clientid..'/state'

print("Connected to WiFi: " .. def_sta_config.ssid)
print("MQTT Host: " .. mqtt_client_cfg.host .. ":" .. mqtt_client_cfg.port)


c = mqtt.Client(mqtt_client_cfg.clientid, mqtt_client_cfg.keepalive, 
    mqtt_client_cfg.user, mqtt_client_cfg.pass)
c:lwt("/lwt", "offline " .. mqtt_client_cfg.clientid, 0, 0)
is_connected = false

-- ============================================================
-- SETUP OLED DISPLAY (if configured)
-- ============================================================

local HAS_OLED = settings.DISPLAY.ENABLED
local disp = nil
local hasOLEDConfigured = false

if HAS_OLED then
    local sda, scl = 2, 1  -- D2 (GPIO4), D1 (GPIO5)
    i2c.setup(0, sda, scl, i2c.SLOW)
    
    local ok, d = pcall(u8g2.ssd1306_i2c_128x64_noname, 0, settings.DISPLAY.I2C_ADDR)
    if ok and d then
        disp = d
        disp:setFont(u8g2.font_6x10_tf)
        hasOLEDConfigured = true
    else
        print("OLED not detected (addr=0x" .. string.format("%x", settings.DISPLAY.I2C_ADDR) .. "), running headless")
    end
end

-- ============================================================
-- TIMER SETUP
-- ============================================================

local pub_timer = tmr.create()
local updateDisplay = settings.DISPLAY.UPDATE_INTERVAL_MS
local pub_counter = 0
local pub_counter_max = settings.MQTT.DISCOVERY_UPDATE_INTERVAL_MS / updateDisplay

if pub_counter_max < 1 then
    pub_counter_max = 1
end

-- ============================================================
-- PUBLISH TIMER
-- ============================================================

pub_timer:register(updateDisplay, tmr.ALARM_AUTO, function()
    local ma, watts_x10, raw_val = meter:read_watts()
    
    -- Display updates every 2 seconds (or configured interval) if OLED is available
    if disp then
        disp:clearBuffer()
        
        -- Format power with configurable voltage for display accuracy
        local voltage_display = settings.SENSOR_CURVE.VOLTAGE_V
        
        disp:drawStr(0, 12, string.format("Power:   %d.%d W", watts_x10 / 10, watts_x10 % 10))
        disp:drawStr(0, 28, string.format("Current: %d.%03d A", ma / 1000, ma % 1000))
        
        -- Optional: show sensor configuration
        if DEBUG == 1 then
            disp:drawStr(0, 44, string.format("V:    %d V", voltage_display))
        end
        
        disp:drawStr(0, 60, is_connected and "MQTT: OK" or "MQTT: OFF")
        disp:sendBuffer()
    end
    
    -- Increment counter (publishs discovery every configured interval)
    pub_counter = pub_counter + 1
    if pub_counter >= pub_counter_max then
        pub_counter = 0
        
        -- Update Home Assistant once per discovery interval when connected
        if is_connected then
            local payload = string.format(
                '{"power":%d.%d,"current":%d.%03d,"raw":%d}',
                watts_x10 / 10, watts_x10 % 10,
                ma / 1000, ma % 1000,
                raw_val
            )
            if DEBUG == 1 then 
                print("Publishing: " .. payload) 
            end
            
            -- Publish with empty callback to avoid stale PUBACK from ha_discovery
            c:publish(mqtt_client_cfg.topic_state, payload, 0, 0, function() end)
        end
    end
end)

-- ============================================================
-- MQTT CONNECTION LOGIC
-- ============================================================

local RECONNECT_DELAY_MS = 10000  -- 10 seconds delay between reconnect attempts

local function connect_mqtt()
    -- Check if Wi-Fi is ready before attempting MQTT connection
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

-- ============================================================
-- HANDLE DISCONNECTIONS
-- ============================================================

c:on("offline", function(conn)
    print("MQTT went offline")
    is_connected = false
    pub_timer:stop()
    reconnect_tmr:alarm(RECONNECT_DELAY_MS, tmr.ALARM_SINGLE, connect_mqtt)
end)

-- ============================================================
-- START MQTT CONNECTION
-- ============================================================

reconnect_tmr = tmr.create()
connect_mqtt()
