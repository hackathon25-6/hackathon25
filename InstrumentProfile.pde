/**
 * InstrumentProfile.pde
 * 楽器音色プロファイル - 倍音データの保持と JSON 読み書き
 * Phase 2: データ構造のみ実装。Phase 3 で加算合成に接続する。
 */
class InstrumentProfile {

  String  name;
  float   f0;
  float[] freqs;   // 各倍音の周波数 (Hz)
  float[] amps;    // 各倍音の振幅   (0〜1)
  float[] phases;  // 各倍音の初期位相 (rad)  ※ Phase 2 では 0
  int     sampleRate;

  /** SpectralAnalyzer の解析結果からプロファイルを構築する */
  InstrumentProfile(String name, SpectralAnalyzer analyzer) {
    this.name       = name;
    this.f0         = analyzer.f0;
    this.freqs      = analyzer.peakFreqs.clone();
    this.amps       = analyzer.peakAmps.clone();
    this.phases     = analyzer.peakPhases.clone();
    this.sampleRate = analyzer.sampleRate;
  }

  /** JSON ファイルからプロファイルを読み込む（Phase 3 以降で使用） */
  InstrumentProfile(String name, String jsonPath) {
    this.name = name;
    try {
      JSONObject json = loadJSONObject(jsonPath);
      this.f0         = json.getFloat("f0");
      this.sampleRate = json.getInt("sampleRate");

      JSONArray arr = json.getJSONArray("harmonics");
      int n = arr.size();
      freqs  = new float[n];
      amps   = new float[n];
      phases = new float[n];
      for (int i = 0; i < n; i++) {
        JSONObject h = arr.getJSONObject(i);
        freqs[i]  = h.getFloat("frequency");
        amps[i]   = h.getFloat("amplitude");
        phases[i] = h.getFloat("phase");
      }
      println("プロファイル読み込み完了: " + name + " (" + n + " 倍音)");
    } catch (Exception e) {
      println("プロファイル読み込みエラー: " + e.getMessage());
      freqs  = new float[0];
      amps   = new float[0];
      phases = new float[0];
      f0     = 0;
    }
  }

  int numHarmonics() { return freqs.length; }
}
