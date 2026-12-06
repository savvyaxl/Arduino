from flowmeter import FlowMeter
from display import Display
import time
import mqtt as MQTT
import json

mqtt = None
# try:
#     mqtt = MQTT.MQTTHandler()
# except Exception as e:
#     print(f"Error occurred: {e}")

display = None
try:
    text = "Starting up..."
    display = Display(scl_pin=5, sda_pin=7, width=128, height=64)
    display.display_text(text.strip())
except Exception as e:
    print(f"Error occurred: {e}")

flowmeter = FlowMeter(flow_pin=3, calibration_factor=6.6)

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
        result = flowmeter.calculate_flow()
        current_time = time.localtime()
        # Format as HH:MM:SS (e.g., 22:55:04)
        timestamp = "{:02d}:{:02d}:{:02d}".format(current_time[3], current_time[4], current_time[5])
        combined_payload = {}
        text = ""
        if result:
            frequency, flow_rate, total_liters = result
            combined_payload['frequency'] = frequency
            combined_payload['flow_rate'] = flow_rate
            combined_payload['total_liters'] = total_liters
            print("Pulse Frequency: {} Hz | Flow Rate: {:.2f} L/min | Total Volume: {:.2f} L".format(
                frequency, flow_rate, total_liters
            ))
            text = "{}Hz\n{:.2f}R\n{:.2f}L".format(frequency, flow_rate, total_liters)

        print(text)
        # 4. Try to update the display safely (isolated from the loop crash)
        if display is not None and text:
            try:
                display.display_text(text, x=0, y=0)
            except Exception as display_error:
                print(f"Hardware warning (Display crashed): {display_error}")
                # Optional: If your display driver has a re-init method, call it here:
                # display.init() 
            
        # 5. Only publish to MQTT if we successfully collected sensor pairs
        if combined_payload and counter % 10 == 0 and mqtt is not None:
            try:
                mqtt.publish("test", json.dumps(combined_payload))
            except Exception as mqtt_error:
                print(f"MQTT publish error: {mqtt_error}")
        counter += 1
        time.sleep(0.25)
except KeyboardInterrupt:
    pass
except Exception as e:
    print(f"Error occurred: {e}")

