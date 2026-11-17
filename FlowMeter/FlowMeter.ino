/*
YF‐ S201 Water Flow Sensor
Water Flow Sensor output processed to read in litres/hour
Adaptation Courtesy: www.hobbytronics.co.uk

And a preassure sensore on A0
*/

volatile int interruptCount; // Measures flow sensor pulsesunsigned 

unsigned char flowsensor = 2; // Sensor Input GPIO
unsigned long lastMeasureTime = 0;
unsigned long lastReadTime = 0;
const float FLOW_FACTOR = 6.6; // Example: 6.6 L/min per pulse
float totalFlow = 0.0;
int advertiseCount = 0;
int advertiseCountMAX = 3600; //every hour
float totalPressure = 0.0;
int pressureCount = 0;
const float ZERO_OFFSET = 102.3;      // 0.5V on 5V 10-bit ADC (0.5 / 5.0 * 1023)
const float MCA_PER_COUNT = 0.14663;  // 120 mca / 818.4 counts (4.0V span)

void flow () { // Interrupt function
  interruptCount++;
}

float readFlowData() {
  unsigned long currentTime = millis();
  unsigned long elapsedTime = currentTime - lastReadTime;
//  //Q=L/MIN
  float Q = (1000 * (interruptCount / (float)elapsedTime)) / FLOW_FACTOR;
  float flowLitersPerSecond = 0;
  if (Q == Q ){
    flowLitersPerSecond = Q / 60 ;
  }
  totalFlow += flowLitersPerSecond; //this it the thing that i am really setting
  interruptCount = 0;
  lastReadTime = millis();
  return flowLitersPerSecond;
}

float readPressureData() {

  float pressureMca = (analogRead(A0) - ZERO_OFFSET) * MCA_PER_COUNT;

  if (pressureMca < 0.0) {
    pressureMca = 0.0;
  }

  return pressureMca;
}

int sec_counter = 0;
void reportTotalFlow() {
  String str = String("{ ");
  str += String(  "\"WaterFlowMain\" : ") + String(totalFlow);
  str += String(  ",\"WaterPressureMain\" : ") + String(totalPressure/sec_counter);
  str += String(" }");
  Serial.println(str);
  // Reset the total flow
  totalFlow = 0.0;
  totalPressure = 0;
}

void printConfig () {
  Serial.println("CONFIGdevice_class:volume_flow_rate,name:Water_Flow_Main,unit_of_measurement:L/min,value_template:{{value_json.WaterFlowMain}}");
  delay(100);
  Serial.println("CONFIGname:Water_Pressure_Main,unit_of_measurement:mca,value_template:{{value_json.WaterPressureMain|float|round(2)}}");
}

void setup() {
  pinMode(flowsensor, INPUT_PULLUP);
  Serial.begin(115200);
  Serial.println("Starting... yf-b5 Flow Meter");
  delay(20000);
  printConfig ();

  attachInterrupt(digitalPinToInterrupt(flowsensor), flow, RISING); // Setup Interrupt
  sei(); // Enable interrupts
  lastMeasureTime = millis();
  lastReadTime = millis();
}

void loop() {
  if ((millis() - lastMeasureTime) >= 1000) {
    float flow = readFlowData();
    totalPressure += readPressureData();
    sec_counter++;
    lastMeasureTime = millis(); // Update lastMeasureTime for every second
    // Check if one minute has passed and report the total flow
    if (sec_counter >= 60 ) {
      reportTotalFlow();
      sec_counter = 0;
    }
    advertiseCount++;
    if ( advertiseCount > advertiseCountMAX ){
      // send the config every advertiseCountMAX
      printConfig ();
      advertiseCount = 0;
    }
  }
}
