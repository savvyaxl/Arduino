import time
from machine import Pin

led = Pin(15, Pin.OUT)

while True:
    led.value(not led.value()) # Switch between 0 and 1
    time.sleep(0.5)
