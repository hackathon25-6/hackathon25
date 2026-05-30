import ddf.minim.*;
import ddf.minim.analysis.*;

/**
 * analyzer.pde
 * 役割: WAV ファイルを FFT 解析して JSON プロファイルを生成する
 *
 * 操作方法:
 *   ↑↓        : ファイルリスト移動
 *   Enter      : 選択ファイルを解析して JSON 保存
 *   A          : 全ファイルを一括解析・保存
 *   R          : ファイルリストを再スキャン
 *   Q          : 終了
 *
 * 入力: ../aa/data/samples/*.wav
 * 出力: ../aa/data/profiles/<name>.json
 */

// ── 共有データパス ────────────────────────────────────
String SAMPLE_DIR;
String PROFILE_DIR;
int    lastSR = 44100;

// ── Minim ───────────────────────────────────────────
Minim minim;

// ── ファイルリスト ────────────────────────────────────
ArrayList<String> wavFiles = new ArrayList<String>();
int selIdx  = 0;
int scroll  = 0;
final int ROWS = 16;

// ── 解析結果 ─────────────────────────────────────────
SpectralAnalyzer analyzer = null;
String           statusMsg = "起動中...";

// ────────────────────────────────────────────────────
void setup() {
  size(1200, 820);
  textFont(createFont("Monospaced", 12));
  minim = new Minim(this);

  SAMPLE_DIR  = sketchPath("../aa/data/samples/");
  PROFILE_DIR = sketchPath("../aa/data/profiles/");
  new File(PROFILE_DIR).mkdirs();

  scanWAVFiles();
  statusMsg = (wavFiles.size() > 0)
    ? wavFiles.size() + " 件  [↑↓] 選択  [Enter] 解析・保存  [A] 全解析"
    : "WAV なし: " + SAMPLE_DIR;
}

// ────────────────────────────────────────────────────
void draw() {
  background(20);
  fill(255); textSize(18); textAlign(LEFT, TOP);
  text("Analyzer  —  WAV → FFT 解析 → JSON プロファイル生成", 20, 12);
  fill(140, 210, 140); textSize(12); textAlign(LEFT, TOP);
  text(statusMsg, 20, 42);

  drawFileList();
  if (analyzer != null && analyzer.analyzed) {
    drawSpectrum();
    drawHarmonicTable();
  }
  drawHelp();
}

// ── ファイルリストパネル ──────────────────────────────
void drawFileList() {
  int px = 20, py = 68, pw = 360, ph = height - 110;
  fill(25, 30, 40); stroke(55, 65, 95); strokeWeight(1);
  rect(px, py, pw, ph, 4);
  fill(110, 140, 200); textSize(11); textAlign(LEFT, TOP);
  text("WAV ファイル  (" + wavFiles.size() + " 件)", px + 6, py + 5);

  int lh = 22, ty = py + 24;
  for (int i = scroll; i < min(scroll + ROWS, wavFiles.size()); i++) {
    int row = i - scroll;
    boolean sel = (i == selIdx);

    String pName  = wavFiles.get(i).replaceAll("(?i)\\.wav$", "");
    boolean hasJSON = new File(PROFILE_DIR + pName + ".json").exists();

    if (sel) {
      fill(40, 65, 40); noStroke();
      rect(px + 2, ty + row * lh - 2, pw - 4, lh, 2);
    }

    color c = sel ? color(130, 235, 130) : (hasJSON ? color(100, 200, 155) : color(155));
    fill(c); textSize(11); textAlign(LEFT, TOP);
    text((sel ? "> " : (hasJSON ? "+ " : "  ")) + wavFiles.get(i),
         px + 8, ty + row * lh + 2);
  }

  // スクロールインジケーター
  if (wavFiles.size() > ROWS) {
    fill(80); textSize(10); textAlign(LEFT, BOTTOM);
    text((scroll + 1) + "〜" + min(scroll + ROWS, wavFiles.size())
       + " / " + wavFiles.size(), px + 6, py + ph - 4);
  }
}

// ── スペクトルパネル ──────────────────────────────────
void drawSpectrum() {
  final float DISPLAY_MAX = 6000;
  int px = 400, py = 68, pw = width - 420, ph = 270;

  fill(25, 30, 42); stroke(50, 60, 90); strokeWeight(1);
  rect(px, py, pw, ph, 4);
  fill(100, 130, 210); textSize(12); textAlign(LEFT, TOP);
  text("振幅スペクトル  f0 = " + nf(analyzer.f0, 0, 1) + " Hz"
     + "  |  " + analyzer.peakFreqs.length + " ピーク検出"
     + "  |  " + analyzer.FFT_SIZE + "pt FFT × " + analyzer.NUM_FRAMES + " フレーム",
       px + 8, py + 5);

  int gx = px + 38, gy = py + 26, gw = pw - 50, gh = ph - 38;

  // グリッド（振幅軸）
  for (int a = 0; a <= 100; a += 25) {
    float y = gy + gh - a * 0.01 * gh;
    stroke(50, 55, 70); strokeWeight(0.5); line(gx, y, gx + gw, y);
    fill(95); textSize(9); textAlign(RIGHT, CENTER); text(a + "%", gx - 3, y);
  }
  // グリッド（周波数軸）
  for (int f = 0; f <= (int)DISPLAY_MAX; f += 1000) {
    float x = gx + map(f, 0, DISPLAY_MAX, 0, gw);
    stroke(50, 55, 70); strokeWeight(0.5); line(x, gy, x, gy + gh);
    fill(105); textSize(9); textAlign(CENTER, TOP);
    text(f == 0 ? "0" : (f / 1000) + "k", x, gy + gh + 3);
  }

  // スペクトル面
  float freqRes = (float)analyzer.sampleRate / analyzer.FFT_SIZE;
  int   maxBin  = min(analyzer.avgSpectrum.length - 1, (int)(DISPLAY_MAX / freqRes));
  fill(55, 100, 175, 150); stroke(80, 150, 230); strokeWeight(1);
  beginShape();
  vertex(gx, gy + gh);
  for (int k = 0; k <= maxBin; k++) {
    float x = gx + map(k * freqRes, 0, DISPLAY_MAX, 0, gw);
    float y = gy + gh - analyzer.avgSpectrum[k] * gh;
    vertex(x, y);
  }
  vertex(gx + gw, gy + gh);
  endShape(CLOSE);

  // ピークマーカー
  for (int i = 0; i < analyzer.peakFreqs.length; i++) {
    float freq = analyzer.peakFreqs[i];
    if (freq > DISPLAY_MAX) break;
    float x  = gx + map(freq, 0, DISPLAY_MAX, 0, gw);
    float hh = analyzer.peakAmps[i] * gh;
    stroke(i == 0 ? color(255, 220, 60) : color(0, 210, 210), 200);
    strokeWeight(i == 0 ? 2.0 : 1.5);
    line(x, gy + gh, x, gy + gh - hh);
    fill(i == 0 ? color(255, 220, 60) : color(0, 210, 210), 190);
    textSize(9); textAlign(CENTER, BOTTOM);
    text(nf(freq, 0, 0) + "Hz", x, max(gy + gh - hh - 2, gy + 11));
  }

  fill(255, 220, 60); textSize(11); textAlign(RIGHT, TOP);
  text("f0 = " + nf(analyzer.f0, 0, 1) + " Hz", px + pw - 8, py + 6);
}

// ── 倍音テーブルパネル ────────────────────────────────
void drawHarmonicTable() {
  int px = 400, py = 348;

  fill(150); textSize(12); textAlign(LEFT, TOP);
  text("検出倍音  ( " + analyzer.peakFreqs.length + " 成分 )"
     + "   % = エネルギー比（合計100%）   φ = 位相(rad)  sin:零交差開始  cos:ピーク開始",
       px, py);

  float totalEnergy = 0;
  for (float a : analyzer.peakAmps) totalEnergy += a * a;

  int cols = 3, colW = (width - px - 20) / cols, lineH = 17;
  for (int i = 0; i < analyzer.peakFreqs.length; i++) {
    int   col = i % cols, row = i / cols;
    float x = px + col * colW;
    float y = py + 20 + row * lineH;
    if (y > height - 50) break;

    float  ph    = analyzer.peakPhases[i];
    String ptype = (abs(sin(ph)) < 0.4) ? "sin" : "cos";
    float  epct  = (totalEnergy > 0)
                 ? (analyzer.peakAmps[i] * analyzer.peakAmps[i] / totalEnergy * 100) : 0;

    fill(i == 0 ? color(255, 220, 60) : color(165));
    textSize(11); textAlign(LEFT, TOP);
    text(nf(i + 1, 2) + "倍 "
       + nf(analyzer.peakFreqs[i], 0, 0) + "Hz "
       + nf(epct, 0, 1) + "%  "
       + "φ" + (ph >= 0 ? "+" : "") + nf(ph, 1, 2) + "(" + ptype + ")",
       x, y);
  }
}

// ── 操作説明 ─────────────────────────────────────────
void drawHelp() {
  fill(90); textSize(11); textAlign(LEFT, BOTTOM);
  text("[ ↑↓ ] 選択移動   [ Enter ] 解析・JSON保存   [ A ] 全件解析   [ R ] 再スキャン   [ Q ] 終了",
       20, height - 8);
}

// ── WAV スキャン ──────────────────────────────────────
void scanWAVFiles() {
  wavFiles.clear();
  File dir = new File(SAMPLE_DIR);
  String[] files = dir.list();
  if (files == null) return;
  files = sort(files);
  for (String f : files) {
    if (f.toLowerCase().endsWith(".wav")) wavFiles.add(f);
  }
  selIdx = constrain(selIdx, 0, max(0, wavFiles.size() - 1));
  clampScroll();
}

// ── WAV 読み込み → 解析 → JSON 保存 ──────────────────
void loadAndAnalyze(int idx) {
  if (idx < 0 || idx >= wavFiles.size()) return;
  String fname = wavFiles.get(idx);
  statusMsg = "解析中: " + fname + " ...";
  redraw();

  float[] s = loadWAVSamples(SAMPLE_DIR + fname);
  if (s.length == 0) {
    statusMsg = "エラー: 読み込み失敗 (16/24bit PCM のみ対応) → " + fname;
    return;
  }

  analyzer = new SpectralAnalyzer();
  analyzer.analyze(s, lastSR);

  String pName = fname.replaceAll("(?i)\\.wav$", "");
  analyzer.saveProfileTo(pName, PROFILE_DIR);

  statusMsg = "完了: " + fname
            + "  f0=" + nf(analyzer.f0, 0, 1) + " Hz"
            + "  " + analyzer.peakFreqs.length + " 倍音"
            + "  → " + pName + ".json";
}

// ── キー操作 ──────────────────────────────────────────
void keyPressed() {
  if (keyCode == DOWN) {
    selIdx = min(selIdx + 1, wavFiles.size() - 1);
    clampScroll();
  }
  if (keyCode == UP) {
    selIdx = max(selIdx - 1, 0);
    clampScroll();
  }
  if (keyCode == ENTER || keyCode == RETURN) {
    loadAndAnalyze(selIdx);
  }
  if (key == 'a' || key == 'A') {
    for (int i = 0; i < wavFiles.size(); i++) loadAndAnalyze(i);
    statusMsg = "全 " + wavFiles.size() + " 件の解析・保存完了";
  }
  if (key == 'r' || key == 'R') {
    scanWAVFiles();
    statusMsg = "再スキャン完了: " + wavFiles.size() + " 件";
  }
  if (key == 'q' || key == 'Q') exit();
}

void clampScroll() {
  if (selIdx < scroll)          scroll = selIdx;
  if (selIdx >= scroll + ROWS)  scroll = selIdx - ROWS + 1;
  scroll = max(0, scroll);
}

// ── WAV パーサー ──────────────────────────────────────
float[] loadWAVSamples(String path) {
  byte[] bytes = loadBytes(path);
  if (bytes == null || bytes.length < 44) {
    println("WAV 読み込み失敗: " + path);
    return new float[0];
  }
  String riff = "" + (char)bytes[0] + (char)bytes[1] + (char)bytes[2]  + (char)bytes[3];
  String wave = "" + (char)bytes[8] + (char)bytes[9] + (char)bytes[10] + (char)bytes[11];
  if (!riff.equals("RIFF") || !wave.equals("WAVE")) {
    println("WAV フォーマットエラー: " + path);
    return new float[0];
  }

  int numCh = 1, bps = 16, dataOff = -1, dataSz = 0, pos = 12;
  while (pos < bytes.length - 8) {
    String tag = "" + (char)bytes[pos] + (char)bytes[pos+1]
                    + (char)bytes[pos+2] + (char)bytes[pos+3];
    int sz = readI32LE(bytes, pos + 4);
    if (tag.equals("fmt ")) {
      numCh  = readI16LE(bytes, pos + 10);
      lastSR = readI32LE(bytes, pos + 12);
      bps    = readI16LE(bytes, pos + 22);
    } else if (tag.equals("data")) {
      dataOff = pos + 8;
      dataSz  = sz;
      break;
    }
    pos += 8 + sz;
  }

  if (dataOff < 0 || (bps != 16 && bps != 24)) {
    println("非対応フォーマット (16/24bit PCM のみ): " + path);
    return new float[0];
  }

  int bytesPerSample = bps / 8;
  int frameSize      = numCh * bytesPerSample;
  int numFrames      = dataSz / frameSize;
  float[] out        = new float[numFrames];

  for (int i = 0; i < numFrames; i++) {
    int off = dataOff + i * frameSize;
    float sum = 0;
    for (int ch = 0; ch < numCh; ch++) {
      int co = off + ch * bytesPerSample;
      float sv;
      if (bps == 16) {
        short pcm = (short)((bytes[co + 1] << 8) | (bytes[co] & 0xFF));
        sv = pcm / 32768.0;
      } else {
        int pcm = ((bytes[co + 2]) << 16) | ((bytes[co + 1] & 0xFF) << 8) | (bytes[co] & 0xFF);
        sv = pcm / 8388608.0;
      }
      sum += sv;
    }
    out[i] = sum / numCh;
  }

  String shortName = path.substring(max(0, max(path.lastIndexOf('/'), path.lastIndexOf('\\')) + 1));
  println("WAV 読み込み: " + numFrames + " フレーム  " + bps + "bit  " + numCh + "ch  " + shortName);
  return out;
}

int readI32LE(byte[] b, int o) {
  return (b[o] & 0xFF) | ((b[o+1] & 0xFF) << 8) | ((b[o+2] & 0xFF) << 16) | ((b[o+3] & 0xFF) << 24);
}
int readI16LE(byte[] b, int o) {
  return (b[o] & 0xFF) | ((b[o+1] & 0xFF) << 8);
}

// ── 終了処理 ─────────────────────────────────────────
void stop() {
  minim.stop();
  super.stop();
}
