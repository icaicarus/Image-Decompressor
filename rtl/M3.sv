`timescale 1ns/100ps

`ifndef DISABLE_DEFAULT_NET
`default_nettype none
`endif

// TODO: make stuff signed 
`include "define_state.h"

module M3_interface (
    input logic Clock,
    input logic resetn,

    input logic is_luma,
    input logic [15:0] SRAM_read_data,

    input logic M3_start,

    output logic [7:0] BRAM_address,
    output logic [15:0] BRAM_write_data,
    output logic BRAM_write_enable,

    output logic M3_done,
    output logic [17:0] SRAM_address,
    output logic SRAM_we_n
);

enum logic [3:0] {
    S_IDLE,
    S_0,
    S_1,
    S_2,
    S_3,
    S_4,
    S_5,
    S_6,
    S_7,
    S_8,
    S_ZERO_RUN,
    S_INSERT_VAL,
    S_EOB,
    S_DONE_WAIT
} state;

logic [2:0] row_idx;
logic [4:0] col_idx;

logic [7:0] consumed_bits;
logic fetch_next;
logic [63:0] input_shift_reg;
logic [6:0] ptr;
logic [2:0] header;
logic [3:0] packet_bit_count;
logic [2:0] refill_valid_pipe;

logic input_buffer_initialized;
logic quant_idx;

logic [6:0] coeff_idx;                 // zig-zag position in the block (0..127 luma, 0..63 chroma)
logic [3:0] run_counter;
logic [7:0] zz_address;                // raster address of coeff_idx (row*W + col)
logic [4:0] diagonal_idx;              // row + col of coeff_idx
logic signed [8:0] payload;            // decoded value, sign-extended to 9 bits
logic signed [15:0] quantized_payload; // payload x Q(row, col)

M3_zigzag zigzag_unit (
    .is_luma(is_luma),
    .n(coeff_idx),
    .zz_address(zz_address),
    .sum_val(diagonal_idx)
);

// for testing M3 independently - where to write the data
// data is read sequentially - mic20 has 20978 bytes of data

always_comb begin // quantizer - stuff payload through here

    if (quant_idx) begin
        if (is_luma) begin
            if (diagonal_idx <= 4) begin
                // multiply by 16
                quantized_payload = payload << 4;
            end else if (diagonal_idx <= 15) begin
                // multiply by 32
                quantized_payload = payload << 5;
            end else begin
                // multiply by 64
                quantized_payload = payload << 6;
            end
        end else begin
            if (diagonal_idx <= 2) begin
                // multiply by 8
                quantized_payload = payload << 3;
            end else if (diagonal_idx <= 6) begin
                // multiply by 16
                quantized_payload = payload << 4;
            end else if (diagonal_idx <= 11) begin
                // multiply by 32
                quantized_payload = payload << 5;
            end else begin
                // multiply by 64
                quantized_payload = payload << 6;
            end
        end

    end else begin
        if (diagonal_idx <= 6 && ~is_luma) begin
            // multiply by 8
            quantized_payload = payload << 3;
        end else if (diagonal_idx <= 10) begin
            // multiply by 16
            quantized_payload = payload << 4;
        end else begin
            // multiply by 32
            quantized_payload = payload << 5;
        end
    end
end

assign fetch_next = (consumed_bits >= 5'd16) ? 1'b1 : 1'b0;
assign header = input_shift_reg[63:61];

always_comb begin
    if (header == 3'b001) begin
        packet_bit_count = 4'd6;
    end else if (header[2:1] == 3'b01) begin
        packet_bit_count = 4'd6;
    end else if (header[2]) begin
        packet_bit_count = 4'd10;
    end else begin
        packet_bit_count = 4'd3;
    end
end

always @(posedge Clock or negedge resetn) begin
    if (~resetn) begin
        M3_done <= 1'b0;
        state <= S_IDLE;

        row_idx <= 3'd0;
        col_idx <= 5'd0;

        SRAM_address <= 18'd0;
        input_shift_reg <= 64'd0;
        ptr <= 7'd63;
        consumed_bits <= 8'd0;
        refill_valid_pipe <= 3'b000;
        input_buffer_initialized <= 1'b0;
        quant_idx <= 1'b0;

        coeff_idx <= 7'd0;
        run_counter <= 4'd0;
        payload <= 9'd0;
        BRAM_address <= 8'd0;
        BRAM_write_data <= 16'd0;
        BRAM_write_enable <= 1'b0;
        SRAM_we_n <= 1'b1;
    end else begin
        BRAM_write_enable <= 1'b0; // only high for the one cycle a value is written
      
        refill_valid_pipe <= {
            refill_valid_pipe[1:0],
            (state == S_8) && fetch_next
        };
        SRAM_we_n <= 1'b1;
        case (state)
        S_IDLE: begin
            if (M3_start) begin
                if (input_buffer_initialized) begin
                    state <= S_8;
                end else begin
                    state <= S_0;
                end
            end
            M3_done <= 1'b0;
            coeff_idx <= 7'd0;
        end

        // Preload the bit buffer once; later blocks continue from the retained stream.
        S_0: begin
            // Read the quantization flag before starting the compressed stream.
            SRAM_address <= 18'd37633;   // compressed bitstream segment starts at 37632
            state <= S_1;
        end
        S_1: begin
            // Begin the data stream while the address-1 response is in flight.
            SRAM_address <= 18'd37642;
            state <= S_2;
        end
        S_2: begin
            SRAM_address <= SRAM_address + 1'd1;
            state <= S_3;
        end
        S_3: begin
            // Address 1's response arrives here; the data stream starts at address 10.
            quant_idx <= SRAM_read_data[0];
            SRAM_address <= SRAM_address + 1'd1;
            state <= S_4;
        end
        S_4: begin
            for (int i = 0; i < 16; i++) begin
                input_shift_reg[ptr-i] <= SRAM_read_data[15-i];
            end
            ptr <= ptr - 7'd16;
            SRAM_address <= SRAM_address + 1'd1;
            state <= S_5;
        end
        S_5: begin
            for (int i = 0; i < 16; i++) begin
                input_shift_reg[ptr-i] <= SRAM_read_data[15-i];
            end
            ptr <= ptr - 7'd16;

            state <= S_6;
        end
        S_6: begin
            for (int i = 0; i < 16; i++) begin
                input_shift_reg[ptr-i] <= SRAM_read_data[15-i];
            end
            ptr <= ptr - 7'd16;
            state <= S_7;
        end
        S_7: begin
            for (int i = 0; i < 16; i++) begin
                input_shift_reg[ptr-i] <= SRAM_read_data[15-i];
            end
            ptr <= ptr - 7'd16;
            input_buffer_initialized <= 1'b1;
            state <= S_8;
        end
        S_8: begin
            // the cycle

            // refill logic
            // Shift remaining bits toward index 63; append each new word below them.
            if (refill_valid_pipe[2]) begin
                input_shift_reg <= (input_shift_reg << packet_bit_count) |
                                   ({48'd0, SRAM_read_data} <<
                                    (ptr + packet_bit_count - 7'd15));
                ptr <= ptr + packet_bit_count - 7'd16;  
            end else begin
                input_shift_reg <= input_shift_reg << packet_bit_count;
                ptr <= ptr + packet_bit_count;
            end

            if (fetch_next) begin // send out request for next read
                consumed_bits <= consumed_bits + packet_bit_count - 8'd16;
                SRAM_address <= SRAM_address + 1'd1;
            end else begin
                consumed_bits <= consumed_bits + packet_bit_count;
            end

            if (header == 3'b001) begin // zero run
                // fetch leftover payload (3 bits), total bits consumed = 6
                // run length, unsigned; a payload of 000 means a run of 8 zeros
                payload <= (input_shift_reg[60:58] == 3'd0) ? 9'd8 : {6'd0, input_shift_reg[60:58]};
                run_counter <= 4'd0;
                state <= S_ZERO_RUN;
            end else if (header[2:1] == 3'b01) begin // insert small val
                // fetch leftover payload (4 bits), total bits consumed = 6
                // 4-bit two's complement -> sign-extend to 9 bits (1110 = -2)
                payload <= {{5{input_shift_reg[61]}}, input_shift_reg[61:58]};
                state <= S_INSERT_VAL;

            end else if (header[2]) begin // insert large val
                // fetch leftover payload (7 bits), total bits consumed = 10
                payload <= input_shift_reg[62:54];
                state <= S_INSERT_VAL;

            end else begin //eob
                // fetch leftover payload (0 bits), total bits consumed = 3
                // no payload, spam zeroes
                state <= S_EOB;
            end


        end

        S_ZERO_RUN: begin
            if (run_counter < payload[3:0]) begin
                BRAM_write_data <= 16'd0;
                BRAM_address <= zz_address;
                BRAM_write_enable <= 1'b1;
                run_counter <= run_counter + 1'd1;

                if (coeff_idx == (is_luma ? 7'd127 : 7'd63)) begin
                    coeff_idx <= 7'd0;
                    state <= S_DONE_WAIT;
                end else begin
                    coeff_idx <= coeff_idx + 1'd1;
                end
            end else begin
                state <= S_8;
            end
        end

        S_INSERT_VAL: begin

            // write to the position of the current zig-zag index
            BRAM_address <= zz_address;
            BRAM_write_data <= quantized_payload;
            BRAM_write_enable <= 1'b1;

            if (coeff_idx == (is_luma ? 7'd127 : 7'd63)) begin
                // EOB follows, block is done
                coeff_idx <= 7'd0;
                state <= S_DONE_WAIT;
            end else begin
                coeff_idx <= coeff_idx + 1'd1;
                state <= S_8; // decode the next packet
            end
        end

        S_EOB: begin
            BRAM_write_data <= 16'd0;
            BRAM_address <= zz_address;
            BRAM_write_enable <= 1'b1;

            if (coeff_idx == (is_luma ? 7'd127 : 7'd63)) begin
                coeff_idx <= 7'd0;
                state <= S_DONE_WAIT;
            end else begin
                coeff_idx <= coeff_idx + 1'd1;
            end
        end

        S_DONE_WAIT: begin
            if (refill_valid_pipe == 3'b000) begin
                M3_done <= 1'b1;
                state <= S_IDLE;
            end
        end

        default: state <= S_IDLE;
        endcase

        if ((state != S_8) && refill_valid_pipe[2]) begin // capture final read (if issued)
            input_shift_reg <= input_shift_reg |
                               ({48'd0, SRAM_read_data} << (ptr - 7'd15));
            ptr <= ptr - 7'd16;
        end
    end
end

endmodule

