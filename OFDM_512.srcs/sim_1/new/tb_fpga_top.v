`timescale 1ns / 1ps

module tb_fpga_top;

    reg  clk = 0;
    reg  rst = 1;
    reg  valid_in = 0;
    reg  serial_in = 0;
    wire tx_valid;
    wire rx_valid;
    wire recovered_bit;

    // 100 MHz clock (10 ns period)
    always #5 clk = ~clk;

    fpga_top uut (
        .clk          (clk),
        .rst          (rst),
        .valid_in     (valid_in),
        .serial_in    (serial_in),
        .tx_valid     (tx_valid),
        .rx_valid     (rx_valid),
        .recovered_bit(recovered_bit)
    );

    reg [511:0] tx_bits;
    reg [511:0] rx_bits;
    integer i, rx_idx, errors;

    initial begin
        // Generate deterministic 512-bit pseudo-random test pattern
        for (i = 0; i < 512; i = i + 1)
            tx_bits[i] = ((i * 7 + 3) % 5) < 2;

        rx_idx = 0;
        errors = 0;

        #25 rst = 0;
        @(posedge clk);

        // Stream 512 BPSK bits into TX
        for (i = 0; i < 512; i = i + 1) begin
            valid_in  <= 1'b1;
            serial_in <= tx_bits[i];
            @(posedge clk);
        end
        valid_in  <= 1'b0;
        serial_in <= 1'b0;

        // Wait until all 512 bits are recovered
        wait (rx_idx == 512);
        #50;

        for (i = 0; i < 512; i = i + 1) begin
            if (rx_bits[i] !== tx_bits[i])
                errors = errors + 1;
        end

        if (errors == 0)
            $display("PASS: All 512 bits recovered with 0 errors!");
        else
            $display("FAIL: %0d bit errors out of 512.", errors);

        $stop;
    end

    always @(posedge clk) begin
        if (rx_valid && rx_idx < 512) begin
            rx_bits[rx_idx] <= recovered_bit;
            rx_idx          <= rx_idx + 1;
        end
    end

endmodule