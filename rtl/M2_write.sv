
`timescale 1ns/100ps

`ifndef DISABLE_DEFAULT_NET
`default_nettype none
`endif

`include "define_state.h"

module M2_write (
    input logic Clock,
    input logic resetn,
    input logic write_start,

    input logic [1:0] component,

    input logic [4:0] block_row,  // 0-20
    input logic [3:0] block_col,  // 0-13
    input logic [15:0] BRAM_read_data,

    output logic [7:0] BRAM_address,
    output logic BRAM_write_enable,
    
    output logic write_done,
    output logic SRAM_we_n,
    output logic [15:0] SRAM_write_data,
    output logic [17:0] SRAM_address
);

logic [17:0] address_offset;
logic [17:0] address;
logic [17:0] col_address;
logic [17:0] row_address;
logic [17:0] row_offset;
logic [2:0] col_max;
logic [2:0] row_idx;
logic [3:0] col_idx;

enum logic [2:0] {
    S_IDLE,
    S_0,
    S_1,
    S_2
} state;

/*
num cols = 56
01      23      45      ----    110111
112113  114115  116117  ----    222223
----

num cols = 112
0       1       2       ----    111
112     113     114     ----    223
----
*/

// write instead of read
// 2 per location, cut in half
always_comb begin
    if (component == 2'd0) begin
        address_offset = 18'd0;
        col_address = {block_col, 3'd0} + col_idx;
        col_max = 3'd7;
        row_offset = {2'b00, row_address[7:0], 6'd0} +
                     {3'b000, row_address[7:0], 5'd0} +
                     {4'b0000, row_address[7:0], 4'd0};
    end else begin
        if (component == 2'd1)
            address_offset = 18'd18816;
        else
            address_offset = 18'd28224;
        col_address = {block_col, 2'd0} + col_idx;
        col_max = 3'd3;
        row_offset = {4'b000, row_address[7:0], 5'd0} +
                     {5'b0000, row_address[7:0], 4'd0} +
                     {6'b00000, row_address[7:0], 3'd0};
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
        SRAM_write_data <= 16'd0;
        BRAM_write_enable <= 1'd1;
        SRAM_we_n <= 1'b1;

        write_done <= 1'b0;

    end else begin
        SRAM_we_n <= 1'b1;
        write_done <= 1'b0;

        case (state)

            S_IDLE: begin
                BRAM_write_enable <= 1'd1;
                if (write_start) begin
                    row_idx <= 3'd0;
                    col_idx <= 5'd0;
                    BRAM_address <= 8'd128;
                    state <= S_0;
                end
            end
            S_0: begin
                BRAM_address <= BRAM_address + 1'd1;
                state <= S_1;
            end
            S_1: begin
                BRAM_address <= BRAM_address + 1'd1;
                SRAM_we_n <= 1'b0;
                SRAM_write_data <= BRAM_read_data;
                SRAM_address <= address;
                col_idx <= col_idx + 1'd1;
  
                if ((col_idx >= col_max) && (row_idx >= 3'd7)) begin
                    state <= S_2;
                end else if (col_idx >= col_max) begin
                    col_idx <= 5'd0;
                    row_idx <= row_idx + 1'd1;
                end
            end
            S_2: begin
                write_done <= 1'b1;
                state <= S_IDLE;
            end
        default: state <= S_IDLE;
        endcase
    end
end


endmodule