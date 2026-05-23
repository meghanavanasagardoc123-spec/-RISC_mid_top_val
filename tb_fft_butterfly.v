`timescale 1ns/1ps
`include "riscv_defines.vh"

/*
------------------------------------------------------------------------------
iverilog -o fft_tb fft_butterfly.v tb_fft_butterfly.v
vvp fft_tb
gtkwave tb_fft_butterfly.vcd
File        : tb_fft_butterfly.v
Testbench   : tb_fft_butterfly
Purpose     : Self-checking testbench for true fft_butterfly.v

DUT packing:
- a_in   = {a_real[15:0], a_imag[15:0]}
- b_in   = {b_real[15:0], b_imag[15:0]}
- y0_out = {sum_real[15:0],  sum_imag[15:0]}
- y1_out = {diff_real[15:0], diff_imag[15:0]}

Test coverage:
1. Positive-value butterfly
2. Mixed signed-value butterfly
3. Positive saturation
4. Negative saturation
5. Zero-result difference case
------------------------------------------------------------------------------
*/

`timescale 1ns/1ps

module tb_fft_butterfly;

    reg  [`XLEN-1:0] a_in;
    reg  [`XLEN-1:0] b_in;
    reg  [`XLEN-1:0] w_in;

    wire [`XLEN-1:0] y0_out;
    wire [`XLEN-1:0] y1_out;

    integer errors;

    fft_butterfly uut (
        .a_in   (a_in),
        .b_in   (b_in),
        .w_in   (w_in),
        .y0_out (y0_out),
        .y1_out (y1_out)
    );

    function signed [15:0] sat16;
        input signed [16:0] v;
        begin
            if (v > 17'sd32767)      sat16 = 16'sh7FFF;
            else if (v < -17'sd32768) sat16 = 16'sh8000;
            else                     sat16 = v[15:0];
        end
    endfunction

    task calc_expected;
        input  signed [15:0] a_real;
        input  signed [15:0] a_imag;
        input  signed [15:0] b_real;
        input  signed [15:0] b_imag;
        input  signed [15:0] w_real;
        input  signed [15:0] w_imag;
        output [31:0] exp_y0;
        output [31:0] exp_y1;
        reg signed [31:0] mult_rr, mult_ii, mult_ri, mult_ir;
        reg signed [31:0] bw_real_full, bw_imag_full;
        reg signed [16:0] bw_real, bw_imag;
        reg signed [16:0] sum_real_ext, sum_imag_ext, diff_real_ext, diff_imag_ext;
        reg signed [15:0] sum_real_sat, sum_imag_sat, diff_real_sat, diff_imag_sat;
        begin
            mult_rr = b_real * w_real;
            mult_ii = b_imag * w_imag;
            mult_ri = b_real * w_imag;
            mult_ir = b_imag * w_real;

            bw_real_full = mult_rr - mult_ii;
            bw_imag_full = mult_ri + mult_ir;

            bw_real = bw_real_full >>> 15;
            bw_imag = bw_imag_full >>> 15;

            sum_real_ext  = a_real + bw_real;
            sum_imag_ext  = a_imag + bw_imag;
            diff_real_ext = a_real - bw_real;
            diff_imag_ext = a_imag - bw_imag;

            sum_real_sat  = sat16(sum_real_ext);
            sum_imag_sat  = sat16(sum_imag_ext);
            diff_real_sat = sat16(diff_real_ext);
            diff_imag_sat = sat16(diff_imag_ext);

            exp_y0 = {sum_real_sat, sum_imag_sat};
            exp_y1 = {diff_real_sat, diff_imag_sat};
        end
    endtask

    task apply_inputs;
        input [15:0] a_real;
        input [15:0] a_imag;
        input [15:0] b_real;
        input [15:0] b_imag;
        input [15:0] w_real;
        input [15:0] w_imag;
        begin
            a_in = {a_real, a_imag};
            b_in = {b_real, b_imag};
            w_in = {w_real, w_imag};
            #1;
        end
    endtask

    task check_case;
        input [15:0] a_real;
        input [15:0] a_imag;
        input [15:0] b_real;
        input [15:0] b_imag;
        input [15:0] w_real;
        input [15:0] w_imag;
        input [191:0] test_name;
        reg [31:0] exp_y0, exp_y1;
        begin
            apply_inputs(a_real, a_imag, b_real, b_imag, w_real, w_imag);
            calc_expected($signed(a_real), $signed(a_imag), $signed(b_real), $signed(b_imag), $signed(w_real), $signed(w_imag), exp_y0, exp_y1);

            if ((y0_out !== exp_y0) || (y1_out !== exp_y1)) begin
                $display("FAIL : %s", test_name);
                $display("       got  y0=%h y1=%h", y0_out, y1_out);
                $display("       exp  y0=%h y1=%h", exp_y0, exp_y1);
                errors = errors + 1;
            end else begin
                $display("PASS : %s", test_name);
            end
        end
    endtask

    initial begin
        $dumpfile("tb_fft_butterfly.vcd");
        $dumpvars(0, tb_fft_butterfly);

        errors = 0;

        check_case(16'd10, 16'd20, 16'd3, 16'd4, 16'h7FFF, 16'd0, "POSITIVE_VALUES_W1");
        check_case(16'hFFF6, 16'd5, 16'd3, 16'hFFFE, 16'h7FFF, 16'd0, "MIXED_SIGNED_VALUES_W1");
        check_case(16'h7FF8, 16'h7FF8, 16'd10, 16'd20, 16'h7FFF, 16'd0, "POSITIVE_SATURATION_W1");
        check_case(16'h8008, 16'h8008, 16'hFFEC, 16'hFFF1, 16'h7FFF, 16'd0, "NEGATIVE_SATURATION_W1");
        check_case(16'd100, 16'd200, 16'd100, 16'd200, 16'h7FFF, 16'd0, "ZERO_DIFFERENCE_W1");
        check_case(16'd10, 16'd20, 16'd3, 16'd4, 16'd0, 16'h7FFF, "TWIDDLE_J_ROTATION");

        if (errors == 0)
            $display("\nALL FFT_BUTTERFLY TESTS PASSED\n");
        else
            $display("\nFFT_BUTTERFLY TESTS FAILED : total errors = %0d\n", errors);

        $finish;
    end

endmodule
