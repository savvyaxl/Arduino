-- wattmeter.lua (ESP8266 Integer Build - 5-Point Median Filter)
if adc.force_init_mode(adc.INIT_ADC) then
    node.restart()
    return
end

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

-- Fast 5-point median (reuses a single table to avoid Lua GC overhead)
local sort_buf = {0, 0, 0, 0, 0}
local function median5(a, b, c, d, e)
    sort_buf[1], sort_buf[2], sort_buf[3], sort_buf[4], sort_buf[5] = a, b, c, d, e
    table.sort(sort_buf)
    return sort_buf[3]
end

-- Maps Raw mV (~196->20W, ~217->50W, ~229->70W) to tenths of a Watt
local function raw_to_watts_x10(raw_val)
    if raw_val <= 182 then
        return 0
    end
    local watts_x10 = ((raw_val * 1515) - 276900) / 100
    if watts_x10 < 0 then
        return 0
    end
    return watts_x10
end

local WattMeter = {}
WattMeter.__index = WattMeter

function WattMeter.new(voltage, num_samples)
    local self = setmetatable({}, WattMeter)
    self.VOLTAGE = voltage or 128
    self.NUM_SAMPLES = num_samples or 600
    self.V_REF_MV = 3300
    self.buf = {}
    self.hist = {0, 0, 0, 0, 0}
    self.hist_idx = 1
    return self
end

-- 1. Reads raw AC Vrms in millivolts (mV) with 5-point sample spike rejection
function WattMeter:read_raw_vrms_mv()
    local read_adc = adc.read
    local buf = self.buf
    local n = self.NUM_SAMPLES

    for i = 1, n do
        buf[i] = read_adc(0)
    end

    -- 5-point sliding median across raw ADC samples
    local sum = 0
    local clean_count = n - 4
    for i = 3, n - 2 do
        local m = median5(buf[i - 2], buf[i - 1], buf[i], buf[i + 1], buf[i + 2])
        buf[i - 2] = m
        sum = sum + m
    end

    local dc_offset = sum / clean_count
    local sum_squares = 0

    for i = 1, clean_count do
        local ac_mv = ((buf[i] - dc_offset) * self.V_REF_MV) / 1024
        sum_squares = sum_squares + (ac_mv * ac_mv)
    end

    return isqrt(sum_squares / clean_count)
end

-- 2. Applies 5-reading rolling median filter
function WattMeter:read_watts()
    local raw_now = self:read_raw_vrms_mv()

    -- Instant drop to 0 when load is unplugged
    if raw_now <= 182 then
        self.hist[1], self.hist[2], self.hist[3], self.hist[4], self.hist[5] = 0, 0, 0, 0, 0
        return 0, 0, raw_now
    end

    -- Seed all 5 slots on turn-on from 0W for immediate response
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

function WattMeter:start_monitoring(interval_ms)
    local timer = tmr.create()
    timer:register(interval_ms or 500, tmr.ALARM_AUTO, function()
        local ma, watts_x10, raw_val = self:read_watts()
        print(string.format("Raw: %d | Current: %d.%03d A | Power: %d.%d W",
            raw_val,
            ma / 1000, ma % 1000,
            watts_x10 / 10, watts_x10 % 10))
    end)
    timer:start()
    return timer
end

return WattMeter
