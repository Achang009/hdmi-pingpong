----------------------------------------------------------------------------------
-- pong_core：把遊戲、繪圖、HDMI 資料格式與晶片設定接起來
--   全部跑在 25 MHz 像素時脈，不含任何 Xilinx 專用元件，可以直接模擬
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.pong_pkg.ALL;

entity pong_core is
    Generic (
        I2C_QUARTER    : positive := 63;
        I2C_START_WAIT : positive := 6_250_000
    );
    Port (
        clk      : in    STD_LOGIC;
        rst      : in    STD_LOGIC;
        btn_u    : in    STD_LOGIC;
        btn_d    : in    STD_LOGIC;
        btn_l    : in    STD_LOGIC;
        btn_r    : in    STD_LOGIC;
        btn_c    : in    STD_LOGIC;
        sw_2p    : in    STD_LOGIC;
        sw_hard  : in    STD_LOGIC;
        hdmi_d   : out   STD_LOGIC_VECTOR(15 downto 0);
        hdmi_de  : out   STD_LOGIC;
        hdmi_hs  : out   STD_LOGIC;
        hdmi_vs  : out   STD_LOGIC;
        hdmi_scl : inout STD_LOGIC;
        hdmi_sda : inout STD_LOGIC;
        hdmi_ok  : out   STD_LOGIC
    );
end pong_core;

architecture Structural of pong_core is
    signal x, y             : unsigned(9 downto 0);
    signal de0, hs0, vs0    : std_logic;
    signal de1              : std_logic := '0';
    signal hs1, vs1         : std_logic := '1';
    signal frame_tick       : std_logic;
    signal ball_x, ball_y   : integer range 0 to 1023;
    signal pad_l_y, pad_r_y : integer range 0 to 1023;
    signal score_l, score_r : integer range 0 to 99;
    signal state            : game_state_t;
    signal left_won, blink  : std_logic;
    signal rgb              : rgb_t;
begin

    u_sync : entity work.vga_sync
        port map (
            clk => clk, rst => rst, x => x, y => y,
            de => de0, hs => hs0, vs => vs0, frame_tick => frame_tick);

    u_game : entity work.pong_game
        port map (
            clk => clk, rst => rst, frame_tick => frame_tick,
            btn_u => btn_u, btn_d => btn_d, btn_l => btn_l, btn_r => btn_r, btn_c => btn_c,
            sw_2p => sw_2p, sw_hard => sw_hard,
            ball_x => ball_x, ball_y => ball_y, pad_l_y => pad_l_y, pad_r_y => pad_r_y,
            score_l => score_l, score_r => score_r,
            state => state, left_won => left_won, blink => blink);

    u_render : entity work.pong_render
        port map (
            clk => clk, x => x, y => y,
            ball_x => ball_x, ball_y => ball_y, pad_l_y => pad_l_y, pad_r_y => pad_r_y,
            score_l => score_l, score_r => score_r,
            state => state, left_won => left_won, blink => blink, rgb => rgb);

    -- 繪圖晚 1 個 clk，同步訊號跟著延遲
    process(clk)
    begin
        if rising_edge(clk) then
            de1 <= de0;
            hs1 <= hs0;
            vs1 <= vs0;
        end if;
    end process;

    u_422 : entity work.rgb_to_ycbcr422
        port map (
            clk => clk, rgb => rgb, de_in => de1, hs_in => hs1, vs_in => vs1,
            d => hdmi_d, de => hdmi_de, hs => hdmi_hs, vs => hdmi_vs);

    u_init : entity work.adv7511_init
        generic map (QUARTER => I2C_QUARTER, START_WAIT => I2C_START_WAIT)
        port map (clk => clk, rst => rst, scl => hdmi_scl, sda => hdmi_sda, done => hdmi_ok);

end Structural;
