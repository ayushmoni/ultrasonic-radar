// =====================================================================
//  AEGIS-X  ULTRASONIC RADAR  -  Arduino firmware v4
//  Board: Arduino Uno / Nano     Sensor: HC-SR04     Servo: SG90
//
//  WIRING
//    HC-SR04   VCC -> 5V    GND -> GND    Trig -> D10    Echo -> D11
//    Servo     red -> 5V    brown -> GND  orange (signal) -> D12
//    (optional PIR motion sensor: OUT -> D7, then set USE_PIR to 1)
//
//  Talks to radar_display (Processing) over USB at 115200 baud,
//  one message per line:
//
//    Arduino -> Mac
//      #AEGIS,4                            hello (sent at start-up)
//      angle,dist,dir,mode,pir,center,win  one reading (dist in cm, 0 = nothing)
//      #LOST                               lock lost, sweeping again
//
//    Mac -> Arduino
//      T<angle>,<dist>,<win>   lock on: jump to the target and track it
//      C<angle>,<dist>,<win>   correct the aim while tracking (no jump)
//      R                       release the lock, sweep again
//      P1 / P0                 pause / resume
//      S<delay ms>,<step deg>  sweep speed
//      W<min>,<max>            sweep sector in degrees
//      M<cm>                   maximum range (shorter range = faster scan)
//      ?                       send the hello line again
// =====================================================================
#include <Servo.h>

#define USE_PIR 0              // 1 = PIR motion sensor connected to D7

// ---------- pins ----------
const byte TRIG_PIN  = 10;
const byte ECHO_PIN  = 11;
const byte SERVO_PIN = 12;
const byte PIR_PIN   = 7;

// ---------- tuning ----------
const int   HARD_MIN    = 10;    // servo limits in degrees
const int   HARD_MAX    = 170;
const int   PING_GAP_MS = 10;    // pause between pings so old echoes die out
const int   AGREE_CM    = 4;     // two pings must agree this closely to count
const int   GATE_CM     = 15;    // tracking: only echoes this close to the target count
const int   LOST_PASSES = 6;     // empty tracking passes before giving up
const float TEMP_C      = 28.0;  // room temperature, sets the speed of sound

Servo servo;
float usPerCm = 58.0;            // echo time for 1 cm (there and back)

// ---------- sweep state ----------
int  sweepMin = 15, sweepMax = 165;
int  curA = 15, dir = 1, lastWritten = -1;
int  stepDelay = 12, stepDeg = 1;
int  maxCm = 200;
bool paused = false;

// ---------- tracking state ----------
int  mode = 0;                   // 0 = sweeping, 1 = tracking a locked target
int  center = 90, win = 12, targetDist = 0, lostPasses = 0;
long sumA = 0, sumD = 0;
int  hits = 0;
bool aimFromApp = false;         // the Mac sent a (predicted) aim during this pass

// ---------- serial input ----------
const byte CMD_MAX = 23;
char cmd[CMD_MAX + 1];
byte cmdLen = 0;

// ---------------------------------------------------------------------
//  Sensor
// ---------------------------------------------------------------------

// One ping. Returns distance in cm, or 0 for "nothing in range".
int readOnce() {
  // The HC-SR04 keeps ECHO high while it is still listening to the last
  // ping - wait for it (max 30 ms), otherwise the trigger is ignored.
  unsigned long t0 = millis();
  while (digitalRead(ECHO_PIN) == HIGH && millis() - t0 < 30) { }

  digitalWrite(TRIG_PIN, LOW);
  delayMicroseconds(2);
  digitalWrite(TRIG_PIN, HIGH);
  delayMicroseconds(10);
  digitalWrite(TRIG_PIN, LOW);

  unsigned long timeout = (unsigned long)(maxCm * usPerCm) + 1500UL;
  unsigned long us = pulseIn(ECHO_PIN, HIGH, timeout);
  if (us == 0) return 0;
  int cm = (int)(us / usPerCm + 0.5);
  if (cm < 3 || cm > maxCm) return 0;
  return cm;
}

// Anti-ghost reading: two pings must agree (a third one breaks a tie).
// Random echoes almost never repeat, so they are thrown away here.
int readDistance() {
  int a = readOnce();
  delay(PING_GAP_MS);
  int b = readOnce();
  if (a == 0 && b == 0) return 0;
  if (a > 0 && b > 0 && abs(a - b) <= AGREE_CM) return (a + b) / 2;

  delay(PING_GAP_MS);
  int c = readOnce();
  if (c > 0 && a > 0 && abs(c - a) <= AGREE_CM) return (a + c) / 2;
  if (c > 0 && b > 0 && abs(c - b) <= AGREE_CM) return (b + c) / 2;
  return 0;
}

// ---------------------------------------------------------------------
//  Servo
// ---------------------------------------------------------------------
void moveTo(int a) {
  int travel = (lastWritten < 0) ? 90 : abs(a - lastWritten);
  servo.write(a);
  lastWritten = a;
  if (travel > 3) delay(min(450, travel * 3));   // let the servo arrive before pinging
}

// ---------------------------------------------------------------------
//  Tracking
// ---------------------------------------------------------------------
void startTracking(int a, int d, int w, bool jump) {
  center = constrain(a, HARD_MIN, HARD_MAX);
  if (d > 0) targetDist = d;
  win = constrain(w, 6, 30);
  if (jump || mode != 1) {
    mode = 1;
    lostPasses = 0;
    sumA = 0;
    sumD = 0;
    hits = 0;
    aimFromApp = false;
  } else {
    aimFromApp = true;
  }
  if (jump) {
    curA = max(HARD_MIN, center - win);
    dir = 1;
    moveTo(curA);
  }
}

// Called every time the servo turns around inside the tracking window.
void endTrackPass() {
  if (hits >= 2) {
    if (!aimFromApp) {                      // aim at the middle of the echoes
      center = constrain((int)(sumA / hits), HARD_MIN, HARD_MAX);
      targetDist = (int)(sumD / hits);
    }
    lostPasses = 0;
  } else if (++lostPasses >= LOST_PASSES) {
    mode = 0;
    Serial.println(F("#LOST"));
  }
  sumA = 0;
  sumD = 0;
  hits = 0;
  aimFromApp = false;
}

// ---------------------------------------------------------------------
//  Commands from the Mac
// ---------------------------------------------------------------------

// Reads up to maxN integers from text like "120,45,12".
int parseInts(const char* s, int* out, int maxN) {
  int n = 0;
  while (*s && n < maxN) {
    while (*s && *s != '-' && (*s < '0' || *s > '9')) s++;
    if (!*s) break;
    out[n++] = atoi(s);
    if (*s == '-') s++;
    while (*s >= '0' && *s <= '9') s++;
  }
  return n;
}

void setSector(int a, int b) {
  if (a > b) { int t = a; a = b; b = t; }
  a = constrain(a, HARD_MIN, HARD_MAX - 10);
  b = constrain(b, a + 10, HARD_MAX);
  sweepMin = a;
  sweepMax = b;
}

void sayHello() {
  Serial.println(F("#AEGIS,4"));
}

void handleCommand(const char* c) {
  int v[3] = {0, 0, 0};
  int n = parseInts(c + 1, v, 3);
  switch (c[0]) {
    case 'T':
      if (n >= 1) startTracking(v[0], n >= 2 ? v[1] : 0, n >= 3 ? v[2] : 12, true);
      break;
    case 'C':
      if (n >= 1 && mode == 1) startTracking(v[0], n >= 2 ? v[1] : 0, n >= 3 ? v[2] : win, false);
      break;
    case 'R':
      mode = 0;
      break;
    case 'P':
      paused = (n >= 1) ? (v[0] != 0) : !paused;
      break;
    case 'S':
      if (n >= 1) stepDelay = constrain(v[0], 2, 120);
      if (n >= 2) stepDeg = constrain(v[1], 1, 5);
      break;
    case 'W':
      if (n >= 2) setSector(v[0], v[1]);
      break;
    case 'M':
      if (n >= 1) maxCm = constrain(v[0], 20, 400);
      break;
    case '?':
      sayHello();
      break;
  }
}

void readSerial() {
  while (Serial.available() > 0) {
    char ch = (char)Serial.read();
    if (ch == '\n' || ch == '\r') {
      if (cmdLen > 0) {
        cmd[cmdLen] = '\0';
        handleCommand(cmd);
        cmdLen = 0;
      }
    } else if (cmdLen < CMD_MAX) {
      cmd[cmdLen++] = ch;
    }
  }
}

void sendReading(int d) {
  int pir = 0;
#if USE_PIR
  pir = digitalRead(PIR_PIN);
#endif
  Serial.print(curA);   Serial.print(',');
  Serial.print(d);      Serial.print(',');
  Serial.print(dir);    Serial.print(',');
  Serial.print(mode);   Serial.print(',');
  Serial.print(pir);    Serial.print(',');
  Serial.print(center); Serial.print(',');
  Serial.println(win);
}

// ---------------------------------------------------------------------
void setup() {
  pinMode(TRIG_PIN, OUTPUT);
  pinMode(ECHO_PIN, INPUT);
#if USE_PIR
  pinMode(PIR_PIN, INPUT);
#endif
  digitalWrite(TRIG_PIN, LOW);
  Serial.begin(115200);
  usPerCm = 20000.0 / (331.3 + 0.606 * TEMP_C);   // 2 x 10000 / speed of sound in m/s
  servo.attach(SERVO_PIN);
  curA = sweepMin;
  moveTo(curA);
  sayHello();
}

void loop() {
  readSerial();
  if (paused) {
    delay(10);
    return;
  }

  int lo = sweepMin, hi = sweepMax;
  if (mode == 1) {
    lo = max(HARD_MIN, center - win);
    hi = min(HARD_MAX, center + win);
  }

  curA += dir * stepDeg;
  if (curA >= hi) {
    curA = hi;
    dir = -1;
    if (mode == 1) endTrackPass();
  } else if (curA <= lo) {
    curA = lo;
    dir = 1;
    if (mode == 1) endTrackPass();
  }

  moveTo(curA);
  delay(mode == 1 ? max(2, stepDelay / 2) : stepDelay);
  int d = readDistance();

  if (mode == 1 && d > 0 && (targetDist == 0 || abs(d - targetDist) <= GATE_CM)) {
    sumA += curA;
    sumD += d;
    hits++;
    targetDist = (targetDist == 0) ? d : (targetDist * 3 + d) / 4;
  }
  sendReading(d);
}
