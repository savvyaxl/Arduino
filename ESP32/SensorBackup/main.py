import json

from dallastemp import DallasTemp
from display import Display
import time
import mqtt as MQTT

mqtt = None
try:
    mqtt = MQTT.MQTTHandler()
except Exception as e:
    print(f"Error occurred: {e}")

# flowmeter = FlowMeter(flow_pin=3, calibration_factor=6.6)
dallastemp = DallasTemp(onewire_pin=3)
display = None
try:
    display = Display(scl_pin=5, sda_pin=7, width=128, height=64)
except Exception as e:
    print(f"Error occurred: {e}")
counter = 0
try:
    mqtt.connect()
    # 1. Initialize the start time BEFORE the 'try:' block (e.g., around line 12)
    start_time = time.time()
    while True:
        current_time = time.localtime()
        # Format as HH:MM:SS (e.g., 22:55:04)
        timestamp = "{:02d}:{:02d}:{:02d}".format(current_time[3], current_time[4], current_time[5])
        # 2. Inside your 'while True:' loop (e.g., under line 16), calculate elapsed time
        elapsed_seconds = time.time() - start_time
        print(f"Elapsed Time: {elapsed_seconds:.2f}s")


        # Now returns a dictionary: {"rom_address": temp_value, ...}
        temp_data = dallastemp.return_temp() 
        
        if temp_data:  # Check if the dictionary is not empty
            # Initialize a combined payload dictionary
            combined_payload = {}
            text = f"{timestamp}\n"
            
            # Loop through each individual sensor pair to print and build payload
            for rom, temp in temp_data.items():
                #print(f"ROM {rom} Temperature: {temp:.2f}°C")
                #display.display_text(f"{rom[-4:]}: {temp:.2f}°C") # Shows last 4 digits of ROM + temp
                text += f"{rom[-2:]} {temp:.1f}\n"
                # Add this sensor's temperature to the combined payload using the ROM as the key
                combined_payload[f"{rom[-4:]}"] = f"{temp:.1f}"
                
            print(text)
            # 4. Try to update the display safely (isolated from the loop crash)
            if display is not None and text:
                try:
                    display.display_text(text.strip())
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
