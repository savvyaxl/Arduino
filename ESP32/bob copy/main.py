
import uasyncio as asyncio # type: ignore
from SmartHomeManager import SmartHomeManager


manager = SmartHomeManager()
try:
    asyncio.run(manager.run(device_name="ESP32 Smart Tomato Hub"))
except KeyboardInterrupt:
    pass