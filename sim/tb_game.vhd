----------------------------------------------------------------------------------
-- tb_game：自動打完三局，檢查遊戲規則（全部通過會印出 PASS）
--   frame_tick 每 8 個 clk 給一次，不用等真正的一幀，所以很快跑完
--   左方由 testbench 追球（單人），右方是設計裡的電腦
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.pong_pkg.ALL;

entity tb_game is
end tb_game;

architecture sim of tb_game is
    signal clk        : std_logic := '0';
    signal rst        : std_logic := '1';
    signal frame_tick : std_logic := '0';
    signal u, d, c    : std_logic := '0';
    signal l, r       : std_logic := '0';
    signal two_p      : std_logic := '0';
    signal hard       : std_logic := '0';
    signal bx, by, pl, pr : integer range 0 to 1023;
    signal sl, sr     : integer range 0 to 99;
    signal st         : game_state_t;
    signal lw, blink  : std_logic;
    signal finished   : boolean := false;
begin
    clk <= not clk after 20 ns when not finished else '0';

    dut : entity work.pong_game
        port map (
            clk => clk, rst => rst, frame_tick => frame_tick,
            btn_u => u, btn_d => d, btn_l => l, btn_r => r, btn_c => c,
            sw_2p => two_p, sw_hard => hard,
            ball_x => bx, ball_y => by, pad_l_y => pl, pad_r_y => pr,
            score_l => sl, score_r => sr, state => st, left_won => lw, blink => blink);

    process
        variable old_sl, old_sr, old_bx : integer;
        variable old_st                 : game_state_t;
        variable dir, new_dir           : integer;
        variable hits, max_rally, rally : integer := 0;
        variable frames                 : integer := 0;
        variable aim                    : integer := 0;
        variable p0, p1                 : integer;
        variable left_scored            : boolean := true;     -- 第一球由左方發
        variable l_serves, r_serves     : integer := 0;

        procedure frame is
        begin
            for i in 1 to 6 loop                           -- 讓按鈕先通過同步器
                wait until rising_edge(clk);
            end loop;
            frame_tick <= '1';
            wait until rising_edge(clk);
            frame_tick <= '0';
            wait until rising_edge(clk);
            frames := frames + 1;
        end procedure;

        procedure press_c is
        begin
            c <= '1'; frame; frame;
            c <= '0'; frame;
        end procedure;

        -- 打一局；track = 左方會追球，false = 左方完全不動
        procedure play_match(track : boolean) is
        begin
            dir := 0;
            while st /= S_OVER loop
                assert frames < 400000 report "FAIL: match never ends" severity failure;
                old_sl := sl; old_sr := sr; old_st := st; old_bx := bx;
                u <= '0'; d <= '0';
                if track then
                    aim := by + 6 - 32 + ((frames / 64) mod 7) * 8 - 24;
                    if pl > aim + 4 then u <= '1'; elsif pl < aim - 4 then d <= '1'; end if;
                end if;
                if st = S_SERVE then c <= not c; else c <= '0'; end if;
                frame;

                -- 規則檢查
                assert by >= FIELD_T and by + BALL_SZ <= FIELD_B
                    report "FAIL: ball outside top/bottom wall" severity failure;
                assert bx >= 0 and bx + BALL_SZ <= H_ACTIVE
                    report "FAIL: ball outside left/right edge" severity failure;
                assert pl >= FIELD_T and pl + PAD_H <= FIELD_B and pr >= FIELD_T and pr + PAD_H <= FIELD_B
                    report "FAIL: paddle outside table" severity failure;
                assert (sl - old_sl) + (sr - old_sr) <= 1 and sl >= old_sl and sr >= old_sr
                    report "FAIL: score jumped by more than 1" severity failure;
                if sl /= old_sl then
                    assert bx = H_ACTIVE - BALL_SZ report "FAIL: left scored but ball not at right edge" severity failure;
                    assert old_st = S_PLAY report "FAIL: scored outside S_PLAY" severity failure;
                end if;
                if sr /= old_sr then
                    assert bx = 0 report "FAIL: right scored but ball not at left edge" severity failure;
                end if;
                -- 贏家發球：球要黏在得分那一方的球拍上，發出後飛向對手
                if sl /= old_sl then left_scored := true; end if;
                if sr /= old_sr then left_scored := false; end if;
                if st = S_SERVE and old_st = S_SERVE then
                    if left_scored then
                        assert bx = PAD_L_X + PAD_W and by = pl + (PAD_H - BALL_SZ) / 2
                            report "FAIL: ball not held by left server" severity failure;
                    else
                        assert bx = PAD_R_X - BALL_SZ and by = pr + (PAD_H - BALL_SZ) / 2
                            report "FAIL: ball not held by right server" severity failure;
                    end if;
                end if;
                if st = S_PLAY and old_st = S_SERVE then
                    if left_scored then l_serves := l_serves + 1; else r_serves := r_serves + 1; end if;
                elsif st = S_PLAY and old_st = S_PLAY and dir = 0 then
                    assert (bx > old_bx) = left_scored
                        report "FAIL: serve went the wrong way" severity failure;
                end if;
                -- 統計擊球
                if st = S_PLAY and old_st = S_PLAY and bx /= old_bx then
                    if bx > old_bx then new_dir := 1; else new_dir := -1; end if;
                    if dir /= 0 and new_dir /= dir then
                        hits  := hits + 1;
                        rally := rally + 1;
                        if rally > max_rally then max_rally := rally; end if;
                    end if;
                    dir := new_dir;
                elsif st /= S_PLAY then
                    dir := 0;
                    rally := 0;
                end if;
            end loop;
            c <= '0'; u <= '0'; d <= '0';
            frame; frame;
            assert (sl = WIN_SCORE and lw = '1' and sr < WIN_SCORE) or
                   (sr = WIN_SCORE and lw = '0' and sl < WIN_SCORE)
                report "FAIL: wrong final score or winner" severity failure;
            report "Match over  L " & integer'image(sl) & " : " & integer'image(sr) & " R, frames "
                   & integer'image(frames) & ", serves L/R " & integer'image(l_serves) & "/"
                   & integer'image(r_serves) & ", hits " & integer'image(hits)
                   & ", longest rally " & integer'image(max_rally);
        end procedure;
    begin
        for i in 1 to 5 loop wait until rising_edge(clk); end loop;
        rst <= '0';

        -- 沒按 BTNC 之前球不會動
        for i in 1 to 100 loop frame; end loop;
        assert st = S_SERVE and bx = PAD_L_X + PAD_W report "FAIL: ball moved before serve" severity failure;

        play_match(true);                                  -- 簡單
        for i in 1 to 100 loop frame; end loop;
        assert st = S_OVER report "FAIL: restarted without BTNC" severity failure;
        press_c;
        assert st = S_SERVE and sl = 0 and sr = 0 report "FAIL: score not cleared on restart" severity failure;

        hard <= '1';
        play_match(true);                                  -- 困難
        press_c;
        play_match(false);                                 -- 左方不動，右方應該獲勝
        assert lw = '0' report "FAIL: idle left player won" severity failure;

        -- 電腦贏了上一局：重開後由電腦發球，不用按按鈕
        c <= '1'; frame; c <= '0'; frame;
        assert st = S_SERVE and bx = PAD_R_X - BALL_SZ report "FAIL: winner does not serve next match" severity failure;
        for i in 1 to AI_SERVE_WAIT + 5 loop frame; end loop;
        assert st = S_PLAY report "FAIL: computer did not serve by itself" severity failure;

        -- 雙人模式：右方得分後不會自動發球，要按 BTNC
        two_p <= '1';
        while st /= S_SERVE loop frame; end loop;
        while bx /= PAD_R_X - BALL_SZ loop                 -- 打到右方得分為止（左球拍躲在最上面）
            l <= '1';
            press_c;
            while st /= S_SERVE and st /= S_OVER loop frame; end loop;
            assert st = S_SERVE report "FAIL: right side never scored" severity failure;
            frame;
        end loop;
        l <= '0';
        for i in 1 to 200 loop frame; end loop;
        assert st = S_SERVE report "FAIL: served without BTNC in 2-player mode" severity failure;
        press_c;
        assert st = S_PLAY report "FAIL: BTNC did not serve" severity failure;

        -- 雙人模式：四顆按鈕各控制正確的球拍
        rst <= '1'; for i in 1 to 5 loop wait until rising_edge(clk); end loop; rst <= '0';
        two_p <= '1';
        for i in 1 to 5 loop frame; end loop;
        p0 := pl; p1 := pr;
        l <= '1'; for i in 1 to 5 loop frame; end loop; l <= '0';
        assert pl = p0 - 5 * PAD_SPEED and pr = p1 report "FAIL: BTNL" severity failure;
        d <= '1'; for i in 1 to 5 loop frame; end loop; d <= '0';
        assert pl = p0 and pr = p1 report "FAIL: BTND" severity failure;
        u <= '1'; for i in 1 to 5 loop frame; end loop; u <= '0';
        assert pl = p0 and pr = p1 - 5 * PAD_SPEED report "FAIL: BTNU" severity failure;
        r <= '1'; for i in 1 to 5 loop frame; end loop; r <= '0';
        assert pl = p0 and pr = p1 report "FAIL: BTNR" severity failure;

        report "PASS: all game rules OK";
        finished <= true;
        wait;
    end process;
end sim;
