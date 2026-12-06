import json

from dallastemp import DallasTemp
from display import Display
import time
import mqtt as MQTT

SENSOR_NAME = "Dallas Temp"
value_json = SENSOR_NAME.lower().replace(" ", "_")
clean_name = SENSOR_NAME.replace(" ", "")
state_topic = f"homeassistant/sensor/{clean_name}/state"

mqtt = None
try:
    mqtt = MQTT.MQTTHandler(client_id = clean_name + "1")
except Exception as e:
    print(f"Error occurred: {e}")

# flowmeter = FlowMeter(flow_pin=3, calibration_factor=6.6)
dallastemp = DallasTemp(onewire_pin=3)
display = None
try:
    text = "Starting up..."
    display = Display(scl_pin=5, sda_pin=7, width=128, height=64)
    display.display_text(text.strip())
except Exception as e:
    print(f"Error occurred: {e}")


try:
    mqtt.connect()
    if display is not None:
        try:
            display.display_text("MQTT Started")
            time.sleep(5)  # Display the error for 5 seconds
        except Exception as display_error:
            print(f"Hardware warning (Display crashed): {display_error}")
            # Optional: If your display driver has a re-init method, call it here:
            # display.init() 

except Exception as e:
    print(f"Error occurred: {e}")
    if display is not None:
        try:
            display.display_text(e.strip())
            time.sleep(5)  # Display the error for 5 seconds
        except Exception as display_error:
            print(f"Hardware warning (Display crashed): {display_error}")
            # Optional: If your display driver has a re-init method, call it here:
            # display.init() 



counter = 0
try:
    # 1. Initialize the start time BEFORE the 'try:' block (e.g., around line 12)
    start_time = time.time()
    configured_roms = set()  # Tracks which ROMs have been configured
    while True:
        current_time = time.localtime()
        # Format as HH:MM:SS (e.g., 22:55:04)
        timestamp = "{:02d}:{:02d}:{:02d}".format(current_time[3], current_time[4], current_time[5])


        # Now returns a dictionary: {"rom_address": temp_value, ...}
        temp_data = dallastemp.return_temp() 
        
        if temp_data:  # Check if the dictionary is not empty
            # Initialize a combined payload dictionary
            combined_payload = {}
            text = f"{timestamp}\n"
            
            # Loop through each individual sensor pair to print and build payload
            for rom, temp in temp_data.items():
                rom_id = rom[-4:] # Get your unique identifier 
                #print(f"ROM {rom} Temperature: {temp:.2f}°C")
                #display.display_text(f"{rom[-4:]}: {temp:.2f}°C") # Shows last 4 digits of ROM + temp
                text += f"{rom[-2:]}:   {temp:.1f}\n"
                # Add this sensor's temperature to the combined payload using the ROM as the key
                current_sensor = f"{value_json}_{rom_id}"
                combined_payload[current_sensor] = f"{temp:.3f}"

                if rom_id not in configured_roms and mqtt is not None:
                    try:
                        config_payload = {
                            "device_class": "temperature",
                            "name": f"{SENSOR_NAME} {rom_id}",
                            "unit_of_measurement": "°C",
                            "value_template": "{{value_json." + current_sensor + "|float|round(3)}}",
                            "unique_id": f"dallas_temp_{rom_id}",
                            "state_topic": state_topic,
                             "device": {
                                "identifiers": [clean_name],
                                "name": "Dallas Temp Sensors",
                                "model": "ESP32 S2 MINI with ds18x20"
                            }
                        }                        
                        mqtt.publish(f"homeassistant/sensor/{clean_name}/{clean_name}{rom_id}/config", json.dumps(config_payload))
                        # Add to the set so it never configures this specific ROM again
                        configured_roms.add(rom_id)   
                        if display is not None:
                            try:
                                display.display_text("config done for " + rom_id)
                                time.sleep(5)  # Display the error for 5 seconds
                            except Exception as display_error:
                                print(f"Hardware warning (Display crashed): {display_error}")
                                # Optional: If your display driver has a re-init method, call it here:
                                # display.init() 
                                    
                    except Exception as mqtt_error:
                        print(f"MQTT config publish error: {mqtt_error}")
                        if display is not None:
                            try:
                                display.display_text("mqtt error" + str(mqtt_error).strip())
                                time.sleep(5)  # Display the error for 5 seconds
                            except Exception as display_error:
                                print(f"Hardware warning (Display crashed): {display_error}")
                                # Optional: If your display driver has a re-init method, call it here:
                                # display.init() 
                            try:
                                mqtt.connect()
                                if display is not None:
                                    try:
                                        display.display_text("MQTT Started again")
                                        time.sleep(5)  # Display the error for 5 seconds
                                    except Exception as display_error:
                                        print(f"Hardware warning (Display crashed): {display_error}")
                            except Exception as e:
                                print(f"Error occurred: {e}")
                                if display is not None:
                                    try:
                                        display.display_text(str(e).strip())
                                        time.sleep(5)  # Display the error for 5 seconds
                                    except Exception as display_error:
                                        print(f"Hardware warning (Display crashed): {display_error}")
                                        # Optional: If your display driver has a re-init method, call it here:
                                        # display.init()

                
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
                    mqtt.publish(state_topic, json.dumps(combined_payload))
                    counter = 0  # Reset counter after successful publish
                except Exception as mqtt_error:
                    print(f"MQTT publish error: {mqtt_error}")
        counter += 1
        time.sleep(0.25)
except KeyboardInterrupt:
    pass
except Exception as e:
    print(f"Error occurred: {e}")
