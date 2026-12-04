`timescale 1ns/100ps

`ifndef DISABLE_DEFAULT_NET
`default_nettype none
`endif

`include "define_state.h"

module M2_interface (
    input  logic        Clock,
    input  logic        resetn,
    input  logic        M2_start,
    input  logic [15:0] SRAM_read_data,
    output logic [15:0] SRAM_write_data,
    output logic        M2_done,
    output logic        SRAM_we_n,
    output logic [17:0] SRAM_address
);

enum logic [2:0] {
    S_IDLE,
    S_INITIAL_FETCH,
    S_INITIAL_COMPUTE_T,
    S_COMPUTE_S_FETCH,
    S_COMPUTE_T_WRITE,
    S_FINAL_COMPUTE_S,
    S_FINAL_WRITE
} state;

// ============================================================
// Block iterators
// ============================================================

// Component encoding:
// 0 = Y
// 1 = U
// 2 = V

logic [4:0] fetch_block_row;
logic [3:0] fetch_block_col;
logic [1:0] fetch_component;

logic [4:0] process_block_row;
logic [3:0] process_block_col;
logic [1:0] process_component;

logic fetch_is_luma;
logic process_is_luma;

logic fetch_last_block;

assign fetch_is_luma   = (fetch_component == 2'd0);
assign process_is_luma = (process_component == 2'd0);

assign fetch_last_block =
    (fetch_component == 2'd2) &&
    (fetch_block_row == 5'd20) &&
    (fetch_block_col == 4'd13);

// ============================================================
// Control signals
// ============================================================

logic fetch_start;
logic fetch_done;
logic fetch_BRAM_write_enable;
logic write_S_BRAM_write_enable;

logic compute_T_start;
logic compute_T_done;
logic compute_T_write_enable;

logic compute_S_start;
logic compute_S_done;
logic compute_S_write_enable;

logic write_S_start;
logic write_S_done;

// Completion flags.
//
// The paired operations do not necessarily finish on the same
// clock cycle, so remember a completion until both are done.

logic fetch_done_seen;
logic compute_T_done_seen;
logic compute_S_done_seen;
logic write_S_done_seen;

// ============================================================
// Shared multipliers
// ============================================================

// Compute T and Compute S never execute simultaneously.
// Therefore, they can share these two multipliers.

logic signed [31:0] ct_multiplier_a0;
logic signed [31:0] ct_multiplier_a1;
logic signed [15:0] ct_multiplier_b0;
logic signed [15:0] ct_multiplier_b1;

logic signed [31:0] cs_multiplier_a0;
logic signed [31:0] cs_multiplier_a1;
logic signed [15:0] cs_multiplier_b0;
logic signed [15:0] cs_multiplier_b1;

logic signed [31:0] multiplier_a0;
logic signed [31:0] multiplier_a1;
logic signed [15:0] multiplier_b0;
logic signed [15:0] multiplier_b1;

logic signed [47:0] multiplier_product0;
logic signed [47:0] multiplier_product1;

// The multipliers are purely combinational.
// Both products are signed 32-bit x 16-bit operations.

assign multiplier_product0 = multiplier_a0 * multiplier_b0;
assign multiplier_product1 = multiplier_a1 * multiplier_b1;

// Select which module drives the shared multiplier operands.

always_comb begin

    multiplier_a0 = 32'sd0;
    multiplier_a1 = 32'sd0;

    multiplier_b0 = 16'sd0;
    multiplier_b1 = 16'sd0;

    case (state)

        S_INITIAL_COMPUTE_T,
        S_COMPUTE_T_WRITE: begin

            multiplier_a0 = ct_multiplier_a0;
            multiplier_a1 = ct_multiplier_a1;

            multiplier_b0 = ct_multiplier_b0;
            multiplier_b1 = ct_multiplier_b1;

        end

        S_COMPUTE_S_FETCH,
        S_FINAL_COMPUTE_S: begin

            multiplier_a0 = cs_multiplier_a0;
            multiplier_a1 = cs_multiplier_a1;

            multiplier_b0 = cs_multiplier_b0;
            multiplier_b1 = cs_multiplier_b1;

        end

        default: begin
        end

    endcase

end

// ============================================================
// SRAM interface signals
// ============================================================

logic [17:0] fetch_SRAM_address;
logic fetch_SRAM_we_n;
logic [17:0] write_S_SRAM_address;
logic [15:0] write_S_SRAM_data;
logic write_S_SRAM_we_n;

// ============================================================
// BRAM S signals
// ============================================================

logic [7:0] fetch_address_s;
logic [7:0] write_address_s;

logic [7:0]  ct_sp_address;

logic [7:0]  cs_address_s;
logic [15:0] cs_write_data_s;

logic [7:0] address_s [1:0];
logic [15:0] write_data_s [1:0];
logic write_enable_s [1:0];
logic [15:0] read_data_s [1:0];

logic [15:0] fetch_write_data_s;

// ============================================================
// BRAM T signals
// ============================================================

logic [7:0] ct_address_t_a;
logic [7:0] ct_address_t_b;

logic [15:0] ct_write_data_t_a;
logic [15:0] ct_write_data_t_b;

logic [7:0] cs_address_t_a;
logic [7:0] cs_address_t_b;

logic [7:0] address_t [1:0];
logic [15:0] write_data_t [1:0];
logic write_enable_t [1:0];
logic [15:0] read_data_t [1:0];

// ============================================================
// Coefficient BRAM signals
// ============================================================

logic [7:0] ct_address_c_a;
logic [7:0] ct_address_c_b;

logic [7:0] cs_address_c_a;
logic [7:0] cs_address_c_b;

logic [7:0] address_c8 [1:0];
logic [15:0] write_data_c8 [1:0];
logic write_enable_c8 [1:0];
logic [15:0] read_data_c8 [1:0];

logic [7:0] address_c16 [1:0];
logic [15:0] write_data_c16 [1:0];
logic write_enable_c16 [1:0];
logic [15:0] read_data_c16 [1:0];

// ============================================================
// M3 entropy decode and block fetch
// ============================================================

M3_interface fetch_unit (
    .Clock(Clock),
    .resetn(resetn),

    .M3_start(fetch_start),
    .is_luma(fetch_is_luma),

    .BRAM_address(fetch_address_s),
    .BRAM_write_data(fetch_write_data_s),
    .BRAM_write_enable(fetch_BRAM_write_enable),

    .M3_done(fetch_done),

    .SRAM_address(fetch_SRAM_address),
    .SRAM_we_n(fetch_SRAM_we_n),
    .SRAM_read_data(SRAM_read_data)
);

// ============================================================
// M2_compute_T
// ============================================================

M2_compute_T compute_T_unit (
    .Clock(Clock),
    .resetn(resetn),

    .start(compute_T_start),
    .is_luma(fetch_is_luma),
    .done(compute_T_done),

    // S' BRAM, read through port B
    .SP_address(ct_sp_address),
    .SP_read_data(read_data_s[1]),

    // Coefficient BRAM
    .C_address_a(ct_address_c_a),
    .C_address_b(ct_address_c_b),

    .C_read_data_a(
        fetch_is_luma ? read_data_c16[0] : read_data_c8[0]
    ),
    .C_read_data_b(
        fetch_is_luma ? read_data_c16[1] : read_data_c8[1]
    ),

    // Shared multiplier operands
    .multiplier_a0(ct_multiplier_a0),
    .multiplier_a1(ct_multiplier_a1),
    .multiplier_b0(ct_multiplier_b0),
    .multiplier_b1(ct_multiplier_b1),

    // Shared multiplier products
    .multiplier_product0(multiplier_product0),
    .multiplier_product1(multiplier_product1),

    // T BRAM, write through both ports
    .T_address_a(ct_address_t_a),
    .T_address_b(ct_address_t_b),
    .T_write_data_a(ct_write_data_t_a),
    .T_write_data_b(ct_write_data_t_b),
    .T_write_enable(compute_T_write_enable)
);

// ============================================================
// M2_compute_S
// ============================================================

M2_compute_S compute_S_unit (
    .Clock(Clock),
    .resetn(resetn),

    .start(compute_S_start),
    .is_luma(process_is_luma),
    .done(compute_S_done),

    // T BRAM, read through both ports
    .T_address_a(cs_address_t_a),
    .T_address_b(cs_address_t_b),
    .T_read_data_a(read_data_t[0]),
    .T_read_data_b(read_data_t[1]),

    // Coefficient BRAM
    .C8_address_a(cs_address_c_a),
    .C8_address_b(cs_address_c_b),

    .C8_read_data_a(read_data_c8[0]),
    .C8_read_data_b(read_data_c8[1]),

    // Shared multiplier operands
    .multiplier_a0(cs_multiplier_a0),
    .multiplier_a1(cs_multiplier_a1),
    .multiplier_b0(cs_multiplier_b0),
    .multiplier_b1(cs_multiplier_b1),

    // Shared multiplier products
    .multiplier_product0(multiplier_product0),
    .multiplier_product1(multiplier_product1),

    // S BRAM, write through port B only
    .S_address(cs_address_s),
    .S_write_data(cs_write_data_s),
    .S_write_enable(compute_S_write_enable)
);

// ============================================================
// M2_write
// ============================================================

M2_write write_S_unit (
    .Clock(Clock),
    .resetn(resetn),

    .write_start(write_S_start),

    .component(process_component),
    .block_row(process_block_row),
    .block_col(process_block_col),

    .BRAM_address(write_address_s),
    .BRAM_read_data(read_data_s[0]),
    .BRAM_write_enable(write_S_BRAM_write_enable),

    .write_done(write_S_done),

    .SRAM_address(write_S_SRAM_address),
    .SRAM_we_n(write_S_SRAM_we_n),
    .SRAM_write_data(write_S_SRAM_data)
);

// ============================================================
// RAM S
//
// Port A:
//   Fetch writes S'.
//   Write S reads S.
//
// Port B:
//   Compute T reads S'.
//   Compute S writes S.
// ============================================================

dual_port_RAM_S RAM_S (
    .address_a(address_s[0]),
    .address_b(address_s[1]),
    .clock(Clock),
    .data_a(write_data_s[0]),
    .data_b(write_data_s[1]),
    .wren_a(write_enable_s[0]),
    .wren_b(write_enable_s[1]),
    .q_a(read_data_s[0]),
    .q_b(read_data_s[1])
);

// ============================================================
// RAM T
//
// Compute T writes both ports.
// Compute S reads both ports.
// ============================================================

dual_port_RAM_T RAM_T (
    .address_a(address_t[0]),
    .address_b(address_t[1]),
    .clock(Clock),
    .data_a(write_data_t[0]),
    .data_b(write_data_t[1]),
    .wren_a(write_enable_t[0]),
    .wren_b(write_enable_t[1]),
    .q_a(read_data_t[0]),
    .q_b(read_data_t[1])
);

// ============================================================
// RAM C8
// ============================================================

dual_port_RAM_C8 RAM_C8 (
    .address_a(address_c8[0]),
    .address_b(address_c8[1]),
    .clock(Clock),
    .data_a(write_data_c8[0]),
    .data_b(write_data_c8[1]),
    .wren_a(write_enable_c8[0]),
    .wren_b(write_enable_c8[1]),
    .q_a(read_data_c8[0]),
    .q_b(read_data_c8[1])
);

// ============================================================
// RAM C16
// ============================================================

dual_port_RAM_C16 RAM_C16 (
    .address_a(address_c16[0]),
    .address_b(address_c16[1]),
    .clock(Clock),
    .data_a(write_data_c16[0]),
    .data_b(write_data_c16[1]),
    .wren_a(write_enable_c16[0]),
    .wren_b(write_enable_c16[1]),
    .q_a(read_data_c16[0]),
    .q_b(read_data_c16[1])
);

// ============================================================
// RAM S port selection
// ============================================================

always_comb begin

    address_s[0]      = 8'd0;
    address_s[1]      = 8'd0;

    write_data_s[0]   = fetch_write_data_s;
    write_data_s[1]   = 16'd0;

    write_enable_s[0] = 1'b0;
    write_enable_s[1] = 1'b0;

    case (state)

        S_INITIAL_FETCH: begin

            // M3 asserts write-enable for each decoded coefficient.
            address_s[0]      = fetch_address_s;
            write_enable_s[0] = fetch_BRAM_write_enable;
        end

        S_INITIAL_COMPUTE_T: begin

            // Compute T reads S' through port B.
            address_s[1] = ct_sp_address;
        end

        S_COMPUTE_S_FETCH: begin

            // M3 asserts write-enable for each decoded coefficient.
            address_s[0]      = fetch_address_s;
            write_enable_s[0] = fetch_BRAM_write_enable;

            // Compute S writes S through port B.
            address_s[1]      = cs_address_s;
            write_data_s[1]   = cs_write_data_s;
            write_enable_s[1] = compute_S_write_enable;

        end

        S_COMPUTE_T_WRITE: begin

            // Write S reads S through port A while Compute T reads S' through port B.
            address_s[0]      = write_address_s;
            write_enable_s[0] = ~write_S_BRAM_write_enable;
            address_s[1]      = ct_sp_address;

        end

        S_FINAL_COMPUTE_S: begin

            // Compute S writes S through port B.
            address_s[1]      = cs_address_s;
            write_data_s[1]   = cs_write_data_s;
            write_enable_s[1] = compute_S_write_enable;

        end

        S_FINAL_WRITE: begin

            // Final Write S reads through port A.
            address_s[0]      = write_address_s;
            write_enable_s[0] = ~write_S_BRAM_write_enable;

        end

        default: begin
        end

    endcase

end

// ============================================================
// RAM T port selection
// ============================================================

always_comb begin

    address_t[0]      = 8'd0;
    address_t[1]      = 8'd0;

    write_data_t[0]   = 16'd0;
    write_data_t[1]   = 16'd0;

    write_enable_t[0] = 1'b0;
    write_enable_t[1] = 1'b0;

    case (state)

        S_INITIAL_COMPUTE_T,
        S_COMPUTE_T_WRITE: begin

            // Compute T writes both ports.
            address_t[0]      = ct_address_t_a;
            address_t[1]      = ct_address_t_b;

            write_data_t[0]   = ct_write_data_t_a;
            write_data_t[1]   = ct_write_data_t_b;

            write_enable_t[0] = compute_T_write_enable;
            write_enable_t[1] = compute_T_write_enable;

        end

        S_COMPUTE_S_FETCH,
        S_FINAL_COMPUTE_S: begin

            // Compute S reads both ports.
            address_t[0] = cs_address_t_a;
            address_t[1] = cs_address_t_b;

        end

        default: begin
        end

    endcase

end

// ============================================================
// Coefficient RAM port selection
// ============================================================

always_comb begin

    address_c8[0] = 8'd0;
    address_c8[1] = 8'd0;

    address_c16[0] = 8'd0;
    address_c16[1] = 8'd0;

    write_data_c8[0] = 16'd0;
    write_data_c8[1] = 16'd0;

    write_data_c16[0] = 16'd0;
    write_data_c16[1] = 16'd0;

    write_enable_c8[0] = 1'b0;
    write_enable_c8[1] = 1'b0;

    write_enable_c16[0] = 1'b0;
    write_enable_c16[1] = 1'b0;

    case (state)

        S_INITIAL_COMPUTE_T,
        S_COMPUTE_T_WRITE: begin

            address_c8[0]  = ct_address_c_a;
            address_c8[1]  = ct_address_c_b;

            address_c16[0] = ct_address_c_a;
            address_c16[1] = ct_address_c_b;

        end

        S_COMPUTE_S_FETCH,
        S_FINAL_COMPUTE_S: begin

            address_c8[0]  = cs_address_c_a;
            address_c8[1]  = cs_address_c_b;

            address_c16[0] = cs_address_c_a;
            address_c16[1] = cs_address_c_b;

        end

        default: begin
        end

    endcase

end

// ============================================================
// External SRAM arbitration
// ============================================================

always_comb begin

    SRAM_address = 18'd0;
    SRAM_write_data = 16'd0;
    SRAM_we_n = 1'b1;

    case (state)

        S_INITIAL_FETCH,
        S_COMPUTE_S_FETCH: begin

            SRAM_address = fetch_SRAM_address;
            SRAM_we_n = fetch_SRAM_we_n;

        end

        S_COMPUTE_T_WRITE,
        S_FINAL_WRITE: begin

            SRAM_address = write_S_SRAM_address;
            SRAM_write_data = write_S_SRAM_data;
            SRAM_we_n = write_S_SRAM_we_n;

        end

        default: begin
        end

    endcase

end

// ============================================================
// Completion tracking
// ============================================================

always_ff @(posedge Clock or negedge resetn) begin

    if (!resetn) begin

        fetch_done_seen     <= 1'b0;
        compute_T_done_seen <= 1'b0;
        compute_S_done_seen <= 1'b0;
        write_S_done_seen   <= 1'b0;

    end
    else begin

        // Clear a flag when its corresponding operation is started.
        if (fetch_start)
            fetch_done_seen <= 1'b0;
        else if (fetch_done)
            fetch_done_seen <= 1'b1;

        if (compute_T_start)
            compute_T_done_seen <= 1'b0;
        else if (compute_T_done)
            compute_T_done_seen <= 1'b1;

        if (compute_S_start)
            compute_S_done_seen <= 1'b0;
        else if (compute_S_done)
            compute_S_done_seen <= 1'b1;

        if (write_S_start)
            write_S_done_seen <= 1'b0;
        else if (write_S_done)
            write_S_done_seen <= 1'b1;

    end

end

// ============================================================
// Main FSM and block iterators
// ============================================================

always_ff @(posedge Clock or negedge resetn) begin

    if (!resetn) begin

        state <= S_IDLE;

        fetch_block_row <= 5'd0;
        fetch_block_col <= 4'd0;
        fetch_component <= 2'd0;

        process_block_row <= 5'd0;
        process_block_col <= 4'd0;
        process_component <= 2'd0;

        fetch_start     <= 1'b0;
        compute_T_start <= 1'b0;
        compute_S_start <= 1'b0;
        write_S_start   <= 1'b0;

        M2_done <= 1'b0;

    end
    else begin

        // Default: all start signals are one-cycle pulses.
        fetch_start     <= 1'b0;
        compute_T_start <= 1'b0;
        compute_S_start <= 1'b0;
        write_S_start   <= 1'b0;

        M2_done <= 1'b0;

        case (state)

            // ------------------------------------------------
            // IDLE
            // ------------------------------------------------

            S_IDLE: begin

                if (M2_start) begin

                    fetch_block_row <= 5'd0;
                    fetch_block_col <= 4'd0;
                    fetch_component <= 2'd0;

                    process_block_row <= 5'd0;
                    process_block_col <= 4'd0;
                    process_component <= 2'd0;

                    fetch_start <= 1'b1;

                    state <= S_INITIAL_FETCH;

                end

            end

            // ------------------------------------------------
            // Initial fetch of S'(Y,0,0)
            // ------------------------------------------------

            S_INITIAL_FETCH: begin

                if (!fetch_start && fetch_done) begin

                    compute_T_start <= 1'b1;

                    state <= S_INITIAL_COMPUTE_T;

                end

            end

            // ------------------------------------------------
            // Initial Compute T
            // ------------------------------------------------

            S_INITIAL_COMPUTE_T: begin

                if (!compute_T_start &&
                    (compute_T_done || compute_T_done_seen)) begin

                    // The first block is now ready for Compute S.
                    process_block_row <= fetch_block_row;
                    process_block_col <= fetch_block_col;
                    process_component <= fetch_component;

                    // Advance fetch iterator to the next block.
                    if (fetch_block_col == 4'd13) begin

                        fetch_block_col <= 4'd0;

                        if (fetch_block_row == 5'd20) begin

                            fetch_block_row <= 5'd0;

                            if (fetch_component == 2'd0)
                                fetch_component <= 2'd1;
                            else
                                fetch_component <= 2'd2;

                        end
                        else begin

                            fetch_block_row <= fetch_block_row + 1'b1;

                        end

                    end
                    else begin

                        fetch_block_col <= fetch_block_col + 1'b1;
  
                    end

                    compute_S_start <= 1'b1;
                    fetch_start     <= 1'b1;

                    state <= S_COMPUTE_S_FETCH;

                end

            end

            // ------------------------------------------------
            // Compute S for current block + Fetch next block
            // ------------------------------------------------

            S_COMPUTE_S_FETCH: begin

                if (!compute_S_start &&
                    !fetch_start &&
                    (compute_S_done || compute_S_done_seen) &&
                    (fetch_done || fetch_done_seen)) begin

                    compute_T_start <= 1'b1;
                    write_S_start   <= 1'b1;

                    state <= S_COMPUTE_T_WRITE;

                end

            end

            // ------------------------------------------------
            // Compute T for fetched block + Write previous S
            // ------------------------------------------------

            S_COMPUTE_T_WRITE: begin

                if (!compute_T_start &&
                    !write_S_start &&
                    (compute_T_done || compute_T_done_seen) &&
                    (write_S_done || write_S_done_seen)) begin

                    // The fetched block is now the processing block.
                    process_block_row <= fetch_block_row;
                    process_block_col <= fetch_block_col;
                    process_component <= fetch_component;

                    if (fetch_last_block) begin

                        // No more blocks to fetch.
                        // Compute S for the final block.
                        compute_S_start <= 1'b1;

                        state <= S_FINAL_COMPUTE_S;

                    end
                    else begin

                        // Advance fetch iterator.
                        if (fetch_block_col == 4'd13) begin

                            fetch_block_col <= 4'd0;

                            if (fetch_block_row == 5'd20) begin

                                fetch_block_row <= 5'd0;

                                if (fetch_component == 2'd0)
                                    fetch_component <= 2'd1;
                                else
                                    fetch_component <= 2'd2;

                            end
                            else begin

                                fetch_block_row <= fetch_block_row + 1'b1;

                            end

                        end
                        else begin

                            fetch_block_col <= fetch_block_col + 1'b1;

                        end

                        compute_S_start <= 1'b1;
                        fetch_start     <= 1'b1;

                        state <= S_COMPUTE_S_FETCH;

                    end

                end

            end

            // ------------------------------------------------
            // Final Compute S
            // ------------------------------------------------

            S_FINAL_COMPUTE_S: begin

                if (!compute_S_start &&
                    (compute_S_done || compute_S_done_seen)) begin

                    write_S_start <= 1'b1;

                    state <= S_FINAL_WRITE;

                end

            end

            // ------------------------------------------------
            // Final Write S
            // ------------------------------------------------

            S_FINAL_WRITE: begin

                if (!write_S_start &&
                    (write_S_done || write_S_done_seen)) begin

                    M2_done <= 1'b1;

                    state <= S_IDLE;

                end

            end

            default: begin

                state <= S_IDLE;

            end

        endcase

    end

end

endmodule