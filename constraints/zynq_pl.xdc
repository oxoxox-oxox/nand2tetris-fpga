# 50MHz PL system clock (U18)
set_property -dict { PACKAGE_PIN U18   IOSTANDARD LVCMOS33 } [get_ports sys_clk]
create_clock -period 20.000 -name sys_clk [get_ports sys_clk]

# PL reset button (K16, active-low)
set_property -dict { PACKAGE_PIN K16   IOSTANDARD LVCMOS33 } [get_ports pl_rst_n]

# PL user keys (KEY0=L14, KEY1=N16, active-low)
set_property -dict { PACKAGE_PIN L14   IOSTANDARD LVCMOS33 } [get_ports {pl_key_n[0]}]
set_property -dict { PACKAGE_PIN N16   IOSTANDARD LVCMOS33 } [get_ports {pl_key_n[1]}]

# PL LEDs (LED0=H15, LED1=L15, core=J16, active-high)
set_property -dict { PACKAGE_PIN H15   IOSTANDARD LVCMOS33 } [get_ports {pl_led[0]}]
set_property -dict { PACKAGE_PIN L15   IOSTANDARD LVCMOS33 } [get_ports {pl_led[1]}]
set_property -dict { PACKAGE_PIN J16   IOSTANDARD LVCMOS33 } [get_ports {pl_led[2]}]

# PL UART3 via P5 jumper (TX=J15, RX=T19)
set_property -dict { PACKAGE_PIN J15   IOSTANDARD LVCMOS33 } [get_ports uart3_tx]
set_property -dict { PACKAGE_PIN T19   IOSTANDARD LVCMOS33 } [get_ports uart3_rx]

# HDMI TMDS differential outputs (Bank 35, 3.3V -> TMDS_33)
set_property -dict { PACKAGE_PIN J18   IOSTANDARD TMDS_33 } [get_ports hdmi_clk_p]
set_property -dict { PACKAGE_PIN H18   IOSTANDARD TMDS_33 } [get_ports hdmi_clk_n]
set_property -dict { PACKAGE_PIN G19   IOSTANDARD TMDS_33 } [get_ports {hdmi_d_p[0]}]
set_property -dict { PACKAGE_PIN G20   IOSTANDARD TMDS_33 } [get_ports {hdmi_d_n[0]}]
set_property -dict { PACKAGE_PIN K19   IOSTANDARD TMDS_33 } [get_ports {hdmi_d_p[1]}]
set_property -dict { PACKAGE_PIN J19   IOSTANDARD TMDS_33 } [get_ports {hdmi_d_n[1]}]
set_property -dict { PACKAGE_PIN J20   IOSTANDARD TMDS_33 } [get_ports {hdmi_d_p[2]}]
set_property -dict { PACKAGE_PIN H20   IOSTANDARD TMDS_33 } [get_ports {hdmi_d_n[2]}]
