// =====================================================================
//  SOUND  -  little synthesized beeps (no extra library needed).
//  Plays on its own thread so it can never slow the radar down.
//  Press M (or the SOUND button) to mute.
// =====================================================================

class SoundFX implements Runnable {
  boolean ok = false;
  SourceDataLine out;
  LinkedBlockingQueue<float[]> queue = new LinkedBlockingQueue<float[]>();
  final float RATE = 22050;
  int lastContact = 0, lastAlert = 0;

  SoundFX() {
    try {
      AudioFormat fmt = new AudioFormat(RATE, 16, 1, true, false);
      out = AudioSystem.getSourceDataLine(fmt);
      out.open(fmt, 8192);
      out.start();
      Thread th = new Thread(this, "aegis-sound");
      th.setDaemon(true);
      th.start();
      ok = true;
    } catch (Exception e) {
      ok = false;
      println("Sound disabled: " + e);
    }
  }

  void tone(float hz, float ms, float vol) {
    if (!ok || !soundOn || queue.size() > 6) return;
    queue.offer(new float[] {hz, ms, vol});
  }

  public void run() {
    while (true) {
      try {
        float[] t = queue.take();
        int n = (int) (RATE * t[1] / 1000);
        byte[] buf = new byte[n * 2];
        for (int i = 0; i < n; i++) {
          float env = min(1, min(i / 150.0, (n - i) / 600.0));     // soft attack + release
          float s = sin(TWO_PI * t[0] * i / RATE) * t[2] * env;
          int v = (int) (s * 32767);
          buf[2 * i] = (byte) (v & 0xff);
          buf[2 * i + 1] = (byte) ((v >> 8) & 0xff);
        }
        out.write(buf, 0, buf.length);
      } catch (InterruptedException ie) {
        return;
      } catch (Exception e) {
        // never let a sound problem stop the thread
      }
    }
  }

  void click()   { tone(2200, 14, 0.05); }
  void lock()    { tone(880, 70, 0.18); tone(1320, 120, 0.18); }
  void lost()    { tone(700, 90, 0.16); tone(420, 170, 0.16); }

  void contact() {
    if (millis() - lastContact < 400) return;
    lastContact = millis();
    tone(1500, 45, 0.10);
  }

  void alert() {
    if (millis() - lastAlert < 650) return;
    lastAlert = millis();
    tone(1050, 110, 0.20);
  }
}
