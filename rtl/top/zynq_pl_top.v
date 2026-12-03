module zynq_pl_top (
    input  wire       sys_clk,    // U18: 50 MHz oscillator
    input  wire       pl_rst_n,   // K16: PL_RESET (active-low)
    input  wire [1:0] pl_key_n,   // {N16(KEY1), L14(KEY0)} (active-low)
    output wire [2:0] pl_led,     // {J16(PL_LED), L15(PL_LED1), H15(PL_LED0)}
    output wire       uart3_tx,   // J15: UART3_TX -> P5
    input  wire       uart3_rx,   // T19: UART3_RX <- P5
    output wire       hdmi_clk_p,
    output wire       hdmi_clk_n,
    output wire [2:0] hdmi_d_p,
    output wire [2:0] hdmi_d_n
);

    wire       clk_25m;
    wire       mmcm_locked;
    wire [7:0] vid_r, vid_g, vid_b;
    wire       vid_de, vid_hsync, vid_vsync;

    hdmi_phy_7series u_hdmi_phy (
        .sys_clk_50m (sys_clk),
        .rgb_r       (vid_r),
        .rgb_g       (vid_g),
        .rgb_b       (vid_b),
        .de          (vid_de),
        .hsync       (vid_hsync),
        .vsync       (vid_vsync),
        .clk_25m     (clk_25m),
        .mmcm_locked (mmcm_locked),
        .hdmi_clk_p  (hdmi_clk_p),
        .hdmi_clk_n  (hdmi_clk_n),
        .hdmi_d_p    (hdmi_d_p),
        .hdmi_d_n    (hdmi_d_n)
    );

    // Power-on reset held until MMCM locks, then 255 cycles on clk_25m
    reg [7:0] por_cnt = 8'd0;
    wire      por_rst = ~(&por_cnt);

    always @(posedge clk_25m or negedge mmcm_locked) begin
        if (!mmcm_locked) begin
            por_cnt <= 8'd0;
        end else if (por_rst) begin
            por_cnt <= por_cnt + 8'd1;
        end
    end

    // Two-stage input synchronizers on clk_25m
    reg       rst_n_d1 = 1'b1, rst_n_d2 = 1'b1;
    reg [1:0] key_n_d1 = 2'b11, key_n_d2 = 2'b11;

    always @(posedge clk_25m) begin
        rst_n_d1 <= pl_rst_n;
        rst_n_d2 <= rst_n_d1;
        key_n_d1 <= pl_key_n;
        key_n_d2 <= key_n_d1;
    end

    wire       sys_rst  = por_rst | (~rst_n_d2);
    wire [1:0] sys_keys = ~key_n_d2;

    hack_soc #(
        .CLK_FREQ       (25_000_000),
        .BAUD_RATE      (115_200),
        .ROM_DEPTH      (32768),
        .RAM_DEPTH      (16384),
        .KBD_TIMEOUT_MS (150),
        .ROM_INIT       ("tetris.hack")
    ) u_soc (
        .clk       (clk_25m),
        .rst       (sys_rst),
        .keys      (sys_keys),
        .leds      (pl_led),
        .uart_tx_o (uart3_tx),
        .uart_rx_i (uart3_rx),
        .vid_r     (vid_r),
        .vid_g     (vid_g),
        .vid_b     (vid_b),
        .vid_de    (vid_de),
        .vid_hsync (vid_hsync),
        .vid_vsync (vid_vsync)
    );

endmodule
