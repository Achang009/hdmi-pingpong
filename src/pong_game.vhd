----------------------------------------------------------------------------------
-- pong_game：遊戲邏輯（球、球拍、碰撞、記分），每幀更新一次
--
--   狀態機：
--     S_SERVE  球黏在發球方的球拍上，跟著球拍移動；玩家按 BTNC 發球，電腦會自動發球
--              誰得分就由誰發下一球；開機後第一球由左方發
--     S_PLAY   球在飛；出左右邊界 -> 對方加 1 分
--     S_POINT  得分後停約 1 秒，再回 S_SERVE
--     S_OVER   有人先到 WIN_SCORE 分；按 BTNC 清除分數，回 S_SERVE
--
--   按鈕每幀（約 17 ms）才取樣一次，比機械彈跳的時間長，等於順便去彈跳
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.pong_pkg.ALL;

entity pong_game is
    Port (
        clk        : in  STD_LOGIC;
        rst        : in  STD_LOGIC;
        frame_tick : in  STD_LOGIC;
        btn_u      : in  STD_LOGIC;     -- 按鈕按下 = '1'（非同步輸入）
        btn_d      : in  STD_LOGIC;
        btn_l      : in  STD_LOGIC;
        btn_r      : in  STD_LOGIC;
        btn_c      : in  STD_LOGIC;
        sw_2p      : in  STD_LOGIC;     -- '0' 單人對電腦、'1' 雙人
        sw_hard    : in  STD_LOGIC;     -- '1' 球速較快、電腦較強
        ball_x     : out integer range 0 to 1023;
        ball_y     : out integer range 0 to 1023;
        pad_l_y    : out integer range 0 to 1023;
        pad_r_y    : out integer range 0 to 1023;
        score_l    : out integer range 0 to 99;
        score_r    : out integer range 0 to 99;
        state      : out game_state_t;
        left_won   : out STD_LOGIC;     -- S_OVER 時：'1' 左方獲勝
        blink      : out STD_LOGIC      -- 約每 0.5 秒翻轉一次，給閃爍用
    );
end pong_game;

architecture Behavioral of pong_game is

    constant PAD_MIN  : integer := FIELD_T;
    constant PAD_MAX  : integer := FIELD_B - PAD_H;
    constant PAD_MID  : integer := (FIELD_T + FIELD_B - PAD_H) / 2;
    constant FACE_L   : integer := PAD_L_X + PAD_W;       -- 球的左緣碰到左球拍的位置
    constant FACE_R   : integer := PAD_R_X - BALL_SZ;     -- 球的左緣（球碰到右球拍時）
    constant HOLD_Y   : integer := (PAD_H - BALL_SZ) / 2; -- 發球前，球在球拍中間的位置

    -- 球座標計算時會短暫超出畫面，所以留負數空間
    subtype pos_t is integer range -64 to 1023;

    signal st       : game_state_t := S_SERVE;
    signal bx       : pos_t := FACE_L;
    signal by       : pos_t := PAD_MID + HOLD_Y;
    signal vx       : integer range -15 to 15 := 0;
    signal vy       : integer range -15 to 15 := 0;
    signal speed    : integer range 0 to 15 := 4;         -- 目前的水平速度大小
    signal hit_cnt  : integer range 0 to 3 := 0;          -- 每擊球 4 次加速一級
    signal pl, pr   : pos_t := PAD_MID;
    signal sl, sr   : integer range 0 to 99 := 0;
    signal serve_l  : std_logic := '1';                   -- '1' 左方發球，'0' 右方發球
    signal won_l    : std_logic := '0';
    signal wait_cnt : integer range 0 to 127 := 0;
    signal ai_ofs   : integer range -32 to 31 := 0;       -- 電腦瞄準的偏移，讓回球角度有變化
    signal blink_cnt : unsigned(5 downto 0) := (others => '0');

    -- 按鈕、開關的兩級同步器
    signal in_meta, in_sync : std_logic_vector(6 downto 0) := (others => '0');
    signal c_prev  : std_logic := '0';

    -- 16 位元 LFSR 當亂數，每個 clk 都跑，所以結果跟按鈕按下的時間有關
    signal lfsr : std_logic_vector(15 downto 0) := x"ACE1";

    function clamp(v, lo, hi : integer) return integer is
    begin
        if v < lo then
            return lo;
        elsif v > hi then
            return hi;
        else
            return v;
        end if;
    end function;

    -- 球拍下一個位置
    function pad_move(p : integer; up, dn : std_logic; step : integer) return integer is
    begin
        if up = '1' and dn = '0' then
            return clamp(p - step, PAD_MIN, PAD_MAX);
        elsif dn = '1' and up = '0' then
            return clamp(p + step, PAD_MIN, PAD_MAX);
        else
            return p;
        end if;
    end function;

    -- 球與球拍在垂直方向是否重疊
    function overlap(ball, pad : integer) return boolean is
    begin
        return ball + BALL_SZ > pad and ball < pad + PAD_H;
    end function;

    -- 擊球點離球拍中心越遠，回球角度越斜：(球中心 - 球拍中心) / 8，四捨五入
    function bounce_vy(ball, pad : integer) return integer is
        variable d : signed(8 downto 0);
    begin
        d := to_signed((ball + BALL_SZ / 2) - (pad + PAD_H / 2) + 4, 9);
        return clamp(to_integer(shift_right(d, 3)), -BALL_VY_MAX, BALL_VY_MAX);
    end function;

begin

    process(clk)
        variable u, d, l, r, c, two_p, hard : std_logic;
        variable start       : boolean;
        variable l_up, l_dn  : std_logic;
        variable r_up, r_dn  : std_logic;
        variable r_step      : integer range 0 to 15;
        variable target      : integer range -128 to 1151;
        variable pl_n, pr_n  : integer range -64 to 1023;      -- 球拍這一幀的新位置
        variable serve_now   : boolean;
        variable nx, ny      : integer range -128 to 1151;
        variable nvx, nvy    : integer range -15 to 15;
        variable hit         : boolean;
    begin
        if rising_edge(clk) then
            in_meta <= sw_hard & sw_2p & btn_c & btn_r & btn_l & btn_d & btn_u;
            in_sync <= in_meta;
            lfsr    <= lfsr(14 downto 0) & (lfsr(15) xor lfsr(13) xor lfsr(12) xor lfsr(10));

            if rst = '1' then
                st        <= S_SERVE;
                bx        <= FACE_L;
                by        <= PAD_MID + HOLD_Y;
                vx        <= 0;
                vy        <= 0;
                speed     <= 4;
                hit_cnt   <= 0;
                pl        <= PAD_MID;
                pr        <= PAD_MID;
                sl        <= 0;
                sr        <= 0;
                serve_l   <= '1';
                won_l     <= '0';
                wait_cnt  <= 0;
                ai_ofs    <= 0;
                c_prev    <= '1';      -- reset 時按著 BTNC 不會馬上發球
                blink_cnt <= (others => '0');

            elsif frame_tick = '1' then
                u     := in_sync(0);
                d     := in_sync(1);
                l     := in_sync(2);
                r     := in_sync(3);
                c     := in_sync(4);
                two_p := in_sync(5);
                hard  := in_sync(6);

                blink_cnt <= blink_cnt + 1;
                c_prev    <= c;
                start     := c = '1' and c_prev = '0';

                ------------------------------------------------------------------
                -- 1. 球拍
                ------------------------------------------------------------------
                r_step := PAD_SPEED;
                if two_p = '1' then
                    -- 雙人：左方用左下角兩顆（BTNL 上、BTND 下），右方用右上角兩顆（BTNU 上、BTNR 下）
                    l_up := l;
                    l_dn := d;
                    r_up := u;
                    r_dn := r;
                else
                    -- 單人：BTNU / BTND 控制左方，右方由電腦追球
                    l_up := u;
                    l_dn := d;
                    r_up := '0';
                    r_dn := '0';
                    if hard = '1' then
                        r_step := 4;
                    else
                        r_step := 3;
                    end if;
                    -- 球往右飛而且過了中線才追，否則慢慢回到中間
                    if st = S_PLAY and vx > 0 and bx > H_ACTIVE / 2 then
                        target := by + BALL_SZ / 2 - PAD_H / 2 + ai_ofs;
                    else
                        target := PAD_MID;
                    end if;
                    if pr > target + 3 then
                        r_up := '1';
                    elsif pr < target - 3 then
                        r_dn := '1';
                    end if;
                end if;

                pl_n := pl;
                pr_n := pr;
                if st /= S_OVER then
                    pl_n := pad_move(pl, l_up, l_dn, PAD_SPEED);
                    pr_n := pad_move(pr, r_up, r_dn, r_step);
                end if;
                pl <= pl_n;
                pr <= pr_n;

                ------------------------------------------------------------------
                -- 2. 球與狀態機
                ------------------------------------------------------------------
                case st is
                    when S_SERVE =>
                        -- 球黏在發球方的球拍上
                        if serve_l = '1' then
                            bx <= FACE_L;
                            by <= pl_n + HOLD_Y;
                        else
                            bx <= FACE_R;
                            by <= pr_n + HOLD_Y;
                        end if;
                        hit_cnt <= 0;

                        -- 單人模式輪到右方時，電腦等一下就自己發球；其他情況由玩家按 BTNC
                        serve_now := start;
                        if two_p = '0' and serve_l = '0' then
                            serve_now := wait_cnt >= AI_SERVE_WAIT - 1;
                            if wait_cnt < AI_SERVE_WAIT then
                                wait_cnt <= wait_cnt + 1;
                            end if;
                        end if;

                        if serve_now then
                            if hard = '1' then
                                nvx := 6;
                            else
                                nvx := 4;
                            end if;
                            speed <= nvx;
                            if serve_l = '1' then
                                vx <= nvx;                 -- 左方發球，往右飛
                            else
                                vx <= -nvx;                -- 右方發球，往左飛
                            end if;
                            -- 發球的上下角度隨機：-4..3
                            vy <= to_integer(signed(lfsr(2 downto 0)));
                            st <= S_PLAY;
                        end if;

                    when S_PLAY =>
                        nx  := bx + vx;
                        ny  := by + vy;
                        nvx := vx;
                        nvy := vy;
                        hit := false;

                        -- 上下牆反彈
                        if ny < FIELD_T then
                            ny  := FIELD_T;
                            nvy := -vy;
                        elsif ny > FIELD_B - BALL_SZ then
                            ny  := FIELD_B - BALL_SZ;
                            nvy := -vy;
                        end if;

                        -- 球拍：這一幀剛好越過球拍正面，而且高度有重疊才算打到
                        -- （已經飛過球拍正面的球救不回來）
                        if vx < 0 and bx >= FACE_L and nx < FACE_L and overlap(ny, pl) then
                            nx  := FACE_L;
                            nvx := speed;
                            nvy := bounce_vy(ny, pl);
                            hit := true;
                        elsif vx > 0 and bx <= FACE_R and nx > FACE_R and overlap(ny, pr) then
                            nx  := FACE_R;
                            nvx := -speed;
                            nvy := bounce_vy(ny, pr);
                            hit := true;
                        end if;

                        if hit then
                            ai_ofs <= to_integer(signed(lfsr(5 downto 0))) / 2 * 3 / 2;
                            if hit_cnt = 3 then
                                hit_cnt <= 0;
                                if speed < BALL_VX_MAX then
                                    speed <= speed + 1;
                                end if;
                            else
                                hit_cnt <= hit_cnt + 1;
                            end if;
                        end if;

                        -- 出界得分；得分的一方發下一球
                        if nx <= 0 then
                            nx      := 0;
                            sr      <= sr + 1;
                            serve_l <= '0';
                            if sr + 1 = WIN_SCORE then
                                won_l <= '0';
                                st    <= S_OVER;
                            else
                                st <= S_POINT;
                            end if;
                        elsif nx >= H_ACTIVE - BALL_SZ then
                            nx      := H_ACTIVE - BALL_SZ;
                            sl      <= sl + 1;
                            serve_l <= '1';
                            if sl + 1 = WIN_SCORE then
                                won_l <= '1';
                                st    <= S_OVER;
                            else
                                st <= S_POINT;
                            end if;
                        end if;

                        bx       <= nx;
                        by       <= ny;
                        vx       <= nvx;
                        vy       <= nvy;
                        wait_cnt <= 0;

                    when S_POINT =>
                        if wait_cnt = POINT_WAIT - 1 then
                            wait_cnt <= 0;
                            st <= S_SERVE;
                        else
                            wait_cnt <= wait_cnt + 1;
                        end if;

                    when S_OVER =>
                        if start then
                            sl <= 0;
                            sr <= 0;
                            st <= S_SERVE;
                        end if;
                end case;
            end if;
        end if;
    end process;

    ball_x   <= bx;
    ball_y   <= by;
    pad_l_y  <= pl;
    pad_r_y  <= pr;
    score_l  <= sl;
    score_r  <= sr;
    state    <= st;
    left_won <= won_l;
    blink    <= blink_cnt(4);

end Behavioral;
