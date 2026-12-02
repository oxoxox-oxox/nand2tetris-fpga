module hack_soc #(
    parameter CLK_FREQ  = 50_000_000,
    parameter BAUD_RATE = 115_200,
    parameter ROM_DEPTH = 4096,
    parameter RAM_DEPTH = 16384,
    parameter ROM_INIT  = ""
)(
    input  wire        clk,
    input  wire        rst,
    input  wire [1:0]  keys,
    output wire [2:0]  leds,
    output wire        uart_tx_o
);

    wire [14:0] pc;
    wire [15:0] instr;
    wire [14:0] addressM;
    wire [15:0] outM;
    wire [15:0] inM;
    wire        writeM;


    hack_rom #(
        .DEPTH      (ROM_DEPTH),
        .INIT_FILE  (ROM_INIT)
    ) u_rom(
        .clk        (clk),
        .addr       (pc),
        .rdata      (instr)
    );

    hack_cpu u_cpu(
        .clk        (clk),
        .rst        (rst),
        .instr      (instr),
        .inM        (inM),
        .pc         (pc),
        .addressM   (addressM),
        .outM       (outM),
        .writeM     (writeM),
        .readM      ()
    );

    mmio_bridge #(
        .CLK_FREQ       (CLK_FREQ),
        .BAUD_RATE      (BAUD_RATE),
        .RAM_DEPTH      (RAM_DEPTH)
    ) u_mmio_bridge(
        .clk        (clk),
        .rst        (rst),
        .addr       (addressM),
        .wdata      (outM),
        .we         (writeM),
        .rdata      (inM),
        .keys       (keys),
        .leds       (leds),
        .uart_tx_o  (uart_tx_o)
    );

endmodule