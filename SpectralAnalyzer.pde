/**
 * SpectralAnalyzer.pde
 * FFT 解析・スペクトル平均化・ピーク検出・JSON 保存
 */
class SpectralAnalyzer {

  // ── 解析パラメータ ────────────────────────────────────
  final int   FFT_SIZE       = 4096;   // FFT フレームサイズ（2の冪）
  final int   NUM_FRAMES     = 16;     // 平均化フレーム数
  final float OVERLAP        = 0.5;    // フレーム間オーバーラップ率
  final int   NUM_PEAKS      = 24;     // 抽出する最大倍音数
  final float PEAK_THRESHOLD = 0.04;   // ピーク閾値（正規化スペクトルの最大値比）
  final float ANALYSIS_START = 0.0;    // 解析開始時刻（秒）—楽音の定常部を対象とする
  final float ANALYSIS_END   = 1.0;    // 解析終了時刻（秒）

  // ── 解析結果（公開フィールド・描画用）────────────────
  float[] avgSpectrum;   // 正規化済み平均スペクトル [specSize]
  float[] peakFreqs;     // 検出ピーク周波数 (Hz)
  float[] peakAmps;      // 検出ピーク振幅（0〜1 に正規化）
  float[] peakPhases;    // 検出ピーク初期位相 (rad) — 複素数平均から推定
  float   f0;            // 基本周波数 (Hz)
  int     sampleRate;
  boolean analyzed = false;

  private HanningWindow hanWin;

  SpectralAnalyzer() {
    hanWin = new HanningWindow(FFT_SIZE);
  }

  // ── メイン解析 ─────────────────────────────────────
  /**
   * WAV の全サンプルを受け取り、FFT 解析パイプラインを実行する。
   * 1. 定常部（ANALYSIS_START〜END）を切り出す
   * 2. ハニング窓 × FFT を NUM_FRAMES 回実行してスペクトルを平均化
   * 3. ピーク検出（放物線補間で精密周波数を推定）
   */
  void analyze(float[] samples, int sr) {
    sampleRate = sr;
    analyzed   = false;

    int startIdx = (int)(ANALYSIS_START * sr);
    int endIdx   = min((int)(ANALYSIS_END * sr), samples.length);

    // 定常部が短すぎる場合は全体を使用
    if (endIdx - startIdx < FFT_SIZE) {
      println("警告: 解析区間がFFTサイズ未満 → 全体を使用");
      startIdx = 0;
      endIdx   = samples.length;
    }

    int     specSize = FFT_SIZE / 2 + 1;
    float[] accum    = new float[specSize];
    float[] accumRe  = new float[specSize];   // 複素数平均用: 実部累積
    float[] accumIm  = new float[specSize];   // 複素数平均用: 虚部累積
    int     hop      = (int)(FFT_SIZE * (1.0 - OVERLAP));
    float[] frame    = new float[FFT_SIZE];
    FFT     fft      = new FFT(FFT_SIZE, sr);
    int     nFrames  = 0;

    for (int s = startIdx; s + FFT_SIZE <= endIdx && nFrames < NUM_FRAMES; s += hop) {
      arrayCopy(samples, s, frame, 0, FFT_SIZE);   // フレームをコピー
      hanWin.apply(frame);                          // ハニング窓適用
      fft.forward(frame);                           // FFT
      float[] specRe = fft.getSpectrumReal();
      float[] specIm = fft.getSpectrumImaginary();
      for (int k = 0; k < specSize; k++) {
        accum[k]   += fft.getBand(k);
        accumRe[k] += specRe[k];   // 複素数を直接加算 — ラップ問題を回避
        accumIm[k] += specIm[k];
      }
      nFrames++;
    }

    // 平均化と正規化（0〜1 に）
    avgSpectrum   = new float[specSize];
    float specMax = 1e-10;
    for (int k = 0; k < specSize; k++) {
      avgSpectrum[k] = accum[k] / max(1, nFrames);
      specMax = max(specMax, avgSpectrum[k]);
    }
    for (int k = 0; k < specSize; k++) avgSpectrum[k] /= specMax;

    detectPeaks(accumRe, accumIm);
    analyzed = true;
    println("解析完了: " + nFrames + " フレーム | f0=" + nf(f0, 0, 1)
          + " Hz | ピーク=" + peakFreqs.length);
  }

  // ── ピーク検出 ─────────────────────────────────────
  private void detectPeaks(float[] accumRe, float[] accumIm) {
    float freqRes = (float)sampleRate / FFT_SIZE;
    int   minBin  = max(2, (int)(20.0 / freqRes));  // 20 Hz 以上

    FloatList cFreqs = new FloatList();
    FloatList cAmps  = new FloatList();

    for (int k = minBin; k < avgSpectrum.length - 1; k++) {
      if (avgSpectrum[k] > PEAK_THRESHOLD &&
          avgSpectrum[k] > avgSpectrum[k - 1] &&
          avgSpectrum[k] >= avgSpectrum[k + 1]) {
        // 放物線補間でサブビン精度の周波数を推定
        float a    = avgSpectrum[k - 1], b = avgSpectrum[k], c = avgSpectrum[k + 1];
        float denom = a - 2 * b + c;
        float frac  = (abs(denom) > 1e-12) ? 0.5 * (a - c) / denom : 0;
        cFreqs.append((k + frac) * freqRes);
        cAmps.append(b);
      }
    }

    int total = cFreqs.size();
    int n     = min(NUM_PEAKS, total);
    if (n == 0) {
      peakFreqs  = new float[0];
      peakAmps   = new float[0];
      peakPhases = new float[0];
      f0         = 0;
      return;
    }

    // 振幅上位 n 個を選択（選択法）
    boolean[] used   = new boolean[total];
    int[]     topIdx = new int[n];
    for (int i = 0; i < n; i++) {
      float best = -1;
      for (int j = 0; j < total; j++) {
        if (!used[j] && cAmps.get(j) > best) {
          best      = cAmps.get(j);
          topIdx[i] = j;
        }
      }
      used[topIdx[i]] = true;
    }

    // 周波数昇順で格納（挿入ソート）
    peakFreqs = new float[n];
    peakAmps  = new float[n];
    for (int i = 0; i < n; i++) {
      peakFreqs[i] = cFreqs.get(topIdx[i]);
      peakAmps[i]  = cAmps.get(topIdx[i]);
    }
    for (int i = 1; i < n; i++) {
      float kf = peakFreqs[i], ka = peakAmps[i];
      int j = i - 1;
      while (j >= 0 && peakFreqs[j] > kf) {
        peakFreqs[j + 1] = peakFreqs[j];
        peakAmps[j + 1]  = peakAmps[j];
        j--;
      }
      peakFreqs[j + 1] = kf;
      peakAmps[j + 1]  = ka;
    }

    // 振幅を 0〜1 に正規化
    float maxAmp = 0;
    for (int i = 0; i < n; i++) maxAmp = max(maxAmp, peakAmps[i]);
    if (maxAmp > 0) for (int i = 0; i < n; i++) peakAmps[i] /= maxAmp;

    // 位相推定: ピーク bin の複素数和 → atan2（単純平均はラップで破綻するため複素数平均を使う）
    peakPhases = new float[n];
    for (int i = 0; i < n; i++) {
      int k = constrain(round(peakFreqs[i] / freqRes), 0, accumRe.length - 1);
      peakPhases[i] = atan2(accumIm[k], accumRe[k]);
    }

    f0 = peakFreqs[0];
  }

  // ── JSON 保存 ─────────────────────────────────────
  /** 解析結果を data/profiles/<name>.json に保存する */
  void saveProfile(String name) {
    if (!analyzed) { println("未解析のため保存スキップ"); return; }

    JSONObject root = new JSONObject();
    root.setString("name",         name);
    root.setInt   ("sampleRate",   sampleRate);
    root.setFloat ("f0",           f0);
    root.setInt   ("numHarmonics", peakFreqs.length);

    JSONArray harmonics = new JSONArray();
    for (int i = 0; i < peakFreqs.length; i++) {
      JSONObject h = new JSONObject();
      h.setInt  ("index",     i + 1);
      h.setFloat("frequency", peakFreqs[i]);
      h.setFloat("amplitude", peakAmps[i]);
      h.setFloat("phase",     peakPhases[i]);
      harmonics.setJSONObject(i, h);
    }
    root.setJSONArray("harmonics", harmonics);

    String path = dataPath("profiles/" + name + ".json");
    saveJSONObject(root, path);
    println("JSON 保存完了: " + path);
  }
}
