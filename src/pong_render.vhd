----------------------------------------------------------------------------------
-- pong_render：給一個座標 (x, y)，算出該像素的顏色
--   不用 framebuffer，每個像素即時判斷落在哪個物件上，前面的蓋過後面的
--   輸出 rgb 比 x、y 晚 1 個 clk
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.pong_pkg.ALL;

entity pong_render is
    Port (
        clk      : in  STD_LOGIC;
        x        : in  UNSIGNED(9 downto 0);
        y        : in  UNSIGNED(9 downto 0);
        ball_x   : in  integer range 0 to 1023;
        ball_y   : in  integer range 0 to 1023;
        pad_l_y  : in  integer range 0 to 1023;
        pad_r_y  : in  integer range 0 to 1023;
        score_l  : in  integer range 0 to 99;
        score_r  : in  integer range 0 to 99;
        state    : in  game_state_t;
        left_won : in  STD_LOGIC;
        blink    : in  STD_LOGIC;
        rgb      : out rgb_t
    );
end pong_render;

architecture Behavioral of pong_render is

    -- 5x7 點陣字：每列 5 bit，最左邊的點是最高位
    -- 編號 0..9 = 數字，10 = W，11 = I，12 = N，13 = 空白
    type glyph_t is array (0 to 6) of std_logic_vector(4 downto 0);
    type font_t  is array (0 to 13) of glyph_t;
    constant G_W     : integer := 10;
    constant G_I     : integer := 11;
    constant G_N     : integer := 12;
    constant G_BLANK : integer := 13;
    constant FONT : font_t := (
        ("01110", "10001", "10011", "10101", "11001", "10001", "01110"),   -- 0
        ("00100", "01100", "00100", "00100", "00100", "00100", "01110"),   -- 1
        ("01110", "10001", "00001", "00110", "01000", "10000", "11111"),   -- 2
        ("01110", "10001", "00001", "00110", "00001", "10001", "01110"),   -- 3
        ("00010", "00110", "01010", "10010", "11111", "00010", "00010"),   -- 4
        ("11111", "10000", "11110", "00001", "00001", "10001", "01110"),   -- 5
        ("00110", "01000", "10000", "11110", "10001", "10001", "01110"),   -- 6
        ("11111", "00001", "00010", "00100", "01000", "01000", "01000"),   -- 7
        ("01110", "10001", "10001", "01110", "10001", "10001", "01110"),   -- 8
        ("01110", "10001", "10001", "01111", "00001", "00010", "01100"),   -- 9
        ("10001", "10001", "10001", "10101", "10101", "11011", "10001"),   -- W
        ("01110", "00100", "00100", "00100", "00100", "00100", "01110"),   -- I
        ("10001", "11001", "10101", "10011", "10001", "10001", "10001"),   -- N
        ("00000", "00000", "00000", "00000", "00000", "00000", "00000"));  -- 空白

    -- 12x12 的圓球
    type ball_rom_t is array (0 to BALL_SZ - 1) of std_logic_vector(0 to BALL_SZ - 1);
    constant BALL_ROM : ball_rom_t := (
        "000011110000",
        "001111111100",
        "011111111110",
        "011111111110",
        "111111111111",
        "111111111111",
        "111111111111",
        "111111111111",
        "011111111110",
        "011111111110",
        "001111111100",
        "000011110000");

    function in_box(px, py, x0, y0, w, h : integer) return boolean is
    begin
        return px >= x0 and px < x0 + w and py >= y0 and py < y0 + h;
    end function;

    -- (px, py) 是否落在左上角為 (x0, y0)、放大 8 倍的字 g 的亮點上
    function glyph_on(px, py, x0, y0 : integer; g : integer range 0 to 13) return boolean is
        variable dx, dy   : unsigned(10 downto 0);
        variable col, row : integer range 0 to 7;
        variable bits     : std_logic_vector(4 downto 0);
    begin
        dx  := unsigned(to_signed(px - x0, 11));
        dy  := unsigned(to_signed(py - y0, 11));
        col := to_integer(dx(5 downto 3));                 -- 除以 8
        row := to_integer(dy(5 downto 3));
        if not in_box(px, py, x0, y0, 40, 56) or col > 4 or row > 6 then
            return false;
        end if;
        bits := FONT(g)(row);
        return bits(4 - col) = '1';
    end function;

    -- (px, py) 是否落在左上角為 (bx, by) 的球上
    function ball_on(px, py, bx, by : integer) return boolean is
        variable dx, dy   : unsigned(10 downto 0);
        variable col, row : integer range 0 to 15;
        variable bits     : std_logic_vector(0 to BALL_SZ - 1);
    begin
        dx  := unsigned(to_signed(px - bx, 11));
        dy  := unsigned(to_signed(py - by, 11));
        col := to_integer(dx(3 downto 0));
        row := to_integer(dy(3 downto 0));
        if not in_box(px, py, bx, by, BALL_SZ, BALL_SZ) or col > BALL_SZ - 1 or row > BALL_SZ - 1 then
            return false;
        end if;
        bits := BALL_ROM(row);
        return bits(col) = '1';
    end function;

    -- 分數每幀最多變一次，先拆成十位、個位存起來
    signal l_tens, l_ones, r_tens, r_ones : integer range 0 to 13 := 0;

    -- 十位數；0 不顯示
    function tens_of(s : integer range 0 to 99) return integer is
    begin
        for i in 9 downto 1 loop
            if s >= i * 10 then
                return i;
            end if;
        end loop;
        return G_BLANK;
    end function;

    function ones_of(s : integer range 0 to 99) return integer is
    begin
        for i in 9 downto 1 loop
            if s >= i * 10 then
                return s - i * 10;
            end if;
        end loop;
        return s;
    end function;

begin

    process(clk)
        variable px, py       : integer range 0 to 1023;
        variable show_l       : boolean;
        variable show_r       : boolean;
        variable win_x        : integer range 0 to 1023;
        variable win_c        : rgb_t;
        variable col          : rgb_t;
    begin
        if rising_edge(clk) then
            l_tens <= tens_of(score_l);
            l_ones <= ones_of(score_l);
            r_tens <= tens_of(score_r);
            r_ones <= ones_of(score_r);

            px := to_integer(x);
            py := to_integer(y);

            -- 比賽結束時，贏家的分數閃爍
            show_l := not (state = S_OVER and left_won = '1' and blink = '1');
            show_r := not (state = S_OVER and left_won = '0' and blink = '1');

            if left_won = '1' then
                win_x := WIN_L_X;
                win_c := C_LEFT;
            else
                win_x := WIN_R_X;
                win_c := C_RIGHT;
            end if;

            if py < WALL_T_Y then
                ----------------------------------------------------------------
                -- 記分板
                ----------------------------------------------------------------
                col := C_BOARD;
                if show_l and (glyph_on(px, py, SCORE_L_X, SCORE_Y, l_tens) or
                               glyph_on(px, py, SCORE_L_X + GLYPH_CELL, SCORE_Y, l_ones)) then
                    col := C_LEFT;
                elsif show_r and (glyph_on(px, py, SCORE_R_X, SCORE_Y, r_tens) or
                                  glyph_on(px, py, SCORE_R_X + GLYPH_CELL, SCORE_Y, r_ones)) then
                    col := C_RIGHT;
                elsif in_box(px, py, 316, 24, 8, 8) or in_box(px, py, 316, 40, 8, 8) then
                    col := C_NET;                          -- 冒號
                end if;
            else
                ----------------------------------------------------------------
                -- 球桌
                ----------------------------------------------------------------
                col := C_TABLE;
                if px >= H_ACTIVE / 2 - 2 and px < H_ACTIVE / 2 + 2 and y(4) = '0' then
                    col := C_NET;                          -- 虛線球網
                end if;
                if py < WALL_T_Y + WALL_H or (py >= WALL_B_Y and py < WALL_B_Y + WALL_H) then
                    col := C_WHITE;
                elsif py >= WALL_B_Y + WALL_H then
                    col := C_BOARD;
                end if;
                if in_box(px, py, PAD_L_X, pad_l_y, PAD_W, PAD_H) then
                    col := C_LEFT;
                end if;
                if in_box(px, py, PAD_R_X, pad_r_y, PAD_W, PAD_H) then
                    col := C_RIGHT;
                end if;
                if state = S_OVER then
                    if glyph_on(px, py, win_x, WIN_Y, G_W) or
                       glyph_on(px, py, win_x + GLYPH_CELL, WIN_Y, G_I) or
                       glyph_on(px, py, win_x + 2 * GLYPH_CELL, WIN_Y, G_N) then
                        col := win_c;
                    end if;
                elsif ball_on(px, py, ball_x, ball_y) then
                    col := C_WHITE;
                end if;
            end if;

            rgb <= col;
        end if;
    end process;

end Behavioral;
