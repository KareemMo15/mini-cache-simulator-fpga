-- ============================================================
--  4-line direct-mapped cache demo (hits and misses only)
--  Quartus II 13.1 - RZ-EasyFPGA A2.2 (EP4CE6E22C8)
--
--  KEY1 : step one number        KEY2 : run the whole list
--  KEY3 : next list              KEY4 : next display view
--  RESET: clear the cache (red button)
--
--  Lists : 0 loop, 1 conflict, 2 pairs, 3 random
--  Views : 0 box contents, 1 last number, 2 hits, 3 misses
--  LED1 = hit   LED2 = miss   LED4 = running   Buzzer = beep on miss
--
--  For a number "num" (0..15):  box = num mod 4,  tag = num / 4
--  Board: 50 MHz clock, keys/LEDs/segments/digits are on with '0'.
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;

entity cache_demo is
  port (
    clk    : in  std_logic;                      -- 50 MHz clock (PIN_23)
    key_n  : in  std_logic_vector(3 downto 0);   -- key_n(0)=KEY1 ... key_n(3)=KEY4
    rst_n  : in  std_logic;                      -- red reset button (PIN_25)
    led    : out std_logic_vector(3 downto 0);   -- led(0)=LED1 ... led(3)=LED4
    buzzer : out std_logic;                      -- buzzer (PIN_110)
    seg    : out std_logic_vector(6 downto 0);   -- segments: g f e d c b a ('0' = on)
    dp     : out std_logic;                      -- decimal point (kept off)
    dig_n  : out std_logic_vector(3 downto 0)    -- DIG1 (left) .. DIG4 (right) ('0' = on)
  );
end cache_demo;

architecture rtl of cache_demo is

  -- 10 ms = 500000 clocks at 50 MHz.
  -- For simulation change TICK_CLKS to 10, then back to 500000 for the board.
  constant TICK_CLKS : integer := 500000;
  constant SCAN_CLKS : integer := TICK_CLKS / 10; -- 1 ms per digit (50000 clocks)

  -- The four lists, 16 numbers each (list 1 uses only the first 12)
  type rom_type is array (0 to 63) of integer range 0 to 15;
  constant ROM : rom_type := (
     0, 1, 2, 3,  0, 1, 2, 3,  0, 1, 2, 3,  0, 1, 2, 3,     -- 0 loop
     0, 4, 0, 4,  0, 4, 0, 4,  0, 4, 0, 4,  0, 0, 0, 0,     -- 1 conflict
     0, 1, 4, 5,  0, 1, 4, 5,  0, 1, 4, 5,  0, 1, 4, 5,     -- 2 pairs
    10, 5,10, 4,  9, 3, 7,14, 13,11, 7,14, 13,11, 6,12);    -- 3 random

  -- Seven segment patterns (g f e d c b a, 0 = lit)
  -- code 0..15 = hex digit, 16 = "-", 17 = blank, 18 = "P"
  function seg7 (code : integer) return std_logic_vector is
  begin
    case code is
      when 0  => return "1000000";
      when 1  => return "1111001";
      when 2  => return "0100100";
      when 3  => return "0110000";
      when 4  => return "0011001";
      when 5  => return "0010010";
      when 6  => return "0000010";
      when 7  => return "1111000";
      when 8  => return "0000000";
      when 9  => return "0010000";
      when 10 => return "0001000";   -- A
      when 11 => return "0000011";   -- b
      when 12 => return "1000110";   -- C
      when 13 => return "0100001";   -- d
      when 14 => return "0000110";   -- E
      when 15 => return "0001110";   -- F
      when 16 => return "0111111";   -- -
      when 18 => return "0001100";   -- P
      when others => return "1111111";  -- blank
    end case;
  end seg7;

  -- clock tick, display scan, and keys
  signal count    : integer range 0 to TICK_CLKS - 1 := 0;
  signal tick     : std_logic := '0';                       -- 1 clock every 10 ms
  signal scan_cnt : integer range 0 to SCAN_CLKS - 1 := 0;
  signal scan_idx : integer range 0 to 3 := 0;              -- which digit (0..3) is on
  signal raw      : std_logic_vector(4 downto 0);           -- reset & keys
  signal last_raw : std_logic_vector(4 downto 0) := "11111";
  signal stable   : std_logic_vector(4 downto 0) := "11111";
  signal press    : std_logic_vector(4 downto 0) := "00000";
        -- press(0)=KEY1  press(1)=KEY2  press(2)=KEY3  press(3)=KEY4  press(4)=RESET
        -- each one is '1' for one clock when that key is pushed

  -- cache memory: 4 boxes, each has a valid bit and a tag
  type tag_type is array (0 to 3) of integer range 0 to 3;
  signal valid   : std_logic_vector(0 to 3) := "0000";
  signal tag_mem : tag_type := (0, 0, 0, 0);

  -- state
  signal lst      : integer range 0 to 3  := 0;    -- which list
  signal pos      : integer range 0 to 16 := 0;    -- next number in the list
  signal view     : integer range 0 to 3  := 0;    -- which display view
  signal hits     : integer range 0 to 16 := 0;
  signal miss     : integer range 0 to 16 := 0;
  signal last     : integer range 0 to 15 := 0;    -- last number used
  signal last_ok  : std_logic := '0';              -- '1' after the first step
  signal running  : std_logic := '0';
  signal run_cnt  : integer range 0 to 44  := 0;   -- counts 10 ms ticks
  signal flash    : integer range 0 to 160 := 0;   -- "P  n" message timer
  signal beep     : integer range 0 to 18  := 0;   -- buzzer timer
  signal led_hit  : std_logic := '0';
  signal led_miss : std_logic := '0';

  -- values worked out from the current state
  signal len   : integer range 0 to 16;            -- how many numbers in the list
  signal idx   : integer range 0 to 63;            -- position in ROM
  signal num   : integer range 0 to 15;            -- the number to use now
  signal box   : integer range 0 to 3;             -- which box it goes to
  signal tag   : integer range 0 to 3;             -- its tag
  signal hit   : std_logic;                        -- '1' if it is already in the box

  -- what each digit shows (see seg7)
  signal d0, d1, d2, d3 : integer range 0 to 18 := 16;

begin

  ------------------------------------------------------------
  -- 1) 10 ms tick and 1 ms display scan
  ------------------------------------------------------------
  process (clk)
  begin
    if rising_edge(clk) then
      if count = TICK_CLKS - 1 then
        count <= 0;
        tick  <= '1';
      else
        count <= count + 1;
        tick  <= '0';
      end if;

      if scan_cnt = SCAN_CLKS - 1 then
        scan_cnt <= 0;
        if scan_idx = 3 then
          scan_idx <= 0;
        else
          scan_idx <= scan_idx + 1;
        end if;
      else
        scan_cnt <= scan_cnt + 1;
      end if;
    end if;
  end process;

  ------------------------------------------------------------
  -- 2) Keys: remove bounce and make a one-clock pulse when pushed.
  --    A key value is accepted only if it is the same in two
  --    readings 10 ms apart.
  ------------------------------------------------------------
  raw <= rst_n & key_n;

  process (clk)
  begin
    if rising_edge(clk) then
      press <= "00000";
      if tick = '1' then
        last_raw <= raw;
        for i in 0 to 4 loop
          if last_raw(i) = raw(i) then
            stable(i) <= raw(i);
            if stable(i) = '1' and raw(i) = '0' then
              press(i) <= '1';
            end if;
          end if;
        end loop;
      end if;
    end if;
  end process;

  ------------------------------------------------------------
  -- 3) Values worked out from the state (no clock needed)
  ------------------------------------------------------------
  len <= 12 when lst = 1 else 16;
  idx <= lst * 16 + pos when pos < 16 else 0;
  num <= ROM(idx);
  box <= num mod 4;
  tag <= num / 4;
  hit <= '1' when (valid(box) = '1' and tag_mem(box) = tag) else '0';

  ------------------------------------------------------------
  -- 4) Main control
  ------------------------------------------------------------
  process (clk)
    variable go  : std_logic;    -- '1' = do one cache access now
    variable clr : std_logic;    -- '1' = clear the cache now
  begin
    if rising_edge(clk) then
      go  := '0';
      clr := '0';

      -- every 10 ms: timers and the automatic run
      if tick = '1' then
        if flash > 0 then flash <= flash - 1; end if;
        if beep  > 0 then beep  <= beep  - 1; end if;
        if running = '1' then
          if run_cnt = 44 then                 -- 45 ticks = 450 ms
            run_cnt <= 0;
            if pos = len then
              running <= '0';                  -- list finished
            else
              go := '1';                       -- next number
            end if;
          else
            run_cnt <= run_cnt + 1;
          end if;
        end if;
      end if;

      -- keys
      if press(4) = '1' then                   -- RESET
        clr := '1';
        running <= '0';
        flash <= 0;
      elsif press(1) = '1' then                -- KEY2: run
        clr := '1';
        running <= '1';
        run_cnt <= 0;
      elsif press(2) = '1' then                -- KEY3: next list
        clr := '1';
        running <= '0';
        flash <= 160;                          -- show "P  n" for 1.6 s
        if lst = 3 then lst <= 0; else lst <= lst + 1; end if;
      elsif press(0) = '1' then                -- KEY1: step
        running <= '0';
        if pos = len then
          clr := '1';                          -- list was finished: start again
        else
          go := '1';
        end if;
      elsif press(3) = '1' then                -- KEY4: next view
        flash <= 0;
        if view = 3 then view <= 0; else view <= view + 1; end if;
      end if;

      -- clear the cache
      if clr = '1' then
        valid    <= "0000";
        hits     <= 0;
        miss     <= 0;
        pos      <= 0;
        last_ok  <= '0';
        led_hit  <= '0';
        led_miss <= '0';
      end if;

      -- one cache access
      if go = '1' and clr = '0' then
        valid(box)   <= '1';
        tag_mem(box) <= tag;
        if hit = '1' then
          hits     <= hits + 1;
          led_hit  <= '1';
          led_miss <= '0';
        else
          miss     <= miss + 1;
          led_hit  <= '0';
          led_miss <= '1';
          beep     <= 18;                      -- beep 180 ms
        end if;
        last    <= num;
        last_ok <= '1';
        pos     <= pos + 1;
      end if;

    end if;
  end process;

  ------------------------------------------------------------
  -- 5) What the four digits show
  ------------------------------------------------------------
  process (flash, view, valid, tag_mem, last, last_ok, hits, miss, lst)
  begin
    d0 <= 17;  d1 <= 17;  d2 <= 17;  d3 <= 17;      -- blank

    if flash > 0 then                                -- "P  n"
      d0 <= 18;
      d3 <= lst;

    elsif view = 0 then                              -- box contents
      if valid(0) = '1' then d0 <= tag_mem(0) * 4 + 0; else d0 <= 16; end if;
      if valid(1) = '1' then d1 <= tag_mem(1) * 4 + 1; else d1 <= 16; end if;
      if valid(2) = '1' then d2 <= tag_mem(2) * 4 + 2; else d2 <= 16; end if;
      if valid(3) = '1' then d3 <= tag_mem(3) * 4 + 3; else d3 <= 16; end if;

    elsif view = 1 then                              -- last number
      if last_ok = '1' then
        d3 <= last;
      else
        d0 <= 16;  d1 <= 16;  d2 <= 16;  d3 <= 16;
      end if;

    elsif view = 2 then                              -- hits
      if hits >= 10 then
        d2 <= 1;
        d3 <= hits - 10;
      else
        d3 <= hits;
      end if;

    else                                             -- misses
      if miss >= 10 then
        d2 <= 1;
        d3 <= miss - 10;
      else
        d3 <= miss;
      end if;
    end if;
  end process;

  ------------------------------------------------------------
  -- 6) Outputs (show one digit at a time + active-low LEDs)
  ------------------------------------------------------------
  process (scan_idx, d0, d1, d2, d3)
  begin
    case scan_idx is
      when 0 =>
        dig_n <= "1110";      -- DIG1 (leftmost)
        seg   <= seg7(d0);
      when 1 =>
        dig_n <= "1101";      -- DIG2
        seg   <= seg7(d1);
      when 2 =>
        dig_n <= "1011";      -- DIG3
        seg   <= seg7(d2);
      when others =>
        dig_n <= "0111";      -- DIG4 (rightmost)
        seg   <= seg7(d3);
    end case;
  end process;

  dp <= '1';                  -- decimal point off

  led(0) <= not led_hit;      -- LED1 hit     ('0' = on)
  led(1) <= not led_miss;     -- LED2 miss    ('0' = on)
  led(2) <= '1';              -- LED3 off
  led(3) <= not running;      -- LED4 running ('0' = on)

  buzzer <= '1' when (beep > 0 and (count mod 25000) < 12500) else '0';   -- swap '1'/'0' if buzzer is active-low

end rtl;