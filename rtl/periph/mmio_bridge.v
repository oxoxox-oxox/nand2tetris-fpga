module mmio_bridge #(
    parameter CLK_FREQ       = 25_000_000,
    parameter BAUD_RATE      = 115_200,
    parameter RAM_DEPTH      = 16384,
    parameter KBD_TIMEOUT_MS = 150
)(
    input  wire        clk,
    input  wire        rst,

    // CPU memory bus
    input  wire [14:0] addr,
    input  wire [15:0] wdata,
    input  wire        we,
    output wire [15:0] rdata,

    // Board peripherals
    input  wire [1:0]  keys,
    output reg  [2:0]  leds,
    output wire        uart_tx_o,
    input  wire        uart_rx_i,

    // Video scanout Port B
    input  wire [12:0] vram_addr_b,
    output wire [15:0] vram_rdata_b
);

    // 15-bit data memory map:
    //   0x0000 - 0x3FFF : 16K RAM
    //   0x4000 - 0x5FFF : 8K Screen VRAM (512x256 monochrome)
    //   0x6000          : Hack KBD register
    //   0x7000 - 0x7004 : LED / KEY / UART_STAT / UART_DATA / TIMER_MS
    wire is_ram = ~addr[14];
    wire is_scr = (addr[14:13] == 2'b10);
    wire is_io  = (addr[14:13] == 2'b11);

    wire ram_we = is_ram & we;
    wire scr_we = is_scr & we;
    wire io_we  = is_io  & we;

    wire [15:0] ram_rdata;
    wire [15:0] scr_rdata;
    wire        uart_tx_start = io_we & (addr == 15'h7003);
    wire        uart_tx_busy;
    wire [7:0]  uart_rx_data;
    wire        uart_rx_done;

    hack_ram #(
        .DEPTH(RAM_DEPTH)
    ) u_ram (
        .clk   (clk),
        .we    (ram_we),
        .wdata (wdata),
        .addr  (addr[13:0]),
        .rdata (ram_rdata)
    );

    hack_screen_ram u_screen_ram (
        .clk     (clk),
        .we_a    (scr_we),
        .addr_a  (addr[12:0]),
        .wdata_a (wdata),
        .rdata_a (scr_rdata),
        .addr_b  (vram_addr_b),
        .rdata_b (vram_rdata_b)
    );

    uart_tx #(
        .CLK_FREQ  (CLK_FREQ),
        .BAUD_RATE (BAUD_RATE)
    ) u_uart_tx (
        .clk      (clk),
        .rst      (rst),
        .tx_start (uart_tx_start),
        .tx_data  (wdata[7:0]),
        .tx       (uart_tx_o),
        .tx_busy  (uart_tx_busy)
    );

    uart_rx #(
        .CLK_FREQ  (CLK_FREQ),
        .BAUD_RATE (BAUD_RATE)
    ) u_uart_rx (
        .clk     (clk),
        .rst     (rst),
        .rx      (uart_rx_i),
        .rx_data (uart_rx_data),
        .rx_done (uart_rx_done)
    );

    // LED register at 0x7000
    always @(posedge clk) begin
        if (rst) begin
            leds <= 3'b000;
        end else if (io_we && (addr == 15'h7000)) begin
            leds <= wdata[2:0];
        end
    end

    // Free-running 1 kHz millisecond timer (0x7004)
    localparam CLKS_PER_MS = CLK_FREQ / 1000;

    reg [15:0] ms_cnt;
    reg [15:0] timer_ms;
    wire       ms_tick = (ms_cnt == CLKS_PER_MS - 1);

    always @(posedge clk) begin
        if (rst) begin
            ms_cnt   <= 16'd0;
            timer_ms <= 16'd0;
        end else if (ms_tick) begin
            ms_cnt   <= 16'd0;
            timer_ms <= timer_ms + 16'd1;
        end else begin
            ms_cnt   <= ms_cnt + 16'd1;
        end
    end

    // Hack KBD register at 0x6000: updated by UART RX, auto-clears on timeout if no release byte arrives
    reg [7:0]  kbd_reg;
    reg [15:0] kbd_age_ms;

    always @(posedge clk) begin
        if (rst) begin
            kbd_reg    <= 8'd0;
            kbd_age_ms <= 16'd0;
        end else if (uart_rx_done) begin
            kbd_reg    <= uart_rx_data;
            kbd_age_ms <= 16'd0;
        end else if (ms_tick && (kbd_reg != 8'd0)) begin
            if (kbd_age_ms == KBD_TIMEOUT_MS - 1) begin
                kbd_reg    <= 8'd0;
                kbd_age_ms <= 16'd0;
            end else begin
                kbd_age_ms <= kbd_age_ms + 16'd1;
            end
        end
    end

    // Synchronous 1-cycle readback aligned with BRAMs
    reg [1:0]  rd_sel_q;
    reg [15:0] io_rdata;

    always @(posedge clk) begin
        if (rst) begin
            rd_sel_q <= 2'd0;
            io_rdata <= 16'd0;
        end else begin
            rd_sel_q <= is_ram ? 2'd0 : (is_scr ? 2'd1 : 2'd2);
            case (addr)
                15'h6000: io_rdata <= {8'd0, kbd_reg};
                15'h7000: io_rdata <= {13'd0, leds};
                15'h7001: io_rdata <= {14'd0, keys};
                15'h7002: io_rdata <= {15'd0, uart_tx_busy};
                15'h7004: io_rdata <= timer_ms;
                default:  io_rdata <= 16'd0;
            endcase
        end
    end

    assign rdata = (rd_sel_q == 2'd0) ? ram_rdata :
                   (rd_sel_q == 2'd1) ? scr_rdata :
                                        io_rdata;

endmodule
