----------------------------------------------------------------------------------
-- tb_hdmi：檢查送給 ADV7511 的訊號（全部通過會印出 PASS）
--   1. I2C：模擬一顆 ADV7511，第一次故意不回 ACK，確認會整張表重送
--   2. 影像：hs / vs / de 的寬度與週期
--   3. 把 YCbCr 4:2:2 照晶片的算法轉回 RGB，存成 frame.ppm 方便看圖
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use STD.TEXTIO.ALL;
use work.pong_pkg.ALL;

entity tb_hdmi is
end tb_hdmi;

architecture sim of tb_hdmi is
    signal clk      : std_logic := '0';
    signal rst      : std_logic := '1';
    signal d        : std_logic_vector(15 downto 0);
    signal de, hs, vs, ok : std_logic;
    signal scl, sda : std_logic;
    signal btn_c    : std_logic := '0';
    signal i2c_pass, vid_pass : boolean := false;
begin
    clk <= not clk after 20 ns when not (i2c_pass and vid_pass) else '0';
    rst <= '0' after 200 ns;
    scl <= 'H';
    sda <= 'H';

    dut : entity work.pong_core
        generic map (I2C_QUARTER => 4, I2C_START_WAIT => 100)
        port map (
            clk => clk, rst => rst,
            btn_u => '0', btn_d => '0', btn_l => '0', btn_r => '0', btn_c => btn_c,
            sw_2p => '0', sw_hard => '0',
            hdmi_d => d, hdmi_de => de, hdmi_hs => hs, hdmi_vs => vs,
            hdmi_scl => scl, hdmi_sda => sda, hdmi_ok => ok);

    -- ADV7511 的 I2C 模型 ---------------------------------------------------------
    i2c : process
        type mem_t is array (0 to 255) of integer;
        variable mem    : mem_t := (others => -1);
        variable byte   : std_logic_vector(7 downto 0);
        variable reg    : integer := 0;
        variable writes : integer := 0;
        variable first  : boolean := true;

        procedure get_byte(ack : boolean) is
        begin
            for i in 7 downto 0 loop
                wait until to_x01(scl) = '1';
                byte(i) := to_x01(sda);
                wait until to_x01(scl) = '0';
                assert to_x01(sda) = byte(i) report "FAIL: SDA changed while SCL high" severity failure;
            end loop;
            if ack then
                wait for 30 ns;
                sda <= '0';
            end if;
            wait until to_x01(scl) = '1';
            wait until to_x01(scl) = '0';
            wait for 30 ns;
            sda <= 'Z';
        end procedure;

        procedure expect(r, v : integer) is
        begin
            assert mem(r) = v report "FAIL: register " & integer'image(r) & " = " & integer'image(mem(r))
                severity failure;
        end procedure;
    begin
        sda <= 'Z';
        while ok /= '1' loop
            -- 等 START；或是設定完成
            wait until (falling_edge(sda) and to_x01(scl) = '1') or ok = '1';
            exit when ok = '1';
            wait until to_x01(scl) = '0';
            get_byte(not first);
            assert byte = x"72" report "FAIL: wrong I2C address" severity failure;
            if first then
                first := false;                            -- 這一筆不回 ACK，應該整張表重來
                writes := 0;
            else
                get_byte(true);
                reg := to_integer(unsigned(byte));
                get_byte(true);
                mem(reg) := to_integer(unsigned(byte));
                writes := writes + 1;
            end if;
        end loop;
        expect(16#41#, 16#10#);
        expect(16#15#, 16#01#);
        expect(16#16#, 16#38#);
        expect(16#48#, 16#08#);
        expect(16#AF#, 16#14#);
        expect(16#18#, 16#C7#);
        expect(16#1A#, 16#04#);
        expect(16#2F#, 16#77#);
        report "I2C OK: retried after NACK, writes = " & integer'image(writes);
        i2c_pass <= true;
        wait;
    end process;

    -- 影像：在 hdmi_clk 的上升緣（= clk 的下降緣）取樣 --------------------------------
    video : process
        type ppm_t is file of character;
        file f : ppm_t open write_mode is "frame.ppm";
        type line_t is array (0 to 639) of integer;
        variable yy, cb, cr      : line_t;
        variable n, lines        : integer;
        variable hlow, hper      : integer;
        variable hs_prev         : std_logic;
        variable c0, c1          : integer;

        procedure puts(s : string) is
        begin
            for i in s'range loop write(f, s(i)); end loop;
        end procedure;

        procedure putpix(v1024 : integer) is               -- 輸入是 1024 倍的值
            variable v : integer;
        begin
            v := v1024 / 1024;
            if v < 0 then v := 0; elsif v > 255 then v := 255; end if;
            write(f, character'val(v));
        end procedure;
    begin
        puts("P6" & LF & "640 480" & LF & "255" & LF);
        wait until falling_edge(vs);

        -- 量一個 hs 週期
        wait until falling_edge(hs);
        hlow := 0; hper := 0;
        loop
            hs_prev := hs;
            wait until falling_edge(clk);
            hper := hper + 1;
            if hs = '0' then hlow := hlow + 1; end if;
            exit when hs = '0' and hs_prev = '1' and hper > 1;
        end loop;
        assert hper = 800 or hper = 801 report "FAIL: hs period " & integer'image(hper) severity failure;
        assert hlow >= 96 and hlow <= 98 report "FAIL: hs width " & integer'image(hlow) severity failure;

        -- 擷取一整幀
        lines := 0;
        while vs = '0' loop wait until falling_edge(clk); end loop;
        while vs = '1' loop
            wait until falling_edge(clk);
            if de = '1' then
                n := 0;
                while de = '1' loop
                    assert n < 640 report "FAIL: line longer than 640" severity failure;
                    yy(n) := to_integer(unsigned(d(7 downto 0)));
                    if n mod 2 = 0 then
                        cb(n) := to_integer(unsigned(d(15 downto 8)));
                    else
                        cr(n) := to_integer(unsigned(d(15 downto 8)));
                    end if;
                    n := n + 1;
                    wait until falling_edge(clk);
                end loop;
                assert n = 640 report "FAIL: line length " & integer'image(n) severity failure;
                -- 照 ADV7511 的 CSC 係數轉回 RGB
                for i in 0 to 639 loop
                    c0 := cb(i - i mod 2);
                    c1 := cr(i - i mod 2 + 1);
                    putpix(1844 * c1 + 1197 * yy(i) - 997 * 256);
                    putpix(-548 * c1 + 1197 * yy(i) - 220 * c0 + 309 * 256);
                    putpix(1197 * yy(i) + 2172 * c0 - 1161 * 256);
                end loop;
                lines := lines + 1;
            end if;
        end loop;
        assert lines = 480 report "FAIL: lines in frame " & integer'image(lines) severity failure;
        report "Video OK: 640 x 480, saved to frame.ppm";
        vid_pass <= true;
        wait;
    end process;

    process
    begin
        wait until i2c_pass and vid_pass;
        report "PASS: all HDMI signals OK";
        wait;
    end process;
end sim;
