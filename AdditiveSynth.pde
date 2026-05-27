/**
 * AdditiveSynth.pde
 * 加算合成エンジン
 * s(t) = Σ Ai * sin(2π * fi * t + φi)   (i = 1..M)
 *
 * Minim の AudioSignal を実装し、AudioOutput.addSignal() に登録して使う。
 */
class AdditiveSynth implements AudioSignal {

  float[] freqs;       // 各倍音の周波数 (Hz)
  float[] amps;        // 各倍音の振幅（正規化済み, 0〜1）
  float[] phases;      // 各倍音の現在位相 (rad) — オーディオスレッドが更新
  float   sr;          // サンプルレート (Hz)
  float   masterAmp;   // Σamps の最悪ケースでも±1 に収めるスケール係数
  boolean playing      = false;
  String  profileName  = "（未ロード）";

  AdditiveSynth(float sampleRate) {
    sr     = sampleRate;
    freqs  = new float[0];
    amps   = new float[0];
    phases = new float[0];
    masterAmp = 0.8;
  }

  /** InstrumentProfile を読み込んでパラメータを更新する */
  void loadProfile(InstrumentProfile p) {
    freqs       = p.freqs.clone();
    amps        = p.amps.clone();
    phases      = p.phases.clone();   // 解析で推定した初期位相を使用
    profileName = p.name;

    // Σ|Ai| が最大振幅になるのでその逆数でスケール（余裕 0.8 係数付き）
    float ampSum = 0;
    for (float a : amps) ampSum += a;
    masterAmp = (ampSum > 0) ? (0.8 / ampSum) : 0.8;

    println("AdditiveSynth 読み込み: '" + p.name + "'  " + freqs.length
          + " 倍音  masterAmp=" + nf(masterAmp, 0, 4));
  }

  void play()  { playing = true;  }
  void pause() { playing = false; }
  boolean isPlaying() { return playing; }

  /** 発音位置をリセット（クリックノイズを防ぐ） */
  void reset() {
    for (int i = 0; i < phases.length; i++) phases[i] = 0;
  }

  // ── AudioSignal 実装 ──────────────────────────────────
  /** Minim から呼ばれる。samp を合成サンプルで満たす（モノラル） */
  void generate(float[] samp) {
    for (int n = 0; n < samp.length; n++) {
      float s = 0;
      if (playing && freqs.length > 0) {
        for (int h = 0; h < freqs.length; h++) {
          s += amps[h] * sin(phases[h]);
          phases[h] += TWO_PI * freqs[h] / sr;
          if (phases[h] > TWO_PI) phases[h] -= TWO_PI;
        }
        s *= masterAmp;
      }
      samp[n] = constrain(s, -1.0, 1.0);
    }
  }

  /** ステレオ出力（左右同一） */
  void generate(float[] left, float[] right) {
    generate(left);
    arrayCopy(left, right);
  }

  // ── 表示用サンプル生成 ───────────────────────────────
  /**
   * numSamples 分の合成サンプルを返す。
   * 実際の位相（phases[]）は変更しない。表示専用。
   */
  float[] getDisplayBuffer(int numSamples) {
    float[] buf = new float[numSamples];
    if (freqs.length == 0) return buf;

    float[] ph = new float[freqs.length];  // ローカル位相（コピー）
    for (int n = 0; n < numSamples; n++) {
      float s = 0;
      for (int h = 0; h < freqs.length; h++) {
        s += amps[h] * sin(ph[h]);
        ph[h] += TWO_PI * freqs[h] / sr;
        if (ph[h] > TWO_PI) ph[h] -= TWO_PI;
      }
      buf[n] = constrain(s * masterAmp, -1.0, 1.0);
    }
    return buf;
  }

  String getProfileName() { return profileName; }
  int    numHarmonics()   { return freqs.length; }
}
