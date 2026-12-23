create_clock -name clk -period 20.000 [get_ports {clk}]
create_clock -name pclk -period 20.000 [get_ports {cam_pclk}]
set_clock_groups -asynchronous -group [get_clocks {clk}] -group [get_clocks {pclk}]
