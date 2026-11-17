-- switch.lua
local M = {}

-- --- Configuration, Timers & Pin Definitions ---
local mosfet_pin = 1 -- NodeMCU D1 pin maps to hardware GPIO 5
local timer_active = false
local on_seconds = 10  
local off_seconds = 50 
local duty_percent = 100 -- New: Motor speed percentage (0-100%)
local pwm_freq = 1000    -- 1kHz frequency is optimal for standard DC motors

local interval_timer = tmr.create()
local deferred_timer = tmr.create() -- Handles state shifts safely outside network events
local CONFIG_FILE = "switch_config.dat"

-- --- Helper to Translate % to NodeMCU PWM Duty (0-1023) ---
local function get_pwm_duty(percent)
    local pct = tonumber(percent) or 100
    if pct > 100 then pct = 100 elseif pct < 0 then pct = 0 end
    return (pct * 1023) / 100
end

-- --- State Persistence Handlers ---
local function save_state()
    if file.open(CONFIG_FILE, "w") then
        local state_str = timer_active and "1" or "0"
        file.write(state_str .. "," .. tostring(on_seconds) .. "," .. tostring(off_seconds) .. "," .. tostring(duty_percent))
        file.close()
        print("Saved: Active=" .. state_str .. ", ON=" .. on_seconds .. "s, OFF=" .. off_seconds .. "s, Speed=" .. duty_percent .. "%")
    end
end

local function load_state()
    if file.exists(CONFIG_FILE) then
        if file.open(CONFIG_FILE, "r") then
            local data = file.read()
            file.close()
            if data then
                local state, on_t, off_t, d_pct = data:match("([^,]+),([^,]+),([^,]+),([^,]+)")
                if state and on_t and off_t and d_pct then
                    timer_active = (state == "1")
                    on_seconds = tonumber(on_t) or 10
                    off_seconds = tonumber(off_t) or 50
                    duty_percent = tonumber(d_pct) or 100
                    print("Restored: Active=" .. tostring(timer_active) .. ", ON=" .. on_seconds .. "s, OFF=" .. off_seconds .. "s, Speed=" .. duty_percent .. "%")
                    return
                end
            end
        end
    end
    timer_active = false
end

-- --- Non-blocking Custom Timer State Control ---
local start_interval 

local function stop_interval()
    interval_timer:unregister()
    pwm.stop(mosfet_pin)
    print("MOSFET Stopped.")
end

start_interval = function()
    local function cycle_on()
        if not timer_active then return end
        
        -- Start PWM at the designated speed percentage
        pwm.setduty(mosfet_pin, get_pwm_duty(duty_percent))
        pwm.start(mosfet_pin)
        print("MOSFET ON (" .. on_seconds .. "s) at Speed: " .. duty_percent .. "%")
        
        interval_timer:register(on_seconds * 1000, tmr.ALARM_SINGLE, function()
            if not timer_active then pwm.stop(mosfet_pin) return end
            
            -- Stop PWM during the off period
            pwm.stop(mosfet_pin)
            print("MOSFET OFF (" .. off_seconds .. "s)")
            
            interval_timer:register(off_seconds * 1000, tmr.ALARM_SINGLE, cycle_on)
            interval_timer:start()
        end)
        interval_timer:start()
    end
    cycle_on()
end

-- Safely defer loop changes until the network transmission finishes 
local function safely_restart_loop()
    deferred_timer:register(200, tmr.ALARM_SINGLE, function()
        stop_interval()
        if timer_active then
            start_interval()
        end
    end)
    deferred_timer:start()
end

-- --- Hardware Initialization ---
function M.init_hardware()
    load_state()
    -- Initialize the PWM module on D1 instead of simple GPIO output
    pwm.setup(mosfet_pin, pwm_freq, 0) 
    if timer_active then
        start_interval()
    end
end

-- --- Web Server Controller ---
function M.start_server(port)
    local server_port = port or 80
    local srv = net.createServer(net.TCP)
    
    srv:listen(server_port, function(conn)
        conn:on("receive", function(sck, payload)
            local should_redirect = false
            
            -- 1. Check for form inputs (Parses timing variables and the new speed percentage)
            local on_t_match = payload:match("on_t=(%d+)")
            local off_t_match = payload:match("off_t=(%d+)")
            local speed_match = payload:match("speed=(%d+)")
            
            if on_t_match and off_t_match and speed_match then
                on_seconds = tonumber(on_t_match) or on_seconds
                off_seconds = tonumber(off_t_match) or off_seconds
                duty_percent = tonumber(speed_match) or duty_percent
                save_state()
                should_redirect = true
                safely_restart_loop()
            end

            -- 2. Check for manual activation buttons
            if string.find(payload, "action=enable") then
                if not timer_active then
                    timer_active = true
                    save_state()
                    should_redirect = true
                    safely_restart_loop()
                end
            elseif string.find(payload, "action=disable") then
                if timer_active then
                    timer_active = false
                    save_state()
                    should_redirect = true
                    safely_restart_loop()
                end
            end
            
            payload = nil -- Instantly clean request data from memory
            
            -- If user executed a modification form action, redirect them immediately to keep the root path clean
            if should_redirect then
                local redirect_header = "HTTP/1.1 303 See Other\r\nLocation: /\r\nConnection: close\r\n\r\n"
                sck:on("sent", function(c) c:close() end)
                sck:send(redirect_header)
                return
            end
            
            -- 3. Standard Home Page UI Render Routine (Optimized Streaming)
            local status_text = timer_active and ("ENABLED (" .. on_seconds .. "s ON / " .. off_seconds .. "s OFF at " .. duty_percent .. "% Speed)") or "DISABLED"
            local button_action = timer_active and "disable" or "enable"
            local button_label = timer_active and "Turn OFF Interval" or "Turn ON Interval"
            local button_color = timer_active and "#dc3545" or "#28a745"

            -- Define chunks to keep individual string allocations small
            local chunks = {
                "HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nConnection: close\r\n\r\n<!DOCTYPE html><html><head><title>MOSFET Switch</title><meta name='viewport' content='width=device-width,initial-scale=1'>",
                "<style>body{font-family:sans-serif;text-align:center;margin-top:40px;background:#f4f4f9;color:#333}.box{max-width:360px;margin:auto;padding:20px;background:#fff;border-radius:10px;box-shadow:0 4px 8px rgba(0,0,0,0.1)}",
                ".status{font-size:1.1em;font-weight:bold;margin:15px 0;color:" .. button_color .. "}.btn{display:block;width:100%;box-sizing:border-box;padding:12px;font-size:1.1em;color:#fff;background:" .. button_color .. ";border:none;border-radius:5px;text-decoration:none;cursor:pointer;text-align:center}",
                ".form-group{text-align:left;margin-bottom:15px}label{font-size:0.9em;font-weight:bold;display:block;margin-bottom:5px}input[type='number']{width:100%;box-sizing:border-box;padding:10px;font-size:1em;border:1px solid #ccc;border-radius:5px}hr{border:0;height:1px;background:#eee;margin:20px 0}</style></head>",
                "<body><div class='box'><h2>MOSFET Controller</h2><div class='status'>" .. status_text .. "</div><a href='/?action=" .. button_action .. "' class='btn'>" .. button_label .. "</a><hr>",
                "<form method='GET' action='/'><div class='form-group'><label>Motor Speed (0-100%):</label><input type='number' name='speed' min='0' max='100' value='" .. duty_percent .. "' required></div>",
                "<div class='form-group'><label>ON Duration (secs):</label><input type='number' name='on_t' min='1' value='" .. on_seconds .. "' required></div>",
                "<div class='form-group'><label>OFF Duration (secs):</label><input type='number' name='off_t' min='1' value='" .. off_seconds .. "' required></div>",
                "<input type='submit' value='Update & Save Settings' class='btn' style='background:#007bff'></form></div></body></html>"
            }

            local chunk_index = 1

            -- Recursive sender function triggered sequentially on "sent"
            local function send_next_chunk(c)
                if chunk_index <= #chunks then
                    c:send(chunks[chunk_index])
                    chunks[chunk_index] = nil -- Free memory immediately after sending
                    chunk_index = chunk_index + 1
                else
                    c:close()
                    chunks = nil
                    collectgarbage()
                end
            end

            sck:on("sent", send_next_chunk)
            send_next_chunk(sck) -- Start the loop


            
            html = nil
            collectgarbage()
        end)
    end)
    print("Switch Web Server active on port " .. server_port)
end

return M
