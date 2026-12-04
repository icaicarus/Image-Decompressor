`timescale 1ns/100ps

`ifndef DISABLE_DEFAULT_NET
`default_nettype none
`endif



module M3_zigzag (
    input  logic       is_luma,     // 1 = luma 8x16 block, 0 = chroma 8x8 block
    input  logic [6:0] n,           // position in scan order
    output logic [7:0] zz_address,  // raster address row*W + col
    output logic [4:0] sum_val      // row + col (0..22)
);

logic [7:0] luma_address;
logic [7:0] chroma_address;
logic [4:0] luma_sum;
logic [4:0] chroma_sum;

assign zz_address = is_luma ? luma_address : chroma_address;
assign sum_val    = is_luma ? luma_sum     : chroma_sum;

// luma 8x16
always_comb begin
    case (n)
        7'd0  : begin luma_address = 8'd0  ; luma_sum = 5'd0 ; end   // row 0, col  0
        7'd1  : begin luma_address = 8'd16 ; luma_sum = 5'd1 ; end   // row 1, col  0
        7'd2  : begin luma_address = 8'd1  ; luma_sum = 5'd1 ; end   // row 0, col  1
        7'd3  : begin luma_address = 8'd2  ; luma_sum = 5'd2 ; end   // row 0, col  2
        7'd4  : begin luma_address = 8'd17 ; luma_sum = 5'd2 ; end   // row 1, col  1
        7'd5  : begin luma_address = 8'd32 ; luma_sum = 5'd2 ; end   // row 2, col  0
        7'd6  : begin luma_address = 8'd48 ; luma_sum = 5'd3 ; end   // row 3, col  0
        7'd7  : begin luma_address = 8'd33 ; luma_sum = 5'd3 ; end   // row 2, col  1
        7'd8  : begin luma_address = 8'd18 ; luma_sum = 5'd3 ; end   // row 1, col  2
        7'd9  : begin luma_address = 8'd3  ; luma_sum = 5'd3 ; end   // row 0, col  3
        7'd10 : begin luma_address = 8'd4  ; luma_sum = 5'd4 ; end   // row 0, col  4
        7'd11 : begin luma_address = 8'd19 ; luma_sum = 5'd4 ; end   // row 1, col  3
        7'd12 : begin luma_address = 8'd34 ; luma_sum = 5'd4 ; end   // row 2, col  2
        7'd13 : begin luma_address = 8'd49 ; luma_sum = 5'd4 ; end   // row 3, col  1
        7'd14 : begin luma_address = 8'd64 ; luma_sum = 5'd4 ; end   // row 4, col  0
        7'd15 : begin luma_address = 8'd80 ; luma_sum = 5'd5 ; end   // row 5, col  0
        7'd16 : begin luma_address = 8'd65 ; luma_sum = 5'd5 ; end   // row 4, col  1
        7'd17 : begin luma_address = 8'd50 ; luma_sum = 5'd5 ; end   // row 3, col  2
        7'd18 : begin luma_address = 8'd35 ; luma_sum = 5'd5 ; end   // row 2, col  3
        7'd19 : begin luma_address = 8'd20 ; luma_sum = 5'd5 ; end   // row 1, col  4
        7'd20 : begin luma_address = 8'd5  ; luma_sum = 5'd5 ; end   // row 0, col  5
        7'd21 : begin luma_address = 8'd6  ; luma_sum = 5'd6 ; end   // row 0, col  6
        7'd22 : begin luma_address = 8'd21 ; luma_sum = 5'd6 ; end   // row 1, col  5
        7'd23 : begin luma_address = 8'd36 ; luma_sum = 5'd6 ; end   // row 2, col  4
        7'd24 : begin luma_address = 8'd51 ; luma_sum = 5'd6 ; end   // row 3, col  3
        7'd25 : begin luma_address = 8'd66 ; luma_sum = 5'd6 ; end   // row 4, col  2
        7'd26 : begin luma_address = 8'd81 ; luma_sum = 5'd6 ; end   // row 5, col  1
        7'd27 : begin luma_address = 8'd96 ; luma_sum = 5'd6 ; end   // row 6, col  0
        7'd28 : begin luma_address = 8'd112; luma_sum = 5'd7 ; end   // row 7, col  0
        7'd29 : begin luma_address = 8'd97 ; luma_sum = 5'd7 ; end   // row 6, col  1
        7'd30 : begin luma_address = 8'd82 ; luma_sum = 5'd7 ; end   // row 5, col  2
        7'd31 : begin luma_address = 8'd67 ; luma_sum = 5'd7 ; end   // row 4, col  3
        7'd32 : begin luma_address = 8'd52 ; luma_sum = 5'd7 ; end   // row 3, col  4
        7'd33 : begin luma_address = 8'd37 ; luma_sum = 5'd7 ; end   // row 2, col  5
        7'd34 : begin luma_address = 8'd22 ; luma_sum = 5'd7 ; end   // row 1, col  6
        7'd35 : begin luma_address = 8'd7  ; luma_sum = 5'd7 ; end   // row 0, col  7
        7'd36 : begin luma_address = 8'd8  ; luma_sum = 5'd8 ; end   // row 0, col  8
        7'd37 : begin luma_address = 8'd23 ; luma_sum = 5'd8 ; end   // row 1, col  7
        7'd38 : begin luma_address = 8'd38 ; luma_sum = 5'd8 ; end   // row 2, col  6
        7'd39 : begin luma_address = 8'd53 ; luma_sum = 5'd8 ; end   // row 3, col  5
        7'd40 : begin luma_address = 8'd68 ; luma_sum = 5'd8 ; end   // row 4, col  4
        7'd41 : begin luma_address = 8'd83 ; luma_sum = 5'd8 ; end   // row 5, col  3
        7'd42 : begin luma_address = 8'd98 ; luma_sum = 5'd8 ; end   // row 6, col  2
        7'd43 : begin luma_address = 8'd113; luma_sum = 5'd8 ; end   // row 7, col  1
        7'd44 : begin luma_address = 8'd114; luma_sum = 5'd9 ; end   // row 7, col  2
        7'd45 : begin luma_address = 8'd99 ; luma_sum = 5'd9 ; end   // row 6, col  3
        7'd46 : begin luma_address = 8'd84 ; luma_sum = 5'd9 ; end   // row 5, col  4
        7'd47 : begin luma_address = 8'd69 ; luma_sum = 5'd9 ; end   // row 4, col  5
        7'd48 : begin luma_address = 8'd54 ; luma_sum = 5'd9 ; end   // row 3, col  6
        7'd49 : begin luma_address = 8'd39 ; luma_sum = 5'd9 ; end   // row 2, col  7
        7'd50 : begin luma_address = 8'd24 ; luma_sum = 5'd9 ; end   // row 1, col  8
        7'd51 : begin luma_address = 8'd9  ; luma_sum = 5'd9 ; end   // row 0, col  9
        7'd52 : begin luma_address = 8'd10 ; luma_sum = 5'd10; end   // row 0, col 10
        7'd53 : begin luma_address = 8'd25 ; luma_sum = 5'd10; end   // row 1, col  9
        7'd54 : begin luma_address = 8'd40 ; luma_sum = 5'd10; end   // row 2, col  8
        7'd55 : begin luma_address = 8'd55 ; luma_sum = 5'd10; end   // row 3, col  7
        7'd56 : begin luma_address = 8'd70 ; luma_sum = 5'd10; end   // row 4, col  6
        7'd57 : begin luma_address = 8'd85 ; luma_sum = 5'd10; end   // row 5, col  5
        7'd58 : begin luma_address = 8'd100; luma_sum = 5'd10; end   // row 6, col  4
        7'd59 : begin luma_address = 8'd115; luma_sum = 5'd10; end   // row 7, col  3
        7'd60 : begin luma_address = 8'd116; luma_sum = 5'd11; end   // row 7, col  4
        7'd61 : begin luma_address = 8'd101; luma_sum = 5'd11; end   // row 6, col  5
        7'd62 : begin luma_address = 8'd86 ; luma_sum = 5'd11; end   // row 5, col  6
        7'd63 : begin luma_address = 8'd71 ; luma_sum = 5'd11; end   // row 4, col  7
        7'd64 : begin luma_address = 8'd56 ; luma_sum = 5'd11; end   // row 3, col  8
        7'd65 : begin luma_address = 8'd41 ; luma_sum = 5'd11; end   // row 2, col  9
        7'd66 : begin luma_address = 8'd26 ; luma_sum = 5'd11; end   // row 1, col 10
        7'd67 : begin luma_address = 8'd11 ; luma_sum = 5'd11; end   // row 0, col 11
        7'd68 : begin luma_address = 8'd12 ; luma_sum = 5'd12; end   // row 0, col 12
        7'd69 : begin luma_address = 8'd27 ; luma_sum = 5'd12; end   // row 1, col 11
        7'd70 : begin luma_address = 8'd42 ; luma_sum = 5'd12; end   // row 2, col 10
        7'd71 : begin luma_address = 8'd57 ; luma_sum = 5'd12; end   // row 3, col  9
        7'd72 : begin luma_address = 8'd72 ; luma_sum = 5'd12; end   // row 4, col  8
        7'd73 : begin luma_address = 8'd87 ; luma_sum = 5'd12; end   // row 5, col  7
        7'd74 : begin luma_address = 8'd102; luma_sum = 5'd12; end   // row 6, col  6
        7'd75 : begin luma_address = 8'd117; luma_sum = 5'd12; end   // row 7, col  5
        7'd76 : begin luma_address = 8'd118; luma_sum = 5'd13; end   // row 7, col  6
        7'd77 : begin luma_address = 8'd103; luma_sum = 5'd13; end   // row 6, col  7
        7'd78 : begin luma_address = 8'd88 ; luma_sum = 5'd13; end   // row 5, col  8
        7'd79 : begin luma_address = 8'd73 ; luma_sum = 5'd13; end   // row 4, col  9
        7'd80 : begin luma_address = 8'd58 ; luma_sum = 5'd13; end   // row 3, col 10
        7'd81 : begin luma_address = 8'd43 ; luma_sum = 5'd13; end   // row 2, col 11
        7'd82 : begin luma_address = 8'd28 ; luma_sum = 5'd13; end   // row 1, col 12
        7'd83 : begin luma_address = 8'd13 ; luma_sum = 5'd13; end   // row 0, col 13
        7'd84 : begin luma_address = 8'd14 ; luma_sum = 5'd14; end   // row 0, col 14
        7'd85 : begin luma_address = 8'd29 ; luma_sum = 5'd14; end   // row 1, col 13
        7'd86 : begin luma_address = 8'd44 ; luma_sum = 5'd14; end   // row 2, col 12
        7'd87 : begin luma_address = 8'd59 ; luma_sum = 5'd14; end   // row 3, col 11
        7'd88 : begin luma_address = 8'd74 ; luma_sum = 5'd14; end   // row 4, col 10
        7'd89 : begin luma_address = 8'd89 ; luma_sum = 5'd14; end   // row 5, col  9
        7'd90 : begin luma_address = 8'd104; luma_sum = 5'd14; end   // row 6, col  8
        7'd91 : begin luma_address = 8'd119; luma_sum = 5'd14; end   // row 7, col  7
        7'd92 : begin luma_address = 8'd120; luma_sum = 5'd15; end   // row 7, col  8
        7'd93 : begin luma_address = 8'd105; luma_sum = 5'd15; end   // row 6, col  9
        7'd94 : begin luma_address = 8'd90 ; luma_sum = 5'd15; end   // row 5, col 10
        7'd95 : begin luma_address = 8'd75 ; luma_sum = 5'd15; end   // row 4, col 11
        7'd96 : begin luma_address = 8'd60 ; luma_sum = 5'd15; end   // row 3, col 12
        7'd97 : begin luma_address = 8'd45 ; luma_sum = 5'd15; end   // row 2, col 13
        7'd98 : begin luma_address = 8'd30 ; luma_sum = 5'd15; end   // row 1, col 14
        7'd99 : begin luma_address = 8'd15 ; luma_sum = 5'd15; end   // row 0, col 15
        7'd100: begin luma_address = 8'd31 ; luma_sum = 5'd16; end   // row 1, col 15
        7'd101: begin luma_address = 8'd46 ; luma_sum = 5'd16; end   // row 2, col 14
        7'd102: begin luma_address = 8'd61 ; luma_sum = 5'd16; end   // row 3, col 13
        7'd103: begin luma_address = 8'd76 ; luma_sum = 5'd16; end   // row 4, col 12
        7'd104: begin luma_address = 8'd91 ; luma_sum = 5'd16; end   // row 5, col 11
        7'd105: begin luma_address = 8'd106; luma_sum = 5'd16; end   // row 6, col 10
        7'd106: begin luma_address = 8'd121; luma_sum = 5'd16; end   // row 7, col  9
        7'd107: begin luma_address = 8'd122; luma_sum = 5'd17; end   // row 7, col 10
        7'd108: begin luma_address = 8'd107; luma_sum = 5'd17; end   // row 6, col 11
        7'd109: begin luma_address = 8'd92 ; luma_sum = 5'd17; end   // row 5, col 12
        7'd110: begin luma_address = 8'd77 ; luma_sum = 5'd17; end   // row 4, col 13
        7'd111: begin luma_address = 8'd62 ; luma_sum = 5'd17; end   // row 3, col 14
        7'd112: begin luma_address = 8'd47 ; luma_sum = 5'd17; end   // row 2, col 15
        7'd113: begin luma_address = 8'd63 ; luma_sum = 5'd18; end   // row 3, col 15
        7'd114: begin luma_address = 8'd78 ; luma_sum = 5'd18; end   // row 4, col 14
        7'd115: begin luma_address = 8'd93 ; luma_sum = 5'd18; end   // row 5, col 13
        7'd116: begin luma_address = 8'd108; luma_sum = 5'd18; end   // row 6, col 12
        7'd117: begin luma_address = 8'd123; luma_sum = 5'd18; end   // row 7, col 11
        7'd118: begin luma_address = 8'd124; luma_sum = 5'd19; end   // row 7, col 12
        7'd119: begin luma_address = 8'd109; luma_sum = 5'd19; end   // row 6, col 13
        7'd120: begin luma_address = 8'd94 ; luma_sum = 5'd19; end   // row 5, col 14
        7'd121: begin luma_address = 8'd79 ; luma_sum = 5'd19; end   // row 4, col 15
        7'd122: begin luma_address = 8'd95 ; luma_sum = 5'd20; end   // row 5, col 15
        7'd123: begin luma_address = 8'd110; luma_sum = 5'd20; end   // row 6, col 14
        7'd124: begin luma_address = 8'd125; luma_sum = 5'd20; end   // row 7, col 13
        7'd125: begin luma_address = 8'd126; luma_sum = 5'd21; end   // row 7, col 14
        7'd126: begin luma_address = 8'd111; luma_sum = 5'd21; end   // row 6, col 15
        7'd127: begin luma_address = 8'd127; luma_sum = 5'd22; end   // row 7, col 15
        default: begin luma_address = 8'd0; luma_sum = 5'd0; end
    endcase
end

// chroma 8x8
always_comb begin
    case (n[5:0])
        6'd0 : begin chroma_address = 8'd0  ; chroma_sum = 5'd0 ; end   // row 0, col  0
        6'd1 : begin chroma_address = 8'd1  ; chroma_sum = 5'd1 ; end   // row 0, col  1
        6'd2 : begin chroma_address = 8'd8  ; chroma_sum = 5'd1 ; end   // row 1, col  0
        6'd3 : begin chroma_address = 8'd16 ; chroma_sum = 5'd2 ; end   // row 2, col  0
        6'd4 : begin chroma_address = 8'd9  ; chroma_sum = 5'd2 ; end   // row 1, col  1
        6'd5 : begin chroma_address = 8'd2  ; chroma_sum = 5'd2 ; end   // row 0, col  2
        6'd6 : begin chroma_address = 8'd3  ; chroma_sum = 5'd3 ; end   // row 0, col  3
        6'd7 : begin chroma_address = 8'd10 ; chroma_sum = 5'd3 ; end   // row 1, col  2
        6'd8 : begin chroma_address = 8'd17 ; chroma_sum = 5'd3 ; end   // row 2, col  1
        6'd9 : begin chroma_address = 8'd24 ; chroma_sum = 5'd3 ; end   // row 3, col  0
        6'd10: begin chroma_address = 8'd32 ; chroma_sum = 5'd4 ; end   // row 4, col  0
        6'd11: begin chroma_address = 8'd25 ; chroma_sum = 5'd4 ; end   // row 3, col  1
        6'd12: begin chroma_address = 8'd18 ; chroma_sum = 5'd4 ; end   // row 2, col  2
        6'd13: begin chroma_address = 8'd11 ; chroma_sum = 5'd4 ; end   // row 1, col  3
        6'd14: begin chroma_address = 8'd4  ; chroma_sum = 5'd4 ; end   // row 0, col  4
        6'd15: begin chroma_address = 8'd5  ; chroma_sum = 5'd5 ; end   // row 0, col  5
        6'd16: begin chroma_address = 8'd12 ; chroma_sum = 5'd5 ; end   // row 1, col  4
        6'd17: begin chroma_address = 8'd19 ; chroma_sum = 5'd5 ; end   // row 2, col  3
        6'd18: begin chroma_address = 8'd26 ; chroma_sum = 5'd5 ; end   // row 3, col  2
        6'd19: begin chroma_address = 8'd33 ; chroma_sum = 5'd5 ; end   // row 4, col  1
        6'd20: begin chroma_address = 8'd40 ; chroma_sum = 5'd5 ; end   // row 5, col  0
        6'd21: begin chroma_address = 8'd48 ; chroma_sum = 5'd6 ; end   // row 6, col  0
        6'd22: begin chroma_address = 8'd41 ; chroma_sum = 5'd6 ; end   // row 5, col  1
        6'd23: begin chroma_address = 8'd34 ; chroma_sum = 5'd6 ; end   // row 4, col  2
        6'd24: begin chroma_address = 8'd27 ; chroma_sum = 5'd6 ; end   // row 3, col  3
        6'd25: begin chroma_address = 8'd20 ; chroma_sum = 5'd6 ; end   // row 2, col  4
        6'd26: begin chroma_address = 8'd13 ; chroma_sum = 5'd6 ; end   // row 1, col  5
        6'd27: begin chroma_address = 8'd6  ; chroma_sum = 5'd6 ; end   // row 0, col  6
        6'd28: begin chroma_address = 8'd7  ; chroma_sum = 5'd7 ; end   // row 0, col  7
        6'd29: begin chroma_address = 8'd14 ; chroma_sum = 5'd7 ; end   // row 1, col  6
        6'd30: begin chroma_address = 8'd21 ; chroma_sum = 5'd7 ; end   // row 2, col  5
        6'd31: begin chroma_address = 8'd28 ; chroma_sum = 5'd7 ; end   // row 3, col  4
        6'd32: begin chroma_address = 8'd35 ; chroma_sum = 5'd7 ; end   // row 4, col  3
        6'd33: begin chroma_address = 8'd42 ; chroma_sum = 5'd7 ; end   // row 5, col  2
        6'd34: begin chroma_address = 8'd49 ; chroma_sum = 5'd7 ; end   // row 6, col  1
        6'd35: begin chroma_address = 8'd56 ; chroma_sum = 5'd7 ; end   // row 7, col  0
        6'd36: begin chroma_address = 8'd57 ; chroma_sum = 5'd8 ; end   // row 7, col  1
        6'd37: begin chroma_address = 8'd50 ; chroma_sum = 5'd8 ; end   // row 6, col  2
        6'd38: begin chroma_address = 8'd43 ; chroma_sum = 5'd8 ; end   // row 5, col  3
        6'd39: begin chroma_address = 8'd36 ; chroma_sum = 5'd8 ; end   // row 4, col  4
        6'd40: begin chroma_address = 8'd29 ; chroma_sum = 5'd8 ; end   // row 3, col  5
        6'd41: begin chroma_address = 8'd22 ; chroma_sum = 5'd8 ; end   // row 2, col  6
        6'd42: begin chroma_address = 8'd15 ; chroma_sum = 5'd8 ; end   // row 1, col  7
        6'd43: begin chroma_address = 8'd23 ; chroma_sum = 5'd9 ; end   // row 2, col  7
        6'd44: begin chroma_address = 8'd30 ; chroma_sum = 5'd9 ; end   // row 3, col  6
        6'd45: begin chroma_address = 8'd37 ; chroma_sum = 5'd9 ; end   // row 4, col  5
        6'd46: begin chroma_address = 8'd44 ; chroma_sum = 5'd9 ; end   // row 5, col  4
        6'd47: begin chroma_address = 8'd51 ; chroma_sum = 5'd9 ; end   // row 6, col  3
        6'd48: begin chroma_address = 8'd58 ; chroma_sum = 5'd9 ; end   // row 7, col  2
        6'd49: begin chroma_address = 8'd59 ; chroma_sum = 5'd10; end   // row 7, col  3
        6'd50: begin chroma_address = 8'd52 ; chroma_sum = 5'd10; end   // row 6, col  4
        6'd51: begin chroma_address = 8'd45 ; chroma_sum = 5'd10; end   // row 5, col  5
        6'd52: begin chroma_address = 8'd38 ; chroma_sum = 5'd10; end   // row 4, col  6
        6'd53: begin chroma_address = 8'd31 ; chroma_sum = 5'd10; end   // row 3, col  7
        6'd54: begin chroma_address = 8'd39 ; chroma_sum = 5'd11; end   // row 4, col  7
        6'd55: begin chroma_address = 8'd46 ; chroma_sum = 5'd11; end   // row 5, col  6
        6'd56: begin chroma_address = 8'd53 ; chroma_sum = 5'd11; end   // row 6, col  5
        6'd57: begin chroma_address = 8'd60 ; chroma_sum = 5'd11; end   // row 7, col  4
        6'd58: begin chroma_address = 8'd61 ; chroma_sum = 5'd12; end   // row 7, col  5
        6'd59: begin chroma_address = 8'd54 ; chroma_sum = 5'd12; end   // row 6, col  6
        6'd60: begin chroma_address = 8'd47 ; chroma_sum = 5'd12; end   // row 5, col  7
        6'd61: begin chroma_address = 8'd55 ; chroma_sum = 5'd13; end   // row 6, col  7
        6'd62: begin chroma_address = 8'd62 ; chroma_sum = 5'd13; end   // row 7, col  6
        6'd63: begin chroma_address = 8'd63 ; chroma_sum = 5'd14; end   // row 7, col  7
        default: begin chroma_address = 8'd0; chroma_sum = 5'd0; end
    endcase
end

endmodule
