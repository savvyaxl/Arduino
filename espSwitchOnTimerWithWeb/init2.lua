tmr.create():alarm(1000, tmr.ALARM_AUTO, function()
    local min_v, max_v, sum = 1024, 0, 0
    for i = 1, 200 do
        local r = adc.read(0)
        if r < min_v then min_v = r end
        if r > max_v then max_v = r end
        sum = sum + r
    end
    print(string.format("Raw Min: %d | Avg: %d | Max: %d | Diff: %d", min_v, sum/200, max_v, max_v - min_v))
end)
