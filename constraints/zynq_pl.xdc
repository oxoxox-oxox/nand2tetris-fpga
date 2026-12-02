# 50MHz PL system clock u18
set_property -dict { PACKAGE_PIN U18   IOSTANDARD LVCMOS33 } [get_ports sys_clk]
create_clock -period 20.000 -name sys_clk [get_ports sys_clk]

# PL reset press k16
set_property -dict { PACKAGE_PIN K16   IOSTANDARD LVCMOS33 } [get_ports pl_rst_n]

# PL key 0:L14, 1:N16
set_property -dict { PACKAGE_PIN L14   IOSTANDARD LVCMOS33 } [get_ports {pl_key_n[0]}]
set_property -dict { PACKAGE_PIN N16   IOSTANDARD LVCMOS33 } [get_ports {pl_key_n[1]}]

# PL LED 0:H15, 1:L15, core:J16
set_property -dict { PACKAGE_PIN H15   IOSTANDARD LVCMOS33 } [get_ports {pl_led[0]}]
set_property -dict { PACKAGE_PIN L15   IOSTANDARD LVCMOS33 } [get_ports {pl_led[1]}]
set_property -dict { PACKAGE_PIN J16   IOSTANDARD LVCMOS33 } [get_ports {pl_led[2]}]

# PL send UART3_TX
set_property -dict { PACKAGE_PIN J15   IOSTANDARD LVCMOS33 } [get_ports uart3_tx]