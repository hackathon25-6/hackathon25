/**
 * visualizer.pde
 * 役割: 入力WAV波形と加算合成波形を同じスケールで並べて比較表示する
 *       音の再生は行わない（表示専用）
 *
 * 操作方法:
 *   ↑↓        : ファイルリスト移動
 *   Enter      : 選択ファイルを読み込んで表示
 *   R          : ファイルリストを再スキャン
 *   Q          : 終了
 *
 * 入力: ../aa/data/samples/*.wav
 *       ../aa/data/profiles/<name>.json  （なくても動作、比較不可になる）
 */

// ── 共有データパス ────────────────────────────────────
String SAMPLE_DIR;
String PROFILE_DIR;
int    lastSR = 44100;

// ── ファイルリスト ────────────────────────────────────
ArrayList<String> wavFiles = new ArrayList<String>();
int selIdx = 0, scroll = 0;
final int ROWS = 14;

// ── 表示データ ────────────────────────────────────────
float[]           wavSamples  = null;
float[]           synthBuffer = null;
InstrumentProfile profile     = null;
String            statusMsg   = "起動中...";

// ────────────────────────────────────────────────────
void setup() {
  size(1200, 820);
  textFont(createFont("Monospaced", 12));

  SAMPLE_DIR  = sketchPath("../aa/data/samples/");
  PROFILE_DIR = sketchPath("../aa/data/profiles/");

  scanWAVFiles();
  statusMsg = (wavFiles.size() > 0)
    ? wavFiles.size() + " 件  [↑↓] 選択  [Enter] 読み込み・表示"
    : "WAV なし: " + SAMPLE_DIR;
}

// ────────────────────────────────────────────────────
void draw() {
  background(20);
  fill(255); textSize(18); textAlign(LEFT, TOP);
  text("Visualizer  —  入力波形 vs 合成波形 比較表示", 20, 12);
  fill(140, 210, 140); textSize(12); textAlign(LEFT, TOP);
  text(statusMsg, 20, 42);

  drawFileList();
  if (wavSamples != null) {
    drawWaveformComparison();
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
    String  pName   = wavFiles.get(i).replaceAll("(?i)\\.wav$", "");
    boolean hasJSON = new File(PROFILE_DIR + pName + ".json").exists();

    if (sel) {
      fill(40, 65, 40); noStroke();
      rect(px + 2, ty + row * lh - 2, pw - 4, lh, 2);
    }
    fill(sel ? color(130, 235, 130) : (hasJSON ? color(100, 200, 155) : color(155)));
    textSize(11); textAlign(LEFT, TOP);
    text((sel ? "> " : (hasJSON ? "+ " : "  ")) + wavFiles.get(i),
         px + 8, ty + row * lh + 2);

    if (!hasJSON) {
      fill(160, 100, 80); textSize(9); textAlign(RIGHT, TOP);
      text("JSON なし", px + pw - 8, ty + row * lh + 4);
    }
  }

  if (wavFiles.size() > ROWS) {
    fill(80); textSize(10); textAlign(LEFT, BOTTOM);
    text((scroll + 1) + "〜" + min(scroll + ROWS, wavFiles.size()) + " / " + wavFiles.size(),
         px + 6, py + ph - 4);
  }
}

// ── 波形比較パネル ────────────────────────────────────
void drawWaveformComparison() {
  int px = 400, py = 68, pw = width - 420, ph = 230;

  fill(25, 30, 40); stroke(50, 60, 90); strokeWeight(1);
  rect(px, py, pw, ph, 4);

  // タイトル + 凡例
  fill(200); textSize(12); textAlign(LEFT, TOP);
  text("波形比較  ( 3 周期表示 )", px + 8, py + 5);
  fill(220, 130, 50);  textSize(11); text("─ 入力 WAV", px + 145, py + 5);
  fill(100, 210, 255); textSize(11); text("─ 合成",     px + 240, py + 5);

  if (profile == null || synthBuffer == null) {
    fill(150, 110, 80); textSize(12); textAlign(CENTER, CENTER);
    text("JSON プロファイルがありません\nAnalyzer で先に解析してください", px + pw / 2, py + ph / 2);
    return;
  }

  int   midY   = py + ph / 2 + 10;
  int   drawW  = pw - 8;
  int   numDisp = synthBuffer.length;
  float scale  = ph / 2 - 22;

  // オンセット検出（最初に 5% を超える位置）
  float globalPeak = 0;
  for (float s : wavSamples) globalPeak = max(globalPeak, abs(s));
  int startIdx = 0;
  for (int i = 0; i < wavSamples.length - numDisp; i++) {
    if (abs(wavSamples[i]) > globalPeak * 0.05) {
      startIdx = max(0, i - (int)(0.005 * lastSR));
      break;
    }
  }

  // 共通ピーク正規化
  float peak = 0;
  for (int i = 0; i < numDisp; i++) {
    int idx = startIdx + i;
    if (idx < wavSamples.length) peak = max(peak, abs(wavSamples[idx]));
  }
  for (float s : synthBuffer) peak = max(peak, abs(s));
  float norm = (peak > 0) ? (1.0 / peak) : 1.0;

  // 中心線
  stroke(60, 65, 75); strokeWeight(1);
  line(px + 4, midY, px + pw - 4, midY);

  // 入力波形（オレンジ・背面）
  stroke(220, 130, 50, 200); strokeWeight(1.2); noFill();
  beginShape();
  for (int i = 0; i < drawW; i++) {
    int idx = startIdx + (int)map(i, 0, drawW, 0, numDisp - 1);
    if (idx >= wavSamples.length) break;
    vertex(px + 4 + i, midY - constrain(wavSamples[idx] * norm, -1, 1) * scale);
  }
  endShape();

  // 合成波形（シアン・前面）
  stroke(100, 210, 255, 220); strokeWeight(1.5); noFill();
  beginShape();
  for (int i = 0; i < drawW; i++) {
    int idx = (int)map(i, 0, drawW, 0, numDisp - 1);
    vertex(px + 4 + i, midY - constrain(synthBuffer[idx] * norm, -1, 1) * scale);
  }
  endShape();

  fill(120); textSize(10); textAlign(LEFT, BOTTOM);
  text("3 周期  (" + nf(3.0 / profile.f0 * 1000, 0, 1) + " ms)"
     + "  入力開始: " + nf((float)startIdx / lastSR, 0, 3) + "s"
     + "  f0=" + nf(profile.f0, 0, 1) + " Hz"
     + "  " + profile.numHarmonics() + " 倍音",
       px + 8, py + ph - 4);
}

// ── 倍音テーブル ──────────────────────────────────────
void drawHarmonicTable() {
  if (profile == null) return;
  int px = 400, py = 308;

  fill(150); textSize(12); textAlign(LEFT, TOP);
  text("倍音構成  (" + profile.numHarmonics() + " 成分)"
     + "   % = エネルギー比（合計100%）   φ = 位相(rad)", px, py);

  float totalEnergy = 0;
  for (float a : profile.amps) totalEnergy += a * a;

  int cols = 3, colW = (width - px - 20) / cols, lh = 17;
  for (int i = 0; i < profile.freqs.length; i++) {
    int   col = i % cols, row = i / cols;
    float x = px + col * colW, y = py + 20 + row * lh;
    if (y > height - 50) break;

    float  epct  = (totalEnergy > 0)
                 ? (profile.amps[i] * profile.amps[i] / totalEnergy * 100) : 0;
    float  ph    = profile.phases[i];
    String ptype = (abs(sin(ph)) < 0.4) ? "sin" : "cos";

    fill(i == 0 ? color(255, 220, 60) : color(165));
    textSize(11); textAlign(LEFT, TOP);
    text(nf(i + 1, 2) + "倍 "
       + nf(profile.freqs[i], 0, 0) + "Hz "
       + nf(epct, 0, 1) + "%  "
       + "φ" + (ph >= 0 ? "+" : "") + nf(ph, 1, 2) + "(" + ptype + ")", x, y);
  }
}

// ── 操作説明 ─────────────────────────────────────────
void drawHelp() {
  fill(90); textSize(11); textAlign(LEFT, BOTTOM);
  text("[ ↑↓ ] 選択移動   [ Enter ] 読み込み・表示   [ R ] 再スキャン   [ Q ] 終了",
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

// ── WAV + JSON 読み込み ───────────────────────────────
void loadSelected(int idx) {
  if (idx < 0 || idx >= wavFiles.size()) return;
  selIdx = idx;
  String fname = wavFiles.get(idx);
  statusMsg = "読み込み中: " + fname + " ...";
  redraw();

  wavSamples = loadWAVSamples(SAMPLE_DIR + fname);
  if (wavSamples.length == 0) {
    statusMsg = "エラー: 読み込み失敗 (16/24bit PCM のみ対応) → " + fname;
    return;
  }

  String pName    = fname.replaceAll("(?i)\\.wav$", "");
  String jsonPath = PROFILE_DIR + pName + ".json";

  if (new File(jsonPath).exists()) {
    profile     = new InstrumentProfile(pName, jsonPath);
    int numDisp = max(256, (int)(3.0 * lastSR / max(profile.f0, 1)));
    synthBuffer = computeSynthBuffer(profile, lastSR, numDisp);
    statusMsg   = fname
                + "  f0=" + nf(profile.f0, 0, 1) + " Hz"
                + "  " + profile.numHarmonics() + " 倍音";
  } else {
    profile     = null;
    synthBuffer = null;
    statusMsg   = fname + "  ( JSON なし — Analyzer で解析してください )";
  }
}

// ── 合成波形計算（Minim 不要・AdditiveSynth.getDisplayBuffer と同ロジック）──
float[] computeSynthBuffer(InstrumentProfile p, int sr, int numSamples) {
  float[] buf = new float[numSamples];
  if (p == null || p.freqs == null || p.freqs.length == 0) return buf;

  float ampSum = 0;
  for (float a : p.amps) ampSum += a;
  float masterAmp = (ampSum > 0) ? (0.8 / ampSum) : 0.8;

  float[] ph = p.phases.clone();
  for (int n = 0; n < numSamples; n++) {
    float s = 0;
    for (int h = 0; h < p.freqs.length; h++) {
      s += p.amps[h] * sin(ph[h]);
      ph[h] += TWO_PI * p.freqs[h] / sr;
      if (ph[h] > TWO_PI) ph[h] -= TWO_PI;
    }
    buf[n] = constrain(s * masterAmp, -1.0, 1.0);
  }
  return buf;
}

// ── キー操作 ──────────────────────────────────────────
void keyPressed() {
  if (keyCode == DOWN) { selIdx = min(selIdx + 1, wavFiles.size() - 1); clampScroll(); }
  if (keyCode == UP)   { selIdx = max(selIdx - 1, 0);                    clampScroll(); }
  if (keyCode == ENTER || keyCode == RETURN) loadSelected(selIdx);
  if (key == 'r' || key == 'R') { scanWAVFiles(); statusMsg = "再スキャン: " + wavFiles.size() + " 件"; }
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
  if (bytes == null || bytes.length < 44) { println("WAV 読み込み失敗: " + path); return new float[0]; }
  String riff = "" + (char)bytes[0] + (char)bytes[1] + (char)bytes[2]  + (char)bytes[3];
  String wave = "" + (char)bytes[8] + (char)bytes[9] + (char)bytes[10] + (char)bytes[11];
  if (!riff.equals("RIFF") || !wave.equals("WAVE")) { println("WAV フォーマットエラー"); return new float[0]; }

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

  int bytesPerSample = bps / 8, frameSize = numCh * bytesPerSample;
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
  String n = path.substring(max(0, max(path.lastIndexOf('/'), path.lastIndexOf('\\')) + 1));
  println("WAV: " + numFrames + " フレーム  " + bps + "bit  " + numCh + "ch  " + n);
  return out;
}

int readI32LE(byte[] b, int o) {
  return (b[o] & 0xFF) | ((b[o+1] & 0xFF) << 8) | ((b[o+2] & 0xFF) << 16) | ((b[o+3] & 0xFF) << 24);
}
int readI16LE(byte[] b, int o) {
  return (b[o] & 0xFF) | ((b[o+1] & 0xFF) << 8);
}
