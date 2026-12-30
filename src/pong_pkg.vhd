----------------------------------------------------------------------------------
-- pong_pkg：全設計共用的尺寸、顏色與型別
-- 想改畫面配置、球拍大小、獲勝分數，改這裡就好
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

package pong_pkg is

    -- 640x480@60 時序（像素時脈 25 MHz）
    constant H_ACTIVE : integer := 640;
    constant H_FP     : integer := 16;
    constant H_SYNC   : integer := 96;
    constant H_BP     : integer := 48;
    constant H_TOTAL  : integer := H_ACTIVE + H_FP + H_SYNC + H_BP;   -- 800
    constant V_ACTIVE : integer := 480;
    constant V_FP     : integer := 10;
    constant V_SYNC   : integer := 2;
    constant V_BP     : integer := 33;
    constant V_TOTAL  : integer := V_ACTIVE + V_FP + V_SYNC + V_BP;   -- 525

    -- 畫面配置：y = 0..71 是記分板，下面是球桌
    constant WALL_T_Y : integer := 72;                    -- 上牆（球桌白邊）的頂端
    constant WALL_H   : integer := 4;
    constant FIELD_T  : integer := WALL_T_Y + WALL_H;     -- 球可以到的最上面一行
    constant WALL_B_Y : integer := 468;                   -- 下牆的頂端
    constant FIELD_B  : integer := WALL_B_Y;              -- 球的下緣不能超過這裡

    -- 球拍與球
    constant PAD_W    : integer := 12;
    constant PAD_H    : integer := 64;
    constant PAD_L_X  : integer := 24;
    constant PAD_R_X  : integer := H_ACTIVE - 24 - PAD_W; -- 604
    constant BALL_SZ  : integer := 12;

    -- 遊戲規則
    constant WIN_SCORE   : integer := 11;                 -- 先得幾分獲勝（1..99）
    constant PAD_SPEED   : integer := 6;                  -- 玩家球拍每幀移動幾個像素
    constant BALL_VX_MAX : integer := 10;                 -- 球的最高水平速度，要小於 PAD_W + BALL_SZ
    constant BALL_VY_MAX : integer := 5;
    constant POINT_WAIT  : integer := 60;                 -- 得分後停幾幀（60 幀約 1 秒）
    constant AI_SERVE_WAIT : integer := 45;               -- 電腦拿到球後等幾幀才發球

    -- 記分板數字：5x7 點陣放大 8 倍，每個字佔 48 像素
    constant GLYPH_CELL : integer := 48;
    constant SCORE_Y    : integer := 8;
    constant SCORE_L_X  : integer := 92;                  -- 左方兩位數的左緣
    constant SCORE_R_X  : integer := 412;                 -- 右方兩位數的左緣

    -- WIN 字樣（出現在贏家那半邊）
    constant WIN_Y   : integer := 160;
    constant WIN_L_X : integer := 92;
    constant WIN_R_X : integer := 412;

    subtype rgb_t is STD_LOGIC_VECTOR(23 downto 0);       -- R(23:16) G(15:8) B(7:0)
    constant C_BLACK : rgb_t := x"000000";
    constant C_WHITE : rgb_t := x"FFFFFF";
    constant C_BOARD : rgb_t := x"101820";                -- 記分板底色
    constant C_TABLE : rgb_t := x"0B4A7A";                -- 球桌藍
    constant C_NET   : rgb_t := x"8FB4CC";                -- 中線
    constant C_LEFT  : rgb_t := x"FF5A4D";                -- 左方：紅
    constant C_RIGHT : rgb_t := x"FFD23F";                -- 右方：黃

    type game_state_t is (S_SERVE, S_PLAY, S_POINT, S_OVER);

end package pong_pkg;
