module mmio_bridge #(
    parameter CLK_FREQ  = 50_000_000,
    parameter BAUD_RATE = 115_200,
    parameter RAM_DEPTH = 16384
)(
    input   wire        clk,
    input   wire        rst,

    // for cpu
    input   wire [14:0] addr,   // for the addressM of CPU
    input   wire [15:0] wdata,  // for the outM of CPU
    input   wire        we,     // for writeM of CPU
    output  wire [15:0] rdata,

    // for outset
    input   wire [1:0]  keys,
    output  reg  [2:0]  leds,
    output  wire        uart_tx_o
);

    wire is_ram     = ~addr[14];
    wire is_mmio    =  addr[14];
    wire ram_we     = is_ram  & we;
    wire mmio_we    = is_mmio & we;

    wire [15:0] ram_rdata;
    wire uart_tx_start = mmio_we & (addr == 15'h4003);
    wire uart_tx_busy;

    hack_ram #(
        .DEPTH(RAM_DEPTH)
    ) u_ram(
        .clk    (clk),
        .we     (ram_we),
        .wdata  (wdata),
        .addr   (addr[13:0]),
        .rdata  (ram_rdata)
    );

    uart_tx #(
        .CLK_FREQ   (CLK_FREQ),
        .BAUD_RATE  (BAUD_RATE)
    ) u_uart_tx(    
        .clk        (clk),
        .rst        (rst),
        .tx_start   (uart_tx_start),
        .tx_data    (wdata[7:0]),
        .tx         (uart_tx_o),
        .tx_busy    (uart_tx_busy)
    );

    always @(posedge clk) begin
        if (rst) begin
            leds <= 3'b000;
        end else if (mmio_we && (addr == 15'h4000)) begin
            leds <= wdata[2:0];
        end
    end

    localparam CLKS_PER_MS = CLK_FREQ / 1000;

    reg [15:0] ms_cnt;
    reg [15:0] timer_ms;

    always @(posedge clk) begin
        if (rst) begin
            ms_cnt   <= 16'b0;
            timer_ms <= 16'b0;
        end else if(ms_cnt == CLKS_PER_MS - 1) begin
            ms_cnt   <= 16'b0;
            timer_ms <= timer_ms + 16'd1;
        end else begin
            ms_cnt   <= ms_cnt + 16'd1;
        end
    end

    reg        is_mmio_q;
    reg [15:0] mmio_rdata;

    always @(posedge clk) begin
        is_mmio_q <= is_mmio;
        case (addr)
            15'h4000: mmio_rdata <= {13'd0, leds};
            15'h4001: mmio_rdata <= {14'd0, keys};
            15'h4002: mmio_rdata <= {15'd0, uart_tx_busy};
            15'h4004: mmio_rdata <= timer_ms;
            default:  mmio_rdata <= 16'd0;
        endcase
    end

    assign rdata = is_mmio_q ? mmio_rdata : ram_rdata;
endmodule