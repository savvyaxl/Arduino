-- wattmeter.lua (Low-RAM Streaming 5-Point Median Filter)
if adc.force_init_mode(adc.INIT_ADC) then node.restart() return end

local function isqrt(n)
    if n <= 0 then return 0 end
    local x = n
    local y = (x + 1) / 2
    while y < x do
        x = y
        y = (x + n / x) / 2
    end
    return x
end

-- Branchless/fast 5-element median without table.sort overhead
local function median5(a, b, c, d, e)
    if a > b then a, b = b, a end
    if d > e then d, e = e, d end
    if a > c then a, c = c, a end
    if b > c then b, c = c, b end
    if a > d then a, d = d, a end
    if c > d then c, d = d, c end
    if b > e then b, e = e, b end
    if b > c then b, c = c, b end
    if c > d then c, d = d, c end
    return c
end


RAW_MIN = 8
-- local function raw_to_watts_x10(raw_val)
--     if raw_val <= 182 then return 0 end
--     local watts_x10 = ((raw_val * 1515) - 276900) / 100
--     if watts_x10 < 0 then return 0 end
--     return watts_x10
-- end

-- local function raw_to_watts_x10(raw_val)
--     if raw_val <= RAW_MIN then return 0 end -- Set 2-3 units above your 0W idle noise
--     -- At 127V: raw 46 = 40.0W (400). Formula: (46 * 870) / 100 = 400
--     local watts_x10 = (raw_val * 870) / 100
--     return watts_x10
-- end

local function raw_to_watts_x10(raw_val)
    if raw_val <= RAW_MIN then return 0 end
    -- Two-point fit: raw 31 -> 200 (20.0W), raw 46 -> 400 (40.0W)
    local watts_x10 = ((raw_val * 1333) - 21333) / 100
    if watts_x10 < 0 then return 0 end
    return watts_x10
end

local WattMeter = {}
WattMeter.__index = WattMeter

function WattMeter.new(voltage, num_samples)
    local self = setmetatable({}, WattMeter)
    self.VOLTAGE = voltage or 128
    self.NUM_SAMPLES = num_samples or 400
    self.V_REF_MV = 3300
    self.hist = {0, 0, 0, 0, 0}
    self.hist_idx = 1
    return self
end

-- Streams ADC samples using only 5 local variables (zero table allocation)
function WattMeter:read_raw_vrms_mv()
    local read_adc = adc.read
    local n = self.NUM_SAMPLES
    local vref = self.V_REF_MV

    -- Prime the 5-sample sliding window
    local s1, s2, s3, s4 = read_adc(0), read_adc(0), read_adc(0), read_adc(0)
    local s5 = 0

    local sum = 0
    local sum_sq_adc = 0
    local count = n - 4

    for i = 5, n do
        s5 = read_adc(0)
        local m = median5(s1, s2, s3, s4, s5)
        sum = sum + m
        sum_sq_adc = sum_sq_adc + (m * m)
        s1, s2, s3, s4 = s2, s3, s4, s5
    end

    -- Variance identity: E[X^2] - (E[X])^2 avoids storing samples for a second pass
    local mean = sum / count
    local variance_adc = (sum_sq_adc / count) - (mean * mean)
    if variance_adc <= 0 then return 0 end

    -- Convert ADC variance to millivolts^2: (var * 3300^2) / 1024^2
    -- Reduced fraction (3300/1024)^2 = (825/256)^2 = 680625 / 65536
    local variance_mv = (variance_adc * 680625) / 65536
    return isqrt(variance_mv)
end

function WattMeter:read_watts()
    local raw_now = self:read_raw_vrms_mv()

    if raw_now <= RAW_MIN then
        self.hist[1], self.hist[2], self.hist[3], self.hist[4], self.hist[5] = 0, 0, 0, 0, 0
        return 0, 0, raw_now
    end

    if self.hist[1] == 0 then
        self.hist[1], self.hist[2], self.hist[3], self.hist[4], self.hist[5] = raw_now, raw_now, raw_now, raw_now, raw_now
    else
        self.hist[self.hist_idx] = raw_now
        self.hist_idx = (self.hist_idx % 5) + 1
    end

    local h = self.hist
    local filtered_raw = median5(h[1], h[2], h[3], h[4], h[5])
    local watts_x10 = raw_to_watts_x10(filtered_raw)
    local ma = (watts_x10 * 100) / self.VOLTAGE
    return ma, watts_x10, filtered_raw
end

return WattMeter
