`timescale 1ns/1ps

module tb_hack_soc;

    localparam CLK_FREQ     = 50_000_000;
    localparam BAUD_RATE    = 5_000_000;
    localparam CLKS_PER_BIT = CLK_FREQ / BAUD_RATE; // = 10

    reg        clk = 1'b0;
    reg        rst;
    reg  [1:0] keys;
    wire [2:0] leds;
    wire       uart_tx_o;

    always #10 clk = ~clk; // 50MHz

    hack_soc #(
        .CLK_FREQ  (CLK_FREQ),
        .BAUD_RATE (BAUD_RATE),
        .ROM_DEPTH (256),
        .RAM_DEPTH (256),
        .ROM_INIT  ("sw/build/soc_test.hack")
    ) dut (
        .clk       (clk),
        .rst       (rst),
        .keys      (keys),
        .leds      (leds),
        .uart_tx_o (uart_tx_o)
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
        if (uart_tx_o !== 1'b1)
            $display("[FAIL] UART stop bit error!");
    end
    endtask

    reg [7:0] ch1, ch2;

    initial begin
        $dumpfile("tb_hack_soc.vcd");
        $dumpvars(0, tb_hack_soc);

        rst  = 1'b1;
        keys = 2'b00;
        repeat (5) @(posedge clk);
        rst  = 1'b0;

        recv_uart_byte(ch1);
        $display("[UART] Received #1: '%c' (0x%h)", ch1, ch1);

        recv_uart_byte(ch2);
        $display("[UART] Received #2: '%c' (0x%h)", ch2, ch2);

        if (leds === 3'b101 && ch1 === "H" && ch2 === "i") begin
            $display("==== [PASS] LED=%b, UART=\"%c%c\" ====", leds, ch1, ch2);
        end else begin
            $display("==== [FAIL] LED=%b (exp 101), UART=0x%h 0x%h (exp 48 69) ====",
                     leds, ch1, ch2);
        end

        repeat (20) @(posedge clk);
        $finish;
    end

    initial begin
        #100000;
        $display("[FAIL] Simulation TIMEOUT! (UART never sent 2 bytes)");
        $finish;
    end

endmodule