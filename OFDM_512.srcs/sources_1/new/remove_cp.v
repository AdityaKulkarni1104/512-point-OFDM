module remove_cp #(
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

    reg [9:0] cnt; // Counts 0..575

    always @(posedge clk) begin
        if (rst) begin
            cnt       <= 10'd0;
            valid_out <= 1'b0;
            out_re    <= 0;
            out_im    <= 0;
        end else if (valid_in) begin
            if (cnt >= 10'd64) begin
                valid_out <= 1'b1;
                out_re    <= in_re;
                out_im    <= in_im;
            end else begin
                valid_out <= 1'b0;
            end

            if (cnt == 10'd575)
                cnt <= 10'd0;
            else
                cnt <= cnt + 10'd1;
        end else begin
            valid_out <= 1'b0;
        end
    end

endmodule