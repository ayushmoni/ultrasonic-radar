// =====================================================================
//  TARGETING  -  lock-on, auto-track, lost-target handling
//
//  When you lock a target the Arduino stops the full sweep and scans a
//  narrow window around it. After every pass the app sends a corrected
//  aim that leads a moving target (it aims where the target WILL be).
// =====================================================================

int lockedId = 0, lockStart = 0, lastLockSend = 0, lockResends = 0;
int lostAt = -99999, autoHoldUntil = 0;
String lostMsg = "";

Track findTrack(int id) {
  if (id == 0) return null;
  for (Track t : tracks) if (t.id == id) return t;
  return null;
}

void lockOn(Track t, String why) {
  if (t == null) return;
  if (t.ignored) {
    logEvent("T" + t.id + " IS FILTERED - NOT LOCKING");
    return;
  }
  boolean relock = lockedId != 0 && lockedId != t.id;
  lockedId = t.id;
  lockStart = millis();
  lockResends = 0;
  sendLock(t, true);
  logEvent((relock ? "RE-LOCK T" : "LOCK T") + t.id + " " + t.cls + " " + round(t.range()) + "cm"
    + (why.length() > 0 ? "  [" + why + "]" : ""));
  sfx.lock();
}

// jump = true: servo jumps to the target (T). false: small correction (C).
void sendLock(Track t, boolean jump) {
  float lead = min(3, t.age() + constrain(passTime(1) / 2000.0, 0.3, 1.2));   // seconds ahead
  float px = t.predX(lead), py = max(1, t.predY(lead));
  int a = round(constrain(degrees(atan2(py, px)), 10, 170));
  int d = round(constrain(sqrt(px * px + py * py), 3, 400));
  // window: wide enough for the whole target, wider still for fast ones
  int w = round(constrain(max(10 + abs(t.angRate()) * 1.2, expectedSpan(t) / 2 + 5), 10, 30));
  if (jump) {
    send(fwVersion >= 4 || linkState == LINK_SIM ? "T" + a + "," + d + "," + w : "T" + a + "," + d);
    lastLockSend = millis();
  } else if (fwVersion >= 4) {
    send("C" + a + "," + d + "," + w);
  }
}

void unlock(String why) {
  if (lockedId == 0) return;
  logEvent(why + " T" + lockedId);
  lockedId = 0;
  send("R");
  if (autoTrack) autoHoldUntil = millis() + 6000;      // don't grab a new target straight away
}

void loseLock(String why) {
  if (lockedId == 0) return;
  logEvent(why + "  T" + lockedId);
  lostMsg = why;
  lostAt = millis();
  lockedId = 0;
  send("R");
  sfx.lost();
}

void onHardwareLost() {
  loseLock("TARGET LOST");
}

void updateTargeting() {
  int now = millis();
  if (lockedId != 0) {
    Track t = findTrack(lockedId);
    if (t == null) {
      loseLock("TARGET LOST");
    } else if (t.ignored) {
      unlock("FILTERED - LOCK RELEASED");
    } else if (now - t.lastUpdate > (hwMode == 1 ? max(7000, 8 * passTime(1)) : 2 * passTime(0) + 3000)) {
      loseLock("TARGET LOST");
    } else if (hwMode == 0 && !scanPaused && linkState != LINK_WAIT && now - lastLockSend > 2500) {
      if (lockResends++ < 2) sendLock(t, true);           // the lock command got lost? try again
      else loseLock("TRACKER NOT RESPONDING");
    }
  }
  if (autoTrack && lockedId == 0 && now - lostAt > 1500 && now > autoHoldUntil && linkState != LINK_WAIT && !scanPaused) {
    Track best = null;
    for (Track t : tracks) {
      if (t.ignored || !t.solid() || t.range() > maxRange) continue;
      if (now - t.lastUpdate > 2 * passTime(0) + 1000) continue;
      if (best == null || t.threat > best.threat) best = t;
    }
    if (best != null) lockOn(best, "AUTO");
  }
}

void lockNext() {
  ArrayList<Track> c = new ArrayList<Track>();
  for (Track t : tracks) if (!t.ignored && t.range() <= maxRange) c.add(t);
  if (c.isEmpty()) {
    logEvent("NO TARGETS TO LOCK");
    return;
  }
  sortByThreat(c);
  int idx = -1;
  for (int i = 0; i < c.size(); i++) if (c.get(i).id == lockedId) idx = i;
  lockOn(c.get((idx + 1) % c.size()), "NEXT");
}

void sortByThreat(ArrayList<Track> list) {
  Collections.sort(list, new Comparator<Track>() {
    public int compare(Track a, Track b) {
      return Float.compare(b.threat, a.threat);
    }
  });
}
