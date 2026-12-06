from machine import ADC, Pin
import time

adc = ADC(Pin(3))
adc.atten(ADC.ATTN_11DB)

while True:
  samples = [adc.read_uv() / 1_000_000.0 for _ in range(500)]
  v_min = min(samples)
  v_max = max(samples)
  v_avg = sum(samples) / len(samples)
  print(
      f"Min: {v_min:.3f}V | Avg (Bias): {v_avg:.3f}V | Max: {v_max:.3f}V | Vpp:"
      f" {v_max - v_min:.3f}V"
  )
  time.sleep(1)
