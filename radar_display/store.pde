// =====================================================================
//  STORE  -  saved settings, CSV recording, screenshots, event log
// =====================================================================

final String SETTINGS_FILE = "aegis-settings.txt";
boolean settingsDirty = false;
int settingsSavedAt = 0;
boolean snapRequested = false;
PrintWriter logWriter = null;
ArrayList<String> events = new ArrayList<String>();

void loadSettings() {
  File f = new File(sketchPath(SETTINGS_FILE));
  if (!f.exists()) return;
  String[] lines = loadStrings(f.getAbsolutePath());
  if (lines == null) return;
  for (String ln : lines) {
    String[] kv = split(ln, '=');
    if (kv.length != 2) continue;
    String k = trim(kv[0]), v = trim(kv[1]);
    boolean b = v.equals("1");
    if (k.equals("range")) maxRange = constrain(int(v), 10, 400);
    else if (k.equals("speed")) speedLevel = constrain(int(v), 1, 5);
    else if (k.equals("sectorMin")) sectorMin = constrain(int(v), 10, 160);
    else if (k.equals("sectorMax")) sectorMax = constrain(int(v), 20, 170);
    else if (k.equals("alert")) alertCm = constrain(int(v), 5, 100);
    else if (k.equals("ignHuman")) ignHuman = b;
    else if (k.equals("ignStatic")) ignStatic = b;
    else if (k.equals("ignSmall")) ignSmall = b;
    else if (k.equals("ignWall")) ignWall = b;
    else if (k.equals("ignMoving")) ignMoving = b;
    else if (k.equals("hideIgnored")) hideIgnored = b;
    else if (k.equals("autoTrack")) autoTrack = b;
    else if (k.equals("sound")) soundOn = b;
    else if (k.equals("trails")) showTrails = b;
    else if (k.equals("labels")) showLabels = b;
  }
  if (sectorMax - sectorMin < 10) {
    sectorMin = 15;
    sectorMax = 165;
  }
}

void saveSettings() {
  String[] s = {
    "range=" + maxRange,
    "speed=" + speedLevel,
    "sectorMin=" + sectorMin,
    "sectorMax=" + sectorMax,
    "alert=" + alertCm,
    "ignHuman=" + (ignHuman ? 1 : 0),
    "ignStatic=" + (ignStatic ? 1 : 0),
    "ignSmall=" + (ignSmall ? 1 : 0),
    "ignWall=" + (ignWall ? 1 : 0),
    "ignMoving=" + (ignMoving ? 1 : 0),
    "hideIgnored=" + (hideIgnored ? 1 : 0),
    "autoTrack=" + (autoTrack ? 1 : 0),
    "sound=" + (soundOn ? 1 : 0),
    "trails=" + (showTrails ? 1 : 0),
    "labels=" + (showLabels ? 1 : 0)
  };
  try {
    saveStrings(sketchPath(SETTINGS_FILE), s);
  } catch (Exception e) {
    println("Could not save settings: " + e);
  }
}

void markSettings() {
  settingsDirty = true;
}

void autoSave() {
  if (settingsDirty && millis() - settingsSavedAt > 1000) {
    saveSettings();
    settingsDirty = false;
    settingsSavedAt = millis();
  }
  if (logWriter != null && frameCount % 120 == 0) logWriter.flush();
}

String stamp() {
  return year() + nf(month(), 2) + nf(day(), 2) + "-" + nf(hour(), 2) + nf(minute(), 2) + nf(second(), 2);
}

String snapName() {
  String name = "screenshots/aegis-" + stamp() + ".png";
  logEvent("SNAPSHOT SAVED");
  return name;
}

void toggleRecording() {
  if (logWriter == null) {
    String name = "logs/aegis-" + stamp() + ".csv";
    logWriter = createWriter(name);
    logWriter.println("time_ms,type,angle_deg,distance_cm,info");
    logEvent("REC -> " + name);
  } else {
    logWriter.flush();
    logWriter.close();
    logWriter = null;
    logEvent("REC SAVED");
  }
}

void logEvent(String s) {
  events.add(0, nf(hour(), 2) + ":" + nf(minute(), 2) + ":" + nf(second(), 2) + "  " + s);
  while (events.size() > 60) events.remove(events.size() - 1);
  if (logWriter != null) logWriter.println(millis() + ",EVENT,,," + s.replace(',', ' '));
}

void exit() {
  if (logWriter != null) {
    logWriter.flush();
    logWriter.close();
    logWriter = null;
  }
  saveSettings();
  super.exit();
}
