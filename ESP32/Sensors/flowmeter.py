import asyncio

from machine import Pin # type: ignore
import time


class FlowMeter:
    def __init__(self, flow_pin=5, calibration_factor=6.6):
        self.flow_pin = flow_pin
        self.calibration_factor = calibration_factor
        self.pulse_count = 0
        self.total_liters = 0.0
        self.last_check_time = time.ticks_ms()

        # Setup the flow sensor pin with internal pull-up resistor
        self.flow_sensor = Pin(self.flow_pin, Pin.IN, Pin.PULL_UP)
        self.flow_sensor.irq(trigger=Pin.IRQ_FALLING, handler=self.pulse_handler)

    def pulse_handler(self, pin):
        """Interrupt Service Routine (ISR) called on every pulse."""
        self.pulse_count += 1

    def calculate_flow(self):
        """Calculate flow rate and total volume."""
        current_time = time.ticks_ms()
        
        # Calculate values once every second (1000 milliseconds)
        if time.ticks_diff(current_time, self.last_check_time) >= 1000:
            current_pulses = self.pulse_count
            self.pulse_count = 0  # Reset pulse counter for next interval
            self.last_check_time = current_time
            
            # 1 Hz = 1 pulse per second
            frequency = current_pulses 
            
            # Calculate flow rate in Liters/Minute
            flow_rate = frequency / self.calibration_factor
            
            # Accumulate total volume over time
            liters_this_second = flow_rate / 60.0
            self.total_liters += liters_this_second
            
            return frequency, flow_rate, self.total_liters
        
        return None

# --- 3. Entry Point ---
if __name__ == "__main__":
    flowmeter = FlowMeter()
    try:
        while True:
            result = flowmeter.calculate_flow()
            if result:
                frequency, flow_rate, total_liters = result
                print("Pulse Frequency: {} Hz | Flow Rate: {:.2f} L/min | Total Volume: {:.2f} L".format(
                    frequency, flow_rate, total_liters
                ))
            time.sleep_ms(100)  # Sleep for 100 milliseconds to reduce CPU usage
    except KeyboardInterrupt:
        pass

# from flowmeter import FlowMeter
# from display import Display
# import time

# flowmeter = FlowMeter(flow_pin=5, calibration_factor=6.6)
# display = Display(scl_pin=7, sda_pin=9, width=128, height=64)
# try:
#     while True:
#         result = flowmeter.calculate_flow()
#         if result:
#             frequency, flow_rate, total_liters = result
#             print("Pulse Frequency: {} Hz | Flow Rate: {:.2f} L/min | Total Volume: {:.2f} L".format(
#                 frequency, flow_rate, total_liters
#             ))
#             display.display_text("{}Hz\n{:.2f}R\n{:.2f}L".format(
#                 frequency, flow_rate, total_liters
#             ), x=0, y=0)
#         time.sleep_ms(100)  # Sleep for 100 milliseconds to reduce CPU usage
# except KeyboardInterrupt:
#     pass
