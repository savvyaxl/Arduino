
from machine import Pin, SoftI2C # type: ignore
import ssd1306
from time import sleep
from writer import Writer
import courier20

class Display:
    def __init__(self, scl_pin=7, sda_pin=9, width=128, height=64):
        self.scl_pin = scl_pin
        self.sda_pin = sda_pin
        self.width = width
        self.height = height

        # 1. Force internal pull-up resistors and lock speed to 100kHz standard mode
        self.i2c = SoftI2C(
            scl=Pin(self.scl_pin, Pin.PULL_UP), 
            sda=Pin(self.sda_pin, Pin.PULL_UP),
            freq=100000
        )

        # Test scanning for the display address (should print [60] or [0x3C])
        print("I2C Scan:", self.i2c.scan())

        # Create the display object (default I2C address is 0x3C)
        self.oled = ssd1306.SSD1306_I2C(self.width, self.height, self.i2c)
        self.writer = Writer(self.oled, courier20)

    def display_text(self, text, x=0, y=0):
        """Display text on the OLED screen."""
        self.oled.fill(0)  # Clear the display
        Writer.set_textpos(self.oled, x, y)
        self.writer.printstring(text)
        self.oled.show()

