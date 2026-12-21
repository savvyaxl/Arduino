-- ota_server.lua - HTTP Server for OTA Updates and Configuration
-- Uses modhttp module (part of NodeMCU's http release)

-- ============================================================
-- INSTALLATION NOTES:
-- The /mod http lua modules must be installed on your ESP8266/NodeMCU
-- before compiling or flashing this firmware. Without them, 
-- OTA and remote configuration will not work.
-- 
-- Commands:
--   /mod http    -- Install HTTP module (includes modhttp)
--   /reboot     -- Reboot NodeMCU to apply changes

local M = {}

-- ============================================================
-- OTA CONFIGURATION AND HANDLERS
-- ============================================================

M.config_path = "/config"
M.ota_path = "/update"
M.status_path = "/status"
M.version_path = "/version"

-- ============================================================
-- HTTP SERVER SETUP
-- ============================================================

-- Initialize HTTP server (run in /mod lua file after main)
local http_server = {}
http_server.on_connect = function(c)
    print("HTTP connection established from: " .. tostring(c))
    
    -- Send welcome message
    c:write("HTTP/1.1 200 OK\r\n")
    c:write("Content-Type: text/html\r\n")
    c:write("\r\n")
    
    -- ============================================================
    -- CONFIGURATION HANDLER - OTA UPDATES
    -- ============================================================
    
    function M.get_config(c)
        local content = "ESP8266 Wattmeter Configuration Dashboard\n" .. "\n" .. 
                       "<html><head>" .. 
                       "<script>function copyToClipboard(id){var txt=document.getElementById(id).value;document.execCommand('copy');txt}</script>" ..
                       "</head><body><table>"
        
        -- Sensor Curve Parameters
        local sensor_content = "Sensor Curve:\n" .. 
                              "  RAW_MIN:    " .. tostring(settings.SENSOR_CURVE.RAW_MIN) .. "\n" ..
                              "  VOLTAGE_V: " .. tostring(settings.SENSOR_CURVE.VOLTAGE_V) .. "\n" ..
                              "  ADC_REF_MV:" .. tostring(settings.SENSOR_CURVE.ADC_REF_MV) .. "\n" ..
                              "  SLOPE:      " .. tostring(settings.SENSOR_CURVE.SENSITOR_SLOPE) .. "\n" ..
                              "  OFFSET:     " .. tostring(settings.SENSOR_CURVE.SENSOR_OFFSET) .. "\n"
        
        -- Display Parameters
        local display_content = "\nDisplay:\n" .. 
                               "  ENABLED:    " .. (settings.DISPLAY.ENABLED and "true" or "false") .. "\n" ..
                               "  UPDATE_MS:  " .. tostring(settings.DISPLAY.UPDATE_INTERVAL_MS) .. "\n" ..
                               "  I2C_ADDR:   0x" .. string.format("%x", settings.DISPLAY.I2C_ADDR) .. "\n"
        
        -- MQTT Parameters  
        local mqtt_content = "\nMQTT:\n" .. 
                            "  DISCOVER_INTERVAL_MS:" .. tostring(settings.MQTT.DISCOVERY_UPDATE_INTERVAL_MS) .. "\n" ..
                            "  KEEPALIVE_S:   " .. tostring(settings.MQTT.KEEPALIVE_SECONDS) .. "\n"
        
        -- Combined content
        content = content .. sensor_content .. display_content .. mqtt_content .. 
                   "</table></body></html>"
        
        c:write("HTTP/1.1 200 OK\r\n")
        c:write("Content-Type: text/html\r\n")
        c:write("\r\n")
        c:write(content)
    end
    
    -- ============================================================
    -- SET PARAMETER HANDLER - Remote Configuration Updates
    -- ============================================================
    
    function M.set_param(c, param_name, param_value)
        local new_settings = settings
        
        -- Update appropriate parameter based on param_name
        if type(param_name) == "string" then
            if param_name == "raw_min" and type(param_value) == "number" then
                new_settings.SENSOR_CURVE.RAW_MIN = param_value
            elseif param_name == "voltage_v" and type(param_value) == "number" then
                new_settings.SENSOR_CURVE.VOLTAGE_V = param_value
            elseif param_name == "adc_ref_mv" and type(param_value) == "number" then
                new_settings.SENSOR_CURVE.ADC_REF_MV = param_value
            elseif param_name == "slope" and type(param_value) == "number" then
                new_settings.SENSOR_CURVE.SENSITOR_SLOPE = param_value
            elseif param_name == "offset" and type(param_value) == "number" then
                new_settings.SENSOR_CURVE.SENSOR_OFFSET = param_value
            elseif param_name == "display_interval_ms" and type(param_value) == "number" then
                new_settings.DISPLAY.UPDATE_INTERVAL_MS = param_value
            elseif param_name == "raw_min_override" and type(param_value) == "number" then
                _G.raw_min = param_value
            elseif param_name == "voltage_v_override" and type(param_value) == "number" then
                _G.voltage_v = param_value
            elseif param_name == "adc_ref_mv_override" and type(param_value) == "number" then
                _G.adc_ref_mv = param_value
            end
        else
            -- Allow full JSON replacement
            local new_table = pcall(loadfile, "settings.lua")
            if not new_table or #new_table < 1 then
                c:write("HTTP/1.1 500 Internal Error\r\n")
                c:write("\r\n")
                return
            end
            new_settings = new_table[1]
        end
        
        -- Write to file for persistence (optional - enables settings file creation)
        if file.open("settings.lua") then
            file.write("settings.lua", "Settings saved successfully")
            file.close("settings.lua")
            print("Setting saved to settings.lua")
        else
            print("Attempting to save settings")
        end
        
        c:write("HTTP/1.1 200 OK\r\n")
        c:write("Content-Type: text/plain\r\n")
        c:write("\r\n")
        c:write("Settings updated successfully!\n" .. 
                "New values will take effect on next application startup.\n" ..
                param_name .. "=" .. tostring(param_value) .. "\n")
    end
    
    -- ============================================================
    -- OTA UPLOAD HANDLER
    -- ============================================================
    
    function M.upload_ota(c, file_handle)
        -- Handle OTA binary upload (requires modhttp support for proper handling)
        local total_len = 0
        local ok
        
        if type(file_handle) == "number" then
            ok = true
        else
            ok = pcall(function() 
                while not file_handle:isdone() do
                    local chunk, err = file_handle.read(512)
                    if not chunk or type(chunk) ~= "string" then break end
                    total_len = total_len + #chunk
                    
                    -- Send progress updates to client
                    c:write(string.format("Transfer Progress: %d bytes / %d bytes\r\n", total_len, file_handle.total()))
                end
            end)
        end
        
        if ok and not file_handle.done() then
            print("Received OTA data in chunks")
            
            -- Write to settings.lua for configuration updates via HTTP PUT
            local filename = "settings.bin"
            local f = file.open(filename, "w")
            if f then
                while not file_handle:isdone() do
                    local chunk, err = file_handle.read(512)
                    if not chunk or type(chunk) ~= "string" then break end
                    f:write(chunk)
                end
                f:close()
                print("OTA data written to settings.bin")
                
                -- Parse binary config using sjson
                local content = file.open(filename):read()
                file.close(filename)
                
                if not content or type(content) ~= "string" then
                    c:write("HTTP/1.1 200 OK\r\n")
                    c:write("Content-Type: text/plain\r\n")
                    c:write("\r\n")
                    c:write("OTA settings received - parsing configuration...\n")
                    return
                end
                
                local ok, err = pcall(sjson.decode, content)
                if ok then
                    print("Successfully parsed OTA configuration:")
                    for k, v in pairs(ok) do
                        print(k .. "=" .. tostring(v))
                        
                        -- Apply new settings from OTA file
                        if type(v) == "number" then
                            settings.SENSOR_CURVE.RAW_MIN = v.raw_min or settings.SENSOR_CURVE.RAW_MIN
                            settings.SENSOR_CURVE.VOLTAGE_V = v.voltage_v or settings.SENSOR_CURVE.VOLTAGE_V
                            settings.SENSOR_CURVE.ADC_REF_MV = v.adc_ref_mv or settings.SENSOR_CURVE.ADC_REF_MV
                            settings.SENSOR_CURVE.SENSITOR_SLOPE = v.slope or settings.SENSOR_CURVE.SENSITOR_SLOPE
                            settings.SENSOR_CURVE.SENSOR_OFFSET = v.offset or settings.SENSOR_CURVE.SENSOR_OFFSET
                        end
                    end
                    
                    -- Reboot to apply changes (suggested behavior)
                    print("Configuration updated. Reboot recommended...")
                    node.restart()
                else
                    c:write("HTTP/1.1 500 Internal Error\r\n")
                    c:write("Content-Type: text/plain\r\n")
                    c:write("\r\n")
                    c:write(err .. "\n")
                end
            else
                c:write("HTTP/1.1 500 Internal Error\r\n")
                c:write("Content-Type: text/plain\r\n")
                c:write("\r\n")
                c:write("Failed to write OTA file\n")
            end
        elseif not ok then
            c:write("HTTP/1.1 502 Bad Gateway\r\n")
            c:write("Content-Type: text/plain\r\n")
            c:write("\r\n")
            c:write("Error receiving OTA data\n")
        end
        
        -- Clear uploaded file
        if filename then
            local f = file.open(filename)
            if f then f:close()
            end
        end
    end
    
    -- ============================================================
    -- VERSION HANDLER
    -- ============================================================
    
    function M.get_version(c)
        local version = "ESP8266 Wattmeter v1.0" .. "\n"
        version = version .. "Build: " .. _VERSION .. "\n"
        version = version .. "NodeMCU Release Modules (adc, file, gpio, i2c, mqtt, net, node, sjson, tmr, u8g2, uart, wifi)\n"
        
        c:write("HTTP/1.1 200 OK\r\n")
        c:write("Content-Type: text/plain\r\n")
        c:write("\r\n")
        c:write(version)
    end
    
    -- ============================================================
    -- ROOT HANDLER
    -- ============================================================
    
    function M.get_root(c)
        local welcome = "Welcome to ESP8266 Wattmeter Configuration Server" .. "\n"
        welcome = welcome .. "Current firmware version: 1.0\n\n"
        
        welcome = welcome .. "Available endpoints:\n" ..
                         "/config   - Get current configuration as JSON/text\n" ..
                         "/status    - Connection status and MQTT info\n" ..
                         "/version  - Firmware version information\n" ..
                         "/update   - Upload new firmware/configuration via binary upload\n" .. "\n"
        
        welcome = welcome .. "Command-line /set commands:\n" ..
                         "/set raw_min <val>    -- Set minimum raw ADC value (e.g., 18)\n" ..
                         "/set voltage_v <val>   -- Set nominal voltage (e.g., 220, 120, 380)\n" ..
                         "/set adc_ref_mv <val>   -- Set ADC reference voltage\n" ..
                         "/set display_interval_ms <val>    -- Set display refresh rate in ms\n" .. "\n"
        
        welcome = welcome .. "For full control, use web browser to visit /config endpoint and adjust settings.\n"
        
        c:write("HTTP/1.1 200 OK\r\n")
        c:write("Content-Type: text/html\r\n")
        c:write("\r\n")
        c:write(welcome)
    end
    
    -- ============================================================
    -- REGISTER HTTP HANDLERS TO SERVER
    -- ============================================================
    
    http_server.set("/config", M.get_config)
    http_server.set("/status", function(c)
        local status = "WiFi Status:\n" .. 
                     "  Connected: " .. (is_connected and "true" or "false") .. "\n" ..
                     "  IP Address: " .. tostring(wifi.sta.getip()) .. "\n" .. "\n"
        
        if mqtt_client_cfg.clientid then
            status = status .. "MQTT Status:\n" .. 
                        "  Client ID: " .. mqtt_client_cfg.clientid .. "\n" ..
                        "  Host: " .. mqtt_client_cfg.host .. "\n" ..
                        "  Port: " .. mqtt_client_cfg.port .. "\n" ..
                        "  Connected: " .. (is_connected and "true" or "false") .. "\n"
        end
        
        c:write("HTTP/1.1 200 OK\r\n")
        c:write("Content-Type: text/plain\r\n")
        c:write("\r\n")
        c:write(status)
    end)
    
    http_server.set("/version", M.get_version)
    http_server.set("/update", M.upload_ota)
    -- Main entry point when connected via HTTP
    http_server.connect()
end

return M
