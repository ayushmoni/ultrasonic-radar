// =====================================================================
//  SIMULATION  -  a virtual Arduino running the same logic as
//  radar_arduino.ino, scanning a virtual room with a person walking
//  around, a box, a thin pole, a toy car and a wall. It produces the
//  exact same text lines as the real Arduino, so every feature can be
//  tried without hardware. Press D to switch it on/off.
// =====================================================================

class SimObject {
  String kind;
  float x, y, r, noise, missRate;      // cm; noise = +/- cm; missRate = chance an echo is lost
  float[] pts = null;                  // route waypoints x0,y0,x1,y1,...
  int target = 1;
  float speed = 0, pause = 0, wait = 0;

  SimObject(String kind, float x, float y, float r, float noise, float missRate) {
    this.kind = kind;
    this.x = x;
    this.y = y;
    this.r = r;
    this.noise = noise;
    this.missRate = missRate;
  }

  void route(float[] p, float speedCms, float pauseS) {
    pts = p;
    speed = speedCms;
    pause = pauseS;
    x = p[0];
    y = p[1];
    target = 1;
  }

  void update(float dt) {
    if (pts == null) return;
    if (wait > 0) {
      wait -= dt;
      return;
    }
    float tx = pts[target * 2], ty = pts[target * 2 + 1];
    float dx = tx - x, dy = ty - y, d = sqrt(dx * dx + dy * dy);
    float stepLen = speed * dt;
    if (d <= stepLen) {
      x = tx;
      y = ty;
      target = (target + 1) % (pts.length / 2);
      wait = pause;
    } else {
      x += dx / d * stepLen;
      y += dy / d * stepLen;
    }
  }
}

class SimWall {
  float x1, y1, x2, y2, noise;
  SimWall(float x1, float y1, float x2, float y2, float noise) {
    this.x1 = x1;
    this.y1 = y1;
    this.x2 = x2;
    this.y2 = y2;
    this.noise = noise;
  }
}

class SimFirmware {
  // ---- same variables as the firmware ----
  final int HARD_MIN = 10, HARD_MAX = 170, AGREE_CM = 4, GATE_CM = 15, LOST_PASSES = 6;
  int sweepMin, sweepMax, curA, dir, stepDelay, stepDeg, maxCm;
  boolean paused;
  int mode, center, win, targetDist, lostPasses, hits;
  long sumA, sumD;
  boolean aimFromApp;

  // ---- simulation plumbing ----
  ArrayList<SimObject> objs = new ArrayList<SimObject>();
  ArrayList<SimWall> walls = new ArrayList<SimWall>();
  ArrayList<String> inbox = new ArrayList<String>();   // commands waiting for the next loop()
  float debt = 0, cost = 0;
  int lastRun = -1;
  final float BEAM_HALF = 7.5;          // half of the simulated sensor's beam width

  SimFirmware() {
    reset();
  }

  void reset() {
    sweepMin = 15;
    sweepMax = 165;
    curA = 15;
    dir = 1;
    stepDelay = 12;
    stepDeg = 1;
    maxCm = 200;
    paused = false;
    mode = 0;
    center = 90;
    win = 12;
    targetDist = 0;
    lostPasses = 0;
    hits = 0;
    sumA = 0;
    sumD = 0;
    aimFromApp = false;
    inbox.clear();
    debt = 0;
    lastRun = -1;
    buildScene();
  }

  void buildScene() {
    objs.clear();
    walls.clear();
    // a person walking slowly across the room (soft target: noisy, sometimes no echo)
    SimObject person = new SimObject("person", -5, 35, 18, 2.5, 0.18);
    person.route(new float[] {-5, 35, 25, 45}, 6, 3);
    objs.add(person);
    objs.add(new SimObject("box", -50, 45, 13, 0.7, 0.03));     // cardboard box
    objs.add(new SimObject("pole", -25, 80, 2.5, 0.6, 0.12));   // thin pole (the person walks in front of it)
    SimObject car = new SimObject("car", -45, 20, 6, 1.0, 0.08);// toy car driving back and forth
    car.route(new float[] {-45, 20, -10, 20}, 8, 3);
    objs.add(car);
    walls.add(new SimWall(20, 88, 88, 14, 1.0));               // wall on the right
  }

  void command(String c) {
    inbox.add(c);
  }

  // Called every frame: runs as many firmware loop() steps as real time allows.
  void run() {
    int now = millis();
    if (lastRun < 0) {
      lastRun = now;
      emit("#AEGIS,4");
      return;
    }
    float dt = min(250, now - lastRun);
    lastRun = now;
    for (SimObject o : objs) o.update(dt / 1000.0);
    debt += dt;
    int guard = 0;
    while (debt > 0 && guard++ < 30) debt -= loopOnce();
    if (debt > 0) debt = 0;
  }

  // ---------- firmware loop(), returns the time it took in ms ----------
  float loopOnce() {
    cost = 0;
    ArrayList<String> todo = new ArrayList<String>(inbox);   // like readSerial()
    inbox.clear();
    for (String c : todo) handleCommand(c);
    if (paused) return 10;

    int lo = sweepMin, hi = sweepMax;
    if (mode == 1) {
      lo = max(HARD_MIN, center - win);
      hi = min(HARD_MAX, center + win);
    }
    int prev = curA;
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
    int travel = abs(curA - prev);
    if (travel > 3) cost += min(450, travel * 3);
    cost += (mode == 1) ? max(2, stepDelay / 2) : stepDelay;
    int d = readDistance(curA);
    if (random(1) < 0.006) d = (int) random(10, maxCm);      // rare echo that repeats (multipath)

    if (mode == 1 && d > 0 && (targetDist == 0 || abs(d - targetDist) <= GATE_CM)) {
      sumA += curA;
      sumD += d;
      hits++;
      targetDist = (targetDist == 0) ? d : (targetDist * 3 + d) / 4;
    }
    emit(curA + "," + d + "," + dir + "," + mode + ",0," + center + "," + win);
    return cost;
  }

  void handleCommand(String c) {
    if (c.length() == 0) return;
    char k = c.charAt(0);
    int[] v = parseNums(c.substring(1));
    int n = v.length;
    if (k == 'T' && n >= 1) startTracking(v[0], n >= 2 ? v[1] : 0, n >= 3 ? v[2] : 12, true);
    else if (k == 'C' && n >= 1 && mode == 1) startTracking(v[0], n >= 2 ? v[1] : 0, n >= 3 ? v[2] : win, false);
    else if (k == 'R') mode = 0;
    else if (k == 'P') paused = n >= 1 ? v[0] != 0 : !paused;
    else if (k == 'S') {
      if (n >= 1) stepDelay = constrain(v[0], 2, 120);
      if (n >= 2) stepDeg = constrain(v[1], 1, 5);
    } else if (k == 'W' && n >= 2) {
      int a = min(v[0], v[1]), b = max(v[0], v[1]);
      a = constrain(a, HARD_MIN, HARD_MAX - 10);
      b = constrain(b, a + 10, HARD_MAX);
      sweepMin = a;
      sweepMax = b;
    } else if (k == 'M' && n >= 1) maxCm = constrain(v[0], 20, 400);
    else if (k == '?') emit("#AEGIS,4");
  }

  int[] parseNums(String s) {
    String[] parts = splitTokens(s, ",");
    int[] out = new int[parts.length];
    for (int i = 0; i < parts.length; i++) out[i] = int(trim(parts[i]));
    return out;
  }

  void startTracking(int a, int d, int w, boolean jump) {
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
      int prev = curA;
      curA = max(HARD_MIN, center - win);
      dir = 1;
      cost += min(450, abs(curA - prev) * 3);
    }
  }

  void endTrackPass() {
    if (hits >= 2) {
      if (!aimFromApp) {
        center = constrain((int) (sumA / hits), HARD_MIN, HARD_MAX);
        targetDist = (int) (sumD / hits);
      }
      lostPasses = 0;
    } else if (++lostPasses >= LOST_PASSES) {
      mode = 0;
      emit("#LOST");
    }
    sumA = 0;
    sumD = 0;
    hits = 0;
    aimFromApp = false;
  }

  // ---------- the sensor ----------
  int readDistance(float a) {
    int p1 = ping(a);
    cost += 10;
    int p2 = ping(a);
    if (p1 == 0 && p2 == 0) return 0;
    if (p1 > 0 && p2 > 0 && abs(p1 - p2) <= AGREE_CM) return (p1 + p2) / 2;
    cost += 10;
    int p3 = ping(a);
    if (p3 > 0 && p1 > 0 && abs(p3 - p1) <= AGREE_CM) return (p1 + p3) / 2;
    if (p3 > 0 && p2 > 0 && abs(p3 - p2) <= AGREE_CM) return (p2 + p3) / 2;
    return 0;
  }

  int ping(float a) {
    int result;
    if (random(1) < 0.03) {
      result = (int) random(5, maxCm);                          // random ghost echo
    } else {
      float best = 99999;
      for (SimObject o : objs) {
        float d = sqrt(o.x * o.x + o.y * o.y);
        if (d < 1) continue;
        float oa = degrees(atan2(o.y, o.x));
        float half = BEAM_HALF + degrees(asin(min(1, o.r / d)));
        if (abs(oa - a) <= half && random(1) >= o.missRate) {
          float dd = d - o.r + random(-o.noise, o.noise);
          if (dd < best) best = dd;
        }
      }
      for (SimWall w : walls) {
        for (int k = -1; k <= 1; k++) {
          float dd = rayHit(a + k * 3.5, w);
          if (dd > 0) {
            dd += random(-w.noise, w.noise);
            if (dd < best) best = dd;
          }
        }
      }
      result = (best < 3 || best > maxCm) ? 0 : round(best);
    }
    cost += (result > 0 ? result : maxCm) * 0.058 + 0.5;
    return result;
  }

  // distance along a ray from the sensor to a wall segment, or -1
  float rayHit(float a, SimWall w) {
    float dx = cos(radians(a)), dy = sin(radians(a));
    float ex = w.x2 - w.x1, ey = w.y2 - w.y1;
    float den = dx * ey - dy * ex;
    if (abs(den) < 0.000001) return -1;
    float t = (w.x1 * ey - w.y1 * ex) / den;
    float u = (w.x1 * dy - w.y1 * dx) / den;
    if (t <= 0 || u < 0 || u > 1) return -1;
    return t;
  }

  void emit(String line) {
    handleLine(line);
  }
}
