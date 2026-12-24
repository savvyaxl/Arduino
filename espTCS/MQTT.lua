--MQTT
DEBUG = true

local myID = wifi.sta.getmac()
myID = myID:gsub(":", "")
local def_sta_config=wifi.sta.getconfig(true)

local mqtt_client_cfg = {}
mqtt_client_cfg.clientid            = 'tcs_'..myID        
mqtt_client_cfg.keepalive           = 120             
mqtt_client_cfg.host                = credentials[def_sta_config.ssid].MQTTHOST
mqtt_client_cfg.port                = credentials[def_sta_config.ssid].MQTTPORT
mqtt_client_cfg.user                = credentials[def_sta_config.ssid].MQTTUSER
mqtt_client_cfg.pass                = credentials[def_sta_config.ssid].MQTTPASS
mqtt_client_cfg.topic_state         = 'homeassistant/sensor/'..mqtt_client_cfg.clientid..'/state'
mqtt_client_cfg.topic_subscribe     = 'homeassistant/sensor/'..mqtt_client_cfg.clientid..'/do'

c=mqtt.Client(mqtt_client_cfg.clientid,mqtt_client_cfg.keepalive,mqtt_client_cfg.user,mqtt_client_cfg.pass)
c:lwt("/lwt", "offline "..mqtt_client_cfg.clientid, 0, 0)
is_connected = 0
--callback on connect and disconnects
c:on("connect", function(conn) 
    print("online")
    conn:subscribe(mqtt_client_cfg.topic_subscribe,0,
            function(conn) print("subscribe success connect callback") end)
    is_connected = 1
end)
c:on("connfail", function(client, reason) 
    print ("connection failed", reason) 
end)
c:on("offline", function(conn) 
    is_connected = 0
    conn:close()
    publish("restarting")
end)

c:on("message", function(conn,topic,data)
end)

-- on publish overflow receive event
c:on("overflow", function(client, topic, data)
    print(topic .. " partial overflowed message: " .. data )
end)

-- ################################################################

local publish_state = function (data)
    local p = "CONFIG"
    data = trim2(data)
    if DEBUG then print(data) end
    if data:sub(0, #p) == p then
        local name = ''
        local value_template = ''
        local stringBulder = "{ "
        local t = (data:sub(0, #p) == p) and data:sub(#p+1) or data
        local outerTable = mysplit (t, ",")
        for i = 1, #outerTable do
            local b = outerTable[i]
            local innerTable = mysplit (b, ":")
            stringBulder = stringBulder .. quote_d ( innerTable[1] ) .. ":" .. quote_d ( innerTable[2] )
            stringBulder = stringBulder .. ","
            if innerTable[1]=="name" then name = innerTable[2] end
            if innerTable[1]=="value_template" then value_template = innerTable[2] end
        end
        stringBulder = stringBulder .. quote_d ( 'state_topic' ) .. ":" .. quote_d ( mqtt_client_cfg.topic_state )
        stringBulder = stringBulder .. " }"
        c:publish('homeassistant/sensor/' .. mqtt_client_cfg.clientid..'/' .. name .. '/config', stringBulder, 0, 0 )
    else
	    c:publish(mqtt_client_cfg.topic_state, data, 0, 0 )
    end
end

local publish = function (data)
    if is_connected == 0 then
        c:connect(mqtt_client_cfg.host,mqtt_client_cfg.port,false,
            function(conn) 
                print("reconnected") 
                publish_state (data) 
                is_connected = 1
            end,
            function(conn, reason)
                print("failed reason: " .. reason) 
            end
        ) 
    else
        publish_state (data) 
    end
end

c:connect(mqtt_client_cfg.host,mqtt_client_cfg.port,false,
    function(conn)
        print("connected")
        is_connected = 1
        conn:subscribe(mqtt_client_cfg.topic_subscribe,0,
            function(conn) print("subscribe successful to "..mqtt_client_cfg.topic_subscribe) end)      
        end,
    function(conn, reason)
        print("failed reason: " .. reason)
end)

function configure()
    publish("CONFIGdevice_class:illuminance,name:Red,unit_of_measurement:lx,value_template:{{value_json.red1 | round(0) }}")
    publish("CONFIGdevice_class:illuminance,name:Green,unit_of_measurement:lx,value_template:{{ value_json.green1 | round(0) }}")
    publish("CONFIGdevice_class:illuminance,name:Blue,unit_of_measurement:lx,value_template:{{ value_json.blue1 | round(0) }}")
    publish("CONFIGdevice_class:illuminance,name:Clear,unit_of_measurement:lx,value_template:{{ ((value_json.clear1 | float) / 3) | round(0) }}")
    publish("CONFIGname:ColorTemperature,unit_of_measurement:K,value_template:{{ value_json.cct1 | round(0)}}")
end

local function calculate_cct(r, g, b)
    -- Convert RGB to CIE XYZ
    local X = (-0.14282 * r) + (1.54924 * g) + (-0.95641 * b)
    local Y = (-0.32466 * r) + (1.57837 * g) + (-0.73191 * b)
    local Z = (-0.68202 * r) + (0.77073 * g) + (0.56332 * b)

    local sum = X + Y + Z
    if sum <= 0 then return 0 end

    -- Chromaticity coordinates
    local xc = X / sum
    local yc = Y / sum

    local denom = 0.1858 - yc
    if denom == 0 then return 0 end

    -- McCamy's formula
    local n = (xc - 0.3320) / denom
    local cct = (449.0 * (n ^ 3)) + (3525.0 * (n ^ 2)) + (6823.3 * n) + 5520.33

    -- Round to nearest integer and clamp between 1000 K and 15000 K
    cct = math.floor(cct + 0.5)
    if cct < 1000 then return 1000 end
    if cct > 15000 then return 15000 end
    return cct
end

function read_tcs()
    local clear,red,green,blue=tcs34725.raw()
    local cct = calculate_cct(red, green, blue)
    local payload = string.format('{"red1":%d,"green1":%d,"blue1":%d,"clear1":%d,"cct1":%d}', red, green, blue, clear, cct)
    publish(payload)

    -- publish ("{ \"red1\": "..red..", \"green1\": "..green..", \"blue1\": "..blue..", \"clear1\": "..clear.." }")
end

local tObj1 = tmr.create()
tObj1:alarm(2000, tmr.ALARM_AUTO,function() 
    if is_connected then
        tObj1:unregister()
        configure()
        if DEBUG then print("TCS34275 Initialising") end
        i2c.setup(0, 2, 1, i2c.SLOW) -- id=0, sda=D2 (2), scl=D1 (1)
        if tcs34725.setup() == 1 then
            tcs34725.enable(function()
                if DEBUG then print("TCS34275 Enabled") end
                tcs34725.setGain(0x00)
                tcs34725.setIntegrationTime(0xEB)
                clear,red,green,blue=tcs34725.raw() -- read once to clear the first reading
            end)
        else
            print("TCS34725 not found")
        end
    end
end)

local tObj2 = tmr.create()
tObj2:alarm(5000,tmr.ALARM_AUTO,function() 
    read_tcs() 
end)

