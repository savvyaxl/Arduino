import time
import network
from machine import Pin
from wifi_as import WiFiHandler

# 1. Initialize the LED on GPIO 15
led = Pin(15, Pin.OUT)
led.value(1)
WiFiHandler("esp32-alarm")
led.value(0)


