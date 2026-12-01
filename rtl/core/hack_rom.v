module hack_rom #(
    parameter DEPTH     = 4096,
    parameter INIT_FILE = ""
)(
    input  wire        clk,
    input  wire [14:0] addr,
    output reg  [15:0] rdata
);

    reg [15:0] mem [0:DEPTH-1];
    integer i;

    initial begin
        for (i=0; i<DEPTH; i=i+1) begin
            mem[i] = 16'h0000;
        end
        if (INIT_FILE != "") begin
            $readmemb(INIT_FILE, mem);
        end
    end

    localparam ADDR_W = $clog2(DEPTH);

    always @(posedge clk) begin
        rdata <= mem[addr[ADDR_W-1:0]];
    end

endmodule