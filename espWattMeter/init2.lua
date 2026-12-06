for k, v in pairs(u8g2) do
    if k:match("^font_") then
        print("u8g2." .. k)
    end
end
