// =====================================================================
//  TRACKER  -  turns raw echoes into tracked targets
//
//  1. PLOTS   echoes on neighbouring angles at a similar distance are
//             grouped into one "plot". A plot needs 2+ echoes, so a
//             single random echo (a ghost) is thrown away.
//  2. TRACKS  each plot is matched to an existing track (or starts a
//             new one). An alpha-beta filter smooths the position and
//             estimates speed + direction.
//  3. CLASSES each track gets a best-guess class from its size,
//             movement and echo texture:
//             HUMAN / WALL / SMALL / MOVER / OBJECT
// =====================================================================

// ---------- tuning ----------
final int   MIN_PLOT_HITS = 2;      // echoes needed for a real object
final float PLOT_JOIN_CM  = 9;      // neighbouring echoes closer than this belong together
final int   PLOT_MAX_GAP  = 1;      // allow 1 missing echo inside an object
final float BEAM_DEG      = 15;     // HC-SR04 beam width, removed when estimating size
final float GATE_CM       = 20;     // how far a plot may be from a track to belong to it
final float MOVING_CMS    = 3.5;    // faster than this = moving

class Plot {
  float ang, dist, span, width, sdev, x, y, minA, maxA;
  int hits, t;
  boolean truncated;
}

class Blip {
  float a, d;
  int t, trackId;
  Blip(float a, float d, int trackId) {
    this.a = a;
    this.d = d;
    this.trackId = trackId;
    t = millis();
  }
}

class Track {
  int id, born, lastUpdate, lastPass = -1, missPass = -1;
  int plots = 0, hits = 0, misses = 0;
  float x, y, vx = 0, vy = 0;                  // cm and cm/s (x = right, y = forward)
  float widthCm = -1, sdev = 0, jitter = 0, humanP = 0, threat = 0, spanDeg = 0, lastDist = -1;
  float lastMinA = 0, lastMaxA = 0, minWidth = -1;     // minWidth: "at least this wide" (edge of scan)
  boolean occluded = false, lastTruncated = false;    // hidden behind something nearer / last view cut off
  float[] wHist = new float[5], lbHist = new float[5];  // recent sizes: full views / cut-off views
  int wN = 0, wHead = 0, lbN = 0, lbHead = 0;
  String cls = "NEW";
  boolean ignored = false, announced = false;
  ArrayList<float[]> trail = new ArrayList<float[]>();

  Track(Plot p) {
    id = nextTrackId++;
    born = p.t;
    x = p.x;
    y = p.y;
    lastUpdate = p.t;
    absorb(p);
  }

  void update(Plot p) {
    float dt = (p.t - lastUpdate) / 1000.0;
    // speed is only measured between two similar, complete views of the object;
    // otherwise a partly hidden object would seem to jump
    boolean comparable = !p.truncated && !lastTruncated && p.span > 0.7 * spanDeg && p.span < 1.43 * spanDeg;
    if (dt < 0.35) {                           // same pass: one object seen in two pieces
      x = (x + p.x) / 2;
      y = (y + p.y) / 2;
    } else if (!comparable && plots >= 2) {
      x = lerp(x, p.x, 0.5);
      y = lerp(y, p.y, 0.5);
      vx *= 0.8;
      vy *= 0.8;
      lastUpdate = p.t;
    } else {
      float pdt = min(dt, 4);                       // never extrapolate further than 4 s
      float px = x + vx * pdt, py = y + vy * pdt;   // where we expected it
      float rx = p.x - px, ry = p.y - py;           // how far off we were
      float a = plots < 2 ? 0.8 : 0.55;
      float b = plots < 2 ? 0.6 : (plots < 4 ? 0.4 : 0.25);
      x = px + a * rx;
      y = py + a * ry;
      vx += b * rx / max(dt, 0.5);
      vy += b * ry / max(dt, 0.5);
      if (sqrt(rx * rx + ry * ry) < 2.5) {          // it is where we expected: calm the speed
        vx *= 0.7;
        vy *= 0.7;
      }
      float sp = speed();
      if (sp > 150) {
        vx *= 150 / sp;
        vy *= 150 / sp;
      }
      if (lastDist >= 0) jitter = lerp(jitter, abs(p.dist - lastDist), 0.5);
      lastUpdate = p.t;
    }
    y = max(y, 1);                              // it can't be behind the sensor
    absorb(p);
  }

  void absorb(Plot p) {
    plots++;
    hits += p.hits;
    misses = 0;
    lastPass = passId;
    lastDist = p.dist;
    spanDeg = p.span;
    lastMinA = p.minA;
    lastMaxA = p.maxA;
    occluded = false;
    lastTruncated = p.truncated;
    boolean frozen = hwMode == 1 && id == lockedId && plots > 3;    // keep the class stable while locked
    if (!frozen) {
      // size = median of the last 5 views (robust to a view merged with a neighbour or half hidden)
      if (p.truncated) {
        lbHist[lbHead] = p.width;
        lbHead = (lbHead + 1) % 5;
        lbN = min(5, lbN + 1);
        minWidth = median(lbHist, lbN);
      } else {
        wHist[wHead] = p.width;
        wHead = (wHead + 1) % 5;
        wN = min(5, wN + 1);
        widthCm = median(wHist, wN);
      }
      sdev = plots == 1 ? p.sdev : lerp(sdev, p.sdev, 0.5);
    }
    if (trail.isEmpty() || p.t - (int) trail.get(trail.size() - 1)[2] > 200) {
      trail.add(new float[] {x, y, p.t});
      if (trail.size() > 30) trail.remove(0);
    }
  }

  float range()    { return sqrt(x * x + y * y); }
  float angle()    { return degrees(atan2(y, x)); }
  float speed()    { return sqrt(vx * vx + vy * vy); }
  float heading()  { return (degrees(atan2(vy, vx)) + 360) % 360; }
  float approach() { return -(x * vx + y * vy) / max(1, range()); }       // + = coming closer
  float angRate()  { return degrees((x * vy - y * vx) / max(1, x * x + y * y)); }
  boolean solid()  { return plots >= 2 || hits >= 5; }
  boolean moving() { return plots >= 3 && speed() > MOVING_CMS; }
  float sizeAtLeast() { return max(widthCm, minWidth); }
  float age()      { return (millis() - lastUpdate) / 1000.0; }
  float predX(float s) { return x + vx * s; }
  float predY(float s) { return y + vy * s; }
}

float median(float[] a, int n) {
  float[] b = java.util.Arrays.copyOf(a, n);
  java.util.Arrays.sort(b);
  return b[(n - 1) / 2];          // lower median: one odd view can't decide
}

ArrayList<Track> tracks = new ArrayList<Track>();
ArrayList<Blip> blips = new ArrayList<Blip>();
ArrayList<float[]> openPlot = new ArrayList<float[]>();     // echoes of the object under the beam
HashMap<Integer, Track> trackById = new HashMap<Integer, Track>();
int openDir = 0, plotGap = 0, nextTrackId = 1, passId = 0;
float[] pending = null;     // an echo that didn't fit the open plot: a ghost, or the start of a new object
int noiseRejected = 0, plotsTotal = 0;
float[] memDist = new float[181];
int[] memTime = new int[181];

// One reading from the Arduino.
void processReading(int a, int d, int dir, int mode, int pir, int center, int win) {
  a = constrain(a, 0, 180);
  int now = millis();
  if (dir != beamDir) {                        // the servo turned around: a new pass
    closePlot();
    dropPending();
    passId++;
    if (passStart > 0) {
      int m = hwMode == 1 ? 1 : 0;
      float pt = now - passStart;
      passTimeMs[m] = passTimeMs[m] <= 0 ? pt : lerp(passTimeMs[m], pt, 0.3);
    }
    passStart = now;
    passStartAngle = a;
  }
  beamAngle = a;
  beamDir = dir;
  lastEcho = d;
  if (hwMode == 1 && mode == 0 && lockedId != 0) onHardwareLost();
  hwMode = mode;
  hwCenter = center;
  hwWin = win;
  pirActive = pir == 1;
  readingsTotal++;
  rateCount++;

  boolean hit = d >= 3 && d <= maxRange;
  memDist[a] = hit ? d : 0;
  memTime[a] = now;
  feedPlot(a, d, hit, dir);
  checkMisses(a, dir);
  if (logWriter != null) logWriter.println(now + ",R," + a + "," + d + "," + mode);
}

int stepDegNow() {
  return fwVersion >= 4 ? SPEED_STEP[speedLevel] : 1;
}

void feedPlot(float a, int d, boolean hit, int dir) {
  if (!openPlot.isEmpty() && dir != openDir) closePlot();
  if (!hit) {
    if (!openPlot.isEmpty()) {
      if (++plotGap > PLOT_MAX_GAP) closePlot();
    } else {
      dropPending();
    }
    return;
  }
  float[] h = new float[] {a, d, millis()};
  if (openPlot.isEmpty()) {
    if (pending != null && fits(pending, h)) openPlot.add(pending);   // 2 in a row: an object starts
    else dropPending();
    pending = null;
    openPlot.add(h);
    openDir = dir;
    plotGap = 0;
    return;
  }
  if (fits(openPlot.get(openPlot.size() - 1), h)) {
    dropPending();                          // the odd echo in between was a ghost
    openPlot.add(h);
    plotGap = 0;
    return;
  }
  // this echo doesn't belong to the object under the beam
  if (pending != null && fits(pending, h)) {          // ...but it matches the previous odd one:
    float[] p0 = pending;                             // a new object begins here
    pending = null;
    closePlot();
    openPlot.add(p0);
    openPlot.add(h);
    openDir = dir;
    plotGap = 0;
    return;
  }
  dropPending();
  pending = h;
  if (++plotGap > PLOT_MAX_GAP) {
    float[] p0 = pending;
    pending = null;
    closePlot();
    pending = p0;                           // may still be the first echo of a new object
  }
}

boolean fits(float[] p, float[] q) {
  return abs(q[1] - p[1]) <= PLOT_JOIN_CM && abs(q[0] - p[0]) <= 3 + 3 * stepDegNow();
}

void dropPending() {
  if (pending != null) {
    noiseRejected++;
    pending = null;
  }
}

void closePlot() {
  int n = openPlot.size();
  if (n == 0) {
    plotGap = 0;
    return;
  }
  if (n < MIN_PLOT_HITS) {                     // a single echo: almost always a ghost
    noiseRejected++;
    openPlot.clear();
    plotGap = 0;
    return;
  }
  float sa = 0, sd = 0, mn = 999, mx = -999;
  for (float[] p : openPlot) {
    sa += p[0];
    sd += p[1];
    mn = min(mn, p[0]);
    mx = max(mx, p[0]);
  }
  Plot pl = new Plot();
  pl.ang = sa / n;
  pl.dist = sd / n;
  float variance = 0;
  for (float[] p : openPlot) variance += sq(p[1] - pl.dist);
  pl.sdev = sqrt(variance / n);
  pl.hits = n;
  pl.t = millis();
  pl.span = mx - mn + stepDegNow();
  pl.minA = mn;
  pl.maxA = mx;
  pl.x = pl.dist * cos(radians(pl.ang));
  pl.y = pl.dist * sin(radians(pl.ang));
  boolean tracking = hwMode == 1 && hwCenter >= 0;
  int lo = tracking ? hwCenter - hwWin : sectorMin;
  int hi = tracking ? hwCenter + hwWin : sectorMax;
  pl.truncated = mn <= lo + 1 || mx >= hi - 1;        // cut off by the scan edge: size unknown
  // size: remove the beam width, then treat the object as round (r = d*sin(h) / (1 - sin(h)))
  float sn = sin(radians(constrain((pl.span - BEAM_DEG) / 2, 0.5, 70)));
  pl.width = 2 * pl.dist * sn / (1 - sn);      // if truncated this is only a lower bound

  Track t = associate(pl);
  for (float[] p : openPlot) blips.add(new Blip(p[0], p[1], t.id));
  if (logWriter != null) logWriter.println(pl.t + ",PLOT," + nf(pl.ang, 0, 1) + "," + nf(pl.dist, 0, 1) + ",T" + t.id + " " + t.cls);
  openPlot.clear();
  plotGap = 0;
  plotsTotal++;
}

Track associate(Plot p) {
  Track best = null;
  float bestScore = 1;
  for (Track t : tracks) {
    if (t.lastPass == passId && !adjacent(t, p)) continue;          // one object per track per pass
    float dt = max(0, (p.t - t.lastUpdate) / 1000.0);
    float pdt = min(dt, 4);
    float px = t.x + t.vx * pdt, py = max(1, t.y + t.vy * pdt);     // where it should be now
    float growth = (t.plots < 2 ? 6 : 1.5 + 0.8 * t.speed()) * min(dt, 6);   // how far it may have strayed
    // The sensor measures DISTANCE precisely but ANGLE only roughly (wide beam),
    // so the gate is tight along the beam and loose across it.
    float predR = sqrt(px * px + py * py), predA = degrees(atan2(py, px));
    float dR = abs(p.dist - predR);
    float dT = radians(abs(p.ang - predA)) * p.dist;
    float gateR = 10 + min(40, growth) + (t.id == lockedId ? 5 : 0);
    float gateT = GATE_CM + min(50, growth) + radians(p.span / 2) * p.dist * 0.5 + (t.id == lockedId ? 10 : 0);
    float score = max(dR / gateR, dT / gateT);
    // big objects (walls): the centre jumps when only part is visible, so also
    // accept a plot covering the same angles at the same distance
    float overlap = min(p.maxA, t.lastMaxA) - max(p.minA, t.lastMinA);
    float smaller = min(p.maxA - p.minA, t.lastMaxA - t.lastMinA) + 1;
    if (hwMode == 0 && !t.moving() && t.sizeAtLeast() > 40 && overlap > 0.3 * smaller && abs(p.dist - t.lastDist) < 15) {
      score = min(score, 0.6);
    }
    if (score < bestScore) {
      bestScore = score;
      best = t;
    }
  }
  if (best == null) {
    best = new Track(p);
    tracks.add(best);
  } else {
    best.update(p);
  }
  classify(best);
  if (best.id == lockedId && hwMode == 1) sendLock(best, false);   // steer the servo
  return best;
}

// Two pieces of one object seen in the same pass?
boolean adjacent(Track t, Plot p) {
  return abs(p.dist - t.lastDist) <= 2 * PLOT_JOIN_CM && (abs(p.minA - t.lastMaxA) <= 8 || abs(t.lastMinA - p.maxA) <= 8);
}

// How many degrees wide the target looks to the sensor.
float expectedSpan(Track t) {
  if (t.widthCm <= 0) return t.spanDeg;
  float r = t.widthCm / 2;
  return max(t.spanDeg, BEAM_DEG + 2 * degrees(asin(min(1, r / (t.range() + r)))));
}

// A track the beam has just swept over without seeing it again gets a miss.
void checkMisses(int a, int dir) {
  for (int i = tracks.size() - 1; i >= 0; i--) {
    Track t = tracks.get(i);
    if (t.lastPass == passId || t.missPass == passId) continue;
    if (t.range() > maxRange) continue;
    float ta = t.angle();
    if ((ta - passStartAngle) * dir < 0) continue;       // this pass started beyond it
    float margin = 8 + 2 * stepDegNow() + max(4, t.spanDeg * 0.5);
    if ((a - ta) * dir > margin) {
      t.missPass = passId;
      if (occludedAt(t)) {                       // something nearer hid it: not a real miss
        t.occluded = true;
        continue;
      }
      t.misses++;
      if (t.id != lockedId && t.misses >= (t.solid() ? 3 : 1)) tracks.remove(i);
    }
  }
}

// Did the beam see something nearer at this track's angle during this pass?
boolean occludedAt(Track t) {
  int ta = round(constrain(t.angle(), 0, 180));
  float r = t.range();
  int window = (int) passTime(hwMode == 1 ? 1 : 0);
  for (int k = -3; k <= 3; k++) {
    int i = ta + k;
    if (i < 0 || i > 180) continue;
    if (millis() - memTime[i] < window && memDist[i] > 0 && memDist[i] < r - 10) return true;
  }
  return false;
}

void classify(Track t) {
  float w = t.widthCm, sp = t.speed();
  boolean moving = t.moving();
  float ws = w < 0 ? 0.3 : (w >= 25 && w <= 75) ? 1 : (w >= 15 && w <= 95) ? 0.5 : 0;   // body-sized?
  float ms = moving ? 1 : (t.jitter > 1.8 ? 0.5 : 0);                                // moving / fidgeting?
  float ts = t.sdev > 1.6 ? 1 : (t.sdev > 0.9 ? 0.5 : 0);                            // soft, uneven echo?
  float p = 0.45 * ws + 0.35 * ms + 0.2 * ts;
  if (pirActive && ws > 0) p = min(1, p + 0.3);                                      // body heat (PIR)
  t.humanP = t.plots <= 1 ? p : lerp(t.humanP, p, 0.4);

  boolean wall = (t.wN >= 2 && t.widthCm > 65) || (t.lbN >= 2 && t.minWidth > 65);
  if (wall && !moving) t.cls = "WALL";
  else if (t.humanP >= 0.6 && ws > 0) t.cls = "HUMAN";
  else if (w >= 0 && w < 10 && t.minWidth < 10) t.cls = "SMALL";
  else if (moving) t.cls = "MOVER";
  else t.cls = "OBJECT";
}

boolean isFiltered(Track t) {
  if (ignHuman && t.cls.equals("HUMAN")) return true;
  if (ignWall && t.cls.equals("WALL")) return true;
  if (ignSmall && t.cls.equals("SMALL")) return true;
  if (ignStatic && t.plots >= 2 && !t.moving()) return true;     // need 2 looks to know it is still
  if (ignMoving && t.moving()) return true;
  return false;
}

float threatOf(Track t) {
  if (t.ignored) return 0;
  float r = constrain(t.range(), 0, maxRange);
  float th = map(r, maxRange, 0, 5, 65);                 // closer = more dangerous
  th += constrain(t.approach() * 1.5, 0, 25);            // coming towards us
  if (t.cls.equals("HUMAN")) th += 8;
  if (t.moving()) th += 7;
  return constrain(th, 0, 100);
}

// Every frame: filters, threat, expiry, blip fading.
void updateTracker() {
  int now = millis();
  float maxAge = max(30000, 3 * passTime(0));
  trackById.clear();
  for (int i = tracks.size() - 1; i >= 0; i--) {
    Track t = tracks.get(i);
    t.ignored = isFiltered(t);
    t.threat = threatOf(t);
    if (t.id != lockedId && now - t.lastUpdate > maxAge) {
      tracks.remove(i);
      continue;
    }
    trackById.put(t.id, t);
    if (!t.announced && t.solid()) {
      t.announced = true;
      if (!t.ignored) {
        logEvent("NEW T" + t.id + " " + t.cls + " " + round(t.range()) + "cm");
        sfx.contact();
      }
    }
  }
  int life = showTrails ? 5000 : 1500;
  while (!blips.isEmpty() && now - blips.get(0).t > life) blips.remove(0);
  if (blips.size() > 3000) blips.subList(0, blips.size() - 3000).clear();
}

float passTime(int m) {
  float v = passTimeMs[m];
  return v > 0 ? v : (m == 1 ? 1200 : 7000);
}

int countClass(String c) {
  int n = 0;
  for (Track t : tracks) if (t.solid() && t.cls.equals(c)) n++;
  return n;
}

int countWhere(int what) {           // 0 = static, 1 = moving
  int n = 0;
  for (Track t : tracks) if (t.solid() && (what == 1) == t.moving() && (what == 1 || t.plots >= 2)) n++;
  return n;
}
