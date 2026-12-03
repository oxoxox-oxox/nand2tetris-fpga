module hdmi_phy_7series (
    input  wire       sys_clk_50m,
    input  wire [7:0] rgb_r,
    input  wire [7:0] rgb_g,
    input  wire [7:0] rgb_b,
    input  wire       de,
    input  wire       hsync,
    input  wire       vsync,
    output wire       clk_25m,
    output wire       mmcm_locked,
    output wire       hdmi_clk_p,
    output wire       hdmi_clk_n,
    output wire [2:0] hdmi_d_p,
    output wire [2:0] hdmi_d_n
);

    wire clk_fb_unbuf, clk_fb;
    wire clk_25m_unbuf, clk_125m_unbuf;
    wire clk_125m;

    // 50 MHz -> VCO 1000 MHz -> CLKOUT0 = 25 MHz (pixel/SoC), CLKOUT1 = 125 MHz (5x DDR = 250 Mbps)
    MMCME2_BASE #(
        .BANDWIDTH          ("OPTIMIZED"),
        .CLKFBOUT_MULT_F    (20.0),
        .CLKIN1_PERIOD      (20.0),
        .CLKOUT0_DIVIDE_F   (40.0),
        .CLKOUT1_DIVIDE     (8),
        .DIVCLK_DIVIDE      (1),
        .STARTUP_WAIT       ("FALSE")
    ) u_mmcm (
        .CLKIN1   (sys_clk_50m),
        .CLKFBIN  (clk_fb),
        .RST      (1'b0),
        .PWRDWN   (1'b0),
        .CLKFBOUT (clk_fb_unbuf),
        .CLKOUT0  (clk_25m_unbuf),
        .CLKOUT1  (clk_125m_unbuf),
        .LOCKED   (mmcm_locked)
    );

    BUFG u_bufg_fb   (.I(clk_fb_unbuf),   .O(clk_fb));
    BUFG u_bufg_25m  (.I(clk_25m_unbuf),  .O(clk_25m));
    BUFG u_bufg_125m (.I(clk_125m_unbuf), .O(clk_125m));

    // Synchronized reset for TMDS encoders & OSERDESE2 until MMCM locks
    reg rst_sync1 = 1'b1, rst_sync2 = 1'b1;
    always @(posedge clk_25m or negedge mmcm_locked) begin
        if (!mmcm_locked) begin
            rst_sync1 <= 1'b1;
            rst_sync2 <= 1'b1;
        end else begin
            rst_sync1 <= 1'b0;
            rst_sync2 <= rst_sync1;
        end
    end
    wire phy_rst = rst_sync2;

    wire [9:0] tmds_ch0, tmds_ch1, tmds_ch2;

    tmds_encoder u_enc_b (
        .clk   (clk_25m),
        .rst   (phy_rst),
        .din   (rgb_b),
        .c0    (hsync),
        .c1    (vsync),
        .de    (de),
        .q_out (tmds_ch0)
    );

    tmds_encoder u_enc_g (
        .clk   (clk_25m),
        .rst   (phy_rst),
        .din   (rgb_g),
        .c0    (1'b0),
        .c1    (1'b0),
        .de    (de),
        .q_out (tmds_ch1)
    );

    tmds_encoder u_enc_r (
        .clk   (clk_25m),
        .rst   (phy_rst),
        .din   (rgb_r),
        .c0    (1'b0),
        .c1    (1'b0),
        .de    (de),
        .q_out (tmds_ch2)
    );

    oserdes_10to1 u_ser_clk (
        .clk_pixel (clk_25m),
        .clk_5x    (clk_125m),
        .rst       (phy_rst),
        .din       (10'b0000011111),
        .out_p     (hdmi_clk_p),
        .out_n     (hdmi_clk_n)
    );

    oserdes_10to1 u_ser_d0 (
        .clk_pixel (clk_25m),
        .clk_5x    (clk_125m),
        .rst       (phy_rst),
        .din       (tmds_ch0),
        .out_p     (hdmi_d_p[0]),
        .out_n     (hdmi_d_n[0])
    );

    oserdes_10to1 u_ser_d1 (
        .clk_pixel (clk_25m),
        .clk_5x    (clk_125m),
        .rst       (phy_rst),
        .din       (tmds_ch1),
        .out_p     (hdmi_d_p[1]),
        .out_n     (hdmi_d_n[1])
    );

    oserdes_10to1 u_ser_d2 (
        .clk_pixel (clk_25m),
        .clk_5x    (clk_125m),
        .rst       (phy_rst),
        .din       (tmds_ch2),
        .out_p     (hdmi_d_p[2]),
        .out_n     (hdmi_d_n[2])
    );

endmodule

module oserdes_10to1 (
    input  wire       clk_pixel,
    input  wire       clk_5x,
    input  wire       rst,
    input  wire [9:0] din,
    output wire       out_p,
    output wire       out_n
);

    wire shift1, shift2;
    wire ser_out;

    OSERDESE2 #(
        .DATA_RATE_OQ   ("DDR"),
        .DATA_RATE_TQ   ("SDR"),
        .DATA_WIDTH     (10),
        .SERDES_MODE    ("MASTER"),
        .TRISTATE_WIDTH (1)
    ) u_master (
        .OQ        (ser_out),
        .CLK       (clk_5x),
        .CLKDIV    (clk_pixel),
        .RST       (rst),
        .OCE       (1'b1),
        .TCE       (1'b0),
        .D1        (din[0]),
        .D2        (din[1]),
        .D3        (din[2]),
        .D4        (din[3]),
        .D5        (din[4]),
        .D6        (din[5]),
        .D7        (din[6]),
        .D8        (din[7]),
        .SHIFTIN1  (shift1),
        .SHIFTIN2  (shift2),
        .T1(1'b0), .T2(1'b0), .T3(1'b0), .T4(1'b0),
        .TBYTEIN(1'b0)
    );

    OSERDESE2 #(
        .DATA_RATE_OQ   ("DDR"),
        .DATA_RATE_TQ   ("SDR"),
        .DATA_WIDTH     (10),
        .SERDES_MODE    ("SLAVE"),
        .TRISTATE_WIDTH (1)
    ) u_slave (
        .SHIFTOUT1 (shift1),
        .SHIFTOUT2 (shift2),
        .CLK       (clk_5x),
        .CLKDIV    (clk_pixel),
        .RST       (rst),
        .OCE       (1'b1),
        .TCE       (1'b0),
        .D1        (1'b0),
        .D2        (1'b0),
        .D3        (din[8]),
        .D4        (din[9]),
        .D5        (1'b0),
        .D6        (1'b0),
        .D7        (1'b0),
        .D8        (1'b0),
        .SHIFTIN1  (1'b0),
        .SHIFTIN2  (1'b0),
        .T1(1'b0), .T2(1'b0), .T3(1'b0), .T4(1'b0),
        .TBYTEIN(1'b0)
    );

    OBUFDS #(
        .IOSTANDARD ("TMDS_33")
    ) u_obuf (
        .I  (ser_out),
        .O  (out_p),
        .OB (out_n)
    );

endmodule
