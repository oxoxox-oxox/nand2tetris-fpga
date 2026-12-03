module tmds_encoder (
    input  wire       clk,
    input  wire       rst,
    input  wire [7:0] din,
    input  wire       c0,
    input  wire       c1,
    input  wire       de,
    output reg  [9:0] q_out
);

    // Stage 1: count ones in din and generate 9-bit XOR/XNOR intermediate q_m
    wire [3:0] n1_din = din[0] + din[1] + din[2] + din[3] +
                        din[4] + din[5] + din[6] + din[7];
    wire       use_xnor = (n1_din > 4'd4) || (n1_din == 4'd4 && din[0] == 1'b0);

    wire [8:0] q_m;
    assign q_m[0] = din[0];
    assign q_m[1] = use_xnor ? ~(q_m[0] ^ din[1]) : (q_m[0] ^ din[1]);
    assign q_m[2] = use_xnor ? ~(q_m[1] ^ din[2]) : (q_m[1] ^ din[2]);
    assign q_m[3] = use_xnor ? ~(q_m[2] ^ din[3]) : (q_m[2] ^ din[3]);
    assign q_m[4] = use_xnor ? ~(q_m[3] ^ din[4]) : (q_m[3] ^ din[4]);
    assign q_m[5] = use_xnor ? ~(q_m[4] ^ din[5]) : (q_m[4] ^ din[5]);
    assign q_m[6] = use_xnor ? ~(q_m[5] ^ din[6]) : (q_m[5] ^ din[6]);
    assign q_m[7] = use_xnor ? ~(q_m[6] ^ din[7]) : (q_m[6] ^ din[7]);
    assign q_m[8] = ~use_xnor;

    wire [3:0] n1_qm = q_m[0] + q_m[1] + q_m[2] + q_m[3] +
                       q_m[4] + q_m[5] + q_m[6] + q_m[7];
    wire [3:0] n0_qm = 4'd8 - n1_qm;

    // Running DC disparity counter (signed 5-bit)
    reg  signed [4:0] cnt;
    wire signed [4:0] diff_qm = $signed({1'b0, n1_qm}) - $signed({1'b0, n0_qm}); // n1 - n0

    always @(posedge clk) begin
        if (rst) begin
            cnt   <= 5'sd0;
            q_out <= 10'b1101010100;
        end else if (!de) begin
            cnt <= 5'sd0;
            case ({c1, c0})
                2'b00: q_out <= 10'b1101010100;
                2'b01: q_out <= 10'b0010101011;
                2'b10: q_out <= 10'b0101010100;
                2'b11: q_out <= 10'b1010101011;
            endcase
        end else begin
            if (cnt == 5'sd0 || n1_qm == n0_qm) begin
                q_out[9]   <= ~q_m[8];
                q_out[8]   <= q_m[8];
                q_out[7:0] <= q_m[8] ? q_m[7:0] : ~q_m[7:0];
                if (q_m[8] == 1'b0) begin
                    cnt <= cnt - diff_qm; // (n0 - n1)
                end else begin
                    cnt <= cnt + diff_qm; // (n1 - n0)
                end
            end else if ((cnt > 5'sd0 && n1_qm > n0_qm) || (cnt < 5'sd0 && n0_qm > n1_qm)) begin
                q_out[9]   <= 1'b1;
                q_out[8]   <= q_m[8];
                q_out[7:0] <= ~q_m[7:0];
                cnt        <= cnt + (q_m[8] ? 5'sd2 : 5'sd0) - diff_qm;
            end else begin
                q_out[9]   <= 1'b0;
                q_out[8]   <= q_m[8];
                q_out[7:0] <= q_m[7:0];
                cnt        <= cnt - (q_m[8] ? 5'sd0 : 5'sd2) + diff_qm;
            end
        end
    end

endmodule
