----------------------------------------------------------------------------------
-- pong_top：EGO-XZ7（xc7z020clg484-1）乒乓球遊戲，HDMI 輸出
--   100 MHz 進來，用 MMCM 產生 25 MHz 像素時脈
--   hdmi_clk 用 ODDR 送出反相的像素時脈：上升緣落在資料的正中間（前後各 20 ns）
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
library UNISIM;
use UNISIM.VCOMPONENTS.ALL;

entity pong_top is
    Port (
        clk100   : in    STD_LOGIC;                       -- 板上 100 MHz
        sw_rst   : in    STD_LOGIC;                       -- SW7：撥上 = 重置
        sw_2p    : in    STD_LOGIC;                       -- SW0：撥上 = 雙人
        sw_hard  : in    STD_LOGIC;                       -- SW1：撥上 = 困難
        btn_c    : in    STD_LOGIC;
        btn_u    : in    STD_LOGIC;
        btn_d    : in    STD_LOGIC;
        btn_l    : in    STD_LOGIC;
        btn_r    : in    STD_LOGIC;
        led      : out   STD_LOGIC_VECTOR(1 downto 0);    -- LD0 = 時脈正常，LD1 = HDMI 晶片設定完成
        hdmi_clk : out   STD_LOGIC;
        hdmi_d   : out   STD_LOGIC_VECTOR(15 downto 0);
        hdmi_de  : out   STD_LOGIC;
        hdmi_hs  : out   STD_LOGIC;
        hdmi_vs  : out   STD_LOGIC;
        hdmi_scl : inout STD_LOGIC;
        hdmi_sda : inout STD_LOGIC
    );
end pong_top;

architecture Structural of pong_top is
    signal clk_fb, clk25_raw, clk25 : std_logic;
    signal locked   : std_logic;
    signal rst_pipe : std_logic_vector(3 downto 0) := (others => '1');
    signal rst      : std_logic;
begin

    -- VCO = 100 x 10 = 1000 MHz；1000 / 40 = 25 MHz
    u_mmcm : MMCME2_BASE
        generic map (
            CLKIN1_PERIOD    => 10.0,
            CLKFBOUT_MULT_F  => 10.0,
            DIVCLK_DIVIDE    => 1,
            CLKOUT0_DIVIDE_F => 40.0)
        port map (
            CLKIN1    => clk100,
            CLKFBIN   => clk_fb,
            CLKFBOUT  => clk_fb,
            CLKFBOUTB => open,
            CLKOUT0   => clk25_raw,
            CLKOUT0B  => open,
            CLKOUT1   => open,
            CLKOUT1B  => open,
            CLKOUT2   => open,
            CLKOUT2B  => open,
            CLKOUT3   => open,
            CLKOUT3B  => open,
            CLKOUT4   => open,
            CLKOUT5   => open,
            CLKOUT6   => open,
            LOCKED    => locked,
            PWRDWN    => '0',
            RST       => '0');

    u_bufg : BUFG port map (I => clk25_raw, O => clk25);

    -- 重置：非同步進入、同步離開
    process(clk25, locked, sw_rst)
    begin
        if locked = '0' or sw_rst = '1' then
            rst_pipe <= (others => '1');
        elsif rising_edge(clk25) then
            rst_pipe <= rst_pipe(2 downto 0) & '0';
        end if;
    end process;
    rst <= rst_pipe(3);

    u_core : entity work.pong_core
        port map (
            clk => clk25, rst => rst,
            btn_u => btn_u, btn_d => btn_d, btn_l => btn_l, btn_r => btn_r, btn_c => btn_c,
            sw_2p => sw_2p, sw_hard => sw_hard,
            hdmi_d => hdmi_d, hdmi_de => hdmi_de, hdmi_hs => hdmi_hs, hdmi_vs => hdmi_vs,
            hdmi_scl => hdmi_scl, hdmi_sda => hdmi_sda, hdmi_ok => led(1));

    u_oddr : ODDR
        generic map (DDR_CLK_EDGE => "SAME_EDGE", INIT => '0', SRTYPE => "SYNC")
        port map (Q => hdmi_clk, C => clk25, CE => '1', D1 => '0', D2 => '1', R => '0', S => '0');

    led(0) <= locked;

end Structural;
