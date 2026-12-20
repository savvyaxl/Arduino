-- ha_discovery.lua

local M = {}

-- ==========================================
-- CONFIGURATION (Adjust these to match your setup)
-- ==========================================
local node_id = wifi.sta.getmac():gsub(":", "")
local CONFIG = {
    device_id    = "power_meter_01",
    device_name  = "Power Meter",
    node_id      = node_id
    }

local DISCOVERY_PREFIX = "homeassistant"
-- ==========================================

-- local function build_payload(sensor_key, friendly_name, unit, device_class, topic_state)
--     local optional_fields = ""
--     if unit then
--         optional_fields = optional_fields .. string.format('"unit_of_measurement":"%s",', unit)
--     end
--     if device_class then
--         optional_fields = optional_fields .. string.format('"device_class":"%s",', device_class)
--     end

--     return string.format(
--         '{"name":"%s","unique_id":"%s_%s","state_topic":"%s","value_template":"{{ value_json.%s }}",%s"state_class":"measurement","device":{"identifiers":["%s"],"name":"%s"}}',
--         friendly_name,
--         CONFIG.device_id, sensor_key,
--         topic_state,
--         sensor_key,
--         optional_fields,
--         CONFIG.device_id,
--         CONFIG.device_name
--     )
-- end

local function build_payload(sensor_key, friendly_name, unit, device_class, topic_state)
    local payload = {
        name = friendly_name,
        unique_id = CONFIG.device_id .. "_" .. sensor_key,
        state_topic = topic_state,
        value_template = "{{ value_json." .. sensor_key .. " }}",
        state_class = "measurement",
        device = {
            identifiers = { CONFIG.device_id },
            name = CONFIG.device_name
        }
    }

    if unit then
        payload.unit_of_measurement = unit
    end
    if device_class then
        payload.device_class = device_class
    end

    return sjson.encode(payload)
end


-- Call this inside your mqtt:connect() success callback
function M.publish_all(mqtt_client, topic_state, callback)
    local sensors = {
        { key = "power",   name = "Power",   unit = "W", class = "power"   },
        { key = "current", name = "Current", unit = "A", class = "current" },
        { key = "raw",     name = "Raw",     unit = nil, class = nil }
    }

    local index = 1
    local done = false

    local function publish_next()
        if done then return end
        if index > #sensors then
            done = true
            if callback then callback() end
            return
        end

        local s = sensors[index]
        local topic = string.format("%s/sensor/%s/%s/config", DISCOVERY_PREFIX, CONFIG.node_id, s.key)
        local json_str = build_payload(s.key, s.name, s.unit, s.class, topic_state)
        index = index + 1

        -- QoS 1, Retain = 1 (required so HA remembers entities after reboot)
        mqtt_client:publish(topic, json_str, 1, 1, function(client)
            print("[HA Discovery] Published: " .. topic)
            publish_next()
        end)
    end

    publish_next()
end

return M
