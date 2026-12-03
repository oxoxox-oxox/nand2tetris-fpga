module hack_soc #(
    parameter CLK_FREQ       = 25_000_000,
    parameter BAUD_RATE      = 115_200,
    parameter ROM_DEPTH      = 32768,
    parameter RAM_DEPTH      = 16384,
    parameter KBD_TIMEOUT_MS = 150,
    parameter ROM_INIT       = ""
)(
    input  wire       clk,
    input  wire       rst,
    input  wire [1:0] keys,
    output wire [2:0] leds,
    output wire       uart_tx_o,
    input  wire       uart_rx_i,
    output wire [7:0] vid_r,
    output wire [7:0] vid_g,
    output wire [7:0] vid_b,
    output wire       vid_de,
    output wire       vid_hsync,
    output wire       vid_vsync
);

    wire [14:0] pc;
    wire [15:0] instr;
    wire [14:0] addressM;
    wire [15:0] outM;
    wire [15:0] inM;
    wire        writeM;

    wire [12:0] vram_addr_b;
    wire [15:0] vram_rdata_b;

    hack_rom #(
        .DEPTH     (ROM_DEPTH),
        .INIT_FILE (ROM_INIT)
    ) u_rom (
        .clk   (clk),
        .addr  (pc),
        .rdata (instr)
    );

    hack_cpu u_cpu (
        .clk      (clk),
        .rst      (rst),
        .instr    (instr),
        .inM      (inM),
        .pc       (pc),
        .addressM (addressM),
        .outM     (outM),
        .writeM   (writeM),
        .readM    ()
    );

    mmio_bridge #(
        .CLK_FREQ       (CLK_FREQ),
        .BAUD_RATE      (BAUD_RATE),
        .RAM_DEPTH      (RAM_DEPTH),
        .KBD_TIMEOUT_MS (KBD_TIMEOUT_MS)
    ) u_mmio_bridge (
        .clk          (clk),
        .rst          (rst),
        .addr         (addressM),
        .wdata        (outM),
        .we           (writeM),
        .rdata        (inM),
        .keys         (keys),
        .leds         (leds),
        .uart_tx_o    (uart_tx_o),
        .uart_rx_i    (uart_rx_i),
        .vram_addr_b  (vram_addr_b),
        .vram_rdata_b (vram_rdata_b)
    );

    hack_video_ctrl u_video (
        .clk        (clk),
        .rst        (rst),
        .vram_addr  (vram_addr_b),
        .vram_rdata (vram_rdata_b),
        .rgb_r      (vid_r),
        .rgb_g      (vid_g),
        .rgb_b      (vid_b),
        .de         (vid_de),
        .hsync      (vid_hsync),
        .vsync      (vid_vsync)
    );

endmodule
