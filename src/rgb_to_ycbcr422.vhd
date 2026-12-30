----------------------------------------------------------------------------------
-- rgb_to_ycbcr422：RGB888 -> 16 bit YCbCr 4:2:2，送給板上的 ADV7511
--
--   為什麼要轉：ADV7511 收 24 bit RGB 時會用到 D35..D28，但這塊板子沒有把那些腳
--   接到 FPGA，只能用 16 bit 的 YCbCr 4:2:2。晶片收到後會自己轉回 RGB 送到螢幕。
--
--   d(15:8) = Cb、Cr 輪流（每行第一個像素放 Cb），d(7:0) = Y
--   每兩個像素共用一組色度，取第一個像素的
--   轉換係數：BT.709 有限範圍，乘 256 取整數
--   延遲 2 個 clk；de、hs、vs 一起延遲，保持對齊
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.pong_pkg.ALL;

entity rgb_to_ycbcr422 is
    Port (
        clk    : in  STD_LOGIC;
        rgb    : in  rgb_t;
        de_in  : in  STD_LOGIC;
        hs_in  : in  STD_LOGIC;
        vs_in  : in  STD_LOGIC;
        d      : out STD_LOGIC_VECTOR(15 downto 0);
        de     : out STD_LOGIC;
        hs     : out STD_LOGIC;
        vs     : out STD_LOGIC
    );
end rgb_to_ycbcr422;

architecture Behavioral of rgb_to_ycbcr422 is
    signal y1, cb1, cr1  : std_logic_vector(7 downto 0) := (others => '0');
    signal de1           : std_logic := '0';
    signal hs1, vs1      : std_logic := '1';
    signal second        : std_logic := '0';                      -- '1' = 一對像素中的第二個
    signal cr_hold       : std_logic_vector(7 downto 0) := (others => '0');

    -- 除以 256（取高位元）
    function div256(v : integer) return std_logic_vector is
        variable u : unsigned(15 downto 0);
    begin
        u := to_unsigned(v, 16);
        return std_logic_vector(u(15 downto 8));
    end function;
begin

    process(clk)
        variable r, g, b : integer range 0 to 255;
    begin
        if rising_edge(clk) then
            -- 第 1 級：色彩轉換（偏移量多加 128 是為了四捨五入）
            r := to_integer(unsigned(rgb(23 downto 16)));
            g := to_integer(unsigned(rgb(15 downto 8)));
            b := to_integer(unsigned(rgb(7 downto 0)));
            y1  <= div256( 16 * 256 + 128 +  47 * r + 157 * g +  16 * b);
            cb1 <= div256(128 * 256 + 128 -  26 * r -  86 * g + 112 * b);
            cr1 <= div256(128 * 256 + 128 + 112 * r - 102 * g -  10 * b);
            de1 <= de_in;
            hs1 <= hs_in;
            vs1 <= vs_in;

            -- 第 2 級：4:4:4 -> 4:2:2（這一級直接接到輸出腳）
            de <= de1;
            hs <= hs1;
            vs <= vs1;
            if de1 = '0' then
                second <= '0';
                d      <= x"8010";                                -- 遮沒期間送黑色
            elsif second = '0' then
                second  <= '1';
                cr_hold <= cr1;
                d       <= cb1 & y1;
            else
                second <= '0';
                d      <= cr_hold & y1;
            end if;
        end if;
    end process;

end Behavioral;
