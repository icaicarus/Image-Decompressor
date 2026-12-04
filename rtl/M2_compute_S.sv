`timescale 1ns/100ps

`ifndef DISABLE_DEFAULT_NET
`default_nettype none
`endif

module M2_compute_S (
    input  logic        Clock,
    input  logic        resetn,

    input  logic        start,      // 1-cycle pulse
    input  logic        is_luma,    // 1 = luma block, 0 = chroma block (sampled on start)

    output logic        done,       // 1-cycle pulse, after the last S word is written

    // Shared multiplier interface
    output logic signed [31:0] multiplier_a0,
    output logic signed [31:0] multiplier_a1,
    output logic signed [15:0] multiplier_b0,
    output logic signed [15:0] multiplier_b1,
    input  logic signed [47:0] multiplier_product0,
    input  logic signed [47:0] multiplier_product1,

    // T BRAM, both ports read
    output logic [7:0]  T_address_a,
    output logic [7:0]  T_address_b,
    input  logic [15:0] T_read_data_a,   // low half
    input  logic [15:0] T_read_data_b,   // high half

    // C8 BRAM, both ports read
    output logic [7:0]  C8_address_a,
    output logic [7:0]  C8_address_b,
    input  logic [15:0] C8_read_data_a,
    input  logic [15:0] C8_read_data_b,

    // S region of the S'/S BRAM, write (one port, one word per cycle)
    output logic [7:0]  S_address,
    output logic [15:0] S_write_data,
    output logic        S_write_enable
);

enum logic [3:0] {
    S_IDLE,
    S_CC0, S_CC1, S_CC2, S_CC3, S_CC4, S_CC5, S_CC6, S_CC7,   // common case
    S_LO0, S_LO1, S_LO2, S_LO3                                // lead out
} state;

logic       luma;               // 1 = luma block (latched on start)
logic [1:0] ip;                 // row pair we are SENDING addresses for (rows 2ip, 2ip+1)
logic [3:0] j;                  // column we are SENDING addresses for   (0..15 luma, 0..7 chroma)
logic [1:0] wr_ip;              // row pair of the (ip, j) being finished / written
logic [3:0] wr_j;               // column   of the (ip, j) being finished / written
logic       have_prev;          // 1 once a previous (ip, j) exists
logic       c_read;

// operand registers (loaded from BRAM data)
logic signed [31:0] f_t;        // T[k][j]       (32 bits, from both T ports)
logic signed [15:0] f_ca;       // C8[k][2ip]
logic signed [15:0] f_cb;       // C8[k][2ip+1]

// Products from the shared multipliers
logic signed [39:0] pA, pB;

// accumulators
logic signed [39:0] accA, accB;

// clipped 8-bit results
logic [7:0] holdA, holdB;       // even-column bytes waiting for the odd column
logic [7:0] sA_r,  sB_r;        // odd-column bytes waiting to be written

assign multiplier_a0 = f_t;
assign multiplier_a1 = f_t;
assign multiplier_b0 = f_ca;
assign multiplier_b1 = f_cb;
assign pA = multiplier_product0[39:0];
assign pB = multiplier_product1[39:0];

// shift by 17 (floor): just a bit selection, no clock needed
wire signed [39:0] shA = accA >>> 17;              // used in S_CC3 (sum already complete)
wire signed [39:0] shB = accB >>> 17;

wire [3:0] last_j = luma ? 4'd15 : 4'd7;

// used only in S_LO2: last sums including their final product, shifted by 17
wire signed [39:0] shA_final = (accA + pA) >>> 17;
wire signed [39:0] shB_final = (accB + pB) >>> 17;

always @(posedge Clock or negedge resetn) begin
    if (~resetn) begin
        state          <= S_IDLE;
        done           <= 1'b0;
        luma           <= 1'b0;
        ip             <= 2'd0;
        j              <= 4'd0;
        wr_ip          <= 2'd0;
        wr_j           <= 4'd0;
        have_prev      <= 1'b0;
        c_read         <= 1'b0;
        f_t            <= 32'sd0;
        f_ca           <= 16'sd0;
        f_cb           <= 16'sd0;
        accA           <= 40'sd0;
        accB           <= 40'sd0;
        holdA          <= 8'd0;
        holdB          <= 8'd0;
        sA_r           <= 8'd0;
        sB_r           <= 8'd0;
        T_address_a    <= 8'd0;
        T_address_b    <= 8'd0;
        C8_address_a   <= 8'd0;
        C8_address_b   <= 8'd0;
        S_address      <= 8'd0;
        S_write_data   <= 16'd0;
        S_write_enable <= 1'b0;
    end else begin
        S_write_enable <= 1'b0;         // default: no S write this clock
        done           <= 1'b0;

        case (state)
        S_IDLE: begin
            if (start) begin
                luma      <= is_luma;
                ip        <= 2'd0;
                j         <= 4'd0;
                have_prev <= 1'b0;
                c_read   <= 1'b0;
                state     <= S_CC0;
            end
        end

        // ------------------------------------------------------------------
        // COMMON CASE: 8 states per (ip, j), k = state number
        // ------------------------------------------------------------------
        S_CC0: begin
            // send address k=0: T[0][j] (both halves), C8[0][2ip], C8[0][2ip+1]
            T_address_a  <= luma ? {3'd0, j, 1'b0}                  // luma:   k*32 + 2*j
                                : {1'b0, 3'd0, j[2:0], 1'b0};       // chroma: k*16 + 2*j
            T_address_b  <= luma ? {3'd0, j, 1'b1}                  // luma:   k*32 + 2*j + 1 (high)
                                : {1'b0, 3'd0, j[2:0], 1'b1};       // chroma: k*16 + 2*j + 1 (high)
            C8_address_a <= {2'b0, 3'd0, ip, 1'b0};                  // k*8 + 2*ip
            C8_address_b <= {2'b0, 3'd0, ip, 1'b1};                  // k*8 + 2*ip + 1
            // data for k=6 of PREVIOUS (ip, j) arrives -> operand registers

            if (c_read == 1'b0) begin
                //nothing
                c_read <= 1'b1;
            end else begin
                f_t  <= {T_read_data_b, T_read_data_a};
                f_ca <= C8_read_data_a;
                f_cb <= C8_read_data_b;
                // product of k=5 of PREVIOUS (ip, j) -> accumulators (2 multiplications)
                accA <= accA + pA;
                accB <= accB + pB;
            end
            
            state <= S_CC1;
        end

        S_CC1: begin
            // send address k=1
            T_address_a  <= luma ? {3'd1, j, 1'b0}                  // luma:   k*32 + 2*j
                                : {1'b0, 3'd1, j[2:0], 1'b0};       // chroma: k*16 + 2*j
            T_address_b  <= luma ? {3'd1, j, 1'b1}                  // luma:   k*32 + 2*j + 1 (high)
                                : {1'b0, 3'd1, j[2:0], 1'b1};       // chroma: k*16 + 2*j + 1 (high)
            C8_address_a <= {2'b0, 3'd1, ip, 1'b0};                  // k*8 + 2*ip
            C8_address_b <= {2'b0, 3'd1, ip, 1'b1};                  // k*8 + 2*ip + 1
            
            if (c_read == 1'b0) begin
                //nothing
                c_read <= 1'b1;
            end else begin
                f_t  <= {T_read_data_b, T_read_data_a};
                f_ca <= C8_read_data_a;
                f_cb <= C8_read_data_b;
                // product of k=5 of PREVIOUS (ip, j) -> accumulators (2 multiplications)
                accA <= accA + pA;
                accB <= accB + pB;
            end
            state <= S_CC2;
        end

        S_CC2: begin
            // send address k=2
            T_address_a  <= luma ? {3'd2, j, 1'b0}                  // luma:   k*32 + 2*j
                                : {1'b0, 3'd2, j[2:0], 1'b0};       // chroma: k*16 + 2*j
            T_address_b  <= luma ? {3'd2, j, 1'b1}                  // luma:   k*32 + 2*j + 1 (high)
                                : {1'b0, 3'd2, j[2:0], 1'b1};       // chroma: k*16 + 2*j + 1 (high)
            C8_address_a <= {2'b0, 3'd2, ip, 1'b0};                  // k*8 + 2*ip
            C8_address_b <= {2'b0, 3'd2, ip, 1'b1};                  // k*8 + 2*ip + 1
            // data for k=0 of CURRENT (ip, j) arrives
            f_t  <= {T_read_data_b, T_read_data_a};
            f_ca <= C8_read_data_a;
            f_cb <= C8_read_data_b;
            // product of k=7 of PREVIOUS (ip, j): previous sums are now complete
            accA <= accA + pA;
            accB <= accB + pB;
            state <= S_CC3;
        end

        S_CC3: begin
            // send address k=3
            T_address_a  <= luma ? {3'd3, j, 1'b0}                  // luma:   k*32 + 2*j
                                : {1'b0, 3'd3, j[2:0], 1'b0};       // chroma: k*16 + 2*j
            T_address_b  <= luma ? {3'd3, j, 1'b1}                  // luma:   k*32 + 2*j + 1 (high)
                                : {1'b0, 3'd3, j[2:0], 1'b1};       // chroma: k*16 + 2*j + 1 (high)
            C8_address_a <= {2'b0, 3'd3, ip, 1'b0};                  // k*8 + 2*ip
            C8_address_b <= {2'b0, 3'd3, ip, 1'b1};                  // k*8 + 2*ip + 1
            // data for k=1 of CURRENT (ip, j) arrives
            f_t  <= {T_read_data_b, T_read_data_a};
            f_ca <= C8_read_data_a;
            f_cb <= C8_read_data_b;
            // PREVIOUS (ip, j) finished: shift by 17 and clip to 8 bits
            if (have_prev) begin
                if (wr_j[0] == 1'b0) begin
                    // even column: park the bytes until the odd column is done
                    holdA <= (shA < 0) ? 8'd0 : (shA > 255) ? 8'd255 : shA[7:0];   // clip to 0..255
                    holdB <= (shB < 0) ? 8'd0 : (shB > 255) ? 8'd255 : shB[7:0];
                end else begin
                    // odd column: keep the bytes, written in S_CC4 / S_CC5
                    sA_r  <= (shA < 0) ? 8'd0 : (shA > 255) ? 8'd255 : shA[7:0];   // clip to 0..255
                    sB_r  <= (shB < 0) ? 8'd0 : (shB > 255) ? 8'd255 : shB[7:0];
                end
            end
            // product of k=0 of CURRENT (ip, j) STARTS the accumulators (no add)
            accA <= pA;
            accB <= pB;
            state <= S_CC4;
        end

        S_CC4: begin
            // send address k=4
            T_address_a  <= luma ? {3'd4, j, 1'b0}                  // luma:   k*32 + 2*j
                                : {1'b0, 3'd4, j[2:0], 1'b0};       // chroma: k*16 + 2*j
            T_address_b  <= luma ? {3'd4, j, 1'b1}                  // luma:   k*32 + 2*j + 1 (high)
                                : {1'b0, 3'd4, j[2:0], 1'b1};       // chroma: k*16 + 2*j + 1 (high)
            C8_address_a <= {2'b0, 3'd4, ip, 1'b0};                  // k*8 + 2*ip
            C8_address_b <= {2'b0, 3'd4, ip, 1'b1};                  // k*8 + 2*ip + 1
            // data for k=2 arrives
            f_t  <= {T_read_data_b, T_read_data_a};
            f_ca <= C8_read_data_a;
            f_cb <= C8_read_data_b;
            // product of k=1
            accA <= accA + pA;
            accB <= accB + pB;
            // previous column was odd: write row 2ip = {even byte, odd byte}
            if (have_prev && wr_j[0]) begin
                S_address      <= luma ? {2'b10,  wr_ip, 1'b0, wr_j[3:1]}   // luma:   128 + row*8 + j/2
                                  : {3'b100, wr_ip, 1'b0, wr_j[2:1]};  // chroma: 128 + row*4 + j/2
                S_write_data   <= {holdA, sA_r};
                S_write_enable <= 1'b1;
            end
            state <= S_CC5;
        end

        S_CC5: begin
            // send address k=5
            T_address_a  <= luma ? {3'd5, j, 1'b0}                  // luma:   k*32 + 2*j
                                : {1'b0, 3'd5, j[2:0], 1'b0};       // chroma: k*16 + 2*j
            T_address_b  <= luma ? {3'd5, j, 1'b1}                  // luma:   k*32 + 2*j + 1 (high)
                                : {1'b0, 3'd5, j[2:0], 1'b1};       // chroma: k*16 + 2*j + 1 (high)
            C8_address_a <= {2'b0, 3'd5, ip, 1'b0};                  // k*8 + 2*ip
            C8_address_b <= {2'b0, 3'd5, ip, 1'b1};                  // k*8 + 2*ip + 1
            // data for k=3 arrives
            f_t  <= {T_read_data_b, T_read_data_a};
            f_ca <= C8_read_data_a;
            f_cb <= C8_read_data_b;
            // product of k=2
            accA <= accA + pA;
            accB <= accB + pB;
            // previous column was odd: write row 2ip+1 = {even byte, odd byte}
            if (have_prev && wr_j[0]) begin
                S_address      <= luma ? {2'b10,  wr_ip, 1'b1, wr_j[3:1]}   // luma:   128 + row*8 + j/2
                                  : {3'b100, wr_ip, 1'b1, wr_j[2:1]};  // chroma: 128 + row*4 + j/2
                S_write_data   <= {holdB, sB_r};
                S_write_enable <= 1'b1;
            end
            state <= S_CC6;
        end

        S_CC6: begin
            // send address k=6
            T_address_a  <= luma ? {3'd6, j, 1'b0}                  // luma:   k*32 + 2*j
                                : {1'b0, 3'd6, j[2:0], 1'b0};       // chroma: k*16 + 2*j
            T_address_b  <= luma ? {3'd6, j, 1'b1}                  // luma:   k*32 + 2*j + 1 (high)
                                : {1'b0, 3'd6, j[2:0], 1'b1};       // chroma: k*16 + 2*j + 1 (high)
            C8_address_a <= {2'b0, 3'd6, ip, 1'b0};                  // k*8 + 2*ip
            C8_address_b <= {2'b0, 3'd6, ip, 1'b1};                  // k*8 + 2*ip + 1
            // data for k=4 arrives
            f_t  <= {T_read_data_b, T_read_data_a};
            f_ca <= C8_read_data_a;
            f_cb <= C8_read_data_b;
            // product of k=3
            accA <= accA + pA;
            accB <= accB + pB;
            state <= S_CC7;
        end

        S_CC7: begin
            // send address k=7 (last address of this (ip, j))
            T_address_a  <= luma ? {3'd7, j, 1'b0}                  // luma:   k*32 + 2*j
                                : {1'b0, 3'd7, j[2:0], 1'b0};       // chroma: k*16 + 2*j
            T_address_b  <= luma ? {3'd7, j, 1'b1}                  // luma:   k*32 + 2*j + 1 (high)
                                : {1'b0, 3'd7, j[2:0], 1'b1};       // chroma: k*16 + 2*j + 1 (high)
            C8_address_a <= {2'b0, 3'd7, ip, 1'b0};                  // k*8 + 2*ip
            C8_address_b <= {2'b0, 3'd7, ip, 1'b1};                  // k*8 + 2*ip + 1
            // data for k=5 arrives
            f_t  <= {T_read_data_b, T_read_data_a};
            f_ca <= C8_read_data_a;
            f_cb <= C8_read_data_b;
            // product of k=4
            accA <= accA + pA;
            accB <= accB + pB;

            // remember this (ip, j): its sums finish in the next S_CC2 / S_LO2
            wr_ip     <= ip;
            wr_j      <= j;
            have_prev <= 1'b1;

            // move to the next column, next row pair, or lead out
            if (j == last_j && ip == 2'd3) begin
                state <= S_LO0;             // last (ip, j) of the block
            end else begin
                if (j == last_j) begin
                    j  <= 4'd0;
                    ip <= ip + 2'd1;
                end else begin
                    j  <= j + 4'd1;
                end
                state <= S_CC0;
            end
        end

        // ------------------------------------------------------------------
        // LEAD OUT: finish the last (ip, j) (no more addresses to send)
        // The last column is always odd, so it always ends with two writes.
        // ------------------------------------------------------------------
        S_LO0: begin
            // data for k=6 of LAST (ip, j) arrives, product of k=5
            f_t  <= {T_read_data_b, T_read_data_a};
            f_ca <= C8_read_data_a;
            f_cb <= C8_read_data_b;
            accA <= accA + pA;
            accB <= accB + pB;
            state <= S_LO1;
        end

        S_LO1: begin
            // data for k=7 of LAST (ip, j) arrives, product of k=6
            f_t  <= {T_read_data_b, T_read_data_a};
            f_ca <= C8_read_data_a;
            f_cb <= C8_read_data_b;
            accA <= accA + pA;
            accB <= accB + pB;
            state <= S_LO2;
        end

        S_LO2: begin
            // product of k=7 completes the last sums (inside shA_final / shB_final), clip to 0..255:
            // write row 2ip now, keep row 2ip+1's byte for the next state
            S_address      <= luma ? {2'b10,  wr_ip, 1'b0, wr_j[3:1]}   // luma:   128 + row*8 + j/2
                                  : {3'b100, wr_ip, 1'b0, wr_j[2:1]};  // chroma: 128 + row*4 + j/2
            S_write_data   <= {holdA, ((shA_final < 0) ? 8'd0 : (shA_final > 255) ? 8'd255 : shA_final[7:0])};
            S_write_enable <= 1'b1;
            sB_r           <= (shB_final < 0) ? 8'd0 : (shB_final > 255) ? 8'd255 : shB_final[7:0];
            state <= S_LO3;
        end

        S_LO3: begin
            // write row 2ip+1 (happens during the next clock), then finish
            S_address      <= luma ? {2'b10,  wr_ip, 1'b1, wr_j[3:1]}   // luma:   128 + row*8 + j/2
                                  : {3'b100, wr_ip, 1'b1, wr_j[2:1]};  // chroma: 128 + row*4 + j/2
            S_write_data   <= {holdB, sB_r};
            S_write_enable <= 1'b1;
            done  <= 1'b1;
            state <= S_IDLE;
        end

        default: state <= S_IDLE;
        endcase
    end
end

endmodule
