# SoundSynth

Processing + Minim による音源解析・加算合成システム

## セットアップ

1. [Processing 4.x](https://processing.org/download) をインストール
2. Processing を起動 → スケッチ → ライブラリを管理 → `Minim` を検索してインストール
3. `SoundSynth/SoundSynth.pde` を Processing で開いて実行

## WAV ファイルの配置

`data/samples/` に WAV ファイルを配置してください。  
ファイルがない場合は、起動時に自動でテスト用合成音 (`piano_A4.wav`) を生成します。

## 操作方法

| キー | 機能 |
|------|------|
| Space | 再生 / 停止 |
| R | 先頭に巻き戻し |
| 1〜n | (Phase 4 以降) 楽器切替 |

## フェーズ別実装状況

| フェーズ | 内容 | 状態 |
|---------|------|------|
| Phase 1 | WAV 読み込み・波形表示 | ✅ 完了 |
| Phase 2 | FFT 解析・スペクトル表示・JSON 保存 | 未実装 |
| Phase 3 | 加算合成エンジン | 未実装 |
| Phase 4 | 楽器切替 UI | 未実装 |
| Phase 5 | Arduino シリアル連携 (オプション) | 未実装 |

## ディレクトリ構成

```
SoundSynth/
├── SoundSynth.pde          # メインスケッチ
├── SpectralAnalyzer.pde    # (Phase 2) FFT 解析
├── AdditiveSynth.pde       # (Phase 3) 加算合成
├── InstrumentProfile.pde   # (Phase 3) 楽器プロファイル
├── HanningWindow.pde       # (Phase 2) ハニング窓
├── data/
│   ├── samples/            # 入力 WAV ファイル
│   └── profiles/           # 解析結果 JSON
└── README.md
```
