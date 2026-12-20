# espWattMeter - NodeMCU ESP8266 Wattmeter

## Project Overview

**Purpose:**  
The `espWattMeter` is a Lua-based IoT device running on a **NodeMCU (ESP8266)** microcontroller. It measures real-time electrical power consumption using an external energy sensor ADC, displays readings on an OLED screen (optional), and publishes data to an MQTT broker for integration with **Home Assistant** via the Home Assistant Discovery mechanism.

**Main Technologies:**
- **Platform:** NodeMCU ESP8266 running Lua over AT commands (`/mod luat`)
- **Build System:** Custom `nodemcu-release` build with 12 core modules (`adc`, `file`, `gpio`, `i2c`, `mqtt`, `net`, `node`, `sjson`, `tmr`, `u8g2`, `uart`, `wifi`)
- **Architecture:** Main application in `main.lua`, powered by wattmeter measurement and HA discovery libraries
- **Data Flow:** ADC samples → 5-point median filter → power calculation (W, A) → MQTT publish → Home Assistant integration

---

## Building and Running

### Flash the Firmware

The firmware is written to **`main.lua`**. To flash it to your NodeMCU:

```lua
-- Using Lua AT command on serial terminal
/mod luat main.lua
```

Or using Esptool / Arduino IDE via a compiled `.bin` (if created):
- The project ships with `nodemcu-release-12-modules-integer.bin`
- Use the Arduino IDE or esptool.py to flash this binary

### Prerequisites

- **Hardware:** NodeMCU ESP8266 board
- **WiFi:** Connected to a network configured in `credentials.lua` (see below)
- **MQTT Broker:** Accessible at host/port defined in credentials
- **Optional OLED Display:** SSD1306 128x64 I2C display connected to GPIO4 (SDA) & GPIO5 (SCL)
  - If no display is wired, `main.lua` will run headless without the OLED driver

### Configuration

Edit `credentials.lua` to match your setup:

```lua
credentials = {
    ["YOUR_SSID"] = {
        SSID     = "YOUR_SSID",
        PASSWORD = "YOUR_PASSWORD",
        MQTTHOST = "YOUR_MQTT_HOST",      -- e.g. MQTT broker IP or domain
        MQTTPORT = 1883,                  -- Or 8883 for TLS
        MQTTUSER = "user",
        MQTTPASS = "pass"
    },
}
```

---

## Architecture

### File Structure

| File | Purpose |
|------|---------|
| `main.lua` | Main application: MQTT client, OLED display initialization, periodic measurement & publish loop (2s interval) |
| `wattmeter.lua` | Power measurement library with **streaming 5-point median filter** to reduce ADC noise; implements raw-to-watts conversion |
| `ha_discovery.lua` | Home Assistant Device Discovery publisher using `sjson`; publishes MQTT discovery payloads for Power, Current, and Raw sensors |
| `init.lua` | WiFi station initialization, network scan, reconnection logic, credential loading from flash |
| `credentials.lua` | Hard-coded credentials (SSID/password) for different networks; can be expanded to a file-based config if desired |

### Data Flow Diagram

```
┌──────────────┐     ┌─────────────────┐     ┌─────────────┐
│  ADC Sensor  │────▶│ WattMeter.new() │────▶│ raw_to_watts│
│ (GPIO0, VCC) │     │ read_raw_vrms() │     │   function  │
└──────────────┘     │ read_watts()    │     └───────┬──────┘
                     └─────────────────┘              │
                          ┌─────────────────┐         │
                          │ homeassistant/   │         │
                          │ sensor/<mac>/state│       ▼
                          └────────▶ MQTT Publish◀────┘
                                  ┌─────────────────┐
                                  │ Home Assistant  │
                                  │ Discovery Pub.  │
                                  └─────────────────┘
```

### Key Components

#### WattMeter (`wattmeter.lua`)
- Uses **sliding window median filter** (5 samples) to smooth ADC jitter
- Variance-based RMS calculation (no sample storage overhead): `(var * Vref²) / (2^10)²`
- 5-point rolling median for power smoothing
- Raw minimum threshold: `RAW_MIN = 18` (below → report 0W)

#### Home Assistant Discovery (`ha_discovery.lua`)
- Defines 3 sensors: `power`, `current`, `raw`
- Uses `sjson.encode()` to build compact JSON payloads
- Required MQTT QoS 1 with **retain=1** for reliable state persistence after reboot
- Unique IDs per sensor using `<mac>_<key>`

---

## Development Conventions

### Code Style
- Lua standard formatting (no special conventions documented)
- All modules are single-file `.lua` files
- Functions prefix internal methods (`WattMeter:read_watts()`)
- Print statements used for debug logging (`DEBUG = 1` in `main.lua`)

### Testing / Verification
No formal test suite exists. Manual verification:
- Terminal output from NodeMCU (`/mod t` or serial console)
- MQTT client to confirm discovery payloads appear on broker
- Home Assistant to confirm entity visibility

---

## Usage Scenarios

1. **Continuous Power Monitoring:** The device measures and publishes power consumption every 2 seconds via MQTT for real-time visualization in Home Assistant dashboards.
2. **Headless Operation:** If the OLED wiring is missing, the ESP8266 continues measuring and publishing without a display, suitable for low-power deployments.
3. **Multi-SSID Support:** Configured credentials support switching between different WiFi networks with separate MQTT broker settings.
4. **Reconnection Logic:** Automatic MQTT reconnection with 10-second backoff; Wi-Fi events are wiped on disconnection to prevent event loops.

---

## Troubleshooting

| Symptom | Likely Cause | Fix |
|---------|--------------|-----|
| "OLED not detected, running headless" | Display not wired or I2C address mismatch | Wire OLED correctly or disable display |
| WiFi reconnects then drops immediately | Network scan issue or config wrong | Verify SSID/password in `credentials.lua` |
| MQTT publish fails silently | Broker unreachable / auth error | Check broker credentials & network access |
| Home Assistant sensors missing | Discovery payload not published | Ensure MQTT retained message received by HA |

---

## Known Issues

- The project currently has **60 seconds of publish delay** before first discovery (30 cycles × 2s) after connection.
- No OTA update capability is implemented.
- Credentials are hardcoded in `credentials.lua` (could be replaced with file-based config for advanced use cases).

---

## License

Project source code and configuration files are provided as-is without explicit license terms. Consult `nodemcu_release` project documentation for module licensing.
