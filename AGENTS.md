# AGENTS.md

Tang Nano 4K (GW1NSR-4C) の FPGA プロジェクト。Gowin EDA は
`/Applications/GowinIDE.app`（arm64 ネイティブ）にインストール済み。

## コマンド

```sh
tools/build.sh <project-dir>         # 合成 + P&R + ビットストリーム + タイミング検査
tools/build.sh <project-dir> syn     # 合成のみ
tools/build.sh <project-dir> pnr     # P&R のみ
tools/timing_check.py <project-dir>  # impl/pnr/*_tr_content.html を検査
tools/flash.sh <project-dir> [--sram]  # openFPGALoader で書き込み（基板上 FT2232）
```

- `gw_sh` を直接叩く場合は必ず `tools/gwsh` 経由（macOS の dyld リンク切れ対策）。
  パイプ方式で使う: `printf 'open_project X.gprj\nrun all\nexit\n' | tools/gwsh`
- `gw_sh` は失敗しても exit 0 を返す。成否は `<project>/build.log` の `ERROR` 行で判断する。
- Tang Nano 4K の LED1（pin 10）は DONE ピン兼用。`.gprj` に
  `<Option name="use_done_as_gpio" value="1"/>` が無いとピンが設計出力にならず、
  「LED が点灯したまま点滅しない」状態になる。`build.sh` が OptionInfo を
  `set_option` に変換して渡すので、新しいプロジェクトでもこの行を入れること。
- P&R 後はタイミング検査必須: Setup/Hold 違反 0、Fmax ≥ Constraint、TNS = 0.000。
  汚れたビルドを受け入れない。
- ライセンスは `IDE/bin/gwlicense.ini` の `lic=` が指すファイル。動かしたら ini も更新する。
- 書き込みは実機が必要。`openFPGALoader --detect` が `unable to open ftdi device` を返すときは
  ボード未接続。`--sram` は揮発、`-f`（既定）は SPI フラッシュへ永続書き込み。

詳細と検証結果: `docs/gowin-cli.md`
