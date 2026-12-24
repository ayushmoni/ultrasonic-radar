// =====================================================================
//  AEGIS-X  //  ULTRASONIC RADAR TARGETING SYSTEM  //  v4
//  Display for radar_arduino.ino   (Processing 4)
//
//  Open this file in Processing and press Run - the other tabs open
//  with it. With no Arduino plugged in it runs a SIMULATION, and it
//  switches to the real radar as soon as the Arduino is connected.
//
//  MOUSE   click a target ............. lock on (the servo follows it)
//          right-click ................ unlock
//          scroll over the radar ...... zoom (range)
//          hover a target ............. details
//          click a CONTACTS row ....... lock on
//
//  KEYS    A  auto-track          N / TAB  next target     U  unlock
//          1-5  ignore humans / static / small / walls / moving
//          I  hide ignored targets (or show them grey)
//          + -  range      [ ]  speed      P  pause      M  sound
//          L  record CSV   S  screenshot   C  clear      D  simulation
//          O  next serial port    T trails    G labels    H  help
// =====================================================================

import processing.serial.*;
import javax.sound.sampled.*;
import java.util.Collections;
import java.util.Comparator;
import java.util.concurrent.LinkedBlockingQueue;

// ---------- colours ----------
final color CY    = 0xFF00E6FF;   // HUD cyan
final color TXT   = 0xFFD6F7FF;   // bright text
final color MUTED = 0xFF6FA9BC;   // labels
final color AMB   = 0xFFFFBE28;   // contacts
final color RED   = 0xFFFF3246;   // lock / danger
final color GRN   = 0xFF3CFF96;   // humans / ok
final color GRY   = 0xFF5A6E78;   // ignored
final color BG    = 0xFF02080E;   // background
final color PANEL = 0xDC00141E;   // panel fill (semi-transparent)
final color BTN   = 0xFF061E28;   // button fill
final color BTN_HI = 0xFF0C3A48;  // button hover

// ---------- settings (saved between runs) ----------
int maxRange = 100;               // cm shown on the radar
int speedLevel = 3;               // 1 slow .. 5 turbo
int sectorMin = 15, sectorMax = 165;
int alertCm = 20;                 // proximity alert distance
boolean ignHuman = false, ignStatic = false, ignSmall = false, ignWall = false, ignMoving = false;
boolean hideIgnored = false, autoTrack = false, soundOn = true, showTrails = true, showLabels = true;

final int[] RANGE_PRESETS = {30, 50, 100, 150, 200, 300};
final int[] SPEED_DELAY = {0, 40, 25, 12, 10, 6};     // ms per step for speed level 1..5
final int[] SPEED_STEP  = {0, 1, 1, 1, 2, 3};         // degrees per step
final String[] SPEED_NAME = {"", "SLOW", "NORMAL", "QUICK", "FAST", "TURBO"};

// ---------- live radar state ----------
int beamAngle = 90, beamDir = 1, lastEcho = 0;
int hwMode = 0, hwCenter = -1, hwWin = 12;      // what the Arduino reports
boolean pirActive = false, scanPaused = false;
int readingsTotal = 0, rateCount = 0, rateStamp = 0;
float readRate = 0;
float[] passTimeMs = {0, 0};                    // measured pass time: [0] sweep, [1] tracking
int passStart = 0, passStartAngle = 90;

// ---------- layout (recomputed every frame) ----------
float cx, cy, scopeR;                // radar centre + radius
float colLX, colLW, colRX, colRW;    // side columns
float topY, botY;                    // top bar bottom / bottom bar top
float areaX, areaW;                  // centre column
float toolY, toolH;                  // toolbar
float profX, profY, profW, profH;    // range profile strip
float[] lpY = new float[4], lpH = new float[4];   // left panels: system, filters, targeting, log
float[] rpY = new float[2], rpH = new float[2];   // right panels: target lock, contacts

// ---------- misc ----------
PFont monoR, monoB;
int bootStart;
final int BOOT_MS = 1700;
boolean showHelp = false;
SoundFX sfx;
SimFirmware sim;

void settings() {
  size(1360, 800);
  pixelDensity(displayDensity());
}

void setup() {
  surface.setTitle("AEGIS-X  //  Ultrasonic Radar");
  surface.setResizable(true);
  frameRate(60);
  monoR = pickFont(new String[] {"Menlo-Regular", "Monaco", "Consolas", "DejaVuSansMono", "Monospaced.plain"});
  monoB = pickFont(new String[] {"Menlo-Bold", "Consolas-Bold", "DejaVuSansMono-Bold", "Monospaced.bold"});
  textFont(monoR);
  for (int i = 0; i <= 180; i++) memTime[i] = -999999;
  loadSettings();
  sfx = new SoundFX();
  sim = new SimFirmware();
  bootStart = millis();
  rateStamp = millis();
  logEvent("AEGIS-X v4 ONLINE");
  connectLink(true);
}

void draw() {
  updateLayout();
  pollLink();
  updateTracker();
  updateTargeting();
  updateStats();

  drawStaticLayer();
  if (millis() - bootStart < BOOT_MS) {
    drawBoot();
    finishFrame();
    return;
  }
  if (showHelp && clickPending) {        // any click closes the help screen
    showHelp = false;
    clickPending = false;
  }

  drawOuterRing();
  drawMemoryMap();
  drawTrackWindow();
  drawSweep();
  drawBlips();
  drawTracks();
  drawLockReticle();
  drawSimTag();
  drawProfile();
  drawToolbar();
  drawLeftColumn();
  drawRightColumn();
  drawTopBar();
  drawBottomBar();
  drawBanners();
  drawTooltip();
  if (showHelp) drawHelpOverlay();
  finishFrame();
}

// Everything that has to happen at the very end of a frame.
void finishFrame() {
  if (clickPending) {                     // a click no button wanted = a click on the radar
    if (millis() - bootStart < BOOT_MS) bootStart = millis() - BOOT_MS;
    else if (clickRight) unlock("UNLOCK");
    else if (hoverTrack != null) lockOn(hoverTrack, "");
    clickPending = false;
  }
  if (hoverTrack != null) wantHand = true;
  if (wantHand != handShown) {
    cursor(wantHand ? HAND : ARROW);
    handShown = wantHand;
  }
  wantHand = false;
  if (snapRequested) {
    snapRequested = false;
    saveFrame(snapName());
  }
  autoSave();
}

void updateLayout() {
  topY = 46;
  botY = height - 28;
  colLX = 12;
  colLW = 252;
  colRW = 296;
  colRX = width - colRW - 12;
  areaX = colLX + colLW + 14;
  areaW = colRX - 14 - areaX;

  toolY = topY + 10;
  toolH = toolbarRows(areaW) * 34 - 6;

  // radar: as big as the centre column allows, sitting on the bottom bar
  float baseY = botY - 30;
  float minProfile = 70;
  scopeR = min(areaW / 2 - 48, baseY - (toolY + toolH + 10 + minProfile + 44));
  scopeR = max(scopeR, 90);
  cx = areaX + areaW / 2;

  profX = areaX;
  profW = areaW;
  profY = toolY + toolH + 10;
  float spaceAbove = baseY - scopeR - 44 - profY;     // room between toolbar and radar labels
  profH = min(165, spaceAbove - 8);
  float extra = spaceAbove - 8 - profH;                // centre the radar in what is left
  cy = baseY - max(0, extra) / 2;

  float[] lh = {222, 206, 108};
  float y = topY + 10;
  for (int i = 0; i < 3; i++) {
    lpY[i] = y;
    lpH[i] = lh[i];
    y += lh[i] + 10;
  }
  lpY[3] = y;
  lpH[3] = botY - 10 - y;
  rpY[0] = topY + 10;
  rpH[0] = 272;
  rpY[1] = rpY[0] + rpH[0] + 10;
  rpH[1] = botY - 10 - rpY[1];
}

void updateStats() {
  int now = millis();
  if (now - rateStamp >= 1000) {
    readRate = rateCount * 1000.0 / (now - rateStamp);
    rateCount = 0;
    rateStamp = now;
  }
}

PFont pickFont(String[] names) {
  String[] have = PFont.list();
  for (String n : names) {
    for (String h : have) {
      if (h.equalsIgnoreCase(n)) return createFont(h, 13, true);
    }
  }
  return createFont("Monospaced", 13, true);
}

// ---------------------------------------------------------------------
//  Input
// ---------------------------------------------------------------------
boolean clickPending = false, clickRight = false;
int clickX, clickY, lastWheel = 0;

void mousePressed() {
  clickPending = true;
  clickRight = (mouseButton == RIGHT);
  clickX = mouseX;
  clickY = mouseY;
}

void mouseWheel(MouseEvent e) {
  if (millis() - lastWheel < 40) return;
  lastWheel = millis();
  if (mouseX > areaX && mouseX < areaX + areaW && mouseY > profY + profH) {
    setRange(maxRange + (e.getCount() > 0 ? 10 : -10));
  }
}

void keyPressed() {
  if (key == ESC) {                 // don't quit on ESC, just close help
    key = 0;
    showHelp = false;
    return;
  }
  if (millis() - bootStart < BOOT_MS) bootStart = millis() - BOOT_MS;
  if (key == CODED) return;
  if (key == TAB) {
    lockNext();
    return;
  }
  char k = Character.toLowerCase(key);
  if (showHelp && k != 'h') showHelp = false;
  switch (k) {
    case '1': toggleFilter(1); break;
    case '2': toggleFilter(2); break;
    case '3': toggleFilter(3); break;
    case '4': toggleFilter(4); break;
    case '5': toggleFilter(5); break;
    case 'i': hideIgnored = !hideIgnored; markSettings(); break;
    case 'a': toggleAuto(); break;
    case 'n': lockNext(); break;
    case 'u': unlock("UNLOCK"); break;
    case '+': case '=': setRange(maxRange + 10); break;
    case '-': case '_': setRange(maxRange - 10); break;
    case '[': setSpeed(speedLevel - 1); break;
    case ']': setSpeed(speedLevel + 1); break;
    case 'p': setPaused(!scanPaused); break;
    case 'm': toggleSound(); break;
    case 'l': toggleRecording(); break;
    case 's': snapRequested = true; break;
    case 'c': clearAll(); break;
    case 'd': toggleSimulation(); break;
    case 'o': nextPort(); break;
    case 't': showTrails = !showTrails; markSettings(); break;
    case 'g': showLabels = !showLabels; markSettings(); break;
    case 'h': showHelp = !showHelp; break;
  }
}

// ---------------------------------------------------------------------
//  Settings changes (also sent to the Arduino)
// ---------------------------------------------------------------------
void setRange(int r) {
  int v = constrain(r, 10, 400);
  if (v == maxRange) return;
  maxRange = v;
  sendIfV4("M" + maxRange);
  markSettings();
}

void setSpeed(int level) {
  int v = constrain(level, 1, 5);
  if (v == speedLevel) return;
  speedLevel = v;
  sendIfV4("S" + SPEED_DELAY[speedLevel] + "," + SPEED_STEP[speedLevel]);
  logEvent("SPEED " + SPEED_NAME[speedLevel]);
  markSettings();
}

void setSector(int a, int b, String name) {
  sectorMin = a;
  sectorMax = b;
  sendIfV4("W" + a + "," + b);
  logEvent("SECTOR " + name + " " + a + "-" + b + "°");
  markSettings();
}

void setAlert(int cm) {
  alertCm = constrain(cm, 5, 100);
  markSettings();
}

void setPaused(boolean p) {
  scanPaused = p;
  sendIfV4(p ? "P1" : "P0");
  logEvent(p ? "SCAN PAUSED" : "SCAN RESUMED");
}

void toggleSound() {
  soundOn = !soundOn;
  logEvent(soundOn ? "SOUND ON" : "SOUND OFF");
  markSettings();
}

void toggleAuto() {
  autoTrack = !autoTrack;
  autoHoldUntil = 0;
  logEvent(autoTrack ? "AUTO-TRACK ON" : "AUTO-TRACK OFF");
  markSettings();
}

void toggleFilter(int i) {
  String name = "";
  boolean on = false;
  if (i == 1) { ignHuman = !ignHuman;   on = ignHuman;  name = "HUMANS"; }
  if (i == 2) { ignStatic = !ignStatic; on = ignStatic; name = "STATIC"; }
  if (i == 3) { ignSmall = !ignSmall;   on = ignSmall;  name = "SMALL"; }
  if (i == 4) { ignWall = !ignWall;     on = ignWall;   name = "WALLS/LARGE"; }
  if (i == 5) { ignMoving = !ignMoving; on = ignMoving; name = "MOVING"; }
  logEvent("IGNORE " + name + (on ? " ON" : " OFF"));
  markSettings();
}

void clearAll() {
  unlock("CLEAR");
  tracks.clear();
  blips.clear();
  openPlot.clear();
  pending = null;
  for (int i = 0; i <= 180; i++) memTime[i] = -999999;
  noiseRejected = 0;
  logEvent("DISPLAY CLEARED");
}
