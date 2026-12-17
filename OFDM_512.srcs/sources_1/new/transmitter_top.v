module transmitter_top #(
    parameter W = 16
)(
    input  wire                clk,
    input  wire                rst,
    input  wire                valid_in,
    input  wire                data_in,
    output wire signed [W-1:0] tx_out_re,
    output wire signed [W-1:0] tx_out_im,
    output wire                valid_out
);

    // Inline BPSK Mapper: 1 -> +16384, 0 -> -16384 (safe headroom for 9-stage IFFT)
    wire signed [W-1:0] bpsk_re = data_in ? 16'sd16384 : -16'sd16384;
    wire signed [W-1:0] bpsk_im = 16'sd0;

    wire                ifft_valid;
    wire signed [W-1:0] ifft_re, ifft_im;

    cordic_fft_ifft512 #(.WIDTH(W)) u_ifft512 (
        .clk      (clk),
        .rst      (rst),
        .inverse  (1'b1),
        .valid_in (valid_in),
        .in_re    (bpsk_re),
        .in_im    (bpsk_im),
        .valid_out(ifft_valid),
        .out_re   (ifft_re),
        .out_im   (ifft_im)
    );

    cyclic_prefix #(.WIDTH(W)) u_cp (
        .clk      (clk),
        .rst      (rst),
        .valid_in (ifft_valid),
        .in_re    (ifft_re),
        .in_im    (ifft_im),
        .valid_out(valid_out),
        .out_re   (tx_out_re),
        .out_im   (tx_out_im)
    );

endmodule