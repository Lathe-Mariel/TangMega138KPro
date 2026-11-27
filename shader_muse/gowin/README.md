# Phase 1 — Gowin プロジェクト (DVI 720p テストパターン)

Tang Mega 138K Pro Dock の DVI TX0 から 1280×720@60 のテストパターンを出すための土台。
RTL はすべて自作 (ビデオタイミング、TMDSエンコーダ、OSER10シリアライザ接続)。
ピン配置とクロック入力 (50MHz, P16) は Sipeed 公式サンプル `simple_video_out` で確認した値を使用。

## 構成
- `shader720p.gprj` — Gowin プロジェクト (デバイスは公式サンプルと同じ GW5AST-138B / GW5AST-LV138FPG676AES を初期値にした)
- `src/top.v` — トップ。clock_gen → video_timing → test_pattern → dvi_tx
- `src/video_timing.v` — 720p60 タイミング (総画素 1650×750、同期は正極性)
- `src/tmds_encoder.v` — DVI 1.0 仕様の TMDS 8b/10b エンコーダ
- `src/dvi_tx.v` — OSER10 (FCLK=5×ピクセルクロック、DDR) + TLVDS_OBUF ×4
- `src/test_pattern.v` — カラーバー+移動する白枠 (Phase 1b でフレームバッファ読み出しに差し替え)
- `src/clock_gen.v` — **クロック生成の受け口。合成前にIP生成が必要 (下記)**
- `src/shader.cst` / `src/shader.sdc` — ピン制約 (DVI TX0: データ AB24/AC24, V24/W24, AA22/AA23、クロック Y22/Y23、clk P16、resetn G16) / タイミング制約
- `sim/` — Icarus Verilog 用スタブとテストベンチ (合成には入れない)

## 手順
1. Gowin IDE (商用版 V1.9.9以降) で `shader720p.gprj` を開く。
   - デバイス設定は自分のチップ刻印に合わせること。公式Wikiでは GW5AST-LV138FPG676A、
     パッケージ FCPBG676A、Device Version の確認を求めている。サンプルの `...676AES` と
     食い違う場合はチップ側を正とすること。
2. IP Core Generator でクロックを生成し、`src/clock_gen.v` の中身を差し替える:
   - 入力 50MHz → 出力 371.25MHz と 74.25MHz (PLL 1個 + CLKDIV /5 でも可)
   - ポートは `clk_pixel` (74.25MHz), `clk_5x` (371.25MHz), `lock` を維持すること
3. 合成・配置配線・書き込み (Gowin Programmer)。DVI/HDMI モニタを TX0 側コネクタに接続。
4. 期待結果: 8色カラーバー、白い外枠、左上付近を横に移動する白い箱が表示される。

## シミュレーション検証 (実施済み 2026-11-27, Icarus Verilog)
```
cd sim
iverilog -o tb_tmds.vvp  -s tb_tmds  tb_video.v ../src/tmds_encoder.v && vvp tb_tmds.vvp   # TB_TMDS PASS
iverilog -o tb_video.vvp -s tb_video tb_video.v ../src/video_timing.v && vvp tb_video.vvp  # TB_VIDEO PASS
```
- TMDS: 制御トークン4種が仕様値と一致、ランダムデータ2000個のエンコード→デコード往復一致、disparity が ±10 以内
- タイミング: 1フレームの有効画素数 921,600、hsync 幅 40 を確認

## 注意・既知のリスク
- OSER10 のビット順 (D0から送信) と TLVDS_OBUF の差動ペア解決は公式サンプルの流儀に合わせたが、
  実機で色が化ける場合はまずこの2点を疑うこと (次善策: 公式サンプルの svo 式出力段との比較)。
- PLL の具体的なパラメータは IP 生成時に決まるため、このリポジトリには含めていない。
- クロック制約は 50MHz 入力のみ。IP 生成後は生成クロック制約の追加が望ましい。
