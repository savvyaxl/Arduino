-- switch.lua
local M = {}

-- --- Configuration & Pin Definitions ---
local mosfet_pin = 1 -- NodeMCU D1 pin maps to hardware GPIO 5
local timer_active = false
local interval_timer = tmr.create()

-- --- Hardware Initialization ---
function M.init_hardware()
    gpio.mode(mosfet_pin, gpio.OUTPUT)
    gpio.write(mosfet_pin, gpio.LOW)
    print("MOSFET hardware initialized on Pin D1 (GPIO 5)")
end

-- --- HTML Web Page UI Component ---
local function get_html()
    local status_text = timer_active and "ENABLED (10s ON / 50s OFF)" or "DISABLED"
    local button_action = timer_active and "disable" or "enable"
    local button_label = timer_active and "Turn OFF Interval" or "Turn ON Interval"
    local button_color = timer_active and "#dc3545" or "#28a745"

    return [[<!DOCTYPE html>
    <html>
    <head>
        <title>ESP8266 MOSFET Switch</title>
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
            body { font-family: Arial, sans-serif; text-align: center; margin-top: 50px; background-color: #f4f4f9; }
            .container { max-width: 400px; margin: auto; padding: 20px; background: white; border-radius: 10px; box-shadow: 0 4px 8px rgba(0,0,0,0.1); }
            h1 { color: #333; }
            .status { font-size: 1.2em; font-weight: bold; margin: 20px 0; color: ]] .. button_color .. [[; }
            .btn { display: inline-block; padding: 15px 30px; font-size: 1.1em; color: white; background-color: ]] .. button_color .. [[; border: none; border-radius: 5px; text-decoration: none; cursor: pointer; }
            .btn:hover { opacity: 0.9; }
        </style>
    </head>
    <body>
        <div class="container">
            <h1>MOSFET Controller</h1>
            <p>Interval Mode Status:</p>
            <div class="status">]] .. status_text .. [[</div>
            <a href="/?action=]] .. button_action .. [[" class="btn">]] .. button_label .. [[</a>
        </div>
    </body>
    </html>]]
end

-- --- Non-blocking 10s ON / 50s OFF Timer State Control ---
local function stop_interval()
    interval_timer:unregister()
    gpio.write(mosfet_pin, gpio.LOW)
    print("Timer stopped. MOSFET safe-state: OFF.")
end

local function start_interval()
    local function cycle_on()
        if not timer_active then return end
        gpio.write(mosfet_pin, gpio.HIGH)
        print("MOSFET State: ON (10s)")
        
        interval_timer:register(10000, tmr.ALARM_SINGLE, function()
            if not timer_active then gpio.write(mosfet_pin, gpio.LOW) return end
            gpio.write(mosfet_pin, gpio.LOW)
            print("MOSFET State: OFF (50s)")
            
            interval_timer:register(50000, tmr.ALARM_SINGLE, cycle_on)
            interval_timer:start()
        end)
        interval_timer:start()
    end
    
    cycle_on()
end

-- --- Web Server Controller ---
function M.start_server(port)
    local server_port = port or 80
    local srv = net.createServer(net.TCP)
    
    srv:listen(server_port, function(conn)
        conn:on("receive", function(sck, payload)
            -- Simple HTTP Request Parsing
            if string.find(payload, "GET /%?action=enable") then
                if not timer_active then
                    timer_active = true
                    start_interval()
                end
            elseif string.find(payload, "GET /%?action=disable") then
                timer_active = false
                stop_interval()
            end

            -- Build and send response
            local response = get_html()
            sck:send("HTTP/1.1 200 OK\r\n" ..
                     "Content-Type: text/html\r\n" ..
                     "Content-Length: " .. string.len(response) .. "\r\n" ..
                     "Connection: close\r\n\r\n" .. response)
        end)
        
        conn:on("sent", function(sck) sck:close() end)
    end)
    print("Switch Web Server active on port " .. server_port)
end

return M
