library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity i2c_master is
generic (
CLK_FREQ : integer := 27_000_000;
I2C_FREQ : integer := 100_000;
);
port (
clk : in std_logic;
rst : in std_logic;
ena : in std_logic;     -- islem baslatma tetigi
addr : in std_logic_vector(6 downto 0);    -- 7-bit slave adresi
rw : in std_logic;      -- '0': yazma, '1': okuma
data_wr : in std_logic_vector(7 downto 0);      
busy : out std_logic; 
data_rd : out std_logic_vector(7 downto 0);
ack_error : out std_logic;    -- slave ack vermedi hatası
sda : inout std_logic;        -- open-drain veri hattı (3.3v bank)  
scl : inout std_logic         -- open-drain saat hattı (3.3v bank)
);
end entity i2c_master; 

architecture Behavioral of i2c_master is
constant DIVIDER : integer := CLK_FREQ / (I2C_FREQ * 4);
signal clk_cnt : integer range 0 to DIVIDER - 1 := 0;
signal quarter_tick : std_logic := '0';
signal sda_oe : std_logic := '0';
signal scl_oe : std_logic := '0';

type state_type is (IDLE, START_COND, SEND_ADDR, READ_ACK1, WRITE_DATA, READ_DATA, SEND_ACK2, STOP_COND);
signal state : state_type := IDLE;
signal phase : integer range 0 to 3 := 0; --1 SCL periyodunun 4 çeyreği
signal bit_cnt : integer 0 to 7 := 7;  --msb'den lsb'ye (7 -> 0)
signal addr_rw : std_logic_vector(7 downto 0) := (others => '0');
signal tx_shift : std_logic_vector(7 downto 0) := (others => '0');
signal rx_shift : std_logic_vector(7 downto 0) := (others => '0');
begin

-- open-drain pin sürücüleri
-- oe = '1' iken hattı topraga 0 ceker, 0ken serbest(Z bırakır)
sda <= '0' when sda_oe = '1' else 'Z';
scl <= '0' when scl_oe = '1' else 'Z';

-- ceyrek periyot saat bölücü(400 khz tick üretici)
clk_div_proc : process(clk, rst)
begin
if(rst = '0') then
clk_cnt <= 0;
quarter_tick <= '0';
elsif rising_edge(clk) then
if(clk_cnt = DIVIDER - 1) then
quarter_tick <= '1';
else
clk_cnt <= clk_cnt + 1;
quarter_tick <= '0';
end if;
end if;
end process clk_div_proc;

fsm_proc : process(clk, rst)
begin
if(rst = '0') then
state <= IDLE;
phase <= 0;
bit_cnt <= 7;
sda_oe <= '0';
scl_oe <= '0';
busy <= '0';
ack_error <= '0';
data_rd <= (others => '0');
addr_rw <= (others => '0');
tx_shift <= (others => '0');
rx_shift <= (others => '0');
rw_reg <= '0';

elsif rising_edge(clk) then
case state is
--ena = 1 gelmedikce idle yani bosta kalır ena 1 olunca parametreli kitliyip başlar
when IDLE =>
scl_oe <= '0';
sda_oe <= '0';
busy <= '0';
if(ena = '1') then
addr_rw <= addr & rw;
tx_shift <= data_wr;
bit_cnt <= 7;
phase <= 0;
ack_error <= '0';
rw_reg <= rw;
busy <= '1';
state <= START_COND;
end if;

-- start kosulu scl=1ken sda 1den 0a üdşer
when START_COND =>
if(quarter_tick = '1') then
case phase is
when 0 =>
scl_oe <= '0'; -- scl= 1
sda_oe <= '0'; -- sda = 1
phase <= 1;
when 1 =>
sda_oe <= '1'; -- sda = 0(start)
phase <= 2;
when 2 =>
phase <= 3; -- hold süresi
when 3 =>
scl_oe <= '1'; -- scl = 0 (ilk veri bitine hazırlık)
phase <= 0;
state <= SEND_ADDR;
end case;
end if;

--7-bit slave adresi + 1-bit r/w gonderimi
when SEND_ADDR =>
if(quarter_tick = '1') then
case phase is
when 0 => -- scl = 0ken yeni biti hatta koy
if(addr_rw(bit_cnt) = '0') then
sda_oe <= '1';
else 
sda_oe <= '0';
end if;
phase <= 1;
when 1 => -- scl yükselen kenar
scl_oe <= '0';
phase <= 2;
when 2 => -- scl=1 sabit
phase <= 3;
when 3 => -- scl düşen kenar
scl_oe <= '1';
phase <= 0;
if(bit_cnt = 0) then
bit_cnt <= 7;
state <= READ_ACK1;
else
bit_cnt <= bit_cnt - 1;
end if;
end case;
end if;

-- adres sonrası 9. saat darbesi: slaveden ack bekleme
when READ_ACK1 =>
if(quarter_tick = '1') then
case phase is
when 0 => -- master sda'yi serbest bırakır ki slave 0 çekebilsin
sda_oe <= '0';
phase <= 1;
when 1 =>
scl_oe <= '0'; --scl=1
phase <= 2;
if(sda /= '0') then
ack_error <= '1'; -- slvae yanit vermedi(nack)
end if;
phase <= 3;
when 3 =>
scl_oe <= '1'; -- scl=0
phase <= 0;
if(ack_error = '1') then
state <= STOP_COND; --hata varsa işlemi bitir
elsif(rw_reg = '0') then
state <= WRITE_DATA;
else
state <= READ_DATA;
end if;
end case;
end if;
-- Slave'e 8-Bit Veri Yazma
when WRITE_DATA =>
if (quarter_tick = '1') then
case phase is
when 0 =>
if (tx_shift(bit_cnt) = '0') then
sda_oe <= '1';
else
sda_oe <= '0';
end if;
phase <= 1;
when 1 =>
scl_oe <= '0';
phase <= 2;
when 2 =>
phase <= 3;
when 3 =>
scl_oe <= '1';
phase <= 0;
if (bit_cnt = 0) then
state <= SEND_ACK2;
else
bit_cnt <= bit_cnt - 1;
end if;
end case;
end if;

when READ_DATA =>
if (quarter_tick = '1') then
case phase is
when 0 =>
sda_oe <= '0';
phase <= 1;
when 1 =>
scl_oe <= '0';
phase <= 2;
when 2 =>
if (sda = '0') then
rx_shift(bit_cnt) <= '0';
else
rx_shift(bit_cnt) <= '1';
end if;
phase <= 3;
when 3 =>
scl_oe <= '1';
phase <= 0;
if (bit_cnt = 0) then
data_rd <= rx_shift;
state <= SEND_ACK2;
else
bit_cnt <= bit_cnt - 1;
end if;
end case;
end if;

when SEND_ACK2 =>
if (quarter_tick = '1') then
case phase is
when 0 =>
sda_oe <= '0';
phase <= 1;
when 1 =>
scl_oe <= '0';
phase <= 2;
when 2 =>
if (rw_reg = '0' and sda /= '0') then
ack_error <= '1';
end if;
phase <= 3;
when 3 =>
scl_oe <= '1';
phase <= 0;
state <= STOP_COND;
end case;
end if;

when STOP_COND =>
if (quarter_tick = '1') then
case phase is
when 0 =>
scl_oe <= '1';
sda_oe <= '1';
phase <= 1;
when 1 =>
scl_oe <= '0';
phase <= 2;
when 2 =>
sda_oe <= '0';
phase <= 3;
when 3 =>
phase <= 0;
busy <= '0';
state <= IDLE;
end case;
end if;

end case;
end if;
end process fsm_proc;
end architecture Behavioral;