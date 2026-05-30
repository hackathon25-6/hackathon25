import ddf.minim.*;
import ddf.minim.analysis.*;
import ddf.minim.signals.*;

/**
 * synth.pde
 * 役割: JSON プロファイルを読み込み、加算合成で音を鳴らす
 *
 * 操作方法:
 *   ↑↓        : プロファイルリスト移動
 *   Enter      : 選択プロファイルを読み込む
 *   S          : 再生 / 停止（noteOn / noteOff）
 *   R          : プロファイルリストを再スキャン
 *   Q          : 終了
 *
 * 入力: ../aa/data/profiles/*.json
 */

// ── 共有データパス ────────────────────────────────────
String PROFILE_DIR;
int    SR = 44100;

// ── Minim ───────────────────────────────────────────
Minim         minim;
AudioOutput   synOut;
AdditiveSynth synth;

// ── プロファイルリスト ────────────────────────────────
ArrayList<String> jsonFiles = new ArrayList<String>();
int selIdx = 0, scroll = 0;
final int ROWS = 16;

// ── 現在ロード中のプロファイル ────────────────────────
InstrumentProfile currentProfile = null;
float[]           displayBuffer  = null;
String            statusMsg      = "起動中...";

// ────────────────────────────────────────────────────
void setup() {
  size(1200, 820);
  textFont(createFont("Monospaced", 12));

  minim  = new Minim(this);
  synOut = minim.getLineOut(Minim.STEREO, 512);
  SR     = (int)synOut.sampleRate();
  synth  = new AdditiveSynth((float)SR);
  synOut.addSignal(synth);

  PROFILE_DIR = sketchPath("../aa/data/profiles/");

  scanProfiles();
  if (jsonFiles.size() > 0) {
    loadAndSetProfile(0);
    statusMsg = jsonFiles.size() + " 件  [↑↓] 選択  [Enter] 読み込み  [S] 再生・停止";
  } else {
    statusMsg = "JSON なし  先に Analyzer を実行してください: " + PROFILE_DIR;
  }
}

// ────────────────────────────────────────────────────
void draw() {
  background(20);
  fill(255); textSize(18); textAlign(LEFT, TOP);
  text("Synth  —  JSON プロファイル → 加算合成 → 音出し", 20, 12);
  fill(140, 210, 140); textSize(12); textAlign(LEFT, TOP);
  text(statusMsg, 20, 42);

  drawProfileList();
  if (currentProfile != null) {
    drawSynthWaveform();
    drawHarmonicInfo();
  }
  drawHelp();
}

// ── プロファイルリストパネル ──────────────────────────
void drawProfileList() {
  int px = 20, py = 68, pw = 360, ph = height - 110;
  fill(25, 30, 40); stroke(55, 65, 95); strokeWeight(1);
  rect(px, py, pw, ph, 4);
  fill(110, 140, 200); textSize(11); textAlign(LEFT, TOP);
  text("プロファイル  (" + jsonFiles.size() + " 件)", px + 6, py + 5);

  int lh = 22, ty = py + 24;
  for (int i = scroll; i < min(scroll + ROWS, jsonFiles.size()); i++) {
    int row = i - scroll;
    boolean sel = (i == selIdx);
    boolean loaded = (currentProfile != null
      && jsonFiles.get(i).replaceAll("(?i)\\.json$", "").equals(currentProfile.name));

    if (sel) {
      fill(40, 65, 40); noStroke();
      rect(px + 2, ty + row * lh - 2, pw - 4, lh, 2);
    }

    color c = sel ? color(130, 235, 130) : (loaded ? color(100, 210, 160) : color(165));
    fill(c); textSize(11); textAlign(LEFT, TOP);
    text((sel ? "> " : (loaded ? "* " : "  "))
       + jsonFiles.get(i).replaceAll("(?i)\\.json$", ""),
         px + 8, ty + row * lh + 2);
  }

  if (jsonFiles.size() > ROWS) {
    fill(80); textSize(10); textAlign(LEFT, BOTTOM);
    text((scroll + 1) + "〜" + min(scroll + ROWS, jsonFiles.size()) + " / " + jsonFiles.size(),
         px + 6, py + ph - 4);
  }
}

// ── 合成波形パネル ────────────────────────────────────
void drawSynthWaveform() {
  boolean sp = synth.isPlaying();
  int px = 400, py = 68, pw = width - 420, ph = 165;

  fill(sp ? color(28, 42, 28) : color(28, 28, 42));
  stroke(sp ? color(60, 130, 60) : color(55, 55, 90));
  strokeWeight(1); rect(px, py, pw, ph, 4);

  fill(sp ? color(100, 210, 100) : color(120, 120, 190));
  textSize(12); textAlign(LEFT, TOP);
  text("合成波形  " + currentProfile.name
     + "  f0=" + nf(currentProfile.f0, 0, 1) + " Hz"
     + "  " + currentProfile.numHarmonics() + " 倍音",
       px + 8, py + 5);

  fill(sp ? color(80, 220, 80) : color(180, 80, 80));
  textSize(13); textAlign(RIGHT, TOP);
  text(sp ? "▶ PLAYING" : "■ STOPPED", px + pw - 8, py + 5);

  if (displayBuffer != null && displayBuffer.length > 0) {
    int midY  = py + ph / 2 + 10;
    int drawW = pw - 8;
    float scale = ph / 2 - 20;

    stroke(60, 65, 75); strokeWeight(1);
    line(px + 4, midY, px + pw - 4, midY);

    stroke(sp ? color(80, 225, 105) : color(100, 100, 210));
    strokeWeight(1.5); noFill();
    beginShape();
    for (int i = 0; i < drawW; i++) {
      int idx = (int)map(i, 0, drawW, 0, displayBuffer.length - 1);
      vertex(px + 4 + i, midY - constrain(displayBuffer[idx], -1, 1) * scale);
    }
    endShape();

    fill(120); textSize(10); textAlign(LEFT, BOTTOM);
    text("3 周期表示  (" + nf(3.0 / currentProfile.f0 * 1000, 0, 1) + " ms)", px + 8, py + ph - 4);
  }
}

// ── 倍音情報テーブル ──────────────────────────────────
void drawHarmonicInfo() {
  int px = 400, py = 244;
  fill(150); textSize(12); textAlign(LEFT, TOP);
  text("倍音構成  (" + currentProfile.numHarmonics() + " 成分)"
     + "   % = エネルギー比（合計100%）", px, py);

  float totalEnergy = 0;
  for (float a : currentProfile.amps) totalEnergy += a * a;

  int cols = 3, colW = (width - px - 20) / cols, lh = 17;
  for (int i = 0; i < currentProfile.freqs.length; i++) {
    int   col = i % cols, row = i / cols;
    float x = px + col * colW, y = py + 20 + row * lh;
    if (y > height - 50) break;

    float  epct  = (totalEnergy > 0)
                 ? (currentProfile.amps[i] * currentProfile.amps[i] / totalEnergy * 100) : 0;
    float  ph    = currentProfile.phases[i];
    String ptype = (abs(sin(ph)) < 0.4) ? "sin" : "cos";

    fill(i == 0 ? color(255, 220, 60) : color(165));
    textSize(11); textAlign(LEFT, TOP);
    text(nf(i + 1, 2) + "倍 "
       + nf(currentProfile.freqs[i], 0, 0) + "Hz "
       + nf(epct, 0, 1) + "%  "
       + "φ" + (ph >= 0 ? "+" : "") + nf(ph, 1, 2) + "(" + ptype + ")", x, y);
  }
}

// ── 操作説明 ─────────────────────────────────────────
void drawHelp() {
  fill(90); textSize(11); textAlign(LEFT, BOTTOM);
  text("[ ↑↓ ] 選択移動   [ Enter ] 読み込み   [ S ] 再生・停止   [ R ] 再スキャン   [ Q ] 終了",
       20, height - 8);
}

// ── プロファイルスキャン ──────────────────────────────
void scanProfiles() {
  jsonFiles.clear();
  File dir = new File(PROFILE_DIR);
  String[] files = dir.list();
  if (files == null) return;
  files = sort(files);
  for (String f : files) {
    if (f.toLowerCase().endsWith(".json")) jsonFiles.add(f);
  }
  selIdx = constrain(selIdx, 0, max(0, jsonFiles.size() - 1));
  clampScroll();
}

// ── プロファイル読み込み ──────────────────────────────
void loadAndSetProfile(int idx) {
  if (idx < 0 || idx >= jsonFiles.size()) return;
  selIdx = idx;
  String fname = jsonFiles.get(idx);
  String pName = fname.replaceAll("(?i)\\.json$", "");

  boolean wasPlaying = synth.isPlaying();
  synth.stop();

  currentProfile = new InstrumentProfile(pName, PROFILE_DIR + fname);
  synth.loadProfile(currentProfile);
  setEnvelopePreset(pName);

  float f0 = (currentProfile.f0 > 0) ? currentProfile.f0 : 440;
  int numDisp = max(256, (int)(3.0 * SR / f0));
  displayBuffer = synth.getDisplayBuffer(numDisp);

  if (wasPlaying) synth.noteOn();

  statusMsg = "ロード: " + pName
            + "  f0=" + nf(currentProfile.f0, 0, 1) + " Hz"
            + "  " + currentProfile.numHarmonics() + " 倍音"
            + "  [S] で再生";
}

// ── キー操作 ──────────────────────────────────────────
void keyPressed() {
  if (keyCode == DOWN) { selIdx = min(selIdx + 1, jsonFiles.size() - 1); clampScroll(); }
  if (keyCode == UP)   { selIdx = max(selIdx - 1, 0);                    clampScroll(); }

  if (keyCode == ENTER || keyCode == RETURN) loadAndSetProfile(selIdx);

  if (key == 's' || key == 'S') {
    if (currentProfile == null) return;
    if (synth.isPlaying()) { synth.noteOff(); statusMsg = "停止 (フェードアウト中)"; }
    else                   { synth.noteOn();  statusMsg = "再生中: " + currentProfile.name; }
  }

  if (key == 'r' || key == 'R') {
    scanProfiles();
    statusMsg = "再スキャン: " + jsonFiles.size() + " 件";
  }

  if (key == 'q' || key == 'Q') exit();
}

void clampScroll() {
  if (selIdx < scroll)          scroll = selIdx;
  if (selIdx >= scroll + ROWS)  scroll = selIdx - ROWS + 1;
  scroll = max(0, scroll);
}

// ── 楽器別 ADSR プリセット ────────────────────────────
void setEnvelopePreset(String name) {
  String f = name.toLowerCase();
  if (f.contains("drum")||f.contains("dram")||f.contains("hat")
   ||f.contains("snare")||f.contains("snea")||f.contains("kick")) {
    synth.setADSR(0.003, 0.20, 0.0,  0.08); synth.setSpectralDecay(0.15, 0.50);
  } else if (f.contains("piano")||f.contains("si")||f.contains("so")) {
    synth.setADSR(0.01,  0.25, 0.65, 0.5);  synth.setSpectralDecay(2.0,  0.75);
  } else if (f.contains("violin")||f.contains("cello")||f.contains("viola")) {
    synth.setADSR(0.08,  0.05, 0.90, 0.2);  synth.setSpectralDecay(10.0, 0.95);
  } else if (f.contains("flute")||f.contains("flut")) {
    synth.setADSR(0.06,  0.04, 0.88, 0.12); synth.setSpectralDecay(5.0,  0.88);
  } else {
    synth.setADSR(0.02,  0.10, 0.80, 0.3);  synth.setSpectralDecay(1.5,  0.80);
  }
}

// ── 終了処理 ─────────────────────────────────────────
void stop() {
  minim.stop();
  super.stop();
}
