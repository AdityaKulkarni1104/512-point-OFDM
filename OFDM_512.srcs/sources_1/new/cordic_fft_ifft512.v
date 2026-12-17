module cordic_fft_ifft512 #(
    parameter WIDTH = 16
)(
    input  wire                    clk,
    input  wire                    rst,
    input  wire                    inverse,   // 1 = IFFT, 0 = FFT
    input  wire                    valid_in,
    input  wire signed [WIDTH-1:0] in_re,
    input  wire signed [WIDTH-1:0] in_im,
    output wire                    valid_out,
    output wire signed [WIDTH-1:0] out_re,
    output wire signed [WIDTH-1:0] out_im
);

    wire                    v  [0:9];
    wire signed [WIDTH-1:0] re [0:9];
    wire signed [WIDTH-1:0] im [0:9];

    assign v[0]  = valid_in;
    assign re[0] = in_re;
    assign im[0] = in_im;

    genvar s;
    generate
        for (s = 0; s < 9; s = s + 1) begin : r2sdf_chain
            r2sdf_stage #(
                .WIDTH (WIDTH),
                .STAGE (s),
                .N_LOG2(9)
            ) u_stage (
                .clk      (clk),
                .rst      (rst),
                .inverse  (inverse),
                .valid_in (v[s]),
                .in_re    (re[s]),
                .in_im    (im[s]),
                .valid_out(v[s+1]),
                .out_re   (re[s+1]),
                .out_im   (im[s+1])
            );
        end
    endgenerate

    assign valid_out = v[9];
    assign out_re    = re[9];
    assign out_im    = im[9];

endmodule