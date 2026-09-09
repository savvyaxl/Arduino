import json

from dallastemp import DallasTemp
from display import Display
import time
import mqtt as MQTT
mqtt = MQTT.MQTTHandler()

# flowmeter = FlowMeter(flow_pin=3, calibration_factor=6.6)
dallastemp = DallasTemp(onewire_pin=3)
display = Display(scl_pin=5, sda_pin=7, width=128, height=64)
counter = 0
try:
    mqtt.connect()
    # 1. Initialize the start time BEFORE the 'try:' block (e.g., around line 12)
    start_time = time.time()
    while True:

        # 2. Inside your 'while True:' loop (e.g., under line 16), calculate elapsed time
        elapsed_seconds = time.time() - start_time
        print(f"Elapsed Time: {elapsed_seconds:.2f}s")
        temp = dallastemp.return_temp()
        if temp is not None:
            print(f"Temperature: {temp:.2f}°C")
            display.display_text("{:.2f}C".format(temp))
            config_payload = {
                "temperature": "{:.2f}".format(temp)
            }
            if counter % 10 == 0:  # Publish every 10th reading (every second if readings are every 250ms)
                mqtt.publish("test", json.dumps(config_payload))
        counter += 1
        time.sleep(0.25)  # Sleep for 250 milliseconds to reduce CPU usage
except KeyboardInterrupt:
    pass

