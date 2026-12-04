`timescale 1ns/100ps

`ifndef DISABLE_DEFAULT_NET
`default_nettype none
`endif

module M2_compute_T (
    input  logic        Clock,
    input  logic        resetn,

    input  logic        start,      // 1-cycle pulse
    input  logic        is_luma,    // 1 = luma block, 0 = chroma block (sampled on start)

    output logic        done,       // 1-cycle pulse, after the last T word is written

    // Shared multiplier interface
    output logic signed [31:0] multiplier_a0,
    output logic signed [31:0] multiplier_a1,
    output logic signed [15:0] multiplier_b0,
    output logic signed [15:0] multiplier_b1,
    input  logic signed [47:0] multiplier_product0,
    input  logic signed [47:0] multiplier_product1,

    // S' BRAM, read
    output logic [7:0]  SP_address,
    input  logic [15:0] SP_read_data,

    // coefficient BRAM (C16 if luma, C8 if chroma), both ports read
    output logic [7:0]  C_address_a,
    output logic [7:0]  C_address_b,
    input  logic [15:0] C_read_data_a,
    input  logic [15:0] C_read_data_b,

    // T BRAM, write: both ports, one 16-bit word each per cycle
    output logic [7:0]  T_address_a,
    output logic [7:0]  T_address_b,
    output logic [15:0] T_write_data_a,
    output logic [15:0] T_write_data_b,
    output logic        T_write_enable
);

enum logic [3:0] {
    S_IDLE,
    S_CC0, S_CC1, S_CC2, S_CC3, S_CC4, S_CC5, S_CC6, S_CC7,   // common case
    S_LO0, S_LO1, S_LO2, S_LO3                                // lead out
} state;

logic       luma;               // 1 = luma block (latched on start)
logic       half;               // luma only: 0 -> k = 0..7, 1 -> k = 8..15 (always 0 for chroma)
logic [2:0] row;                // row we are SENDING addresses for  (0..7)
logic [2:0] pair;               // pair we are SENDING addresses for (0..7 luma, 0..3 chroma)
logic [2:0] wr_row;             // row  of the pair being finished / written
logic [2:0] wr_pair;            // pair of the pair being finished / written
logic       have_prev;          // 1 once a previous pair exists (blocks the first fake write)
logic       c_read;

// operand registers (loaded from BRAM data, like f11/f12 in M1)
logic signed [15:0] f_s;        // S'[row][k]
logic signed [15:0] f_c0;       // C[k][2*pair]
logic signed [15:0] f_c1;       // C[k][2*pair+1]

// Products from the shared multipliers
logic signed [31:0] p0, p1;

// accumulators and captured results
logic signed [31:0] acc0, acc1;
logic signed [31:0] t0, t1;

assign multiplier_a0 = {{16{f_s[15]}}, f_s};
assign multiplier_a1 = {{16{f_s[15]}}, f_s};
assign multiplier_b0 = f_c0;
assign multiplier_b1 = f_c1;
assign p0 = multiplier_product0[31:0];
assign p1 = multiplier_product1[31:0];

// last pair in a row
wire [2:0] last_pair = luma ? 3'd7 : 3'd3;

// T address of the pair being written: luma row*32 + pair*4, chroma row*16 + pair*4
wire [7:0] t_base = luma ? {wr_row, wr_pair, 2'b00}
                         : {1'b0, wr_row, wr_pair[1:0], 2'b00};

// used only in S_LO2: the last sum including its final product, rounded
wire signed [31:0] T0_final = (acc0 + p0 + 32'sd256) >>> 9;
wire signed [31:0] T1_final = (acc1 + p1 + 32'sd256) >>> 9;

always @(posedge Clock or negedge resetn) begin
    if (~resetn) begin
        state          <= S_IDLE;
        done           <= 1'b0;
        luma           <= 1'b0;
        half           <= 1'b0;
        row            <= 3'd0;
        pair           <= 3'd0;
        wr_row         <= 3'd0;
        wr_pair        <= 3'd0;
        have_prev      <= 1'b0;
        f_s            <= 16'sd0;
        f_c0           <= 16'sd0;
        f_c1           <= 16'sd0;
        acc0           <= 32'sd0;
        acc1           <= 32'sd0;
        t0             <= 32'sd0;
        t1             <= 32'sd0;
        SP_address     <= 8'd0;
        C_address_a    <= 8'd0;
        C_address_b    <= 8'd0;
        T_address_a    <= 8'd0;
        T_address_b    <= 8'd0;
        T_write_data_a <= 16'd0;
        T_write_data_b <= 16'd0;
        T_write_enable <= 1'b0;
        c_read         <= 1'b0;
    end else begin
        T_write_enable <= 1'b0;         // default: no T write this clock
        done           <= 1'b0;

        case (state)
        S_IDLE: begin
            if (start) begin
                luma      <= is_luma;
                half      <= 1'b0;
                row       <= 3'd0;
                pair      <= 3'd0;
                have_prev <= 1'b0;
                c_read    <= 1'b0;
                state     <= S_CC0;
            end
        end

        // ------------------------------------------------------------------
        // COMMON CASE: 8 states (chroma once per pair, luma twice per pair)
        // In the comments, k means {half, state number}: k = 0..7 or k = 8..15
        // ------------------------------------------------------------------
        S_CC0: begin
            // send address k = 0 (or 8)
            SP_address  <= luma ? {1'b0, row, half, 3'd0}          // luma:   row*16 + k
                               : {2'b0, row, 3'd0};               // chroma: row*8  + k
            C_address_a <= luma ? {half, 3'd0, pair, 1'b0}           // luma:   k*16 + 2*pair
                               : {2'b0, 3'd0, pair[1:0], 1'b0};     // chroma: k*8  + 2*pair
            C_address_b <= luma ? {half, 3'd0, pair, 1'b1}           // luma:   k*16 + 2*pair + 1
                               : {2'b0, 3'd0, pair[1:0], 1'b1};     // chroma: k*8  + 2*pair + 1
            // data for k-2 arrives -> operand registers

            if (c_read == 1'b0) begin
                //nothing
                c_read <= 1'b0;
            end else begin
                //   (half=0: last-but-one k of PREVIOUS pair, half=1: k=6)
                f_s  <= SP_read_data;
                f_c0 <= C_read_data_a;
                f_c1 <= C_read_data_b;
                // product of k-3 -> accumulators (2 multiplications)
                acc0 <= acc0 + p0;
                acc1 <= acc1 + p1;
            end

            state <= S_CC1;
        end

        S_CC1: begin
            // send address k = 1 (or 9)
            SP_address  <= luma ? {1'b0, row, half, 3'd1}          // luma:   row*16 + k
                               : {2'b0, row, 3'd1};               // chroma: row*8  + k
            C_address_a <= luma ? {half, 3'd1, pair, 1'b0}           // luma:   k*16 + 2*pair
                               : {2'b0, 3'd1, pair[1:0], 1'b0};     // chroma: k*8  + 2*pair
            C_address_b <= luma ? {half, 3'd1, pair, 1'b1}           // luma:   k*16 + 2*pair + 1
                               : {2'b0, 3'd1, pair[1:0], 1'b1};     // chroma: k*8  + 2*pair + 1
            // data for k-2 arrives (half=0: last k of PREVIOUS pair)
            if (c_read == 1'b0) begin
                c_read <= 1'b1;
            end else begin
                f_s  <= SP_read_data;
                f_c0 <= C_read_data_a;
                f_c1 <= C_read_data_b;
                // product of k-3 -> accumulators
                acc0 <= acc0 + p0;
                acc1 <= acc1 + p1;
            end

            state <= S_CC2;
        end

        S_CC2: begin
            // send address k = 2 (or 10)
            SP_address  <= luma ? {1'b0, row, half, 3'd2}          // luma:   row*16 + k
                               : {2'b0, row, 3'd2};               // chroma: row*8  + k
            C_address_a <= luma ? {half, 3'd2, pair, 1'b0}           // luma:   k*16 + 2*pair
                               : {2'b0, 3'd2, pair[1:0], 1'b0};     // chroma: k*8  + 2*pair
            C_address_b <= luma ? {half, 3'd2, pair, 1'b1}           // luma:   k*16 + 2*pair + 1
                               : {2'b0, 3'd2, pair[1:0], 1'b1};     // chroma: k*8  + 2*pair + 1
            // data for k-2 arrives (half=0: k=0 of CURRENT pair)
            f_s  <= SP_read_data;
            f_c0 <= C_read_data_a;
            f_c1 <= C_read_data_b;
            // product of k-3 -> accumulators
            //   (half=0: LAST product of PREVIOUS pair, its sum is now complete)
            acc0 <= acc0 + p0;
            acc1 <= acc1 + p1;
            state <= S_CC3;
        end

        S_CC3: begin
            // send address k = 3 (or 11)
            SP_address  <= luma ? {1'b0, row, half, 3'd3}          // luma:   row*16 + k
                               : {2'b0, row, 3'd3};               // chroma: row*8  + k
            C_address_a <= luma ? {half, 3'd3, pair, 1'b0}           // luma:   k*16 + 2*pair
                               : {2'b0, 3'd3, pair[1:0], 1'b0};     // chroma: k*8  + 2*pair
            C_address_b <= luma ? {half, 3'd3, pair, 1'b1}           // luma:   k*16 + 2*pair + 1
                               : {2'b0, 3'd3, pair[1:0], 1'b1};     // chroma: k*8  + 2*pair + 1
            // data for k-2 arrives
            f_s  <= SP_read_data;
            f_c0 <= C_read_data_a;
            f_c1 <= C_read_data_b;
            if (half == 1'b0) begin
                // PREVIOUS pair finished: round and shift, keep in t0/t1
                t0 <= (acc0 + 32'sd256) >>> 9;
                t1 <= (acc1 + 32'sd256) >>> 9;
                // product of k=0 of CURRENT pair STARTS the accumulators (no add)
                acc0 <= p0;
                acc1 <= p1;
            end else begin
                // luma second half: product of k=8 -> accumulators
                acc0 <= acc0 + p0;
                acc1 <= acc1 + p1;
            end
            state <= S_CC4;
        end

        S_CC4: begin
            // send address k = 4 (or 12)
            SP_address  <= luma ? {1'b0, row, half, 3'd4}          // luma:   row*16 + k
                               : {2'b0, row, 3'd4};               // chroma: row*8  + k
            C_address_a <= luma ? {half, 3'd4, pair, 1'b0}           // luma:   k*16 + 2*pair
                               : {2'b0, 3'd4, pair[1:0], 1'b0};     // chroma: k*8  + 2*pair
            C_address_b <= luma ? {half, 3'd4, pair, 1'b1}           // luma:   k*16 + 2*pair + 1
                               : {2'b0, 3'd4, pair[1:0], 1'b1};     // chroma: k*8  + 2*pair + 1
            // data for k-2 arrives
            f_s  <= SP_read_data;
            f_c0 <= C_read_data_a;
            f_c1 <= C_read_data_b;
            // product of k-3 -> accumulators
            acc0 <= acc0 + p0;
            acc1 <= acc1 + p1;
            // write T00 of PREVIOUS pair: low word (port a), high word (port b)
            if (half == 1'b0 && have_prev) begin
                T_address_a    <= t_base;                  // +0
                T_address_b    <= t_base | 8'd1;           // +1
                T_write_data_a <= t0[15:0];
                T_write_data_b <= t0[31:16];
                T_write_enable <= 1'b1;
            end
            state <= S_CC5;
        end

        S_CC5: begin
            // send address k = 5 (or 13)
            SP_address  <= luma ? {1'b0, row, half, 3'd5}          // luma:   row*16 + k
                               : {2'b0, row, 3'd5};               // chroma: row*8  + k
            C_address_a <= luma ? {half, 3'd5, pair, 1'b0}           // luma:   k*16 + 2*pair
                               : {2'b0, 3'd5, pair[1:0], 1'b0};     // chroma: k*8  + 2*pair
            C_address_b <= luma ? {half, 3'd5, pair, 1'b1}           // luma:   k*16 + 2*pair + 1
                               : {2'b0, 3'd5, pair[1:0], 1'b1};     // chroma: k*8  + 2*pair + 1
            // data for k-2 arrives
            f_s  <= SP_read_data;
            f_c0 <= C_read_data_a;
            f_c1 <= C_read_data_b;
            // product of k-3 -> accumulators
            acc0 <= acc0 + p0;
            acc1 <= acc1 + p1;
            // write T01 of PREVIOUS pair: low word (port a), high word (port b)
            if (half == 1'b0 && have_prev) begin
                T_address_a    <= t_base | 8'd2;           // +2
                T_address_b    <= t_base | 8'd3;           // +3
                T_write_data_a <= t1[15:0];
                T_write_data_b <= t1[31:16];
                T_write_enable <= 1'b1;
            end
            state <= S_CC6;
        end

        S_CC6: begin
            // send address k = 6 (or 14)
            SP_address  <= luma ? {1'b0, row, half, 3'd6}          // luma:   row*16 + k
                               : {2'b0, row, 3'd6};               // chroma: row*8  + k
            C_address_a <= luma ? {half, 3'd6, pair, 1'b0}           // luma:   k*16 + 2*pair
                               : {2'b0, 3'd6, pair[1:0], 1'b0};     // chroma: k*8  + 2*pair
            C_address_b <= luma ? {half, 3'd6, pair, 1'b1}           // luma:   k*16 + 2*pair + 1
                               : {2'b0, 3'd6, pair[1:0], 1'b1};     // chroma: k*8  + 2*pair + 1
            // data for k-2 arrives
            f_s  <= SP_read_data;
            f_c0 <= C_read_data_a;
            f_c1 <= C_read_data_b;
            // product of k-3 -> accumulators
            acc0 <= acc0 + p0;
            acc1 <= acc1 + p1;
            state <= S_CC7;
        end

        S_CC7: begin
            // send address k = 7 (or 15)
            SP_address  <= luma ? {1'b0, row, half, 3'd7}          // luma:   row*16 + k
                               : {2'b0, row, 3'd7};               // chroma: row*8  + k
            C_address_a <= luma ? {half, 3'd7, pair, 1'b0}           // luma:   k*16 + 2*pair
                               : {2'b0, 3'd7, pair[1:0], 1'b0};     // chroma: k*8  + 2*pair
            C_address_b <= luma ? {half, 3'd7, pair, 1'b1}           // luma:   k*16 + 2*pair + 1
                               : {2'b0, 3'd7, pair[1:0], 1'b1};     // chroma: k*8  + 2*pair + 1
            // data for k-2 arrives
            f_s  <= SP_read_data;
            f_c0 <= C_read_data_a;
            f_c1 <= C_read_data_b;
            // product of k-3 -> accumulators
            acc0 <= acc0 + p0;
            acc1 <= acc1 + p1;

            if (luma && half == 1'b0) begin
                // luma: first half done, run S_CC0..S_CC7 again for k = 8..15
                half  <= 1'b1;
                state <= S_CC0;
            end else begin
                // all addresses of this pair are sent
                half      <= 1'b0;
                wr_row    <= row;           // this pair finishes in the next S_CC2 / S_LO2
                wr_pair   <= pair;
                have_prev <= 1'b1;

                if (pair == last_pair && row == 3'd7) begin
                    state <= S_LO0;         // last pair of the block
                end else begin
                    if (pair == last_pair) begin
                        pair <= 3'd0;
                        row  <= row + 3'd1;
                    end else begin
                        pair <= pair + 3'd1;
                    end
                    state <= S_CC0;
                end
            end
        end

        // ------------------------------------------------------------------
        // LEAD OUT: finish the last pair (no more addresses to send)
        // K = last k + 1 (16 luma, 8 chroma)
        // ------------------------------------------------------------------
        S_LO0: begin
            // data for k = K-2 of LAST pair arrives, product of k = K-3
            f_s  <= SP_read_data;
            f_c0 <= C_read_data_a;
            f_c1 <= C_read_data_b;
            acc0 <= acc0 + p0;
            acc1 <= acc1 + p1;
            state <= S_LO1;
        end

        S_LO1: begin
            // data for k = K-1 of LAST pair arrives, product of k = K-2
            f_s  <= SP_read_data;
            f_c0 <= C_read_data_a;
            f_c1 <= C_read_data_b;
            acc0 <= acc0 + p0;
            acc1 <= acc1 + p1;
            state <= S_LO2;
        end

        S_LO2: begin
            // product of k = K-1 completes the last sum: round it and
            // write T00 straight away, keep T01 in t1 for the next state
            T_address_a    <= t_base;
            T_address_b    <= t_base | 8'd1;
            T_write_data_a <= T0_final[15:0];
            T_write_data_b <= T0_final[31:16];
            T_write_enable <= 1'b1;
            t1             <= T1_final;
            state <= S_LO3;
        end

        S_LO3: begin
            // write T01 of LAST pair (happens during the next clock), then finish
            T_address_a    <= t_base | 8'd2;
            T_address_b    <= t_base | 8'd3;
            T_write_data_a <= t1[15:0];
            T_write_data_b <= t1[31:16];
            T_write_enable <= 1'b1;
            done  <= 1'b1;
            state <= S_IDLE;
        end

        default: state <= S_IDLE;
        endcase
    end
end

endmodule
