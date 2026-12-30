## 乒乓球遊戲腳位檔：EGO-XZ7（xc7z020clg484-1）

## 100 MHz 時脈
set_property -dict {PACKAGE_PIN Y9  IOSTANDARD LVCMOS33} [get_ports clk100]
create_clock -period 10.000 -name sys_clk [get_ports clk100]

## 開關（撥上 = 1）
set_property -dict {PACKAGE_PIN F22 IOSTANDARD LVCMOS25} [get_ports sw_2p]     ;# SW0
set_property -dict {PACKAGE_PIN G22 IOSTANDARD LVCMOS25} [get_ports sw_hard]   ;# SW1
set_property -dict {PACKAGE_PIN M15 IOSTANDARD LVCMOS25} [get_ports sw_rst]    ;# SW7

## 按鈕（按下 = 1）
set_property -dict {PACKAGE_PIN P16 IOSTANDARD LVCMOS25} [get_ports btn_c]     ;# BTNC
set_property -dict {PACKAGE_PIN T18 IOSTANDARD LVCMOS25} [get_ports btn_u]     ;# BTNU
set_property -dict {PACKAGE_PIN R16 IOSTANDARD LVCMOS25} [get_ports btn_d]     ;# BTND
set_property -dict {PACKAGE_PIN N15 IOSTANDARD LVCMOS25} [get_ports btn_l]     ;# BTNL
set_property -dict {PACKAGE_PIN R18 IOSTANDARD LVCMOS25} [get_ports btn_r]     ;# BTNR

## LED（1 = 亮）
set_property -dict {PACKAGE_PIN T22 IOSTANDARD LVCMOS33} [get_ports {led[0]}]  ;# LD0 時脈正常
set_property -dict {PACKAGE_PIN T21 IOSTANDARD LVCMOS33} [get_ports {led[1]}]  ;# LD1 HDMI 晶片設定完成

## HDMI：接到板上的 ADV7511
set_property -dict {PACKAGE_PIN W18  IOSTANDARD LVCMOS33} [get_ports hdmi_clk]
set_property -dict {PACKAGE_PIN V17  IOSTANDARD LVCMOS33} [get_ports hdmi_hs]
set_property -dict {PACKAGE_PIN W17  IOSTANDARD LVCMOS33} [get_ports hdmi_vs]
set_property -dict {PACKAGE_PIN U16  IOSTANDARD LVCMOS33} [get_ports hdmi_de]
set_property -dict {PACKAGE_PIN Y13  IOSTANDARD LVCMOS33} [get_ports {hdmi_d[0]}]
set_property -dict {PACKAGE_PIN AA13 IOSTANDARD LVCMOS33} [get_ports {hdmi_d[1]}]
set_property -dict {PACKAGE_PIN AA14 IOSTANDARD LVCMOS33} [get_ports {hdmi_d[2]}]
set_property -dict {PACKAGE_PIN Y14  IOSTANDARD LVCMOS33} [get_ports {hdmi_d[3]}]
set_property -dict {PACKAGE_PIN AB15 IOSTANDARD LVCMOS33} [get_ports {hdmi_d[4]}]
set_property -dict {PACKAGE_PIN AB16 IOSTANDARD LVCMOS33} [get_ports {hdmi_d[5]}]
set_property -dict {PACKAGE_PIN AA16 IOSTANDARD LVCMOS33} [get_ports {hdmi_d[6]}]
set_property -dict {PACKAGE_PIN AB17 IOSTANDARD LVCMOS33} [get_ports {hdmi_d[7]}]
set_property -dict {PACKAGE_PIN AA17 IOSTANDARD LVCMOS33} [get_ports {hdmi_d[8]}]
set_property -dict {PACKAGE_PIN Y15  IOSTANDARD LVCMOS33} [get_ports {hdmi_d[9]}]
set_property -dict {PACKAGE_PIN W13  IOSTANDARD LVCMOS33} [get_ports {hdmi_d[10]}]
set_property -dict {PACKAGE_PIN W15  IOSTANDARD LVCMOS33} [get_ports {hdmi_d[11]}]
set_property -dict {PACKAGE_PIN V15  IOSTANDARD LVCMOS33} [get_ports {hdmi_d[12]}]
set_property -dict {PACKAGE_PIN U17  IOSTANDARD LVCMOS33} [get_ports {hdmi_d[13]}]
set_property -dict {PACKAGE_PIN V14  IOSTANDARD LVCMOS33} [get_ports {hdmi_d[14]}]
set_property -dict {PACKAGE_PIN V13  IOSTANDARD LVCMOS33} [get_ports {hdmi_d[15]}]
set_property -dict {PACKAGE_PIN AA18 IOSTANDARD LVCMOS33 PULLUP true} [get_ports hdmi_scl]
set_property -dict {PACKAGE_PIN Y16  IOSTANDARD LVCMOS33 PULLUP true} [get_ports hdmi_sda]

## 影像輸出的暫存器放進 IOB，和 ODDR 送出的時脈延遲一致
set_property IOB TRUE [get_ports {hdmi_d[*] hdmi_de hdmi_hs hdmi_vs}]

## 按鈕、開關有同步器；LED、I2C 很慢；影像資料與時脈的相位由電路保證（前後各 20 ns）
set_false_path -from [get_ports {sw_* btn_* hdmi_sda}]
set_false_path -to   [get_ports {led[*] hdmi_*}]
