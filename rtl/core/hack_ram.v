module hack_ram #(
    parameter DEPTH     = 16384
)(
    input  wire        clk,
    input  wire        we,
    input  wire [15:0] wdata,
    input  wire [13:0] addr,
    output reg  [15:0] rdata
);

    reg [15:0] mem [0:DEPTH-1];
    integer i;

    initial begin
        for (i=0; i<DEPTH; i=i+1) begin
            mem[i] = 16'h0000;
        end
    end

    localparam ADDR_W = $clog2(DEPTH);

    always @(posedge clk) begin
        if (we) begin
            mem[addr[ADDR_W-1:0]] <= wdata;
        end
        rdata <= mem[addr[ADDR_W-1:0]];
    end

endmodule