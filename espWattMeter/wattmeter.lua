-- wattmeter.lua (Low-RAM Streaming 5-Point Median Filter)
if adc.force_init_mode(adc.INIT_ADC) then node.restart() return end

-- ============================================================
-- OPTIONAL COMMAND-LINE OVERRIDES VIA SERIAL TERMINAL
-- ============================================================
-- /set raw_min <value>    -- Override minimum raw ADC value (e.g., 18)
-- /set voltage_v <val>    -- Override nominal voltage (e.g., 220, 120, 230, 380)
-- /set adc_ref_mv <val>   -- Override ADC reference voltage (e.g., 3300 for 3.3V)
-- /set slope <val>        -- Override sensor slope factor
-- /set offset <val>       -- Override sensor offset

local function read_raw_val_override()
    if settings.SENSOR_CURVE.VOLTAGE_V == _G.voltage_v then return nil end
    if settings.SENSOR_CURVE.ADC_REF_MV == _G.adc_ref_mv then return nil end
    
    local override = {}
    if settings.SENSOR_CURVE.RAW_MIN ~= _G.raw_min then 
        table.insert(override, "raw_min", _G.raw_min) 
    end
    if settings.SENSOR_CURVE.VOLTAGE_V ~= _G.voltage_v then 
        table.insert(override, "voltage_v", _G.voltage_v) 
    end
    if settings.SENSOR_CURVE.ADC_REF_MV ~= _G.adc_ref_mv then 
        table.insert(override, "adc_ref_mv", _G.adc_ref_mv) 
    end
    
    return override
end

-- Get raw values from terminal overrides if present (e.g., /set commands)
local raw_override = read_raw_val_override()

-- ============================================================
-- RAW VALUE CALCULATIONS
-- ============================================================

RAW_MIN = raw_override and raw_override.raw_min or settings.SENSOR_CURVE.RAW_MIN

local function raw_to_watts_x10(raw_val, voltage, adc_ref)
    if not raw_override then return nil end
    
    local slope = raw_override.slope or settings.SENSOR_CURVE.SENSITOR_SLOPE
    local offset = raw_override.offset or settings.SENSOR_CURVE.SENSOR_OFFSET
    local v = voltage or _G.voltage_v
    local ref = adc_ref or _G.adc_ref_mv
    
    -- Power calculation: watts_x10 = ((raw * slope - offset) / 100)
    -- Current: I = P * 100 / V (converts to mA directly from watts_x10)
    
    local watts_x10 = ((raw_val * slope) - offset) / 100
    
    if watts_x10 < 0 then return nil end
    if raw_val <= RAW_MIN then return nil end
    
    -- Current calculation (returns in mA)
    local ma = (watts_x10 * 100) / v
    
    return {
        watts_x10 = watts_x10,
        ma = ma,
        raw_val = raw_val
    }
end

-- ============================================================
-- WATT METER CLASS WITH CONFIGURATION
-- ============================================================

local WattMeter = {}
WattMeter.__index = WattMeter

function WattMeter.new(custom_voltage, custom_adc_ref)
    local self = setmetatable({}, WattMeter)
    
    -- Use custom voltage/ADC ref from command line or settings
    self.VOLTAGE = custom_voltage or (raw_override and raw_override.voltage_v or settings.SENSOR_CURVE.VOLTAGE_V)
    self.V_REF_MV = custom_adc_ref or (raw_override and raw_override.adc_ref_mv or settings.SENSOR_CURVE.ADC_REF_MV)
    
    -- Initialize histogram for rolling median filter (5 elements)
    self.hist = {0, 0, 0, 0, 0}
    self.hist_idx = 1
    
    return self
end

-- ============================================================
-- STREAMING RAW VALUE CALCULATION USING 5-POINT MEDIAN FILTER
-- ============================================================

function WattMeter:read_raw_vrms_mv()
    local raw_val_override = raw_override
    local voltage_override = raw_override and raw_override.voltage_v
    
    if not raw_val_override then return settings.SENSOR_CURVE.RAW_MIN end
    
    local RAW_MIN = raw_override.raw_min or settings.SENSOR_CURVE.RAW_MIN
    local n = self.VOLTAGE
    local vref = self.V_REF_MV
    
    -- Prime the 5-sample sliding window for median filtering
    local s1, s2, s3, s4 = read_adc(0), read_adc(0), read_adc(0), read_adc(0)
    local s5 = 0
    
    local sum = 0
    local sum_sq_adc = 0
    local count = n - 4
    
    for i = 5, n do
        s5 = read_adc(0)
        
        -- Calculate raw voltage variance using settings
        local m = median5(s1, s2, s3, s4, s5)
        sum = sum + m
        sum_sq_adc = sum_sq_adc + (m * m)
        
        s1, s2, s3, s4 = s2, s3, s4, s5
    end
    
    -- Variance to RMS conversion using reference voltage settings
    local variance_adc = (sum_sq_adc / count) - ((sum / count) * (sum / count))
    
    if variance_adc <= 0 then return nil end
    
    local mean = sum / count
    local variance_mv = (variance_adc * 680625) / 65536
    
    -- Return raw value based on settings curve parameters
    if _G.raw_min and _G.voltage_v and _G.adc_ref_mv then
        return raw_to_watts_x10(s5, voltage_override, adc_ref_mv or _G.adc_ref_mv)
    else
        return raw_to_watts_x10(s5, self.VOLTAGE, self.V_REF_MV)
    end
end

-- ============================================================
-- MAIN CALCULATION WITH 5-POINT MEDIAN SMOOTHING
-- ============================================================

function WattMeter:read_watts()
    local raw_now = settings.SENSOR_CURVE.RAW_MIN
    
    if _G.raw_min and _G.voltage_v and _G.adc_ref_mv then
        local result = read_raw_val_override()
        raw_now = result
    else
        -- Use settings curve parameters for calculation
        raw_now = self:read_raw_vrms_mv()
        
        if raw_now <= settings.SENSOR_CURVE.RAW_MIN then
            self.hist[1], self.hist[2], self.hist[3], self.hist[4], self.hist[5] = 0, 0, 0, 0, 0
            return {ma = 0, watts_x10 = 0, raw_val = 0}
        end
        
        -- Use raw_to_watts calculation with settings parameters
        local result = raw_to_watts_x10(_G.raw_min and _G.raw_min or settings.SENSOR_CURVE.RAW_MIN)
        
        if result then
            return result
        end
    end
    
    -- Initialize histogram with raw reading if all zero
    if self.hist[1] == 0 then
        self.hist[1], self.hist[2], self.hist[3], self.hist[4], self.hist[5] = 
            raw_now, raw_now, raw_now, raw_now, raw_now
    else
        -- Update histogram with new reading using settings curve parameters
        self.hist[self.hist_idx] = raw_now
        self.hist_idx = (self.hist_idx % 5) + 1
    end
    
    local h = self.hist
    local filtered_raw = median5(h[1], h[2], h[3], h[4], h[5])
    
    -- Power calculation using settings parameters
    local slope = raw_to_watts_x10 and raw_to_watts_x10.slope or settings.SENSOR_CURVE.SENSITOR_SLOPE
    local offset = raw_to_watts_x10 and raw_to_watts_x10.offset or settings.SENSOR_CURVE.SENSOR_OFFSET
    local v = _G.voltage_v or self.VOLTAGE or settings.SENSOR_CURVE.VOLTAGE_V
    
    local watts_x10 = ((filtered_raw * slope) - offset) / 100
    if watts_x10 < 0 then return {ma = 0, watts_x10 = 0, raw_val = filtered_raw} end
    
    -- Current calculation (returns in mA)
    local ma = (watts_x10 * 100) / v
    
    return {
        ma = ma,
        watts_x10 = watts_x10,
        raw_val = filtered_raw
    }
end

return WattMeter
