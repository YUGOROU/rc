# rc

Tang Nano 4K (Gowin GW1NSR-4C) の FPGA 実験用リポジトリ。

Gowin EDA を GUI なしで回すための CLI セットアップと、最小の動作確認プロジェクト:

- `tools/gwsh` — dyld リンク切れを吸収して `gw_sh` を起動
- `tools/build.sh` — 合成 + 配置配線 + ビットストリーム + タイミング検査
- `tools/timing_check.py` — タイミングレポートのゲート（違反があれば exit 1）
- `tools/flash.sh` — openFPGALoader で書き込み（基板上 FT2232）
- `fpga/blinky` — 27 MHz クロックで LED を点滅させる最小プロジェクト（ビルド・タイミング検証済み）
- `fpga/rc_drive` — SLS AMG トイ RC の GT-023R パッド（F/B/L/R）を 4 本の 3.3V IO で
  1 本ずつ巡回駆動（F/B 1.5 秒、L/R 0.3 秒）し、極性とパッドの意味を実測する段階 1
  プロジェクト（[docs/rc-drive.md](docs/rc-drive.md)）

```sh
tools/build.sh fpga/blinky
tools/flash.sh fpga/blinky --sram
```

セットアップの詳細、検証結果、つまずきどころは [docs/gowin-cli.md](docs/gowin-cli.md) を参照。
はんだ無しで IO を取るためのクリップの要求仕様は
[docs/clip-requirements.md](docs/clip-requirements.md)。
