// =====================================================================
//  RENDER  -  the radar scope
//  The parts that rarely change (grid, rings, labels, background) are
//  drawn once into an off-screen image and reused every frame.
// =====================================================================

PGraphics staticLayer = null;
String staticKey = "";
Track hoverTrack = null;

float pxPerCm()                { return scopeR / maxRange; }
float scrX(float xcm)          { return cx + xcm * pxPerCm(); }
float scrY(float ycm)          { return cy - ycm * pxPerCm(); }
float polX(float a, float d)   { return cx + d * pxPerCm() * cos(radians(a)); }
float polY(float a, float d)   { return cy - d * pxPerCm() * sin(radians(a)); }

// Processing angles run clockwise; radar angles run anticlockwise from the right.
float arcStart(float a2) { return TWO_PI - radians(a2); }
float arcStop(float a1)  { return TWO_PI - radians(a1); }

void drawStaticLayer() {
  String k = width + "x" + height + "|" + int(cx) + "," + int(cy) + "," + int(scopeR) + "|" + int(profH) + "|" + maxRange
    + "|" + showLabels + "|" + sectorMin + "-" + sectorMax + "|" + alertCm;
  if (staticLayer == null || !k.equals(staticKey)) {
    staticLayer = createGraphics(width, height);
    staticLayer.beginDraw();
    renderStatic(staticLayer);
    staticLayer.endDraw();
    staticKey = k;
  }
  image(staticLayer, 0, 0);
}

void renderStatic(PGraphics pg) {
  pg.background(BG);
  // dot grid
  pg.noStroke();
  pg.fill(0xFF00506E, 70);
  for (int y = 12; y < height; y += 24) {
    for (int x = (y / 24) % 2 * 12 + 6; x < width; x += 24) pg.rect(x, y, 1.6, 1.6);
  }
  // scan lines
  pg.stroke(0xFF003C50, 22);
  pg.strokeWeight(1);
  for (int y = 0; y < height; y += 3) pg.line(0, y, width, y);
  // vignette (darker towards the edges)
  pg.noFill();
  for (int i = 0; i < 18; i++) {
    pg.stroke(0, 0, 0, 70 - i * 4);
    pg.strokeWeight(7);
    pg.rect(i * 7 + 3, i * 7 + 3, width - i * 14 - 6, height - i * 14 - 6);
  }

  float r0 = scopeR;
  // glow disc behind the scope
  pg.noStroke();
  for (int i = 0; i < 6; i++) {
    pg.fill(0xFF00E6FF, 4);
    float rr = r0 * (0.55 + i * 0.09);
    pg.arc(cx, cy, 2 * rr, 2 * rr, PI, TWO_PI);
  }
  // range rings
  pg.noFill();
  for (int i = 1; i <= 5; i++) {
    float r = r0 * i / 5.0;
    pg.stroke(CY, i == 5 ? 230 : 85);
    pg.strokeWeight(i == 5 ? 2.2 : 1);
    pg.arc(cx, cy, 2 * r, 2 * r, PI, TWO_PI);
  }
  pg.stroke(CY, 22);
  pg.strokeWeight(1);
  for (int i = 1; i <= 25; i++) {
    if (i % 5 == 0) continue;
    float r = r0 * i / 25.0;
    pg.arc(cx, cy, 2 * r, 2 * r, PI, TWO_PI);
  }
  // spokes
  for (int a = 0; a <= 180; a += 10) {
    pg.stroke(CY, a % 30 == 0 ? 95 : 28);
    pg.line(cx, cy, cx + r0 * cos(radians(a)), cy - r0 * sin(radians(a)));
  }
  // tick marks
  pg.stroke(CY, 170);
  for (int a = 0; a <= 180; a++) {
    float l = a % 10 == 0 ? 13 : (a % 5 == 0 ? 8 : 4);
    float c = cos(radians(a)), s = sin(radians(a));
    pg.line(cx + r0 * c, cy - r0 * s, cx + (r0 + l) * c, cy - (r0 + l) * s);
  }
  // proximity alert zone
  float az = alertCm * pxPerCm();
  if (az < r0) {
    pg.noStroke();
    pg.fill(RED, 20);
    pg.arc(cx, cy, 2 * az, 2 * az, PI, TWO_PI);
    pg.noFill();
    pg.stroke(RED, 120);
    pg.arc(cx, cy, 2 * az, 2 * az, PI, TWO_PI);
  }
  // areas outside the scan sector
  pg.noStroke();
  pg.fill(0, 0, 0, 120);
  if (sectorMin > 0) pg.arc(cx, cy, 2 * r0, 2 * r0, arcStart(sectorMin), TWO_PI);
  if (sectorMax < 180) pg.arc(cx, cy, 2 * r0, 2 * r0, PI, arcStop(sectorMax));
  pg.stroke(CY, 120);
  pg.strokeWeight(1);
  pg.line(cx, cy, cx + r0 * cos(radians(sectorMin)), cy - r0 * sin(radians(sectorMin)));
  pg.line(cx, cy, cx + r0 * cos(radians(sectorMax)), cy - r0 * sin(radians(sectorMax)));
  // base line
  pg.stroke(CY, 110);
  pg.line(cx - r0 - 36, cy, cx + r0 + 36, cy);
  // labels
  if (showLabels) {
    pg.textFont(monoR);
    pg.textSize(11);
    pg.fill(CY, 175);
    pg.textAlign(CENTER, TOP);
    for (int i = 1; i <= 5; i++) {
      float r = r0 * i / 5.0;
      pg.text(round(maxRange * i / 5.0) + "cm", cx + r, cy + 5);
    }
    pg.textAlign(CENTER, CENTER);
    pg.textSize(12);
    pg.fill(CY);
    for (int a = 0; a <= 180; a += 30) pg.text(a + "°", cx + (r0 + 27) * cos(radians(a)), cy - (r0 + 27) * sin(radians(a)));
  }
  renderStaticChrome(pg);
}

// Panel frames, titles and bar backgrounds never move: draw them once here.
void renderStaticChrome(PGraphics pg) {
  String[] lt = {"SYSTEM", "FILTERS  //  IGNORE", "TARGETING", "EVENT LOG"};
  for (int i = 0; i < 4; i++) if (lpH[i] >= 50) panelOn(pg, colLX, lpY[i], colLW, lpH[i], lt[i]);
  panelOn(pg, colRX, rpY[0], colRW, rpH[0], "TARGET LOCK");
  if (rpH[1] >= 60) {
    panelOn(pg, colRX, rpY[1], colRW, rpH[1], "CONTACTS");
    float kx = colRX + 14;
    pg.noStroke();
    pg.fill(MUTED);
    pg.textFont(monoR);
    pg.textSize(11);
    pg.textAlign(LEFT, BASELINE);
    String[] head = {"ID", "CLASS", "RNG", "BRG", "SPD", "THR"};
    for (int i = 0; i < 6; i++) pg.text(head[i], kx + CONTACT_COLS[i], rpY[1] + 42);
    pg.stroke(CY, 50);
    pg.strokeWeight(1);
    pg.line(kx, rpY[1] + 48, colRX + colRW - 14, rpY[1] + 48);
  }
  if (profH >= 60) panelOn(pg, profX, profY, profW, profH, "RANGE PROFILE");
  // top bar
  pg.noStroke();
  pg.fill(0xF000141E);
  pg.rect(0, 0, width, topY);
  pg.stroke(CY, 120);
  pg.strokeWeight(1);
  pg.line(0, topY, width, topY);
  pg.noStroke();
  pg.fill(CY);
  pg.textFont(monoB);
  pg.textSize(20);
  pg.textAlign(LEFT, BASELINE);
  pg.text("AEGIS-X", 16, 30);
  if (width > 1250) {
    pg.textFont(monoR);
    pg.textSize(11);
    pg.fill(MUTED);
    pg.text("ULTRASONIC TARGETING SYSTEM", 112, 29);
  }
  // bottom bar
  pg.noStroke();
  pg.fill(0xF000141E);
  pg.rect(0, botY, width, height - botY);
  pg.stroke(CY, 90);
  pg.line(0, botY, width, botY);
}

void drawOuterRing() {
  noFill();
  stroke(CY, 70);
  strokeWeight(2);
  float rr = scopeR + 42;
  for (int i = 0; i < 10; i++) {
    float s = PI + (millis() * 0.00025 + i * PI / 10) % PI;
    arc(cx, cy, 2 * rr, 2 * rr, s, min(TWO_PI, s + 0.07));
  }
}

// Fading picture of everything the beam has hit = a map of the room.
void drawMemoryMap() {
  int now = millis();
  for (int a = 0; a <= 180; a++) {
    float d = memDist[a];
    if (d <= 0 || d > maxRange) continue;
    float age = (now - memTime[a]) / 8000.0;
    if (age >= 1) continue;
    float k = 1 - age;
    float r = d * pxPerCm(), r2 = min(scopeR, r + 22);
    float c0 = cos(radians(a - 0.5)), s0 = sin(radians(a - 0.5));
    float c1 = cos(radians(a + 0.5)), s1 = sin(radians(a + 0.5));
    noStroke();
    fill(0xFF00B4FF, 40 * k);
    quad(cx + r * c0, cy - r * s0, cx + r * c1, cy - r * s1, cx + r2 * c1, cy - r2 * s1, cx + r2 * c0, cy - r2 * s0);
    stroke(0xFF00E6FF, 150 * k);
    strokeWeight(2);
    line(cx + r * c0, cy - r * s0, cx + r * c1, cy - r * s1);
  }
}

// The narrow window the servo scans while locked.
void drawTrackWindow() {
  if (hwMode != 1 || hwCenter < 0) return;
  float a1 = max(0, hwCenter - hwWin), a2 = min(180, hwCenter + hwWin);
  noStroke();
  fill(RED, 22 + 10 * sin(millis() * 0.008));
  arc(cx, cy, 2 * scopeR, 2 * scopeR, arcStart(a2), arcStop(a1));
  stroke(RED, 140);
  strokeWeight(1);
  line(cx, cy, polX(a1, maxRange), polY(a1, maxRange));
  line(cx, cy, polX(a2, maxRange), polY(a2, maxRange));
}

void drawSweep() {
  color bc = hwMode == 1 ? RED : CY;
  noStroke();
  int slices = 36;
  for (int i = 0; i < slices; i++) {
    float a = beamAngle - beamDir * i * 0.7, b = a - beamDir * 0.7;
    fill(bc, 70 * (1 - i / (float) slices));
    triangle(cx, cy, polX(a, maxRange), polY(a, maxRange), polX(b, maxRange), polY(b, maxRange));
  }
  float ex = polX(beamAngle, maxRange), ey = polY(beamAngle, maxRange);
  strokeCap(ROUND);
  for (int w = 12; w > 2; w -= 3) {
    stroke(bc, 28);
    strokeWeight(w);
    line(cx, cy, ex, ey);
  }
  stroke(255, 255, 255, 230);
  strokeWeight(1.5);
  line(cx, cy, ex, ey);
  if (lastEcho >= 3 && lastEcho <= maxRange) {          // echo: the beam turns red behind it
    stroke(RED, 210);
    strokeWeight(4);
    line(polX(beamAngle, lastEcho), polY(beamAngle, lastEcho), ex, ey);
  }
  noStroke();
  fill(bc);
  ellipse(cx, cy, 14, 14);
  fill(BG);
  ellipse(cx, cy, 6, 6);
}

color trackColor(Track t) {
  if (t == null) return AMB;
  if (t.id == lockedId) return RED;
  if (t.ignored) return GRY;
  if (t.range() < alertCm) return RED;
  if (t.cls.equals("HUMAN")) return GRN;
  return AMB;
}

void drawBlips() {
  int now = millis();
  float life = showTrails ? 5000 : 1500;
  noStroke();
  for (Blip b : blips) {
    if (b.d > maxRange) continue;
    Track t = trackById.get(b.trackId);
    if (t != null && t.ignored && hideIgnored) continue;
    float k = 1 - (now - b.t) / life;
    if (k <= 0) continue;
    color c = trackColor(t);
    float x = polX(b.a, b.d), y = polY(b.a, b.d);
    fill(c, 45 * k);
    ellipse(x, y, 13, 13);
    fill(c, 235 * k);
    ellipse(x, y, 4.5, 4.5);
  }
  if (openPlot.size() >= MIN_PLOT_HITS) {           // the object the beam is on right now
    for (float[] p : openPlot) {
      if (p[1] > maxRange) continue;
      fill(AMB, 230);
      ellipse(polX(p[0], p[1]), polY(p[0], p[1]), 4.5, 4.5);
    }
  }
}

void drawTracks() {
  hoverTrack = null;
  float hoverD = 18;
  int now = millis();
  for (Track t : tracks) {
    if (t.range() > maxRange) continue;
    if (t.ignored && hideIgnored) continue;
    float x = scrX(t.x), y = scrY(t.y);
    float stale = constrain((now - t.lastUpdate) / 20000.0, 0, 0.65);
    float al = 255 * (1 - stale);
    color c = trackColor(t);
    if (showTrails && t.trail.size() > 1) {
      noFill();
      stroke(c, al * 0.35);
      strokeWeight(1);
      beginShape();
      for (float[] p : t.trail) vertex(scrX(p[0]), scrY(p[1]));
      vertex(x, y);
      endShape();
    }
    stroke(c, al);
    strokeWeight(1.4);
    noFill();
    if (t.ignored) {
      line(x - 5, y - 5, x + 5, y + 5);
      line(x - 5, y + 5, x + 5, y - 5);
    } else if (!t.solid()) {
      dashedCircle(x, y, 9);
    } else if (t.occluded) {                         // hidden behind something nearer
      stroke(c, al * 0.5);
      dashedCircle(x, y, 11);
    } else {
      float s = 9;
      line(x - s, y - s, x - s + 5, y - s);
      line(x - s, y - s, x - s, y - s + 5);
      line(x + s, y - s, x + s - 5, y - s);
      line(x + s, y - s, x + s, y - s + 5);
      line(x - s, y + s, x - s + 5, y + s);
      line(x - s, y + s, x - s, y + s - 5);
      line(x + s, y + s, x + s - 5, y + s);
      line(x + s, y + s, x + s, y + s - 5);
      noStroke();
      fill(c, al);
      ellipse(x, y, 4, 4);
      if (t.moving()) {                                // where it will be in 2 seconds
        float px = scrX(t.predX(2)), py = scrY(t.predY(2));
        stroke(c, al * 0.8);
        strokeWeight(1);
        line(x, y, px, py);
        arrowHead(x, y, px, py);
      }
    }
    if (showLabels || t.id == lockedId) {
      noStroke();
      fill(c, al);
      textFont(monoR);
      textSize(10);
      textAlign(LEFT, BASELINE);
      text("T" + t.id + " " + (t.solid() ? t.cls : "?") + (t.ignored ? " [IGN]" : "") + (t.occluded ? " (HIDDEN)" : ""), x + 12, y - 10);
    }
    float md = dist(mouseX, mouseY, x, y);
    if (md < hoverD) {
      hoverD = md;
      hoverTrack = t;
    }
  }
}

void dashedCircle(float x, float y, float r) {
  for (int i = 0; i < 8; i++) {
    float a = i * TWO_PI / 8;
    arc(x, y, 2 * r, 2 * r, a, a + 0.45);
  }
}

void arrowHead(float x1, float y1, float x2, float y2) {
  float a = atan2(y2 - y1, x2 - x1);
  line(x2, y2, x2 - 6 * cos(a - 0.45), y2 - 6 * sin(a - 0.45));
  line(x2, y2, x2 - 6 * cos(a + 0.45), y2 - 6 * sin(a + 0.45));
}

void dashedLine(float x1, float y1, float x2, float y2) {
  float len = dist(x1, y1, x2, y2);
  int n = max(1, (int) (len / 8));
  for (int i = 0; i < n; i += 2) {
    float a = i / (float) n, b = min(1, (i + 1) / (float) n);
    line(lerp(x1, x2, a), lerp(y1, y2, a), lerp(x1, x2, b), lerp(y1, y2, b));
  }
}

void drawLockReticle() {
  Track t = findTrack(lockedId);
  if (t == null || t.range() > maxRange) return;
  float x = scrX(t.x), y = scrY(t.y), tm = millis() * 0.003;
  float s = 30 + 5 * sin(tm * 2);
  stroke(RED, 90);
  strokeWeight(1);
  line(cx, cy, x, y);
  pushMatrix();
  translate(x, y);
  rotate(tm * 0.6);
  stroke(RED);
  strokeWeight(2);
  noFill();
  for (int k = 0; k < 4; k++) {
    rotate(HALF_PI);
    line(s / 2, -s / 2, s / 2, -s / 4);
    line(s / 2, -s / 2, s / 4, -s / 2);
  }
  popMatrix();
  noFill();
  stroke(RED, 160);
  strokeWeight(1);
  ellipse(x, y, 10, 10);
  line(x - 54, y, x - 22, y);
  line(x + 22, y, x + 54, y);
  line(x, y - 54, x, y - 22);
  line(x, y + 22, x, y + 54);
  if (t.moving()) {                                  // predicted path for the next 3 s
    stroke(RED, 170);
    dashedLine(x, y, scrX(t.predX(3)), scrY(t.predY(3)));
  }
  if ((millis() / 350) % 2 == 0) {
    noStroke();
    fill(RED);
    textFont(monoB);
    textSize(12);
    textAlign(CENTER, BASELINE);
    text("LOCKED  T" + t.id, x, y - 40);
  }
}

void drawSimTag() {
  if (linkState != LINK_SIM) return;
  float x = areaX + 6, y = cy - 26;
  noStroke();
  fill(AMB, 40 + 25 * sin(millis() * 0.004));
  rect(x, y, 112, 20, 3);
  fill(AMB);
  textFont(monoB);
  textSize(11);
  textAlign(CENTER, CENTER);
  text("SIMULATION", x + 56, y + 9);
}

// Distance at every angle, like a skyline: dips are objects.
void drawProfile() {
  if (profH < 60) return;
  float gx = profX + 44, gy = profY + 30, gw = profW - 60, gh = profH - 48;
  stroke(CY, 40);
  strokeWeight(1);
  noFill();
  rect(gx, gy, gw, gh);
  for (int i = 1; i < 4; i++) line(gx, gy + gh * i / 4.0, gx + gw, gy + gh * i / 4.0);
  for (int a = 30; a < 180; a += 30) {
    float xx = gx + gw * (1 - a / 180.0);
    line(xx, gy, xx, gy + gh);
  }
  noStroke();
  fill(0, 0, 0, 110);
  float sx1 = gx + gw * (1 - sectorMax / 180.0), sx2 = gx + gw * (1 - sectorMin / 180.0);
  rect(gx, gy, sx1 - gx, gh);
  rect(sx2, gy, gx + gw - sx2, gh);
  // area + line
  int now = millis();
  fill(CY, 26);
  beginShape();
  vertex(gx, gy + gh);
  for (int a = 180; a >= 0; a--) vertex(gx + gw * (1 - a / 180.0), profileY(a, now, gy, gh));
  vertex(gx + gw, gy + gh);
  endShape(CLOSE);
  noFill();
  stroke(CY);
  strokeWeight(1.5);
  beginShape();
  for (int a = 180; a >= 0; a--) vertex(gx + gw * (1 - a / 180.0), profileY(a, now, gy, gh));
  endShape();
  // beam position
  float bx = gx + gw * (1 - beamAngle / 180.0);
  stroke(hwMode == 1 ? RED : 0xFFFFFFFF, 170);
  line(bx, gy, bx, gy + gh);
  // targets
  textFont(monoR);
  textSize(10);
  for (Track t : tracks) {
    if (t.range() > maxRange || (t.ignored && hideIgnored) || !t.solid()) continue;
    float tx = gx + gw * (1 - constrain(t.angle(), 0, 180) / 180.0);
    float ty = gy + gh - gh * t.range() / maxRange;
    color c = trackColor(t);
    noStroke();
    fill(c);
    triangle(tx, ty - 5, tx - 4, ty + 3, tx + 4, ty + 3);
    textAlign(CENTER, BOTTOM);
    text("T" + t.id, tx, ty - 6);
  }
  // axis labels
  fill(MUTED);
  textAlign(RIGHT, CENTER);
  text(maxRange + "", gx - 6, gy + 2);
  text("0", gx - 6, gy + gh - 2);
  textAlign(CENTER, TOP);
  for (int a = 0; a <= 180; a += 30) text(a + "°", gx + gw * (1 - a / 180.0), gy + gh + 3);
}

float profileY(int a, int now, float gy, float gh) {
  boolean fresh = now - memTime[a] < 8000 && memDist[a] > 0;
  float d = fresh ? min(memDist[a], maxRange) : maxRange;      // no echo = open space
  return gy + gh - gh * d / maxRange;
}
