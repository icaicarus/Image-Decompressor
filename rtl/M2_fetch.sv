
`timescale 1ns/100ps

`ifndef DISABLE_DEFAULT_NET
`default_nettype none
`endif

`include "define_state.h"

module M2_fetch (
    input logic Clock,
    input logic resetn,
    input logic fetch_start,

    input logic [1:0] component,
    input logic [15:0] SRAM_read_data,

    input logic [4:0] block_row,  // 0-20
    input logic [3:0] block_col,  // 0-13

    output logic [7:0] BRAM_address,
    output logic [15:0] BRAM_write_data,
    output logic BRAM_write_enable,

    output logic fetch_done,
    output logic [17:0] SRAM_address
);

logic [17:0] address_offset;
logic [17:0] address;
logic [17:0] col_address;
logic [17:0] row_address;
logic [17:0] row_offset;
logic [4:0] col_max;
logic [2:0] row_idx;
logic [4:0] col_idx;

enum logic [3:0] {          // 4 bits: 9 states now
    S_IDLE,
    S_0,
    S_1,
    S_2,
    S_3,
    S_4,
    S_5,
    S_6,
    S_7
} state;

always_comb begin
    if (component == 2'd0) begin
        address_offset = 18'd37632;
        col_address = {block_col, 4'd0} + col_idx;
        col_max = 5'd15;
        row_offset = {2'b00, row_address[7:0], 7'd0} +
                     {3'b000, row_address[7:0], 6'd0} +
                     {4'b0000, row_address[7:0], 5'd0};
    end else begin
        if (component == 2'd1)
            address_offset = 18'd75264;
        else
            address_offset = 18'd94080;
        col_address = {block_col, 3'd0} + col_idx;
        col_max = 5'd7;
        row_offset = {3'b000, row_address[7:0], 6'd0} +
                     {4'b0000, row_address[7:0], 5'd0} +
                     {5'b00000, row_address[7:0], 4'd0};
    end
end


assign row_address = {block_row, 3'd0} + row_idx;

assign address = address_offset + row_offset + col_address;
always_ff @(posedge Clock or negedge resetn) begin
    if (!resetn) begin

        state <= S_IDLE;

        row_idx <= 3'd0;
        col_idx <= 5'd0;

        SRAM_address <= 18'd0;

        BRAM_address <= 8'd0;
        BRAM_write_data <= 16'd0;
        BRAM_write_enable <= 1'd1;

        fetch_done <= 1'b0;

    end else begin

        BRAM_write_enable <= (state == S_IDLE) ? 1'b1 : 1'b0;

        case (state)

            S_IDLE: begin
                fetch_done <= 1'b0;
                BRAM_write_enable <= 1'b1;
                if (fetch_start) begin
                    row_idx <= 3'd0;
                    col_idx <= 5'd0;
                    BRAM_address <= 8'd0;
                    state <= S_0;
                    BRAM_write_enable <= 1'b0;
                end
            end
            S_0: begin
                SRAM_address <= address;        // read column 0
                col_idx <= col_idx + 1'd1;      // so S_1 reads column 1 (it used to read column 0 again)
                state <= S_1;
            end
            S_1: begin
                SRAM_address <= address;
                col_idx <= col_idx + 1'd1;
                state <= S_2;
            end
            S_2: begin
                SRAM_address <= address;
                col_idx <= col_idx + 1'd1;
                state <= S_3;
            end
            S_3: begin
                SRAM_address <= address;
                col_idx <= col_idx + 1'd1;
            // first read data arrives in this phase
                BRAM_write_data <= SRAM_read_data;
                state <= S_4;
            end
            S_4: begin
                SRAM_address <= address;
                col_idx <= col_idx + 1'd1;

                BRAM_write_data <= SRAM_read_data;
                BRAM_address <= BRAM_address + 1'd1;

                if ((col_idx >= col_max) && (row_idx >= 3'd7)) begin

                    state <= S_5;
                end else if (col_idx >= col_max) begin
                    col_idx <= 5'd0;
                    row_idx <= row_idx + 1'd1;
                end
            end
            S_5: begin
                BRAM_write_data <= SRAM_read_data;
                BRAM_address <= BRAM_address + 1'd1;
                state <= S_6;
            end
            S_6: begin
                BRAM_write_data <= SRAM_read_data;
                BRAM_address <= BRAM_address + 1'd1;
                state <= S_7;
            end
            S_7: begin
                // data for the LAST address (row 7, last column) arrives 3 states after S_4 sent it
                BRAM_write_data <= SRAM_read_data;
                BRAM_address <= BRAM_address + 1'd1;
                fetch_done <= 1'b1;
                state <= S_IDLE;
            end
        default: state <= S_IDLE;
        endcase
    end
end


endmodule