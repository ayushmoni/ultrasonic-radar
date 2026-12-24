// =====================================================================
//  LINK  -  USB serial connection to the Arduino (or the simulator)
//
//  Everything is read on the main thread at the start of each frame,
//  so there is no background thread that can freeze the app.
// =====================================================================

final int LINK_SIM = 0, LINK_WAIT = 1, LINK_LIVE = 2;
int linkState = LINK_SIM;
boolean simForced = false;            // user pressed D
Serial port = null;
String portName = "";
int portIndex = 0;
int lastPortScan = -99999, lastDataMs = 0, linkOpenedAt = 0, liveSince = 0;
boolean helloSeen = false, configSent = false;
int fwVersion = -1;                   // -1 unknown, 0 = old firmware, 4 = v4
StringBuilder lineBuf = new StringBuilder();
String linkNote = "";

// Serial ports that look like an Arduino.
String[] candidatePorts() {
  String[] all;
  try {
    all = Serial.list();
  } catch (Exception e) {
    return new String[0];
  }
  ArrayList<String> c = new ArrayList<String>();
  for (String p : all) {
    String q = p.toLowerCase();
    if (q.contains("bluetooth") || q.contains("debug-console") || q.contains("wlan")) continue;
    if (q.startsWith("/dev/tty.")) continue;          // macOS: use the matching cu.* port
    if (q.contains("usbmodem") || q.contains("usbserial") || q.contains("wchusbserial")
      || q.contains("ttyacm") || q.contains("ttyusb") || q.startsWith("com")) c.add(p);
  }
  return c.toArray(new String[0]);
}

String shortPort(String p) {
  if (p == null || p.length() == 0) return "--";
  return p.replace("/dev/cu.", "").replace("/dev/", "");
}

void connectLink(boolean startup) {
  closePort();
  lastPortScan = millis();
  if (simForced) {
    enterSim("SIMULATION (D)");
    return;
  }
  String[] ports = candidatePorts();
  if (ports.length == 0) {
    if (startup || linkState == LINK_SIM) {
      enterSim("NO ARDUINO FOUND - SIMULATION");
    } else {
      linkState = LINK_WAIT;
      linkNote = "ARDUINO DISCONNECTED";
    }
    return;
  }
  portIndex = portIndex % ports.length;
  try {
    port = new Serial(this, ports[portIndex], 115200);
  } catch (Exception e) {
    port = null;
    if (startup || linkState == LINK_SIM) enterSim("PORT BUSY - SIMULATION");
    else linkState = LINK_WAIT;
    linkNote = "PORT BUSY - close the Arduino Serial Monitor";
    return;
  }
  if (linkState == LINK_SIM) resetWorld();             // leaving the simulation
  portName = ports[portIndex];
  linkState = LINK_WAIT;
  linkNote = "WAITING FOR DATA";
  helloSeen = false;
  configSent = false;
  fwVersion = -1;
  lineBuf.setLength(0);
  linkOpenedAt = millis();
  lastDataMs = millis();
  send("?");
  logEvent("PORT " + shortPort(portName));
}

void enterSim(String note) {
  closePort();
  if (linkState != LINK_SIM) resetWorld();
  linkState = LINK_SIM;
  sim.reset();
  helloSeen = false;
  configSent = false;
  fwVersion = -1;
  linkNote = note;
  logEvent(note);
}

void closePort() {
  if (port != null) {
    try {
      port.clear();
      port.stop();
    } catch (Exception e) {
    }
  }
  port = null;
}

// Wipe targets when switching between simulation and the real radar.
void resetWorld() {
  lockedId = 0;
  tracks.clear();
  blips.clear();
  openPlot.clear();
  pending = null;
  hwMode = 0;
  hwCenter = -1;
  for (int i = 0; i <= 180; i++) memTime[i] = -999999;
}

void toggleSimulation() {
  simForced = !simForced;
  if (simForced) {
    connectLink(false);
  } else {
    linkNote = "LOOKING FOR ARDUINO";
    connectLink(true);
  }
}

void nextPort() {
  portIndex++;
  simForced = false;
  connectLink(linkState == LINK_SIM);
}

// Called every frame.
void pollLink() {
  if (linkState == LINK_SIM) {
    sim.run();
    if (!simForced && millis() - lastPortScan > 4000) {      // Arduino plugged in later?
      lastPortScan = millis();
      if (candidatePorts().length > 0) connectLink(false);
    }
  } else {
    try {
      int guard = 0;
      while (port != null && port.available() > 0 && guard++ < 6000) {
        int b = port.read();
        if (b < 0) break;
        if (b == '\n' || b == '.') {                        // '.' = old firmware line end
          handleLine(lineBuf.toString());
          lineBuf.setLength(0);
        } else if (b != '\r') {
          if (lineBuf.length() < 160) lineBuf.append((char) b);
          else lineBuf.setLength(0);
        }
      }
    } catch (Exception e) {
      linkDown("LINK ERROR");
      return;
    }
    if (millis() - lastDataMs > 4000 && millis() - lastPortScan > 3000) {
      linkDown(port == null ? "ARDUINO DISCONNECTED" : "NO SIGNAL");
      return;
    }
  }
  // send our settings once the Arduino has said hello (or after 3 s of data)
  if (!configSent && (helloSeen || (linkState == LINK_LIVE && millis() - linkOpenedAt > 3000))) sendConfig();
}

void linkDown(String why) {
  if (linkState == LINK_LIVE) logEvent(why + " - RECONNECTING");
  lockedId = 0;
  linkState = LINK_WAIT;
  linkNote = why;
  connectLink(false);
}

void sendConfig() {
  configSent = true;
  if (fwVersion < 4) return;              // old firmware doesn't understand these
  send("M" + maxRange);
  send("S" + SPEED_DELAY[speedLevel] + "," + SPEED_STEP[speedLevel]);
  send("W" + sectorMin + "," + sectorMax);
  send(scanPaused ? "P1" : "P0");
}

void send(String c) {
  if (linkState == LINK_SIM) {
    sim.command(c);
    return;
  }
  if (port == null) return;
  try {
    port.write(c + "\n");
  } catch (Exception e) {
  }
}

void sendIfV4(String c) {
  if (fwVersion >= 4) send(c);
}

// One line from the Arduino (or the simulator).
void handleLine(String s) {
  s = trim(s);
  if (s.length() == 0) return;
  if (s.charAt(0) == '#') {
    handleInfo(s.substring(1));
    return;
  }
  if (!s.matches("-?\\d+(,-?\\d+)*")) return;          // ignore garbage (e.g. during reset)
  int[] v = int(split(s, ','));
  if (v.length < 2) return;
  lastDataMs = millis();
  if (linkState == LINK_WAIT) {
    linkState = LINK_LIVE;
    liveSince = millis();
    linkNote = "";
    logEvent("LINK LIVE  " + shortPort(portName));
  }
  if (fwVersion < 0 && linkState == LINK_LIVE && millis() - linkOpenedAt > 3500) {
    fwVersion = 0;
    logEvent("OLD FIRMWARE - upload radar_arduino.ino");
  }
  int dr = v.length > 2 ? v[2] : beamDir;
  int md = v.length > 3 ? v[3] : 0;
  int pr = v.length > 4 ? v[4] : 0;
  int ce = v.length > 5 ? v[5] : -1;
  int wn = v.length > 6 ? v[6] : 12;
  processReading(v[0], v[1], dr, md, pr, ce, wn);
}

void handleInfo(String s) {
  String[] p = split(s, ',');
  if (p[0].equals("AEGIS")) {
    int ver = p.length > 1 ? int(trim(p[1])) : 4;
    boolean restarted = helloSeen && linkState == LINK_LIVE && millis() - liveSince > 8000;
    helloSeen = true;
    fwVersion = ver;
    configSent = false;
    if (restarted) {
      logEvent("ARDUINO RESTARTED - check servo power");
      if (lockedId != 0) loseLock("LOCK DROPPED");
    } else if (linkState != LINK_SIM) {
      logEvent("FIRMWARE v" + ver);
    }
  } else if (p[0].equals("LOST")) {
    onHardwareLost();
  }
}
