`timescale 1ns/1ps

module tb_hack_soc;

    localparam CLK_FREQ     = 25_000_000;
    localparam BAUD_RATE    = 2_500_000;
    localparam CLKS_PER_BIT = CLK_FREQ / BAUD_RATE; // = 10

    reg        clk = 1'b0;
    reg        rst;
    reg  [1:0] keys;
    reg        uart_rx_i;
    wire [2:0] leds;
    wire       uart_tx_o;
    wire [7:0] vid_r, vid_g, vid_b;
    wire       vid_de, vid_hsync, vid_vsync;

    always #20 clk = ~clk; // 25 MHz

    hack_soc #(
        .CLK_FREQ       (CLK_FREQ),
        .BAUD_RATE      (BAUD_RATE),
        .ROM_DEPTH      (256),
        .RAM_DEPTH      (256),
        .KBD_TIMEOUT_MS (150),
        .ROM_INIT       ("sw/build/soc_test.hack")
    ) dut (
        .clk       (clk),
        .rst       (rst),
        .keys      (keys),
        .leds      (leds),
        .uart_tx_o (uart_tx_o),
        .uart_rx_i (uart_rx_i),
        .vid_r     (vid_r),
        .vid_g     (vid_g),
        .vid_b     (vid_b),
        .vid_de    (vid_de),
        .vid_hsync (vid_hsync),
        .vid_vsync (vid_vsync)
    );

    task recv_uart_byte(output [7:0] rx_byte);
        integer b;
    begin
        @(negedge uart_tx_o);
        repeat (CLKS_PER_BIT / 2) @(posedge clk);
        for (b = 0; b < 8; b = b + 1) begin
            repeat (CLKS_PER_BIT) @(posedge clk);
            rx_byte[b] = uart_tx_o;
        end
        repeat (CLKS_PER_BIT) @(posedge clk);
        if (uart_tx_o !== 1'b1) begin
            $display("[FAIL] UART stop bit error!");
            $fatal(1);
        end
    end
    endtask

    task send_uart_byte(input [7:0] tx_byte);
        integer b;
    begin
        uart_rx_i = 1'b0; // start bit
        repeat (CLKS_PER_BIT) @(posedge clk);
        for (b = 0; b < 8; b = b + 1) begin
            uart_rx_i = tx_byte[b];
            repeat (CLKS_PER_BIT) @(posedge clk);
        end
        uart_rx_i = 1'b1; // stop bit
        repeat (CLKS_PER_BIT) @(posedge clk);
    end
    endtask

    reg [7:0] ch1, ch2;

    initial begin
        $dumpfile("tb_hack_soc.vcd");
        $dumpvars(0, tb_hack_soc);

        rst       = 1'b1;
        keys      = 2'b00;
        uart_rx_i = 1'b1;
        repeat (5) @(posedge clk);
        rst = 1'b0;

        recv_uart_byte(ch1);
        $display("[UART] Received #1: '%c' (0x%h)", ch1, ch1);

        recv_uart_byte(ch2);
        $display("[UART] Received #2: '%c' (0x%h)", ch2, ch2);

        // Send Left Arrow keycode (130 = 0x82) over UART RX -> KBD (0x6000) -> RAM[0]
        send_uart_byte(8'd130);
        repeat (40) @(posedge clk);

        if (leds === 3'b101 &&
            ch1 === "H" && ch2 === "i" &&
            dut.u_mmio_bridge.u_screen_ram.mem[0] === 16'h5555 &&
            dut.u_mmio_bridge.u_ram.mem[0] === 16'd130) begin
            $display("==== [PASS] LED=%b, UART=\"%c%c\", VRAM[0]=0x%h, KBD->RAM[0]=%0d ====",
                     leds, ch1, ch2,
                     dut.u_mmio_bridge.u_screen_ram.mem[0],
                     dut.u_mmio_bridge.u_ram.mem[0]);
        end else begin
            $display("==== [FAIL] LED=%b, UART=0x%h 0x%h, VRAM[0]=0x%h, RAM[0]=%0d ====",
                     leds, ch1, ch2,
                     dut.u_mmio_bridge.u_screen_ram.mem[0],
                     dut.u_mmio_bridge.u_ram.mem[0]);
            $fatal(1);
        end

        $finish;
    end

    initial begin
        #200000;
        $display("[FAIL] Simulation TIMEOUT!");
        $fatal(1);
    end

endmodule
