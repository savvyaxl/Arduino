
from machine import Pin, SoftI2C # type: ignore
import onewire # type: ignore
import ds18x20 # type: ignore
from time import sleep, time, localtime


class DallasTemp:
    def __init__(self, onewire_pin=3):
        self.ow = onewire.OneWire(Pin(onewire_pin))  # Initialize OneWire on GPIO 5
        self.ds_sensor = ds18x20.DS18X20(self.ow)

        try:
            self.roms = self.ds_sensor.scan()

            if not self.roms:
                print("No sensors found. Check your wiring and pull-up resistor.")
                return

        except Exception as e:
            print(f"Error occurred while reading DS18X20 sensor: {e}")

        # Updated database mapping your sensor ROM to the corrected slope and intercept
        self.CALIBRATION_MAP = {
            "2894816b00000071": ( 1.0, -0.0),  #-0.125
            "2844bac9000000ef": ( 1.0, -0.0), #-0.0625
            "2845364800000064": ( 1.0, -0.0),  #-0.625
        }

    def return_temp(self):
        try:
            # Start temperature conversion across all sensors
            self.ds_sensor.convert_temp()

            # Yield control to the event loop during the 750ms conversion time
            sleep(0.75)
            temp_dict = {}
            # Read data from each discovered sensor
            for rom in self.roms:
                rom_address = ''.join(['{:02x}'.format(b) for b in rom])
                temp_c = self.ds_sensor.read_temp(rom)
                #print(f"ROM: {rom_address}")
                # Check if the address doesn't exist in your mapping dictionary
                if rom_address not in self.CALIBRATION_MAP:
                    print(f"ALERT: Unregistered sensor found! ROM: {rom_address}")

                # Grab calibration tuple or default to safe uncalibrated bypass (1.0, 0.0)
                multiplier, offset = self.CALIBRATION_MAP.get(rom_address, (1.0, 0.0))

                # Calculate real temperature: (reading * m) + c
                temp_dict[rom_address] = (temp_c * multiplier) + offset
            
            return temp_dict
    
    
        except Exception as e:
            print(f"Error occurred while reading DS18X20 sensor: {e}")

# --- 3. Entry Point ---
if __name__ == "__main__":
    dallastemp = DallasTemp()
    try:
        while True:
            current_time = localtime()
            # Format as HH:MM:SS (e.g., 22:55:04)
            timestamp = "{:02d}:{:02d}:{:02d}".format(current_time[3], current_time[4], current_time[5])
            temp_data = dallastemp.return_temp() 
            
            if temp_data:  # Check if the dictionary is not empty
                # Initialize a combined payload dictionary
                combined_payload = {}
                text = f"{timestamp}\n"
                
                # Loop through each individual sensor pair to print and build payload
                for rom, temp in temp_data.items():
                    #print(f"ROM {rom} Temperature: {temp:.2f}°C")
                    #display.display_text(f"{rom[-4:]}: {temp:.2f}°C") # Shows last 4 digits of ROM + temp
                    text += f"{rom[-2:]}:   {temp:.1f}\n"
                    # Add this sensor's temperature to the combined payload using the ROM as the key
                    combined_payload[f"{rom[-4:]}"] = f"{temp:.1f}"
                    
            print(text)
            sleep(0.25)  # Sleep for 250 milliseconds to compensate for the 750ms conversion time and reduce CPU usage
    except KeyboardInterrupt:
        pass

