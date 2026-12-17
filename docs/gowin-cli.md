# Tang Nano 4K / Gowin CLI セットアップ（ヘッドレスビルド用）

エージェントが GUI なしで合成 → 配置配線 → ビットストリーム生成まで回すための手順と、
このリポジトリで実際に検証した結果。参照元:
[a2fpga_core `docs/setup-gowin-cli.md`](https://github.com/a2fpga/a2fpga_core/blob/main/docs/setup-gowin-cli.md)

## 現在の状態（このマシンで検証済み）

| 項目 | 状態 |
|---|---|
| Gowin EDA | `/Applications/GowinIDE.app`（**arm64 ネイティブ**、Intel 版 Education ではない） |
| `gw_sh` | 動作。`tools/gwsh` 経由で起動（下記） |
| ライセンス | 有効。`gwlicense.ini` のパスを修正済み |
| 合成〜ビットストリーム | `fpga/blinky` で成功（`blinky.fs` 1,167,808 bytes） |
| タイミング | クリーン: Setup/Hold 違反 0、Fmax 195.9 MHz ≥ 27 MHz、TNS 0.000 |
| openFPGALoader | v1.2.0（`/opt/homebrew/bin`）。検出・SRAM 書き込み・フラッシュ書き込みまで成功 |
| 実機動作 | Tang Nano 4K で LED1（pin 10）が約 1.6 Hz で点滅。SPI フラッシュ書き込み済み |

## 1. macOS のリンク切れ対策 → `tools/gwsh`

Gowin の CLI バイナリは macOS 上で 3 箇所の動的リンクが壊れている
（`$ORIGIN` が展開されない rpath / `/Library/Frameworks/Tcl` 固定 /
Homebrew の libcrypto 固定）。対策は 2 通り:

- **採用: 環境変数で解決（アプリ無改造）** — `tools/gwsh` が
  `DYLD_LIBRARY_PATH` / `DYLD_FRAMEWORK_PATH` / `DYLD_FALLBACK_FRAMEWORK_PATH` を
  `IDE/lib` に向けてから `gw_sh` を exec する。
- 代替: バイナリを直接パッチする
  `tools/gowin_cli_fix_macos.sh`（上流の手順。変更前ファイルは
  `~/.local/state/gowin-cli-fix-backup` に退避され、再実行は冪等）。
  今回はアプリを触らずに済んだため未実行。

インストール先を変えた場合:

```sh
GOWIN_IDE="/path/to/Gowin_EDA/IDE" tools/gwsh
```

## 2. ライセンス

`IDE/bin/gwlicense.ini` の `lic=` が存在しないパス
（`~/Downloads/gowin_E_2AB8EDCB032E.lic`）を指していたため、
`gw_sh` は `License verification failed  File can not be opened.` で停止していた。
実際のライセンスは `/Users/yugoito/fpga/gowin/gowin_E_2AB8EDCB032E.lic` にあったので、
ini をそのパスに向けた（元ファイルは `gwlicense.ini.bak-<timestamp>` として同ディレクトリに保存）。

GUI 側で認証済みでも CLI はこの ini を読むため、**ライセンスを移動したら ini も直す**こと。

## 3. ビルド

`gw_sh` はパイプ方式で呼ぶ（`gw_sh -exit -e ...` は使わない）。ヘルパーがそれを包んでいる:

```sh
tools/build.sh fpga/blinky        # 合成 + P&R + ビットストリーム + タイミング検査
tools/build.sh fpga/blinky syn    # 合成のみ
tools/build.sh fpga/blinky pnr    # P&R のみ（合成済みのものに対して）
```

- プロジェクトディレクトリに `*.gprj` が 1 つだけある前提（複数なら `GPRJ=` で指定）
- ログは `<project>/build.log`。`ERROR` を含めば失敗扱い（`gw_sh` は失敗しても exit 0 を返すため、
  ログを見るのが唯一の確実な判定）
- `run all` の後は必ず `tools/timing_check.py` が走り、汚れていれば exit 1

手で回す場合:

```sh
cd fpga/blinky
printf 'open_project blinky.gprj\nrun all\nexit\n' | ../../tools/gwsh
```

## 4. タイミング検査（P&R の後は必須）

```sh
tools/timing_check.py fpga/blinky     # impl/pnr/*_tr_content.html を自動で探す
```

合格条件（上流ドキュメントと同じ）:

- Setup / Hold の violated endpoints が **0**
- 各クロックで **Actual Fmax ≥ Constraint**
- 各クロックで **TNS = 0.000**

現状の出力:

```
setup violated endpoints: 0
hold violated endpoints: 0
clock              constraint   actual Fmax
clk                27.000(MHz)   195.948(MHz)
TNS clk Setup = 0.000
TNS clk Hold  = 0.000
TIMING CLEAN
```

違反を注入したレポートで exit 1 になることも確認済み。

## 5. 書き込み（openFPGALoader）

Tang Nano 4K は基板上の FT2232 で JTAG 接続するので、外部ライタは不要:

```sh
tools/flash.sh fpga/blinky           # SPI フラッシュへ（電源を切っても保持）
tools/flash.sh fpga/blinky --sram    # SRAM へ（電源を切ると消える）
DRY_RUN=1 tools/flash.sh fpga/blinky # コマンド確認だけ
```

内部では `openFPGALoader -b tangnano4k [-f --verify] <bitstream>` を実行している
（`BOARD=` で上書き可）。

実機での結果（Tang Nano 4K 接続時）:

```
$ openFPGALoader --detect
index 0: idcode 0x100981b  manufacturer Gowin  family GW1NSR  model GW1NSR-4C  irlength 8

$ tools/flash.sh fpga/blinky --sram   # → Load SRAM 100% / CRC check: Success
$ tools/flash.sh fpga/blinky          # → Erase FLASH / write Flash 100% / CRC check: Success
```

- この部品では `--verify` は `writing verification not supported` と返る（無害）。
  フラッシュ書き込みの成否は FPGA 側の `CRC check: Success` で判断する。
- `--dump-flash` による読み戻し検証は実用にならない: 2.5 MHz JTAG で
  約 30 KiB/分しか進まず、1 MB のビットストリームでは完了しない。
- 基板上の LED 点滅・電源再投入後の保持は目視でしか確認できない
  （LED = pin 10、27 MHz = pin 45 は `impl/pnr/<stem>.rpt.txt` で確認済み）。

## 6. 出力ファイル（`<project>/impl/`）

| ファイル | 用途 |
|---|---|
| `pnr/<stem>.fs` | 書き込み用ビットストリーム |
| `pnr/<stem>.rpt.txt` | リソース使用量・I/O・ピン配置 |
| `pnr/<stem>_tr_content.html` | タイミングレポート（検査対象） |
| `pnr/<stem>.power.html` | 消費電力 |
| `gwsynthesis/<stem>.log` | 合成ログ |

## 7. この基板（Tang Nano 4K）の要点

- デバイス: `GW1NSR-4C` / pn `GW1NSR-LV4CQN48PC6/I5`（組み込み Cortex-M3 付き）
- 27 MHz 発振器 = pin **45**、ユーザ LED = pin **10**、キー = pin 14/15（Sipeed 公式例より）
- `<stem>.tr.html` はフレーム分割のみ。実体は `<stem>_tr_content.html`
- `WARN (PR1014) : Generic routing resource will be used to clock signal ...` は
  クロックを専用配線に割り当てていない場合の警告で、この規模では無害
- `.gprj` はファイル名とプロジェクト名が一致しないことがあるため、
  スクリプトは `*.gprj` を自動探索して stem を使う

## 8. LED1（pin 10）は DONE ピン兼用 — ハマりどころ

`fpga/blinky` の初回書き込みで「LED が点灯したまま点滅しない」現象が出た。
原因は P&R 設定の dual-purpose pin:

```
$ grep 'set DONE' impl/pnr/device.cfg
set DONE regular_io = false        # ← 既定。pin 10 は「設定完了」出力のまま
```

この状態では pin 10 は設計の出力にならず、コンフィグ完了を示す固定 High が出るだけ。
LED が光るので「書き込み成功・点滅しない」という紛らわしい見え方になる。
有効化には **Use DONE as regular IO**（`.gprj` の `use_done_as_gpio=1`）が必要。

この版の `gw_sh` は CLI から開いたときに `.gprj` の `<OptionInfo>` を反映しないため、
`tools/build.sh` が `.gprj` の `<Option name="k" value="v"/>` を
`set_option -k {v}` に変換して `build.tcl` として流し込んでいる:

```
$ cat fpga/blinky/build.tcl
open_project blinky.gprj
set_option -use_done_as_gpio {1}
run all
exit
```

結果 `device.cfg` が `set DONE regular_io = true` になり、LED が設計どおり点滅する
（実機で確認済み）。トレードオフとして DONE インジケータは失われる。

同様の dual-purpose 設定（`use_jtag_as_gpio`、`use_mspi_as_gpio` など）も
`.gprj` に追記すれば `build.sh` が同じ経路で反映する。
