import array
import math
from machine import ADC, Pin
import time


class WattMeter:

  def __init__(
      self,
      watt_pin=1,
      calibration_factor=0.556,
      voltage=127.0,
      noise_floor_a=0.02,
  ):
    self.CALIBRATION_FACTOR = calibration_factor
    self.VOLTAGE = voltage
    self.NOISE_FLOOR = noise_floor_a
    self.adc = ADC(Pin(watt_pin))
    self.adc.atten(ADC.ATTN_11DB)
    # Pre-allocate buffer for 1000 samples (~10-15 cycles at 60Hz)
    self.num_samples = 1000
    self.buf = array.array("H", [0] * self.num_samples)

  def read_rms_current(self):
    adc_read = self.adc.read_u16
    buf = self.buf
    n = self.num_samples

    # 1. Fast, tight sampling loop without memory allocation
    for i in range(n):
      buf[i] = adc_read()

    # 2. Calculate DC offset in raw ADC units
    dc_offset = sum(buf) / n

    # 3. Calculate RMS in raw units first
    sum_squares = 0.0
    for val in buf:
      diff = val - dc_offset
      sum_squares += diff * diff

    raw_rms = math.sqrt(sum_squares / n)

    # Convert raw 16-bit ADC value to Volts (approx 3.1V max at 11dB on ESP32-S3/C3, ~3.3V on classic ESP32)
    v_rms = (raw_rms / 65535.0) * 3.1
    i_rms = v_rms * self.CALIBRATION_FACTOR

    # 4. Subtract noise floor in quadrature for better low-end linearity
    if i_rms <= self.NOISE_FLOOR:
      return 0.0
    i_rms = math.sqrt(i_rms**2 - self.NOISE_FLOOR**2)

    return i_rms

  def read_watts(self):
    amps = self.read_rms_current()
    watts = amps * self.VOLTAGE
    return amps, watts

  def start_monitoring(self):
    while True:
      amps, watts = self.read_watts()
      print(f"Current: {amps:.3f} A | Power: {watts:.1f} W")
      time.sleep(1)
