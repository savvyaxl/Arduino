import time
from watts import WattMeter
from display import Display
import mqtt as MQTT
import json


SENSOR_NAME = "Power Meter"
value_json = SENSOR_NAME.lower().replace(" ", "_")
clean_name = SENSOR_NAME.replace(" ", "")
state_topic = f"homeassistant/sensor/{clean_name}/state"

mqtt = None
try:
    mqtt = MQTT.MQTTHandler(client_id = clean_name + "1")
except Exception as e:
    print(f"Error occurred: {e}")

meter = WattMeter(watt_pin=3, calibration_factor=9.11, voltage=127.0)

display = None
try:
    text = "Starting up..."
    display = Display(scl_pin=5, sda_pin=7, width=128, height=64)
    display.display_text(text.strip())
except Exception as e:
    print(f"Error occurred: {e} ")

counter = 0
try:
    mqtt.connect()
except Exception as e:
    print(f"Error occurred: {e}")

try:
    # mqtt.connect()
    # 1. Initialize the start time BEFORE the 'try:' block (e.g., around line 12)
    start_time = time.time()
    while True:
        amps, watts, v_rms = meter.read_watts()
        current_time = time.localtime()
        # Format as HH:MM:SS (e.g., 22:55:04)
        timestamp = "{:02d}:{:02d}:{:02d}".format(current_time[3], current_time[4], current_time[5])
        combined_payload = {}
        text = ""
        if amps is not None and watts is not None:
            combined_payload['amps'] = amps
            combined_payload['watts'] = watts
            text = f"Current: {amps:.3f} A\nPower: {watts:.1f} W"
            print(text)

        # 4. Try to update the display safely (isolated from the loop crash)
        if display is not None and text:
            try:
                display.display_text(text, x=0, y=0)
            except Exception as display_error:
                print(f"Hardware warning (Display crashed): {display_error}")
            
        # 5. Only publish to MQTT if we successfully collected sensor pairs
        if combined_payload and counter % 10 == 0 and mqtt is not None:
            try:
                mqtt.publish(state_topic, json.dumps(combined_payload))
            except Exception as mqtt_error:
                print(f"MQTT publish error: {mqtt_error}")
        counter += 1
        time.sleep(1.0)
except KeyboardInterrupt:
    pass
except Exception as e:
    print(f"Error occurred: {e}")

