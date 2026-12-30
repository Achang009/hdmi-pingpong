# EGO-XZ7 乒乓球遊戲（VHDL、HDMI 輸出）

640×480@60，分數顯示在畫面上方，先得 11 分獲勝。單人對電腦或雙人對打。

![遊戲畫面（由 VHDL 模擬產生）](docs/preview.gif)

目前狀態：遊戲規則、影像時序與 I2C 設定都通過模擬；**尚未上板驗證**。

## 上板

0. 板子電源關閉時，把 **SW8（6 顆的撥碼開關）全部撥到 ON**，再開電源。
   第 6 顆是 JTAG，沒有撥到 ON 時 Vivado 會找不到晶片。USB 線插在 **JTAG/UART**。
1. 開 Vivado，在下方的 Tcl Console 輸入（路徑用 `/`，路徑不要有中文或空格）：

   ```tcl
   source C:/你的路徑/pong_hdmi/create_project.tcl
   ```

2. 按 **Generate Bitstream**，完成後 Open Hardware Manager → Program Device。
3. SW7 撥下、HDMI 線接螢幕。LD0、LD1 都亮就代表時脈與 HDMI 晶片正常。
4. 按 BTNC 發球。

只用到 PL，不需要 Vitis / SDK，也不用建 block design。
Vivado 若警告沒有使用 PS7（ZPS7-1），可以忽略。

## 操作

| | 單人（SW0 撥下） | 雙人（SW0 撥上） |
|---|---|---|
| 左方（紅） | BTNU 上、BTND 下 | BTNL 上、BTND 下 |
| 右方（黃） | 電腦 | BTNU 上、BTNR 下 |

板子上的按鈕編號（依位置推定）：BTNU = S5、BTNL = S7、BTNC = S6、BTNR = S8、BTND = S9。

| 按鍵 | 功能 |
|---|---|
| BTNC | 發球（輪到玩家時）；比賽結束後重新開始 |
| SW1 | 撥上 = 困難（球速較快、電腦較強） |
| SW7 | 撥上 = 重置，玩的時候要撥下 |

**贏家發球**：誰得分就由誰發下一球，開機後第一球由左方發。發球前球黏在球拍上，
可以先移動球拍再發。單人模式輪到電腦時，它約 0.75 秒後會自動發球。

擊球點離球拍中心越遠，回球角度越斜；每 4 次擊球會加速一級。

## 架構

```
clk100 -> MMCM -> 25 MHz 像素時脈
                    |
  vga_sync --x,y--> pong_render --RGB--> rgb_to_ycbcr422 --16 bit--> ADV7511 --> HDMI
     |                  ^
     +--frame_tick--> pong_game（球、球拍、分數）      adv7511_init --I2C--> ADV7511
```

| 檔案 | 內容 |
|---|---|
| `src/pong_top.vhd` | 頂層：時脈、重置、腳位 |
| `src/pong_core.vhd` | 把下面各模組接起來 |
| `src/pong_pkg.vhd` | 尺寸、顏色、獲勝分數等常數，**要調整先看這裡** |
| `src/vga_sync.vhd` | 掃描時序，每幀發一次 `frame_tick` |
| `src/pong_game.vhd` | 遊戲邏輯與狀態機 |
| `src/pong_render.vhd` | 算出每個像素的顏色，包含記分板字型 |
| `src/rgb_to_ycbcr422.vhd` | 轉成 HDMI 晶片收的格式 |
| `src/adv7511_init.vhd` | I2C 主控端，開機設定 HDMI 晶片 |
| `constraints/ego_xz7_pong.xdc` | 腳位 |
| `sim/tb_game.vhd` | 自動打三局並檢查規則 |
| `sim/tb_hdmi.vhd` | 檢查 I2C 與影像時序，輸出 `frame.ppm` |

### 遊戲狀態機

```
     BTNC 或電腦自動              出界，未滿 11 分
S_SERVE --------> S_PLAY ---------------------------> S_POINT
   ^  ^             |                                    |
   |  |             | 出界，滿 11 分                      | 約 1 秒
   |  |             v                                    |
   |  +---BTNC--- S_OVER                                 |
   +-----------------------------------------------------+
```

### 為什麼不是直接輸出 TMDS

EGO-XZ7 的 HDMI 接頭前面有一顆 ADV7511 晶片，TMDS 由它產生。FPGA 要做兩件事：

- 開機時用 I2C（位址 0x72）寫入 42 個設定值，沒設定就不會有畫面。
- 持續送像素資料、同步訊號與像素時脈。資料線不夠送 24 bit RGB，
  所以送 16 bit YCbCr 4:2:2，由晶片轉回 RGB。

## 沒畫面時

| 現象 | 檢查 |
|---|---|
| `[Labtools 27-2269] No devices detected` | 電源燈有沒有亮；SW8 六顆是否全部 ON；改完要關電源再開 |
| LD0 不亮 | bitstream 沒有燒進去，或 100 MHz 時脈有問題 |
| LD1 不亮 | SW7 有沒有撥下；再不行就是 I2C 沒收到 ACK，檢查 `hdmi_scl`、`hdmi_sda` 腳位 |
| 兩顆都亮但沒畫面 | 螢幕輸入源、換 HDMI 線、SW7 撥上再撥下重新設定 |
| 紅色和藍色對調 | `rgb_to_ycbcr422.vhd` 裡 Cb、Cr 的順序互換 |

## 模擬

在 Vivado 直接 Run Simulation 會跑 `tb_game`；要跑 `tb_hdmi` 就把它設成 simulation top。
用 GHDL 的話：

```sh
ghdl -a --std=93c -C src/pong_pkg.vhd src/vga_sync.vhd src/pong_game.vhd src/pong_render.vhd \
  src/rgb_to_ycbcr422.vhd src/adv7511_init.vhd src/pong_core.vhd sim/tb_game.vhd sim/tb_hdmi.vhd
ghdl -e --std=93c tb_game && ghdl -r --std=93c tb_game --ieee-asserts=disable-at-0
ghdl -e --std=93c tb_hdmi && ghdl -r --std=93c tb_hdmi --ieee-asserts=disable-at-0
```

最後印出 `PASS` 就是全部通過。

## 腳位來源

- HDMI：[ADI 的 ZedBoard 參考設計](https://github.com/analogdevicesinc/hdl/blob/main/projects/common/zed/zed_system_constr.xdc)，
  和 [ATGXicefires/VHDL-learning](https://github.com/ATGXicefires/VHDL-learning) 在 EGO-XZ7 實際上板驗證的腳位相同
- 按鈕、開關、LED、時脈：上述專案與 [raylei50653/FPGA_HW](https://github.com/raylei50653/FPGA_HW)，兩者都取自 EGO-XZ7 的 Vivado board file
- ADV7511 暫存器：[Linux 驅動 adv7511_drv.c](https://github.com/torvalds/linux/blob/v6.6/drivers/gpu/drm/bridge/adv7511/adv7511_drv.c)
