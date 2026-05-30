/**
 * AdditiveSynth.pde
 * 加算合成エンジン + ADSR エンベロープ + スペクトル・エンベロープ
 * s(t) = globalEnv(t) × Σ Ai * harmEnv_i(t) * sin(2π*fi*t + φi)
 */
class AdditiveSynth implements AudioSignal {

  float[] freqs;
  float[] amps;
  float[] phases;      // オーディオスレッドが更新する再生位相
  float[] initPhases;  // 解析で推定した初期位相（表示用・変更しない）
  float   sr;
  float   masterAmp;
  boolean playing     = false;
  String  profileName = "（未ロード）";

  // ── ADSR パラメータ ─────────────────────────────────
  float attackTime   = 0.02;
  float decayTime    = 0.15;
  float sustainLevel = 0.7;
  float releaseTime  = 0.3;

  // ── グローバル・エンベロープ状態 ──────────────────────
  // 0=停止, 1=アタック, 2=ディケイ, 3=サステイン, 4=リリース
  int   envState    = 0;
  float envLevel    = 0;
  float releaseFrom = 0;

  // ── スペクトル・エンベロープ（倍音ごとの独立減衰） ──────
  float[] harmLevels;
  float[] harmDecayCoeffs;
  float   spectralDecayBase   = 2.0;
  float   spectralDecayFactor = 0.75;

  AdditiveSynth(float sampleRate) {
    sr              = sampleRate;
    freqs           = new float[0];
    amps            = new float[0];
    phases          = new float[0];
    initPhases      = new float[0];
    harmLevels      = new float[0];
    harmDecayCoeffs = new float[0];
    masterAmp       = 0.8;
  }

  void loadProfile(InstrumentProfile p) {
    freqs       = p.freqs.clone();
    amps        = p.amps.clone();
    phases      = p.phases.clone();
    initPhases  = p.phases.clone();
    profileName = p.name;
    float ampSum = 0;
    for (float a : amps) ampSum += a;
    masterAmp = (ampSum > 0) ? (0.8 / ampSum) : 0.8;
    computeHarmDecayCoeffs();
    println("AdditiveSynth 読み込み: '" + p.name + "'  " + freqs.length
          + " 倍音  masterAmp=" + nf(masterAmp, 0, 4));
  }

  void setADSR(float atk, float dec, float sus, float rel) {
    attackTime   = atk;
    decayTime    = dec;
    sustainLevel = sus;
    releaseTime  = rel;
  }

  void setSpectralDecay(float baseTime, float factor) {
    spectralDecayBase   = baseTime;
    spectralDecayFactor = factor;
    if (freqs.length > 0) computeHarmDecayCoeffs();
  }

  private void computeHarmDecayCoeffs() {
    harmLevels      = new float[freqs.length];
    harmDecayCoeffs = new float[freqs.length];
    for (int h = 0; h < freqs.length; h++) {
      float tau = max(0.02, spectralDecayBase * pow(spectralDecayFactor, h));
      harmDecayCoeffs[h] = exp(-1.0 / (tau * sr));
      harmLevels[h]      = 1.0;
    }
  }

  void noteOn() {
    for (int i = 0; i < phases.length;     i++) phases[i]     = 0;
    for (int i = 0; i < harmLevels.length; i++) harmLevels[i] = 1.0;
    envLevel = 0;
    envState = 1;
    playing  = true;
  }

  void noteOff() {
    if (envState != 0) {
      releaseFrom = envLevel;
      envState    = 4;
    }
  }

  void stop() {
    envState = 0;
    envLevel = 0;
    playing  = false;
  }

  boolean isPlaying() { return envState != 0; }

  // ── AudioSignal 実装 ──────────────────────────────────
  void generate(float[] samp) {
    for (int n = 0; n < samp.length; n++) {
      float s = 0;
      if (envState != 0 && freqs.length > 0) {
        float env = advanceEnvelope();
        for (int h = 0; h < freqs.length; h++) {
          harmLevels[h] *= harmDecayCoeffs[h];
          s += amps[h] * harmLevels[h] * sin(phases[h]);
          phases[h] += TWO_PI * freqs[h] / sr;
          if (phases[h] > TWO_PI) phases[h] -= TWO_PI;
        }
        s *= masterAmp * env;
      }
      samp[n] = constrain(s, -1.0, 1.0);
    }
  }

  void generate(float[] left, float[] right) {
    generate(left);
    arrayCopy(left, right);
  }

  private float advanceEnvelope() {
    switch (envState) {
      case 1:
        envLevel += 1.0 / max(1, attackTime * sr);
        if (envLevel >= 1.0) { envLevel = 1.0; envState = 2; }
        break;
      case 2:
        envLevel -= (1.0 - sustainLevel) / max(1, decayTime * sr);
        if (envLevel <= sustainLevel) { envLevel = sustainLevel; envState = 3; }
        break;
      case 3:
        break;
      case 4:
        envLevel -= releaseFrom / max(1, releaseTime * sr);
        if (envLevel <= 0) { envLevel = 0; envState = 0; playing = false; }
        break;
    }
    return max(0, envLevel);
  }

  // ── 表示用サンプル生成（解析位相から開始・エンベロープなし） ──
  float[] getDisplayBuffer(int numSamples) {
    float[] buf = new float[numSamples];
    if (freqs.length == 0) return buf;
    float[] ph = (initPhases.length == freqs.length) ? initPhases.clone() : new float[freqs.length];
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
