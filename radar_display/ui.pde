// =====================================================================
//  UI  -  panels, buttons, toolbar, banners, tooltip, help, boot
//  Buttons are "immediate mode": button(...) draws itself and returns
//  true on the frame it is clicked.
// =====================================================================

boolean wantHand = false, handShown = false;

boolean overRect(float x, float y, float w, float h, float px, float py) {
  return px >= x && px <= x + w && py >= y && py <= y + h;
}

boolean button(float x, float y, float w, float h, String label, boolean active) {
  return button(x, y, w, h, label, active, true);
}

boolean button(float x, float y, float w, float h, String label, boolean active, boolean enabled) {
  boolean over = enabled && !showHelp && overRect(x, y, w, h, mouseX, mouseY);
  if (over) wantHand = true;
  strokeWeight(1);
  stroke(enabled ? CY : GRY, over ? 255 : 140);
  fill(active ? CY : (over ? BTN_HI : BTN));
  rect(x, y, w, h, 3);
  noStroke();
  fill(active ? BG : (enabled ? CY : GRY));
  textFont(monoB);
  textSize(11);
  textAlign(CENTER, CENTER);
  text(label, x + w / 2, y + h / 2 - 1);
  if (enabled && clickPending && !clickRight && !showHelp && overRect(x, y, w, h, clickX, clickY)) {
    clickPending = false;
    sfx.click();
    return true;
  }
  return false;
}

boolean checkbox(float x, float y, float w, String label, String note, boolean on, color onCol) {
  boolean over = !showHelp && overRect(x - 4, y - 4, w + 8, 24, mouseX, mouseY);
  if (over) wantHand = true;
  if (over) {
    noStroke();
    fill(BTN_HI, 150);
    rect(x - 4, y - 4, w + 8, 24, 3);
  }
  stroke(CY, 200);
  strokeWeight(1);
  noFill();
  rect(x, y, 16, 16, 2);
  if (on) {
    noStroke();
    fill(onCol);
    rect(x + 4, y + 4, 8, 8);
  }
  noStroke();
  textFont(monoR);
  textSize(12);
  textAlign(LEFT, CENTER);
  fill(on ? onCol : TXT);
  text(label, x + 26, y + 7);
  textAlign(RIGHT, CENTER);
  fill(MUTED);
  text(note, x + w, y + 7);
  if (clickPending && !clickRight && !showHelp && overRect(x - 4, y - 4, w + 8, 24, clickX, clickY)) {
    clickPending = false;
    sfx.click();
    return true;
  }
  return false;
}

final float[] CONTACT_COLS = {0, 40, 118, 164, 206, 244};

void panel(float x, float y, float w, float h, String title) {
  panelOn(g, x, y, w, h, title);
}

void panelOn(PGraphics pg, float x, float y, float w, float h, String title) {
  pg.noStroke();
  pg.fill(PANEL);
  panelShape(pg, x, y, w, h);
  pg.noFill();
  pg.stroke(CY, 110);
  pg.strokeWeight(1);
  panelShape(pg, x, y, w, h);
  pg.noStroke();
  pg.fill(CY);
  pg.rect(x + 12, y - 1, 64, 3);
  pg.textFont(monoB);
  pg.textSize(12);
  pg.textAlign(LEFT, BASELINE);
  pg.text(title, x + 14, y + 21);
}

void panelShape(PGraphics pg, float x, float y, float w, float h) {
  pg.beginShape();
  pg.vertex(x + 12, y);
  pg.vertex(x + w, y);
  pg.vertex(x + w, y + h - 12);
  pg.vertex(x + w - 12, y + h);
  pg.vertex(x, y + h);
  pg.vertex(x, y + 12);
  pg.endShape(CLOSE);
}

// label on the left, value on the right
void kv(float x, float y, float w, String k, String v, color vc) {
  noStroke();
  textFont(monoR);
  textSize(12);
  textAlign(LEFT, BASELINE);
  fill(MUTED);
  text(k, x, y);
  fill(vc);
  textAlign(RIGHT, BASELINE);
  text(v, x + w, y);
}

void valueBox(float x, float y, float w, float h, String v) {
  stroke(CY, 90);
  strokeWeight(1);
  fill(0, 0, 0, 120);
  rect(x, y, w, h, 3);
  noStroke();
  fill(TXT);
  textFont(monoB);
  textSize(12);
  textAlign(CENTER, CENTER);
  text(v, x + w / 2, y + h / 2 - 1);
}

void toolLabel(float x, float y, String s) {
  noStroke();
  fill(MUTED);
  textFont(monoR);
  textSize(11);
  textAlign(LEFT, CENTER);
  text(s, x, y + 12);
}

String fit(String s, float maxW) {
  if (textWidth(s) <= maxW) return s;
  while (s.length() > 1 && textWidth(s + "..") > maxW) s = s.substring(0, s.length() - 1);
  return s + "..";
}

// ---------------------------------------------------------------------
//  Toolbar (range / speed / sector / alert) above the radar
// ---------------------------------------------------------------------
final float TB_RANGE = 456, TB_SPEED = 186, TB_SECTOR = 318, TB_ALERT = 178;
float tbX, tbY;

int toolbarRows(float w) {
  float[] g = {TB_RANGE, TB_SPEED, TB_SECTOR, TB_ALERT};
  int rows = 1;
  float x = 0;
  for (float gw : g) {
    if (x > 0 && x + gw > w) {
      rows++;
      x = 0;
    }
    x += gw + 18;
  }
  return rows;
}

float tbPlace(float w) {
  if (tbX > areaX && tbX + w > areaX + areaW) {
    tbX = areaX;
    tbY += 34;
  }
  float x = tbX;
  tbX += w + 18;
  return x;
}

void drawToolbar() {
  tbX = areaX;
  tbY = toolY;
  // range
  float x = tbPlace(TB_RANGE);
  toolLabel(x, tbY, "RANGE");
  if (button(x + 54, tbY, 26, 26, "-", false)) setRange(maxRange - 10);
  valueBox(x + 84, tbY, 74, 26, maxRange + " cm");
  if (button(x + 162, tbY, 26, 26, "+", false)) setRange(maxRange + 10);
  for (int i = 0; i < RANGE_PRESETS.length; i++) {
    if (button(x + 196 + i * 44, tbY, 40, 26, str(RANGE_PRESETS[i]), maxRange == RANGE_PRESETS[i])) setRange(RANGE_PRESETS[i]);
  }
  // speed
  x = tbPlace(TB_SPEED);
  toolLabel(x, tbY, "SPEED");
  if (button(x + 54, tbY, 26, 26, "-", false, speedLevel > 1)) setSpeed(speedLevel - 1);
  valueBox(x + 84, tbY, 72, 26, SPEED_NAME[speedLevel]);
  if (button(x + 160, tbY, 26, 26, "+", false, speedLevel < 5)) setSpeed(speedLevel + 1);
  // sector
  x = tbPlace(TB_SECTOR);
  toolLabel(x, tbY, "SECTOR");
  String[] sn = {"FULL", "LEFT", "CENTRE", "RIGHT"};
  int[][] sv = {{15, 165}, {100, 165}, {55, 125}, {15, 80}};
  for (int i = 0; i < 4; i++) {
    boolean on = sectorMin == sv[i][0] && sectorMax == sv[i][1];
    if (button(x + 62 + i * 64, tbY, 60, 26, sn[i], on)) setSector(sv[i][0], sv[i][1], sn[i]);
  }
  // alert distance
  x = tbPlace(TB_ALERT);
  toolLabel(x, tbY, "ALERT");
  if (button(x + 54, tbY, 26, 26, "-", false)) setAlert(alertCm - 5);
  valueBox(x + 84, tbY, 64, 26, alertCm + " cm");
  if (button(x + 152, tbY, 26, 26, "+", false)) setAlert(alertCm + 5);
}

// ---------------------------------------------------------------------
//  Left column: system, filters, targeting, event log
// ---------------------------------------------------------------------
String linkLabel() {
  if (linkState == LINK_SIM) return simForced ? "SIMULATION" : "SIMULATION (NO ARDUINO)";
  if (linkState == LINK_WAIT) return linkNote.length() > 0 ? linkNote : "CONNECTING";
  return "LIVE";
}

color linkColor() {
  if (linkState == LINK_LIVE) return GRN;
  if (linkState == LINK_SIM) return AMB;
  return RED;
}

String fwLabel() {
  if (linkState == LINK_SIM) return "SIM v4";
  if (fwVersion < 0) return "...";
  if (fwVersion == 0) return "OLD - UPDATE!";
  return "v" + fwVersion;
}

void drawLeftColumn() {
  float x = colLX, y = lpY[0], w = colLW;
  float kx = x + 14, kw = w - 28;

  // SYSTEM
  if (button(x + w - 66, y + 7, 54, 18, "PORT", false)) nextPort();
  float ky = y + 44;
  kv(kx, ky, kw, "LINK", fitLink(kw - 50), linkColor());                 ky += 18.5;
  kv(kx, ky, kw, "PORT", linkState == LINK_SIM ? "--" : shortPort(portName), TXT); ky += 18.5;
  kv(kx, ky, kw, "FIRMWARE", fwLabel(), fwVersion == 0 ? RED : TXT);      ky += 18.5;
  kv(kx, ky, kw, "MODE", scanPaused ? "PAUSED" : (hwMode == 1 ? "TRACKING" : "SWEEPING"),
    scanPaused ? AMB : (hwMode == 1 ? RED : GRN));                       ky += 18.5;
  kv(kx, ky, kw, "BEARING", beamAngle + "°", TXT);                       ky += 18.5;
  kv(kx, ky, kw, "ECHO", (lastEcho >= 3 && lastEcho <= maxRange) ? lastEcho + " cm" : "---", TXT); ky += 18.5;
  kv(kx, ky, kw, "SCAN RATE", round(readRate) + " /s", TXT);          ky += 18.5;
  kv(kx, ky, kw, "SWEEP TIME", passTimeMs[0] > 0 ? nf(passTimeMs[0] / 1000.0, 0, 1) + " s" : "--", TXT); ky += 18.5;
  kv(kx, ky, kw, "GHOSTS REJECTED", str(noiseRejected), noiseRejected > 0 ? AMB : TXT); ky += 18.5;
  kv(kx, ky, kw, "LOGGING", logWriter != null ? "REC" : "off", logWriter != null ? RED : MUTED);

  // FILTERS
  y = lpY[1];
  float fy = y + 36;
  if (checkbox(kx, fy, kw, "1  HUMANS", countClass("HUMAN") + "", ignHuman, RED)) toggleFilter(1);       fy += 26;
  if (checkbox(kx, fy, kw, "2  STATIC", countWhere(0) + "", ignStatic, RED)) toggleFilter(2);           fy += 26;
  if (checkbox(kx, fy, kw, "3  SMALL", countClass("SMALL") + "", ignSmall, RED)) toggleFilter(3);        fy += 26;
  if (checkbox(kx, fy, kw, "4  WALLS / LARGE", countClass("WALL") + "", ignWall, RED)) toggleFilter(4);  fy += 26;
  if (checkbox(kx, fy, kw, "5  MOVING", countWhere(1) + "", ignMoving, RED)) toggleFilter(5);           fy += 30;
  stroke(CY, 50);
  line(kx, fy - 8, kx + kw, fy - 8);
  if (checkbox(kx, fy, kw, "I  HIDE IGNORED", "", hideIgnored, CY)) {
    hideIgnored = !hideIgnored;
    markSettings();
  }

  // TARGETING
  y = lpY[2];
  float bw = (kw - 12) / 3;
  if (button(kx, y + 32, bw, 26, "AUTO", autoTrack)) toggleAuto();
  if (button(kx + bw + 6, y + 32, bw, 26, "NEXT", false)) lockNext();
  if (button(kx + 2 * (bw + 6), y + 32, bw, 26, "UNLOCK", false, lockedId != 0)) unlock("UNLOCK");
  noStroke();
  textFont(monoR);
  textSize(11);
  textAlign(LEFT, BASELINE);
  String st;
  if (lockedId != 0) st = "LOCKED ON T" + lockedId;
  else if (autoTrack) st = "AUTO: SEARCHING" + dots();
  else st = "CLICK A TARGET TO LOCK ON";
  fill(lockedId != 0 ? RED : (autoTrack ? GRN : TXT));
  text(st, kx, y + 78);
  fill(MUTED);
  text("RIGHT-CLICK OR U = UNLOCK", kx, y + 95);

  // EVENT LOG
  y = lpY[3];
  float h4 = lpH[3];
  if (h4 < 50) return;
  textFont(monoR);
  textSize(10.5);
  textAlign(LEFT, BASELINE);
  int lines = (int) ((h4 - 36) / 15);
  for (int i = 0; i < min(lines, events.size()); i++) {
    fill(CY, 255 - min(200, i * 22));
    text(fit(events.get(i), kw), kx, y + 42 + i * 15);
  }
}

String fitLink(float w) {
  textFont(monoR);
  textSize(12);
  return fit(linkLabel(), w);
}

String dots() {
  return "...".substring(0, (millis() / 400) % 4);
}

// ---------------------------------------------------------------------
//  Right column: target lock details + contacts table
// ---------------------------------------------------------------------
void drawRightColumn() {
  float x = colRX, y = rpY[0], w = colRW;
  float kx = x + 14, kw = w - 28;
  Track t = findTrack(lockedId);
  if (t == null) {
    // idle crosshair
    float ix = x + w / 2, iy = y + 118, s = 34;
    noFill();
    stroke(autoTrack ? GRN : CY, 90 + 60 * sin(millis() * 0.004));
    strokeWeight(1.5);
    ellipse(ix, iy, 2 * s, 2 * s);
    line(ix - s - 12, iy, ix - s + 10, iy);
    line(ix + s - 10, iy, ix + s + 12, iy);
    line(ix, iy - s - 12, ix, iy - s + 10);
    line(ix, iy + s - 10, ix, iy + s + 12);
    noStroke();
    textFont(monoB);
    textSize(13);
    textAlign(CENTER, BASELINE);
    fill(autoTrack ? GRN : TXT);
    text(autoTrack ? "AUTO-TRACK: SEARCHING" + dots() : "NO TARGET LOCKED", ix, y + 196);
    textFont(monoR);
    textSize(11);
    fill(MUTED);
    text("click a target or press A for auto-track", ix, y + 216);
    if (millis() - lostAt < 2500 && (millis() / 250) % 2 == 0) {
      fill(RED);
      textFont(monoB);
      textSize(13);
      text(lostMsg, ix, y + 246);
    }
  } else {
    float ky = y + 46;
    String cls = t.cls + (t.cls.equals("HUMAN") ? "  " + round(t.humanP * 100) + "%" : "");
    kv(kx, ky, kw, "TARGET", "T" + t.id, RED);                                    ky += 18;
    kv(kx, ky, kw, "CLASS", cls, t.cls.equals("HUMAN") ? GRN : AMB);              ky += 18;
    kv(kx, ky, kw, "RANGE", nf(t.range(), 0, 1) + " cm", TXT);                    ky += 18;
    kv(kx, ky, kw, "BEARING", nf(t.angle(), 0, 1) + "°", TXT);                    ky += 18;
    kv(kx, ky, kw, "SPEED", nf(t.speed(), 0, 1) + " cm/s", TXT);                  ky += 18;
    kv(kx, ky, kw, "HEADING", t.moving() ? round(t.heading()) + "°" : "--", TXT); ky += 18;
    float ap = t.approach();
    kv(kx, ky, kw, "CLOSING", (ap > 0.5 ? "+" : "") + nf(ap, 0, 1) + " cm/s", ap > 2 ? RED : TXT); ky += 18;
    kv(kx, ky, kw, "IMPACT ETA", ap > 1 ? nf(t.range() / ap, 0, 1) + " s" : "--", ap > 1 ? RED : TXT); ky += 18;
    kv(kx, ky, kw, "SIZE", t.widthCm >= 0 ? "~" + round(t.widthCm) + " cm" : "--", TXT); ky += 18;
    kv(kx, ky, kw, "LOCK TIME", nf((millis() - lockStart) / 1000.0, 0, 1) + " s", TXT); ky += 18;
    kv(kx, ky, kw, "LAST SEEN", nf(t.age(), 0, 1) + " s ago", t.age() > 3 ? AMB : TXT); ky += 22;
    noStroke();
    fill(MUTED);
    textFont(monoR);
    textSize(12);
    textAlign(LEFT, BASELINE);
    text("THREAT", kx, ky);
    float bx = kx + 70, bw = kw - 70;
    noFill();
    stroke(CY, 120);
    rect(bx, ky - 10, bw, 12);
    noStroke();
    fill(lerpColor(GRN, RED, t.threat / 100.0));
    rect(bx, ky - 10, bw * t.threat / 100.0, 12);
  }

  // CONTACTS
  float y2 = rpY[1], h2 = rpH[1];
  if (h2 < 60) return;
  float[] col = new float[6];
  for (int i = 0; i < 6; i++) col[i] = kx + CONTACT_COLS[i];

  ArrayList<Track> list = new ArrayList<Track>();
  for (Track c : tracks) if (!(c.ignored && hideIgnored) && c.range() <= maxRange) list.add(c);
  sortByThreat(list);
  int rows = (int) ((h2 - 66) / 19);
  float ry = y2 + 54;
  for (int i = 0; i < min(rows, list.size()); i++) {
    Track c = list.get(i);
    boolean over = !showHelp && overRect(x + 6, ry, w - 12, 18, mouseX, mouseY);
    if (over) {
      wantHand = true;
      noStroke();
      fill(BTN_HI, 180);
      rect(x + 6, ry, w - 12, 18, 2);
    }
    color cc = trackColor(c);
    noStroke();
    fill(cc, c.solid() ? 255 : 140);
    textFont(c.id == lockedId ? monoB : monoR);
    textSize(11);
    textAlign(LEFT, BASELINE);
    text("T" + c.id, col[0], ry + 13);
    text(c.solid() ? c.cls : "?", col[1], ry + 13);
    text(str(round(c.range())), col[2], ry + 13);
    text(round(c.angle()) + "°", col[3], ry + 13);
    text(str(round(c.speed())), col[4], ry + 13);
    text(c.ignored ? "IGN" : str(round(c.threat)), col[5], ry + 13);
    if (clickPending && !clickRight && !showHelp && overRect(x + 6, ry, w - 12, 18, clickX, clickY)) {
      clickPending = false;
      lockOn(c, "");
    }
    ry += 19;
  }
  if (list.isEmpty()) {
    fill(MUTED);
    textAlign(CENTER, BASELINE);
    text("no contacts in range", x + w / 2, y2 + 80);
  }
}

// ---------------------------------------------------------------------
//  Top and bottom bars
// ---------------------------------------------------------------------
void drawTopBar() {
  float bx = width - 220 - 5 * 72;
  // status
  int active = 0, ign = 0;
  for (Track t : tracks) {
    if (!t.solid()) continue;
    if (t.ignored) ign++;
    else active++;
  }
  float sx = width > 1250 ? 330 : 120;
  noStroke();
  fill(linkColor());
  ellipse(sx + 6, 24, 9, 9);
  textFont(monoR);
  textSize(11);
  textAlign(LEFT, BASELINE);
  String status = (linkState == LINK_LIVE ? "LIVE" : (linkState == LINK_SIM ? "SIM" : "NO LINK"))
    + "  |  " + (scanPaused ? "PAUSED" : (hwMode == 1 ? "TRACK" : "SCAN"))
    + "  |  CONTACTS " + active + "  IGN " + ign + (autoTrack ? "  |  AUTO" : "");
  fill(TXT);
  text(fit(status, bx - sx - 30), sx + 18, 28);
  // action buttons
  if (button(bx, 10, 68, 26, scanPaused ? "RESUME" : "PAUSE", scanPaused)) setPaused(!scanPaused);
  if (button(bx + 72, 10, 68, 26, soundOn ? "SOUND" : "MUTED", !soundOn)) toggleSound();
  if (button(bx + 144, 10, 68, 26, logWriter != null ? "REC *" : "REC", logWriter != null)) toggleRecording();
  if (button(bx + 216, 10, 68, 26, "SNAP", false)) snapRequested = true;
  if (button(bx + 288, 10, 68, 26, "HELP", showHelp)) showHelp = !showHelp;
  noStroke();
  fill(CY);
  textFont(monoR);
  textSize(12);
  textAlign(RIGHT, BASELINE);
  text(nf(hour(), 2) + ":" + nf(minute(), 2) + ":" + nf(second(), 2) + "  " + nf(day(), 2) + "/" + nf(month(), 2) + "/" + year(), width - 14, 29);
}

void drawBottomBar() {
  noStroke();
  textFont(monoR);
  textSize(11);
  textAlign(LEFT, BASELINE);
  fill(MUTED);
  text(fit("CLICK target = LOCK   RIGHT-CLICK = UNLOCK   SCROLL = ZOOM   A auto   N next   1-5 ignore   [ ] speed   P pause   M sound   L rec   S snap   D sim   H help",
    width - 300), 14, height - 9);
  textAlign(RIGHT, BASELINE);
  fill(linkColor());
  text(linkState == LINK_SIM ? "SIMULATION" : shortPort(portName) + " @ 115200", width - 14, height - 9);
}

// ---------------------------------------------------------------------
//  Banners, tooltip, help, boot
// ---------------------------------------------------------------------
void drawBanners() {
  int now = millis();
  // proximity alert
  Track near = null;
  for (Track t : tracks) {
    if (t.ignored || !t.solid() || t.age() > 3) continue;
    if (t.range() < alertCm && (near == null || t.range() < near.range())) near = t;
  }
  if (near != null) {
    float a = 140 + 110 * sin(now * 0.012);
    noFill();
    stroke(RED, a);
    strokeWeight(6);
    rect(3, 3, width - 6, height - 6);
    banner("PROXIMITY ALERT   T" + near.id + "  " + near.cls + "  " + round(near.range()) + " cm", RED, a);
    sfx.alert();
    return;
  }
  if (linkState == LINK_WAIT && now - linkOpenedAt > 3500) {
    banner(fit(linkNote + "  -  reconnecting" + dots() + "   (check the USB cable, close Serial Monitor, or press D)", areaW - 40), RED, 230);
  } else if (fwVersion == 0 && linkState == LINK_LIVE) {
    banner("OLD FIRMWARE - upload radar_arduino.ino for lock-on, sectors and speed control", AMB, 230);
  }
}

void banner(String s, color c, float a) {
  textFont(monoB);
  textSize(13);
  float w = textWidth(s) + 40, x = cx - w / 2, y = cy - scopeR - 76;
  y = max(y, profY + profH + 6);
  noStroke();
  fill(0, 0, 0, 200);
  rect(x, y, w, 28, 4);
  stroke(c, a);
  strokeWeight(1.5);
  noFill();
  rect(x, y, w, 28, 4);
  noStroke();
  fill(c, a);
  textAlign(CENTER, CENTER);
  text(s, cx, y + 13);
}

void drawTooltip() {
  Track h = hoverTrack;
  if (h == null || showHelp) return;
  String[] L = {
    "T" + h.id + "  //  " + (h.solid() ? h.cls : "UNCONFIRMED") + (h.ignored ? "  (IGNORED)" : ""),
    "RANGE    " + nf(h.range(), 0, 1) + " cm",
    "BEARING  " + nf(h.angle(), 0, 1) + "°",
    "SPEED    " + nf(h.speed(), 0, 1) + " cm/s",
    "CLOSING  " + nf(h.approach(), 0, 1) + " cm/s",
    "SIZE     " + (h.widthCm >= 0 ? "~" + round(h.widthCm) + " cm" : "--"),
    "HUMAN    " + round(h.humanP * 100) + "%",
    "THREAT   " + round(h.threat) + "%",
    "SEEN     " + h.plots + "x  (" + h.hits + " echoes)",
    h.ignored ? "FILTERED - can't lock" : (h.id == lockedId ? "LOCKED" : "CLICK TO LOCK")
  };
  float bw = 232, bh = L.length * 16 + 14;
  float bx = min(mouseX + 18, width - bw - 8), by = min(mouseY + 10, height - bh - 34);
  noStroke();
  fill(0, 20, 30, 240);
  rect(bx, by, bw, bh, 4);
  stroke(CY);
  strokeWeight(1);
  noFill();
  rect(bx, by, bw, bh, 4);
  noStroke();
  textFont(monoR);
  textSize(11.5);
  textAlign(LEFT, BASELINE);
  for (int i = 0; i < L.length; i++) {
    fill(i == 0 || i == L.length - 1 ? CY : TXT);
    text(L[i], bx + 10, by + 20 + i * 16);
  }
}

void drawHelpOverlay() {
  noStroke();
  fill(0, 0, 0, 200);
  rect(0, 0, width, height);
  float w = min(820, width - 80), h = 470, x = (width - w) / 2, y = (height - h) / 2;
  panel(x, y, w, h, "HELP  //  CONTROLS");
  String[] left = {
    "MOUSE",
    "click a target ..... lock on",
    "right-click ........ unlock",
    "scroll on radar .... zoom",
    "hover a target ..... details",
    "click CONTACTS row . lock on",
    "",
    "TARGETING",
    "A ......... auto-track (most threatening)",
    "N / TAB ... next target",
    "U ......... unlock",
    "",
    "IGNORE FILTERS",
    "1 humans  2 static  3 small",
    "4 walls/large  5 moving",
    "I ......... hide ignored / show grey"
  };
  String[] right = {
    "SCAN",
    "+ / - ..... range",
    "[ / ] ..... sweep speed",
    "P ......... pause / resume",
    "",
    "SYSTEM",
    "M ......... sound on/off",
    "L ......... record CSV log",
    "S ......... screenshot",
    "C ......... clear display",
    "D ......... simulation on/off",
    "O ......... try next USB port",
    "T / G ..... trails / labels",
    "",
    "Screenshots + logs are saved in the",
    "radar_display folder."
  };
  textFont(monoR);
  textSize(12);
  textAlign(LEFT, BASELINE);
  for (int i = 0; i < left.length; i++) {
    boolean head = left[i].equals(left[i].toUpperCase()) && left[i].length() > 0 && !left[i].contains(".");
    fill(head ? CY : TXT);
    text(left[i], x + 30, y + 56 + i * 24);
  }
  for (int i = 0; i < right.length; i++) {
    boolean head = right[i].equals(right[i].toUpperCase()) && right[i].length() > 0 && !right[i].contains(".");
    fill(head ? CY : TXT);
    text(right[i], x + w / 2 + 10, y + 56 + i * 24);
  }
  fill(MUTED);
  textAlign(CENTER, BASELINE);
  text("click anywhere or press any key to close", x + w / 2, y + h - 14);
}

void drawBoot() {
  float k = constrain((millis() - bootStart) / (float) BOOT_MS, 0, 1);
  noStroke();
  fill(0, 0, 0, 175);
  rect(0, 0, width, height);
  String[] L = {
    "AEGIS-X  ULTRASONIC TARGETING SYSTEM  v4",
    "TRANSDUCER ......................... OK",
    "SERVO DRIVE ........................ OK",
    "LINK ............................... " + (linkState == LINK_SIM ? "SIMULATION" : shortPort(portName)),
    "GHOST FILTER (2-ECHO PLOTS) ........ OK",
    "TRACKER (ALPHA-BETA) ............... OK",
    "CLASSIFIER ......................... OK",
    "READY"
  };
  int n = (int) (k * L.length * 1.15);
  textFont(monoB);
  textSize(16);
  textAlign(LEFT, BASELINE);
  float x = width / 2 - 250, y = height / 2 - 120;
  for (int i = 0; i < min(n, L.length); i++) {
    fill(i == L.length - 1 ? GRN : CY);
    text(L[i], x, y + i * 26);
  }
  noFill();
  stroke(CY);
  strokeWeight(1);
  rect(x, y + 230, 500, 10);
  noStroke();
  fill(CY);
  rect(x, y + 230, 500 * k, 10);
}
