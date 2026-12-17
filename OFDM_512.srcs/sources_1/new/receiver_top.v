module receiver_top #(
    parameter W = 16
)(
    input  wire                clk,
    input  wire                rst,
    input  wire                valid_in,
    input  wire signed [W-1:0] rx_in_re,
    input  wire signed [W-1:0] rx_in_im,
    output reg                 data_out,
    output reg                 valid_out
);

    wire                cp_rem_valid;
    wire signed [W-1:0] cp_rem_re, cp_rem_im;

    remove_cp #(.WIDTH(W)) u_rem_cp (
        .clk      (clk),
        .rst      (rst),
        .valid_in (valid_in),
        .in_re    (rx_in_re),
        .in_im    (rx_in_im),
        .valid_out(cp_rem_valid),
        .out_re   (cp_rem_re),
        .out_im   (cp_rem_im)
    );

    wire                fft_valid;
    wire signed [W-1:0] fft_re, fft_im;

    cordic_fft_ifft512 #(.WIDTH(W)) u_fft512 (
        .clk      (clk),
        .rst      (rst),
        .inverse  (1'b0),
        .valid_in (cp_rem_valid),
        .in_re    (cp_rem_re),
        .in_im    (cp_rem_im),
        .valid_out(fft_valid),
        .out_re   (fft_re),
        .out_im   (fft_im)
    );

    // Inline BPSK Demapper + 1-bit Bit-Reversal Buffer (512 bits total)
    reg       bit_mem [0:511];
    reg [8:0] wr_cnt, rd_cnt;
    reg       reading;

    wire [8:0] wr_addr = {wr_cnt[0], wr_cnt[1], wr_cnt[2], wr_cnt[3],
                          wr_cnt[4], wr_cnt[5], wr_cnt[6], wr_cnt[7], wr_cnt[8]};

    wire bpsk_bit = ~fft_re[W-1]; // >= 0 -> 1, < 0 -> 0

    always @(posedge clk) begin
        if (rst) begin
            wr_cnt    <= 9'd0;
            rd_cnt    <= 9'd0;
            reading   <= 1'b0;
            valid_out <= 1'b0;
            data_out  <= 1'b0;
        end else begin
            if (fft_valid) begin
                bit_mem[wr_addr] <= bpsk_bit;
                if (wr_cnt == 9'd511) begin
                    wr_cnt  <= 9'd0;
                    reading <= 1'b1;
                    rd_cnt  <= 9'd0;
                end else begin
                    wr_cnt <= wr_cnt + 9'd1;
                end
            end

            if (reading) begin
                data_out  <= bit_mem[rd_cnt];
                valid_out <= 1'b1;
                if (rd_cnt == 9'd511) begin
                    reading <= 1'b0;
                    rd_cnt  <= 9'd0;
                end else begin
                    rd_cnt <= rd_cnt + 9'd1;
                end
            end else begin
                valid_out <= 1'b0;
            end
        end
    end

endmodule