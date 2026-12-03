`timescale 1ns/1ps

module tb_uart;

    localparam CLK_FREQ  = 25_000_000;
    localparam BAUD_RATE = 2_500_000; // CLKS_PER_BIT = 10

    reg        clk = 1'b0;
    reg        rst;
    reg        tx_start;
    reg  [7:0] tx_data;
    wire       tx_line;
    wire       tx_busy;
    wire [7:0] rx_data;
    wire       rx_done;

    always #20 clk = ~clk; // 25 MHz

    uart_tx #(
        .CLK_FREQ  (CLK_FREQ),
        .BAUD_RATE (BAUD_RATE)
    ) u_tx (
        .clk      (clk),
        .rst      (rst),
        .tx_start (tx_start),
        .tx_data  (tx_data),
        .tx       (tx_line),
        .tx_busy  (tx_busy)
    );

    uart_rx #(
        .CLK_FREQ  (CLK_FREQ),
        .BAUD_RATE (BAUD_RATE)
    ) u_rx (
        .clk     (clk),
        .rst     (rst),
        .rx      (tx_line),
        .rx_data (rx_data),
        .rx_done (rx_done)
    );

    integer err_cnt = 0;

    task test_byte(input [7:0] val);
    begin
        @(negedge clk);
        tx_data  = val;
        tx_start = 1'b1;
        @(posedge clk);
        @(negedge clk);
        tx_start = 1'b0;

        @(posedge rx_done);
        @(posedge clk);
        if (rx_data !== val) begin
            $display("[FAIL] sent 0x%h, got 0x%h", val, rx_data);
            err_cnt = err_cnt + 1;
        end else begin
            $display("[PASS] loopback 0x%h", val);
        end

        while (tx_busy) @(posedge clk);
    end
    endtask

    initial begin
        $dumpfile("tb_uart.vcd");
        $dumpvars(0, tb_uart);

        rst      = 1'b1;
        tx_start = 1'b0;
        tx_data  = 8'h00;
        repeat (5) @(posedge clk);
        rst = 1'b0;
        repeat (5) @(posedge clk);

        test_byte(8'h00);
        test_byte(8'h55);
        test_byte(8'hA3);
        test_byte(8'h82); // Hack Left Arrow (130)
        test_byte(8'hFF);

        if (err_cnt == 0)
            $display("==== [PASS] All UART loopback tests passed! ====");
        else
            $fatal(1);

        $finish;
    end

    initial begin
        #500000;
        $display("[FAIL] UART loopback TIMEOUT!");
        $fatal(1);
    end

endmodule
