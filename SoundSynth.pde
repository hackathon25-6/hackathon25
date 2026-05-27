import ddf.minim.*;
import ddf.minim.analysis.*;
import ddf.minim.effects.*;
import ddf.minim.signals.*;
import ddf.minim.spi.*;
import ddf.minim.ugens.*;

/**
 * SoundSynth.pde
 * メインスケッチ - Phase 4: 複数楽器プロファイル・切替 UI
 *
 * 操作方法:
 *   1〜9    : 楽器切替（ボタンクリックでも可）
 *   Space   : WAV 再生 / 停止
 *   R       : WAV 先頭に巻き戻し
 *   S       : 合成音 再生 / 停止
 *   A       : 現在の楽器を再解析（JSON 上書き保存）
 */

import ddf.minim.*;
import ddf.minim.analysis.*;

// ── 定数 ────────────────────────────────────────────
final int    WAVEFORM_H       = 90;
final String SAMPLE_DIR       = "samples/";
final int    SAMPLE_RATE      = 44100;
final float  TEST_DURATION    = 2.0;
final float  DISPLAY_MAX_FREQ = 6000;  // スペクトル表示最大周波数 (Hz)

// ── Minim ───────────────────────────────────────────
Minim       minim;
AudioPlayer player;
AudioOutput synOut;

// ── 楽器リスト（全楽器をキャッシュ）─────────────────
ArrayList<String>            wavFileNames;    // "piano_A4.wav" etc.
ArrayList<float[]>           allSamplesList;  // WAV の全サンプルデータ
ArrayList<SpectralAnalyzer>  analyzers;       // 楽器ごとの FFT 解析結果
ArrayList<InstrumentProfile> profiles;        // 楽器ごとの倍音プロファイル

// ── 現在選択中の楽器（参照）─────────────────────────
int               currentIdx = 0;
SpectralAnalyzer  analyzer;
InstrumentProfile profile;
float[]           allSamples;

// ── 合成系 ───────────────────────────────────────────
AdditiveSynth synth;
float[]       synthDisplayBuffer;

// ── 楽器セレクターボタン（mousePressed 用）───────────
int[] btnX, btnY, btnW, btnH;

// ── フラグ ───────────────────────────────────────────
boolean initialized   = false;
String  statusMessage = "初期化中...";

// ── WAV 読み込み時の実際のサンプルレート ─────────────
int lastWAVSampleRate = SAMPLE_RATE;

// ────────────────────────────────────────────────────
void setup() {
  size(1200, 800);
  background(20);
  textFont(createFont("Monospaced", 13));

  minim  = new Minim(this);
  synOut = minim.getLineOut(Minim.STEREO, 512);
  synth  = new AdditiveSynth((float)synOut.sampleRate());
  synOut.addSignal(synth);

  // テスト用楽器 WAV を生成（存在しない場合のみ）
  ensureTestWAVs();

  // WAV をスキャン → 解析 → プロファイル構築（全楽器を一括処理）
  initInstruments();

  if (profiles.size() > 0) {
    switchInstrument(0);
    initialized   = true;
    statusMessage = profiles.size() + " 楽器読み込み完了"
                  + "  |  現在: " + displayName(wavFileNames.get(0))
                  + "  |  S キーで合成音再生";
  } else {
    statusMessage = "エラー: WAV ファイルが見つかりません ( data/samples/ を確認してください )";
  }
}

// ── テスト楽器 WAV を生成（存在しない場合のみ）─────────
void ensureTestWAVs() {
  // 楽器ごとの倍音振幅パターン（ピアノ・バイオリン・フルート）
  float[] pianoAmps  = { 1.00, 0.60, 0.40, 0.25, 0.15, 0.10, 0.07, 0.04 };
  float[] violinAmps = { 1.00, 0.90, 0.80, 0.70, 0.55, 0.40, 0.28, 0.20, 0.14, 0.09 };
  float[] fluteAmps  = { 1.00, 0.25, 0.06, 0.02, 0.01 };

  String[][] specs = {
    { "piano_A4.wav",  "440" },
    { "violin_A4.wav", "440" },
    { "flute_A4.wav",  "440" }
  };
  float[][] harmTable = { pianoAmps, violinAmps, fluteAmps };

  for (int i = 0; i < specs.length; i++) {
    String path = dataPath(SAMPLE_DIR + specs[i][0]);
    if (!new File(path).exists()) {
      statusMessage = specs[i][0] + " を生成中 ...";
      redraw();
      generateTestWAV(path, float(specs[i][1]), harmTable[i]);
    }
  }
}

// ── WAV スキャン → FFT 解析 → プロファイル生成 ───────
void initInstruments() {
  wavFileNames   = new ArrayList<String>();
  allSamplesList = new ArrayList<float[]>();
  analyzers      = new ArrayList<SpectralAnalyzer>();
  profiles       = new ArrayList<InstrumentProfile>();

  File samplesDir = new File(dataPath(SAMPLE_DIR));
  String[] allFiles = samplesDir.list();
  if (allFiles == null || allFiles.length == 0) return;

  allFiles = sort(allFiles);  // 名前順に並べて順番を安定させる

  for (String fname : allFiles) {
    if (!fname.toLowerCase().endsWith(".wav")) continue;

    String wavPath = dataPath(SAMPLE_DIR + fname);
    String pName   = fname.replaceAll("(?i)\\.wav$", "");

    float[] samples = loadWAVSamples(wavPath);
    if (samples.length == 0) continue;

    SpectralAnalyzer az = new SpectralAnalyzer();
    az.analyze(samples, lastWAVSampleRate);
    az.saveProfile(pName);

    InstrumentProfile ip = new InstrumentProfile(pName, az);

    wavFileNames.add(fname);
    allSamplesList.add(samples);
    analyzers.add(az);
    profiles.add(ip);

    println("登録: " + fname + "  f0=" + nf(az.f0, 0, 1) + " Hz  " + ip.numHarmonics() + " 倍音");
  }
}

// ── 楽器切替（全 UI・合成エンジンを同期）────────────
void switchInstrument(int idx) {
  if (idx < 0 || idx >= profiles.size()) return;
  currentIdx = idx;
  analyzer   = analyzers.get(idx);
  profile    = profiles.get(idx);
  allSamples = allSamplesList.get(idx);

  // WAV プレーヤーを新しいファイルに差し替え
  if (player != null) player.close();
  try {
    player = minim.loadFile(SAMPLE_DIR + wavFileNames.get(idx), 2048);
  } catch (Exception e) {
    println("WAV プレーヤーエラー: " + e.getMessage());
    player = null;
  }

  // 合成エンジンにプロファイルをロード（再生中なら継続）
  boolean wasPlaying = synth.isPlaying();
  synth.pause();
  synth.loadProfile(profile);
  synthDisplayBuffer = synth.getDisplayBuffer(synthDisplaySamples());
  if (wasPlaying) { synth.reset(); synth.play(); }

  statusMessage = "楽器: " + displayName(wavFileNames.get(idx))
                + "  |  f0=" + nf(analyzer.f0, 0, 1) + " Hz"
                + "  |  " + profile.numHarmonics() + " 倍音";
}

/** ファイル名を表示名に変換（例: violin_A4.wav → Violin A4）*/
String displayName(String fname) {
  String base = fname.replaceAll("(?i)\\.wav$", "");
  String[] parts = base.split("_");
  StringBuilder sb = new StringBuilder();
  for (String p : parts) {
    if (p.length() > 0) sb.append(Character.toUpperCase(p.charAt(0))).append(p.substring(1)).append(" ");
  }
  return sb.toString().trim();
}

/** 合成波形表示用サンプル数（f0 の 3 周期分）*/
int synthDisplaySamples() {
  float f0 = (analyzer != null && analyzer.f0 > 0) ? analyzer.f0 : 440;
  return max(256, (int)(3.0 * synOut.sampleRate() / f0));
}

// ────────────────────────────────────────────────────
void draw() {
  background(20);

  // タイトル
  fill(255); textSize(20); textAlign(LEFT, TOP);
  text("音源解析・合成システム  [Phase 4: 楽器切替 UI]", 20, 16);

  fill(140, 210, 140); textSize(13);
  text(statusMessage, 20, 50);

  if (!initialized) return;

  drawInstrumentSelector();
  if (allSamples != null) drawWaveform();
  if (analyzer   != null) drawSpectrum();
                          drawSynthPanel();
  if (analyzer   != null) drawHarmonicTable();
  drawInstructions();
}

// ── 楽器セレクターパネル ──────────────────────────────
void drawInstrumentSelector() {
  int px = 20, py = 78, pw = width - 40, ph = 48;
  int n  = profiles.size();
  if (n == 0) return;

  fill(25, 28, 42); stroke(50, 60, 90); strokeWeight(1);
  rect(px, py, pw, ph, 5);

  fill(100, 130, 210); textSize(11); textAlign(LEFT, TOP);
  text("楽器セレクター  ( 数字キー 1〜" + min(n, 9) + " / クリックで切替 )", px + 8, py + 4);

  // ボタン領域を計算してグローバル配列に保存（mousePressed で使用）
  int margin = 6;
  int bw = (pw - 16 - margin * (n - 1)) / n;
  int bh = ph - 22;
  btnX = new int[n]; btnY = new int[n]; btnW = new int[n]; btnH = new int[n];

  for (int i = 0; i < n; i++) {
    int bx = px + 8 + i * (bw + margin);
    int by = py + 18;
    btnX[i] = bx; btnY[i] = by; btnW[i] = bw; btnH[i] = bh;

    boolean sel = (i == currentIdx);
    fill(sel ? color(45, 85, 45) : color(32, 35, 52));
    stroke(sel ? color(80, 185, 80) : color(58, 63, 85));
    strokeWeight(sel ? 2.0 : 1.0);
    rect(bx, by, bw, bh, 4);

    String label = (i + 1) + ": " + displayName(wavFileNames.get(i));
    fill(sel ? color(130, 235, 130) : color(155));
    textSize(11); textAlign(CENTER, CENTER);
    text(label, bx + bw / 2, by + bh / 2);
  }
}

// ── 入力波形パネル ────────────────────────────────────
void drawWaveform() {
  int px = 20, py = 134, pw = width - 40, ph = WAVEFORM_H;

  fill(28, 38, 28); stroke(55, 90, 55); strokeWeight(1);
  rect(px, py, pw, ph, 5);

  fill(100, 190, 100); textSize(12); textAlign(LEFT, TOP);
  text("入力波形  ( " + wavFileNames.get(currentIdx) + " )", px + 8, py + 5);

  int midY = py + ph / 2;
  stroke(55, 75, 55); strokeWeight(1);
  line(px + 4, midY, px + pw - 4, midY);

  stroke(70, 200, 110); strokeWeight(1.2); noFill();
  beginShape();
  int drawW = pw - 8;
  for (int i = 0; i < drawW; i++) {
    int   idx = (int)map(i, 0, drawW, 0, allSamples.length - 1);
    float s   = constrain(allSamples[idx], -1.0, 1.0);
    vertex(px + 4 + i, midY - s * (ph / 2 - 8));
  }
  endShape();

  // 解析区間マーカー（黄色）
  float startFrac = analyzer.ANALYSIS_START / TEST_DURATION;
  float endFrac   = analyzer.ANALYSIS_END   / TEST_DURATION;
  int   mx1 = px + 4 + (int)(startFrac * drawW);
  int   mx2 = px + 4 + (int)(endFrac   * drawW);
  noFill(); stroke(255, 200, 50, 100); strokeWeight(1);
  rect(mx1, py + 2, mx2 - mx1, ph - 4);
  fill(255, 200, 50, 200); textSize(10); textAlign(LEFT, TOP);
  text("解析区間", mx1 + 3, py + 5);
}

// ── 振幅スペクトルパネル ──────────────────────────────
void drawSpectrum() {
  int px = 20, py = 232, pw = width - 40, ph = 208;

  fill(25, 30, 42); stroke(50, 60, 90); strokeWeight(1);
  rect(px, py, pw, ph, 5);

  fill(100, 130, 210); textSize(12); textAlign(LEFT, TOP);
  text("振幅スペクトル  ( 0 〜 " + (int)DISPLAY_MAX_FREQ + " Hz"
     + "  |  " + analyzer.FFT_SIZE + " pt FFT × " + analyzer.NUM_FRAMES + " フレーム )",
       px + 8, py + 5);

  int gx = px + 40, gy = py + 24, gw = pw - 52, gh = ph - 36;

  // グリッド
  for (int a = 0; a <= 100; a += 25) {
    float y = gy + gh - a * 0.01 * gh;
    stroke(50, 55, 70); strokeWeight(0.5); line(gx, y, gx + gw, y);
    fill(100); textSize(10); textAlign(RIGHT, CENTER); text(a + "%", gx - 3, y);
  }
  fill(110); textSize(10); textAlign(CENTER, TOP);
  for (int f = 0; f <= (int)DISPLAY_MAX_FREQ; f += 1000) {
    float x = gx + map(f, 0, DISPLAY_MAX_FREQ, 0, gw);
    stroke(50, 55, 70); strokeWeight(0.5); line(x, gy, x, gy + gh);
    text(f == 0 ? "0" : (f / 1000) + "k Hz", x, gy + gh + 3);
  }

  // スペクトル（塗りつぶし面）
  float freqRes = (float)analyzer.sampleRate / analyzer.FFT_SIZE;
  int   maxBin  = min(analyzer.avgSpectrum.length - 1, (int)(DISPLAY_MAX_FREQ / freqRes));
  fill(55, 100, 175, 160); stroke(80, 150, 230); strokeWeight(1);
  beginShape();
  vertex(gx, gy + gh);
  for (int k = 0; k <= maxBin; k++) {
    float x = gx + map(k * freqRes, 0, DISPLAY_MAX_FREQ, 0, gw);
    float y = gy + gh - analyzer.avgSpectrum[k] * gh;
    vertex(x, y);
  }
  vertex(gx + gw, gy + gh);
  endShape(CLOSE);

  // 倍音マーカー
  for (int i = 0; i < analyzer.peakFreqs.length; i++) {
    float freq = analyzer.peakFreqs[i];
    if (freq > DISPLAY_MAX_FREQ) break;
    float x     = gx + map(freq, 0, DISPLAY_MAX_FREQ, 0, gw);
    float lineH = analyzer.peakAmps[i] * gh;
    stroke(i == 0 ? color(255, 220, 60) : color(0, 210, 210), 210);
    strokeWeight(i == 0 ? 2.0 : 1.5);
    line(x, gy + gh, x, gy + gh - lineH);
    fill(i == 0 ? color(255, 220, 60) : color(0, 210, 210), 200);
    textSize(9); textAlign(CENTER, BOTTOM);
    float lbY = gy + gh - lineH - (i % 2 == 0 ? 3 : 13);
    text(nf(freq, 0, 0) + "Hz", x, max(lbY, gy + 11));
  }

  fill(255, 220, 60); textSize(12); textAlign(RIGHT, TOP);
  text("f0 = " + nf(analyzer.f0, 0, 1) + " Hz", px + pw - 8, py + 6);
}

// ── 合成波形パネル ────────────────────────────────────
void drawSynthPanel() {
  int px = 20, py = 448, pw = width - 40, ph = 138;

  boolean sp = (synth != null && synth.isPlaying());
  fill(sp ? color(28, 42, 28) : color(28, 28, 42));
  stroke(sp ? color(60, 130, 60) : color(55, 55, 90));
  strokeWeight(1); rect(px, py, pw, ph, 5);

  String lbl = "加算合成波形  ( "
             + synth.getProfileName() + "  |  "
             + synth.numHarmonics() + " 倍音  |  "
             + "masterAmp=" + nf(synth.masterAmp, 0, 3) + " )";
  fill(sp ? color(100, 210, 100) : color(120, 120, 190));
  textSize(12); textAlign(LEFT, TOP);
  text(lbl, px + 8, py + 5);

  int midY = py + ph / 2 + 8;
  stroke(60, 65, 75); strokeWeight(1);
  line(px + 4, midY, px + pw - 4, midY);

  if (synthDisplayBuffer != null && synthDisplayBuffer.length > 0) {
    stroke(sp ? color(80, 225, 105) : color(100, 100, 210));
    strokeWeight(1.5); noFill();
    beginShape();
    int drawW = pw - 8;
    for (int i = 0; i < drawW; i++) {
      int   idx = (int)map(i, 0, drawW, 0, synthDisplayBuffer.length - 1);
      float s   = constrain(synthDisplayBuffer[idx], -1.0, 1.0);
      vertex(px + 4 + i, midY - s * (ph / 2 - 20));
    }
    endShape();
    fill(120); textSize(10); textAlign(LEFT, BOTTOM);
    text("表示: 3 周期  ( " + nf(3.0 / analyzer.f0 * 1000, 0, 1) + " ms )", px + 8, py + ph - 4);
  }

  fill(sp ? color(80, 220, 80) : color(180, 80, 80));
  textSize(14); textAlign(RIGHT, TOP);
  text(sp ? "▶ 合成音 再生中" : "■ 合成音 停止", px + pw - 8, py + 6);
}

// ── 倍音一覧テーブル（コンパクト）────────────────────
void drawHarmonicTable() {
  int px = 20, py = 594;

  fill(150); textSize(12); textAlign(LEFT, TOP);
  text("検出倍音 ( " + analyzer.peakFreqs.length + " 成分 ):", px + 8, py);

  boolean wp = (player != null && player.isPlaying());
  fill(wp ? color(80, 220, 80) : color(155, 80, 80));
  textSize(12); textAlign(RIGHT, TOP);
  text(wp ? "▶ WAV 再生中" : "■ WAV 停止", width - 30, py);

  int cols = 4, colW = (width - 60) / cols, lineH = 15;
  for (int i = 0; i < analyzer.peakFreqs.length; i++) {
    int   col = i % cols, row = i / cols;
    float x = px + 8 + col * colW, y = py + 18 + row * lineH;
    if (y > height - 50) break;
    fill(i == 0 ? color(255, 220, 60) : color(165));
    textSize(11); textAlign(LEFT, TOP);
    text(nf(i+1, 2) + "倍 " + nf(analyzer.peakFreqs[i], 0, 0) + "Hz "
       + nf(analyzer.peakAmps[i] * 100, 0, 0) + "%", x, y);
  }
}

// ── 操作説明 ─────────────────────────────────────────
void drawInstructions() {
  fill(100); textSize(12); textAlign(LEFT, BOTTOM);
  text("[ 1〜" + min(9, profiles.size()) + " / クリック ] 楽器切替    "
     + "[ L ] WAV 読み込み    [ Space ] WAV 再生/停止    [ R ] 巻き戻し    "
     + "[ S ] 合成音 再生/停止    [ A ] 再解析",
       20, height - 16);
}

// ── キー操作 ─────────────────────────────────────────
void keyPressed() {
  // 数字キーで楽器切替
  if (key >= '1' && key <= '9') {
    int idx = key - '1';
    if (idx < profiles.size()) switchInstrument(idx);
    return;
  }

  // WAV 再生制御
  if (key == ' ' && player != null) {
    if (player.isPlaying()) { player.pause(); statusMessage = "WAV 一時停止"; }
    else { player.rewind(); player.play(); statusMessage = "WAV 再生中: " + wavFileNames.get(currentIdx); }
  }
  if ((key == 'r' || key == 'R') && player != null) {
    player.rewind(); statusMessage = "WAV 先頭に巻き戻しました";
  }

  // 現在の楽器を再解析
  if ((key == 'a' || key == 'A') && allSamples != null) {
    statusMessage = "再解析中 ...";
    analyzer.analyze(allSamples, SAMPLE_RATE);
    String pName = wavFileNames.get(currentIdx).replaceAll("(?i)\\.wav$", "");
    analyzer.saveProfile(pName);
    profiles.set(currentIdx, new InstrumentProfile(pName, analyzer));
    profile = profiles.get(currentIdx);
    boolean wasPlaying = synth.isPlaying();
    synth.pause(); synth.loadProfile(profile);
    synthDisplayBuffer = synth.getDisplayBuffer(synthDisplaySamples());
    if (wasPlaying) synth.play();
    statusMessage = "再解析完了: f0=" + nf(analyzer.f0, 0, 1) + " Hz, "
                  + analyzer.peakFreqs.length + " 倍音";
  }

  // 合成音 再生 / 停止
  if ((key == 's' || key == 'S') && synth != null) {
    if (synth.isPlaying()) { synth.pause(); statusMessage = "合成音 停止"; }
    else { synth.reset(); synth.play(); statusMessage = "合成音 再生中: " + synth.getProfileName(); }
  }

  // WAV ファイルをファイルダイアログで読み込む
  if (key == 'l' || key == 'L') {
    statusMessage = "WAV ファイルを選択してください...";
    selectInput("WAV ファイルを選択", "fileSelected");
  }
}

// ── ファイルダイアログのコールバック ──────────────────
void fileSelected(File selection) {
  if (selection == null) {
    statusMessage = "ファイル選択キャンセル";
    return;
  }
  String srcPath = selection.getAbsolutePath();
  if (!srcPath.toLowerCase().endsWith(".wav")) {
    statusMessage = "エラー: .wav ファイルを選択してください";
    return;
  }

  String fname    = selection.getName();
  String destPath = dataPath(SAMPLE_DIR + fname);

  // data/samples/ にコピー（同名なら上書き）
  byte[] wavData = loadBytes(srcPath);
  if (wavData == null || wavData.length == 0) {
    statusMessage = "エラー: ファイル読み込み失敗 → " + fname;
    return;
  }
  saveBytes(destPath, wavData);

  float[] samples = loadWAVSamples(destPath);
  if (samples.length == 0) {
    statusMessage = "エラー: WAV 解析失敗 (16bit PCM のみ対応) → " + fname;
    return;
  }
  int sr = lastWAVSampleRate;

  String pName = fname.replaceAll("(?i)\\.wav$", "");
  SpectralAnalyzer  az = new SpectralAnalyzer();
  az.analyze(samples, sr);
  az.saveProfile(pName);
  InstrumentProfile ip = new InstrumentProfile(pName, az);

  // 同名があれば更新、なければ末尾に追加
  int existIdx = wavFileNames.indexOf(fname);
  if (existIdx >= 0) {
    allSamplesList.set(existIdx, samples);
    analyzers.set(existIdx, az);
    profiles.set(existIdx, ip);
    switchInstrument(existIdx);
  } else {
    wavFileNames.add(fname);
    allSamplesList.add(samples);
    analyzers.add(az);
    profiles.add(ip);
    initialized = true;
    switchInstrument(profiles.size() - 1);
  }
  statusMessage = "読み込み完了: " + fname
                + "  f0=" + nf(az.f0, 0, 1) + " Hz"
                + "  " + ip.numHarmonics() + " 倍音"
                + "  SR=" + sr + " Hz";
}

// ── マウスクリックで楽器切替 ──────────────────────────
void mousePressed() {
  if (btnX == null || !initialized) return;
  for (int i = 0; i < profiles.size(); i++) {
    if (mouseX >= btnX[i] && mouseX <= btnX[i] + btnW[i] &&
        mouseY >= btnY[i] && mouseY <= btnY[i] + btnH[i]) {
      switchInstrument(i);
      return;
    }
  }
}

// ── WAV 全サンプルをパースして読み込む ────────────────
float[] loadWAVSamples(String path) {
  byte[] bytes = loadBytes(path);
  if (bytes == null || bytes.length < 44) { println("WAV 読み込み失敗: " + path); return new float[0]; }

  String riff = "" + (char)bytes[0]+(char)bytes[1]+(char)bytes[2]+(char)bytes[3];
  String wave = "" + (char)bytes[8]+(char)bytes[9]+(char)bytes[10]+(char)bytes[11];
  if (!riff.equals("RIFF") || !wave.equals("WAVE")) { println("WAV フォーマットエラー"); return new float[0]; }

  int numCh=1, bps=16, dataOff=-1, dataSz=0, pos=12;
  while (pos < bytes.length - 8) {
    String tag  = "" + (char)bytes[pos]+(char)bytes[pos+1]+(char)bytes[pos+2]+(char)bytes[pos+3];
    int    size = readI32LE(bytes, pos+4);
    if      (tag.equals("fmt ")) { numCh=readI16LE(bytes,pos+10); lastWAVSampleRate=readI32LE(bytes,pos+12); bps=readI16LE(bytes,pos+22); }
    else if (tag.equals("data")) { dataOff=pos+8; dataSz=size; break; }
    pos += 8 + size;
  }
  if (dataOff < 0 || (bps != 16 && bps != 24)) {
    println("data チャンク未発見またはフォーマット非対応 (対応: 16/24bit PCM)");
    return new float[0];
  }

  int bytesPerSample = bps / 8;
  int frameSize      = numCh * bytesPerSample;
  int numFrames      = dataSz / frameSize;
  float[] samples    = new float[numFrames];

  for (int i = 0; i < numFrames; i++) {
    int   off = dataOff + i * frameSize;
    float sum = 0;
    for (int ch = 0; ch < numCh; ch++) {
      int   co = off + ch * bytesPerSample;
      float s;
      if (bps == 16) {
        short pcm = (short)((bytes[co+1] << 8) | (bytes[co] & 0xFF));
        s = pcm / 32768.0;
      } else {  // 24bit: 符号付き整数として読む
        int pcm = ((bytes[co+2]) << 16) | ((bytes[co+1] & 0xFF) << 8) | (bytes[co] & 0xFF);
        s = pcm / 8388608.0;
      }
      sum += s;
    }
    samples[i] = sum / numCh;  // ステレオはモノラルにミックス
  }
  println("WAV 読み込み: " + numFrames + " フレーム  " + bps + "bit  " + numCh + "ch  "
        + path.substring(max(0, path.lastIndexOf('\\'), path.lastIndexOf('/')) + 1));
  return samples;
}

int readI32LE(byte[] b, int off) {
  return (b[off]&0xFF)|((b[off+1]&0xFF)<<8)|((b[off+2]&0xFF)<<16)|((b[off+3]&0xFF)<<24);
}
int readI16LE(byte[] b, int off) { return (b[off]&0xFF)|((b[off+1]&0xFF)<<8); }

// ── テスト WAV 生成（汎用・任意の倍音パターンで生成）──
void generateTestWAV(String filePath, float f0, float[] harmAmps) {
  int numSamples = (int)(SAMPLE_RATE * TEST_DURATION);
  float[] samples = new float[numSamples];
  int atk = (int)(SAMPLE_RATE*0.05), dec = (int)(SAMPLE_RATE*0.20), rel = (int)(SAMPLE_RATE*0.30);
  int susStart = atk + dec, relStart = numSamples - rel;

  for (int n = 0; n < numSamples; n++) {
    float t = (float)n / SAMPLE_RATE;
    float env;
    if      (n < atk)       env = (float)n / atk;
    else if (n < susStart)  env = 1.0 - 0.4 * ((float)(n-atk) / dec);
    else if (n >= relStart) env = 0.6 * (1.0 - (float)(n-relStart) / rel);
    else                    env = 0.6;
    float s = 0;
    for (int h = 0; h < harmAmps.length; h++) s += harmAmps[h] * sin(TWO_PI * f0 * (h+1) * t);
    samples[n] = s * env;
  }

  float maxAmp = 0;
  for (float s : samples) maxAmp = max(maxAmp, abs(s));
  if (maxAmp > 0) for (int n = 0; n < numSamples; n++) samples[n] /= maxAmp;

  byte[] wav = encodeWAV(samples, SAMPLE_RATE);
  File   dir = new File(new File(filePath).getParent());
  if (!dir.exists()) dir.mkdirs();
  saveBytes(filePath, wav);
  println("WAV 生成: " + filePath);
}

byte[] encodeWAV(float[] samples, int sr) {
  final int CH=1, BPS=16, BLOCK=2, BYTE_RATE=sr*2;
  final int DATA_SIZE=samples.length*BLOCK, RIFF_SIZE=36+DATA_SIZE;
  byte[] buf = new byte[8+RIFF_SIZE]; int off=0;
  off=writeTag(buf,off,"RIFF"); off=writeI32(buf,off,RIFF_SIZE);
  off=writeTag(buf,off,"WAVE"); off=writeTag(buf,off,"fmt ");
  off=writeI32(buf,off,16);    off=writeI16(buf,off,1);
  off=writeI16(buf,off,CH);    off=writeI32(buf,off,sr);
  off=writeI32(buf,off,BYTE_RATE); off=writeI16(buf,off,BLOCK);
  off=writeI16(buf,off,BPS);   off=writeTag(buf,off,"data");
  off=writeI32(buf,off,DATA_SIZE);
  for (float s : samples) { int pcm=(int)(constrain(s,-1,1)*32767); off=writeI16(buf,off,pcm); }
  return buf;
}
int writeTag(byte[] b, int off, String tag) { for(int i=0;i<4;i++) b[off+i]=(byte)tag.charAt(i); return off+4; }
int writeI32(byte[] b, int off, int v) {
  b[off]=(byte)(v&0xFF); b[off+1]=(byte)((v>>8)&0xFF); b[off+2]=(byte)((v>>16)&0xFF); b[off+3]=(byte)((v>>24)&0xFF);
  return off+4;
}
int writeI16(byte[] b, int off, int v) { b[off]=(byte)(v&0xFF); b[off+1]=(byte)((v>>8)&0xFF); return off+2; }

// ── 終了処理 ─────────────────────────────────────────
void stop() {
  if (player != null) player.close();
  if (synOut  != null) synOut.close();
  minim.stop();
  super.stop();
}
