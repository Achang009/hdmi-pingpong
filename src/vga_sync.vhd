----------------------------------------------------------------------------------
-- vga_sync：640x480@60 掃描計數器
--   x、y        目前掃描到的座標（de = '1' 時才在可視區）
--   hs、vs      同步訊號，低電位有效
--   frame_tick  每幀一個 clk 的脈波，在畫面剛掃完時發出；
--               遊戲只在這時候更新位置，所以畫面不會撕裂
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.pong_pkg.ALL;

entity vga_sync is
    Port (
        clk        : in  STD_LOGIC;
        rst        : in  STD_LOGIC;
        x          : out UNSIGNED(9 downto 0);
        y          : out UNSIGNED(9 downto 0);
        de         : out STD_LOGIC;
        hs         : out STD_LOGIC;
        vs         : out STD_LOGIC;
        frame_tick : out STD_LOGIC
    );
end vga_sync;

architecture Behavioral of vga_sync is
    signal h_cnt : integer range 0 to H_TOTAL - 1 := 0;
    signal v_cnt : integer range 0 to V_TOTAL - 1 := 0;
begin

    process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                h_cnt <= 0;
                v_cnt <= 0;
            elsif h_cnt = H_TOTAL - 1 then
                h_cnt <= 0;
                if v_cnt = V_TOTAL - 1 then
                    v_cnt <= 0;
                else
                    v_cnt <= v_cnt + 1;
                end if;
            else
                h_cnt <= h_cnt + 1;
            end if;
        end if;
    end process;

    x  <= to_unsigned(h_cnt, 10);
    y  <= to_unsigned(v_cnt, 10);
    de <= '1' when h_cnt < H_ACTIVE and v_cnt < V_ACTIVE else '0';
    hs <= '0' when h_cnt >= H_ACTIVE + H_FP and h_cnt < H_ACTIVE + H_FP + H_SYNC else '1';
    vs <= '0' when v_cnt >= V_ACTIVE + V_FP and v_cnt < V_ACTIVE + V_FP + V_SYNC else '1';
    frame_tick <= '1' when h_cnt = 0 and v_cnt = V_ACTIVE else '0';

end Behavioral;
