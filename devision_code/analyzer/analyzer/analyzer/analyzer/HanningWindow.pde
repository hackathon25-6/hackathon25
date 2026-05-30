/**
 * HanningWindow.pde
 * ハニング窓関数クラス
 * w(n) = 0.5 - 0.5 * cos(2πn / (N-1))
 */
class HanningWindow {

  final int     N;
  final float[] coeff;

  HanningWindow(int size) {
    N     = size;
    coeff = new float[N];
    for (int n = 0; n < N; n++) {
      coeff[n] = 0.5 - 0.5 * cos(TWO_PI * n / (N - 1));
    }
  }

  /** samples にハニング窓をインプレースで適用する */
  void apply(float[] samples) {
    int len = min(samples.length, N);
    for (int n = 0; n < len; n++) {
      samples[n] *= coeff[n];
    }
  }
}
