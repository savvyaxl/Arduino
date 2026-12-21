-- settings.lua - Configurable device parameters
-- Override values using /set <param> <value> commands via HTTP or serial terminal

M = {}

-- ============================================================
-- SENSOR CURVE PARAMETERS (Affects power calculation accuracy)
-- ============================================================

local function read_settings()
    -- Try to load from file first, otherwise use defaults
    if file.open("settings.lua") then
        local ok, err = pcall(loadfile, "settings.lua")
        if not ok then
            print("Error loading settings.lua: " .. tostring(err))
        end
        file.close("settings.lua")
        
        -- Return loaded settings or defaults
        return M
    else
        print("No settings file found, using defaults")
        -- Return a copy of defaults for modification via /set command
        return setmetatable({}, {__index = M})
    end
end

-- Default sensor curve parameters
M.SENSOR_CURVE = {
    RAW_MIN = 18,              -- Minimum raw ADC value to report power (above noise)
    VOLTAGE_V = 220,          -- Nominal supply voltage (V) for current calc: I = P / V
    ADC_REF_MV = 3300,        -- Reference voltage in mV (typically 3.3V or 1.8V on ESP8266)
    SENSITOR_SLOPE = 1333,    -- Slope factor from sensor calibration: watts_x10 = ((raw * slope) - offset) / 100
    SENSOR_OFFSET = 21333      -- Offset in formula (calibrated value for your sensor)
}

-- ============================================================
-- DISPLAY PARAMETERS  
-- ============================================================

M.DISPLAY = {
    ENABLED = true,          -- Enable OLED display
    UPDATE_INTERVAL_MS = 2000, -- How often to update display (ms)
    I2C_ADDR = 0x3C         -- I2C address for SSD1306 OLED device
}

-- ============================================================
-- MQTT PUBLISH PARAMETERS  
-- ============================================================

M.MQTT = {
    DISCOVERY_UPDATE_INTERVAL_MS = 60000, -- Time between Home Assistant discovery publications (ms)
    KEEPALIVE_SECONDS = 120          -- MQTT keepalive setting
}

-- ============================================================
-- COMMAND OVERRIDE HANDLING
-- ============================================================

local settings_override = {}  -- Temp overrides for /set command

local function apply_overrides()
    -- Apply any temporary command-line overrides to defaults
    M.SENSOR_CURVE.RAW_MIN = settings_override.raw_min or M.SENSOR_CURVE.RAW_MIN
    M.SENSOR_CURVE.VOLTAGE_V = settings_override.voltage_v or M.SENSOR_CURVE.VOLTAGE_V
    M.SENSOR_CURVE.ADC_REF_MV = settings_override.adc_ref_mv or M.SENSOR_CURVE.ADC_REF_MV
    M.DISPLAY.UPDATE_INTERVAL_MS = settings_override.display_interval_ms or M.DISPLAY.UPDATE_INTERVAL_MS
    
    if not file.open("settings.lua") then
        print("Settings file not found. Using values set via /set commands")
    end
end

-- Apply overrides once at startup
apply_overrides()

return read_settings()
