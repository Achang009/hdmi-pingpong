----------------------------------------------------------------------------------
-- adv7511_init：開機後用 I2C 設定 ADV7511（板上的 HDMI 發送晶片）
--
--   ADV7511 上電時是關著的，沒有設定就不會有畫面
--   每筆寫入：START、0x72（位址 0x39 + W）、暫存器位址、資料、STOP，共 3 個 byte
--   全部 ACK -> done = '1'；任何一個 byte 沒收到 ACK -> 等一下整張表重來
--   暫存器數值取自 ADI 的 Linux 驅動（adv7511_drv.c）與 ZedBoard 參考設定
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity adv7511_init is
    Generic (
        QUARTER    : positive := 63;          -- 四分之一個 SCL 週期：25 MHz / (4 x 63) = 99 kHz
        START_WAIT : positive := 6_250_000    -- 開始（或重試）前等 0.25 秒，晶片上電要 0.2 秒
    );
    Port (
        clk  : in    STD_LOGIC;
        rst  : in    STD_LOGIC;
        scl  : inout STD_LOGIC;
        sda  : inout STD_LOGIC;
        done : out   STD_LOGIC
    );
end adv7511_init;

architecture Behavioral of adv7511_init is

    type table_t is array (natural range <>) of std_logic_vector(15 downto 0);   -- 位址 & 資料
    constant TBL : table_t := (
        x"D6C0",                                     -- HPD 一律視為已接上，晚插螢幕也沒關係
        x"4110",                                     -- 解除 power down
        -- ADI 規定要寫的固定值
        x"9803", x"9AE0", x"9C30", x"9D61", x"A2A4", x"A3A4", x"E0D0", x"F900", x"5502",
        x"1501",                                     -- 輸入：16 bit YCbCr 4:2:2，分離同步
        x"1638",                                     -- 每色 8 bit、style 1；輸出 RGB 4:4:4
        x"4808",                                     -- 資料靠右對齊
        x"D00C",
        x"BA60",                                     -- 輸入時脈不加延遲
        x"AF14",                                     -- DVI 模式（只有影像）
        -- 晶片內的色彩轉換：BT.709 YCbCr -> RGB
        x"1A24",                                     -- 進入更新模式
        x"18C7", x"1934",           x"1BAD", x"1C00", x"1D00", x"1E1C", x"1F1B",
        x"201D", x"21DC", x"2204", x"23AD", x"241F", x"2524", x"2601", x"2735",
        x"2800", x"2900", x"2A04", x"2BAD", x"2C08", x"2D7C", x"2E1B", x"2F77",
        x"1A04"                                      -- 離開更新模式，係數同時生效
    );

    constant DEV_W : std_logic_vector(7 downto 0) := x"72";

    type state_t is (S_WAIT, S_START, S_BIT, S_STOP, S_DONE);
    signal state    : state_t := S_WAIT;
    signal wait_cnt : integer range 0 to START_WAIT - 1 := 0;
    signal q_cnt    : integer range 0 to QUARTER - 1 := 0;
    signal phase    : unsigned(1 downto 0) := "00";            -- 一個 SCL 週期分成 4 段
    signal idx      : integer range 0 to TBL'length - 1 := 0;
    signal bit_cnt  : integer range 0 to 26 := 0;
    -- 27 bit = 3 x (8 bit 資料 + ACK)；ACK 的位置填 '1'，也就是放開 SDA 讓晶片拉低
    signal shifter  : std_logic_vector(26 downto 0) := (others => '1');
    signal scl_low  : std_logic := '0';                        -- '1' = 拉低，'0' = 放開
    signal sda_low  : std_logic := '0';
    signal sda_meta, sda_sync : std_logic := '1';
    signal failed   : std_logic := '0';

begin

    -- I2C 是開汲極：只拉低或放開，高電位靠上拉電阻
    scl  <= '0' when scl_low = '1' else 'Z';
    sda  <= '0' when sda_low = '1' else 'Z';
    done <= '1' when state = S_DONE else '0';

    process(clk)
    begin
        if rising_edge(clk) then
            sda_meta <= to_x01(sda);
            sda_sync <= sda_meta;

            if rst = '1' then
                state    <= S_WAIT;
                wait_cnt <= 0;
                q_cnt    <= 0;
                phase    <= "00";
                idx      <= 0;
                bit_cnt  <= 0;
                scl_low  <= '0';
                sda_low  <= '0';
                failed   <= '0';

            elsif state = S_WAIT then
                scl_low <= '0';
                sda_low <= '0';
                idx     <= 0;
                failed  <= '0';
                q_cnt   <= 0;
                phase   <= "00";
                if wait_cnt = START_WAIT - 1 then
                    wait_cnt <= 0;
                    state    <= S_START;
                else
                    wait_cnt <= wait_cnt + 1;
                end if;

            elsif state = S_DONE then
                null;

            elsif q_cnt /= QUARTER - 1 then
                q_cnt <= q_cnt + 1;

            else
                q_cnt <= 0;
                phase <= phase + 1;                            -- 11 之後自動回到 00

                case state is
                    -- START：SCL 高的時候 SDA 由高變低
                    when S_START =>
                        case phase is
                            when "00" =>
                                sda_low <= '0';
                                scl_low <= '0';
                                shifter <= DEV_W & '1' & TBL(idx)(15 downto 8) & '1'
                                                 & TBL(idx)(7 downto 0) & '1';
                                bit_cnt <= 0;
                            when "01"   => null;
                            when "10"   => sda_low <= '1';
                            when others =>
                                scl_low <= '1';
                                state   <= S_BIT;
                        end case;

                    -- 每個 bit：SCL 低時換 SDA，SCL 高時資料保持不動
                    when S_BIT =>
                        case phase is
                            when "00" => sda_low <= not shifter(26);
                            when "01" => scl_low <= '0';
                            when "10" =>
                                if (bit_cnt = 8 or bit_cnt = 17 or bit_cnt = 26)
                                   and sda_sync /= '0' then
                                    failed <= '1';             -- 沒有 ACK
                                end if;
                            when others =>
                                scl_low <= '1';
                                shifter <= shifter(25 downto 0) & '1';
                                if bit_cnt = 26 then
                                    state <= S_STOP;
                                else
                                    bit_cnt <= bit_cnt + 1;
                                end if;
                        end case;

                    -- STOP：SCL 高的時候 SDA 由低變高
                    when S_STOP =>
                        case phase is
                            when "00" => sda_low <= '1';
                            when "01" => scl_low <= '0';
                            when "10" => sda_low <= '0';
                            when others =>
                                if failed = '1' then
                                    state <= S_WAIT;           -- 重試
                                elsif idx = TBL'length - 1 then
                                    state <= S_DONE;
                                else
                                    idx   <= idx + 1;
                                    state <= S_START;
                                end if;
                        end case;

                    when others => null;
                end case;
            end if;
        end if;
    end process;

end Behavioral;
