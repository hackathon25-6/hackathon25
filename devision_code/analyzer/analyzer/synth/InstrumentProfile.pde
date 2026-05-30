/**
 * InstrumentProfile.pde
 * JSON プロファイルからデータを読み込む（合成用・解析機能なし）
 */
class InstrumentProfile {

  String  name;
  float   f0;
  float[] freqs;
  float[] amps;
  float[] phases;
  int     sampleRate;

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
      println("プロファイル読み込み: " + name + " (" + n + " 倍音)");
    } catch (Exception e) {
      println("プロファイル読み込みエラー: " + e.getMessage());
      freqs  = new float[0];
      amps   = new float[0];
      phases = new float[0];
      f0     = 0;
    }
  }

  int numHarmonics() { return freqs != null ? freqs.length : 0; }
}
