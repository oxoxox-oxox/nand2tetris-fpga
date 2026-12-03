module hack_screen_ram (
    input  wire        clk,
    // Port A: CPU read/write (0x4000 - 0x5FFF)
    input  wire        we_a,
    input  wire [12:0] addr_a,
    input  wire [15:0] wdata_a,
    output reg  [15:0] rdata_a,
    // Port B: Video controller read-only scanout
    input  wire [12:0] addr_b,
    output reg  [15:0] rdata_b
);

    (* ram_style = "block" *) reg [15:0] mem [0:8191];
    integer i;

    initial begin
        for (i = 0; i < 8192; i = i + 1) begin
            mem[i] = 16'h0000;
        end
    end

    always @(posedge clk) begin
        if (we_a) begin
            mem[addr_a] <= wdata_a;
        end
        rdata_a <= mem[addr_a];
    end

    always @(posedge clk) begin
        rdata_b <= mem[addr_b];
    end

endmodule
