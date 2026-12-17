module cyclic_prefix #(
    parameter WIDTH = 16
)(
    input  wire                    clk,
    input  wire                    rst,
    input  wire                    valid_in,
    input  wire signed [WIDTH-1:0] in_re,
    input  wire signed [WIDTH-1:0] in_im,
    output reg                     valid_out,
    output reg  signed [WIDTH-1:0] out_re,
    output reg  signed [WIDTH-1:0] out_im
);

    // 512-word BRAM for combined bit-reversal + CP generation
    reg signed [WIDTH-1:0] mem_re [0:511];
    reg signed [WIDTH-1:0] mem_im [0:511];

    reg [8:0] wr_cnt;
    reg [9:0] rd_cnt;   // 0 to 575 (64 CP + 512 data)
    reg       reading;

    // 9-bit bit-reversal function
    wire [8:0] wr_addr = {wr_cnt[0], wr_cnt[1], wr_cnt[2], wr_cnt[3],
                          wr_cnt[4], wr_cnt[5], wr_cnt[6], wr_cnt[7], wr_cnt[8]};

    // Reading starts at address 448 (last 64 samples), then wraps to 0..511
    wire [8:0] rd_addr = rd_cnt[8:0] + 9'd448;

    always @(posedge clk) begin
        if (rst) begin
            wr_cnt    <= 9'd0;
            rd_cnt    <= 10'd0;
            reading   <= 1'b0;
            valid_out <= 1'b0;
            out_re    <= 0;
            out_im    <= 0;
        end else begin
            // Write incoming bit-reversed IFFT samples into natural order
            if (valid_in) begin
                mem_re[wr_addr] <= in_re;
                mem_im[wr_addr] <= in_im;
                if (wr_cnt == 9'd511) begin
                    wr_cnt  <= 9'd0;
                    reading <= 1'b1;
                    rd_cnt  <= 10'd0;
                end else begin
                    wr_cnt <= wr_cnt + 9'd1;
                end
            end

            // Stream out 576 samples (64 CP + 512 OFDM symbol)
            if (reading) begin
                out_re    <= mem_re[rd_addr];
                out_im    <= mem_im[rd_addr];
                valid_out <= 1'b1;
                if (rd_cnt == 10'd575) begin
                    reading <= 1'b0;
                    rd_cnt  <= 10'd0;
                end else begin
                    rd_cnt <= rd_cnt + 10'd1;
                end
            end else begin
                valid_out <= 1'b0;
            end
        end
    end

endmodule