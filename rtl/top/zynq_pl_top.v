module zynq_pl_top (
    input  wire        sys_clk,
    input  wire        pl_rst_n,
    input  wire [1:0]  pl_key_n,
    output wire [2:0]  pl_led,
    output wire        uart3_tx
);

    reg [7:0] por_cnt = 8'd0;
    wire      por_rst = ~(&por_cnt);
    always @(posedge sys_clk) begin
        if (por_rst) begin
            por_cnt <= por_cnt + 8'd1;
        end
    end

    reg         rst_n_d1 = 1'b1, rst_n_d2 = 1'b1;
    reg [1:0]   key_n_d1 = 2'b11, key_n_d2 = 2'b11;

    always @(posedge sys_clk) begin
        rst_n_d1 <= pl_rst_n;
        rst_n_d2 <= rst_n_d1;
        key_n_d1 <= pl_key_n;
        key_n_d2 <= key_n_d1;
    end

    wire        sys_rst  = por_rst | (~rst_n_d2);
    wire [1:0]  sys_keys = ~key_n_d2;

        hack_soc #(
        .CLK_FREQ  (50_000_000),
        .BAUD_RATE (115_200),
        .ROM_DEPTH (4096),
        .RAM_DEPTH (16384),
        .ROM_INIT  ("hello_led.hack")
    ) u_soc (
        .clk       (sys_clk),
        .rst       (sys_rst),
        .keys      (sys_keys),
        .leds      (pl_led),
        .uart_tx_o (uart3_tx)
    );
 
endmodule