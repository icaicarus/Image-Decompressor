`timescale 1ns/100ps

`ifndef DISABLE_DEFAULT_NET
`default_nettype none
`endif

// TODO: move M1 state definition in here
`include "define_state.h"

module M1_interface (
    input logic    Clock,
    input logic    resetn,
    input logic    M1_start,
    input logic    [15:0] SRAM_read_data,
    output logic   [15:0] SRAM_write_data,
    output logic   M1_done,
    output logic   SRAM_we_n,
    output logic   [17:0] SRAM_address
);

enum logic [4:0] {
    S_IDLE,
    S_LI0, S_LI1, S_LI2, S_LI3, S_LI4, S_LI5, S_LI6, S_LI7, S_LI8,
    S_CC0, S_CC1, S_CC2, S_CC3, S_CC4, S_CC5, S_CC6,
    S_FINISH
} state;

parameter U_OFFSET = 18'd18816;
parameter V_OFFSET = 18'd28224;
parameter RGB_OFFSET = 18'd205696;
logic [17:0] chroma_row_offset;
logic [17:0] luma_row_offset;
logic [6:0] chroma_counter;
logic [7:0] luma_counter;
logic [15:0] data_counter;          // Global RGB output-word counter
logic [6:0] pixel_pair_counter;     // 0-111 within each image row
logic [7:0] row_counter;            // 0-167 image row index
logic loading_even;
logic [7:0] v_shift_register [7:0];
logic [7:0] u_shift_register [7:0];
logic [15:0] v_data;
logic [15:0] u_data;
logic [15:0] y_data;
logic signed [31:0] f11, f12, f21, f22, f31, f32;
logic signed [31:0] p1, p2, p3;
logic signed [31:0] y_odd;
logic signed [31:0] y_even;

logic signed [31:0] v_p_acc;
logic signed [31:0] u_p_acc;
logic signed [31:0] u_p_clipped;
logic signed [31:0] v_p_clipped;

logic [31:0] R_acc_even;
logic [31:0] G_acc_even;
logic [31:0] B_acc_even;

logic [31:0] R_acc_odd;
logic [31:0] G_acc_odd;
logic [31:0] B_acc_odd;

logic [7:0] R_even;
logic [7:0] G_even;
logic [7:0] B_even;

logic [7:0] R_odd;
logic [7:0] G_odd;
logic [7:0] B_odd;

logic signed [31:0] coeffs_us [0:3];    // [0:3] so '{...} fills index 0 first
logic signed [31:0] coeffs_rgb [0:3];

assign coeffs_us = '{-32'sd6, -32'sd21, 32'sd59, 32'sd224};
assign coeffs_rgb = '{32'sd12083, -32'sd1352, -32'sd4678, 32'sd15409};

always @(posedge Clock or negedge resetn) begin
    if (~resetn) begin
        chroma_counter <= 7'd0;
        luma_counter <= 8'd0;
        data_counter <= 16'd0;
        loading_even <= 1'b0;
        v_p_acc <= 32'd0;
        u_p_acc <= 32'd0;
        R_acc_even <= 32'd0;
        G_acc_even <= 32'd0;
        B_acc_even <= 32'd0;
        R_acc_odd <= 32'd0;
        G_acc_odd <= 32'd0;
        B_acc_odd <= 32'd0;
        y_data <= 16'd0;
        v_data <= 16'd0;
        u_data <= 16'd0;
        for (int i = 0; i < 8; i++) begin
            v_shift_register[i] <= 8'd0;
            u_shift_register[i] <= 8'd0;
        end
        f11 <= 32'sd0;
        f12 <= 32'sd0;
        f21 <= 32'sd0;
        f22 <= 32'sd0;
        f31 <= 32'sd0;
        f32 <= 32'sd0;
        SRAM_we_n <= 1'b1;
        SRAM_address <= 18'd0;
        M1_done <= 1'b0;
        SRAM_write_data <= 16'd0;
        state <= S_IDLE;
        chroma_row_offset <= 18'd0;
        luma_row_offset <= 18'd0;
        pixel_pair_counter <= 7'd0;
        row_counter <= 8'd0;

    end else begin
        SRAM_we_n <= 1'b1;
        case (state)
        S_IDLE: begin
            if (M1_start) begin
                chroma_counter <= 7'd0;
                luma_counter <= 8'd0;
                data_counter <= 16'd0;
                pixel_pair_counter <= 7'd0;
                row_counter <= 8'd0;
                chroma_row_offset <= 18'd0;
                luma_row_offset <= 18'd0;
                loading_even <= 1'b0;
                state <= S_LI0;
            end
            M1_done <= 1'b0;
        end
        S_LI0: begin
            SRAM_address <= V_OFFSET + chroma_row_offset + chroma_counter;
            state <= S_LI1;
        end
        S_LI1: begin
            SRAM_address <= V_OFFSET + chroma_row_offset + chroma_counter + 18'd1;
            state <= S_LI2;
        end
        S_LI2: begin
            SRAM_address <= V_OFFSET + chroma_row_offset + chroma_counter + 18'd2;
            state <= S_LI3;
        end
        S_LI3: begin
            SRAM_address <= U_OFFSET + chroma_row_offset + chroma_counter;

            for (int i = 0; i < 4; i++) v_shift_register[i] <= SRAM_read_data[15:8];
            v_shift_register[4] <= SRAM_read_data[7:0];
            v_data <= SRAM_read_data;

            state <= S_LI4;
        end
        S_LI4: begin
            SRAM_address <= U_OFFSET + chroma_row_offset + chroma_counter + 18'd1;

            v_shift_register[5] <= SRAM_read_data[15:8];
            v_shift_register[6] <= SRAM_read_data[7:0];
            v_data <= SRAM_read_data;

            state <= S_LI5;
        end
        S_LI5: begin
            SRAM_address <= U_OFFSET + chroma_row_offset + chroma_counter + 18'd2;

            v_shift_register[7] <= SRAM_read_data[15:8];
            v_data <= SRAM_read_data;

            state <= S_LI6;
        end
        S_LI6: begin
            SRAM_address <= U_OFFSET + chroma_row_offset + chroma_counter + 18'd2;
            for (int i = 0; i < 4; i++) u_shift_register[i] <= SRAM_read_data[15:8];
            u_shift_register[4] <= SRAM_read_data[7:0];
            u_data <= SRAM_read_data;

            state <= S_LI7;
        end
        S_LI7: begin
            u_shift_register[5] <= SRAM_read_data[15:8];
            u_shift_register[6] <= SRAM_read_data[7:0];
            u_data <= SRAM_read_data;

            state <= S_LI8;
        end
        S_LI8: begin
            u_shift_register[7] <= SRAM_read_data[15:8];
            u_data <= SRAM_read_data;
            chroma_counter <= 7'd2;
            state <= S_CC0;
        end
        S_CC0: begin
            B_acc_odd <= B_acc_odd + y_odd + p2;

            if (pixel_pair_counter == 7'd112) begin
                state <= S_FINISH;
            end else begin
                SRAM_address <= luma_row_offset + luma_counter;
                SRAM_we_n <= 1'b1;
                luma_counter <= luma_counter + 1'b1;

                v_p_acc <= 32'd0;
                u_p_acc <= 32'd0;

                f11 <= $signed({24'b0, v_shift_register[0]} + {24'b0, v_shift_register[7]});
                f12 <= coeffs_us[0]; // v'

                f21 <= $signed({24'b0, v_shift_register[1]} + {24'b0, v_shift_register[6]});
                f22 <= coeffs_us[1]; // v'

                f31 <= $signed({24'b0, u_shift_register[0]} + {24'b0, u_shift_register[7]});
                f32 <= coeffs_us[0]; // u'
                state <= S_CC1;
            end
        end
        S_CC1: begin
            if (pixel_pair_counter != 1'b0) begin
                SRAM_address <= RGB_OFFSET + data_counter;
                data_counter <= data_counter + 1'b1;
                SRAM_we_n <= 1'b0;
                SRAM_write_data <= {G_odd, B_odd};
            end
            
            v_p_acc <= v_p_acc + p1 + p2; // TODO: move accumulators to separate always_comb blocks
            u_p_acc <= u_p_acc + p3;

            f11 <= $signed({24'b0, v_shift_register[2]} + {24'b0, v_shift_register[5]});
            f12 <= coeffs_us[2]; // v'

            f21 <= $signed({24'b0, v_shift_register[3]} + {24'b0, v_shift_register[4]});
            f22 <= coeffs_us[3]; // v'

            f31 <= $signed({24'b0, u_shift_register[1]} + {24'b0, u_shift_register[6]});
            f32 <= coeffs_us[1]; // u'

            state <= S_CC2;

        end
        S_CC2: begin
            SRAM_address <= V_OFFSET + chroma_row_offset + chroma_counter;
            SRAM_we_n <= 1'b1;

            v_p_acc <= (v_p_acc + p1 + p2) >>> 9; // v' is ready
            u_p_acc <= u_p_acc + p3;
            R_acc_even <= 1'd0;
            G_acc_even <= 1'd0;
            B_acc_even <= 1'd0;

            f11 <= $signed({24'b0, u_shift_register[2]} + {24'b0, u_shift_register[5]});
            f12 <= coeffs_us[2]; // u'

            f21 <= $signed({24'b0, u_shift_register[3]} + {24'b0, u_shift_register[4]});
            f22 <= coeffs_us[3]; // u'

            f31 <= $signed({24'b0, v_shift_register[3]} - 32'd128);
            f32 <= coeffs_rgb[2]; // G even

            state <= S_CC3;

        end
        S_CC3: begin
            SRAM_address <= U_OFFSET + chroma_row_offset + chroma_counter;
            SRAM_we_n <= 1'b1;

            y_data <= SRAM_read_data;

            u_p_acc <= (u_p_acc + p1 + p2) >>> 9; // u' ready
            G_acc_even <= G_acc_even + p3;

            f11 <= $signed({24'b0, v_shift_register[3]} - 32'd128);
            f12 <= coeffs_rgb[0]; // R even

            f21 <= $signed({24'b0, u_shift_register[3]} - 32'd128);
            f22 <= coeffs_rgb[3]; // B even

            f31 <= $signed({24'b0, u_shift_register[3]} - 32'd128);
            f32 <= coeffs_rgb[1]; // G even

            state <= S_CC4;

        end
        S_CC4: begin
            // all RGB even ready
            G_acc_even <= G_acc_even + y_even + p3;
            R_acc_even <= R_acc_even + y_even + p1;
            B_acc_even <= B_acc_even + y_even + p2;

            R_acc_odd <= 32'd0;
            G_acc_odd <= 32'd0;
            B_acc_odd <= 32'd0;

            f11 <= v_p_clipped - 32'sd128;
            f12 <= coeffs_rgb[0]; // R odd

            f21 <= v_p_clipped - 32'sd128;
            f22 <= coeffs_rgb[2]; // G odd

            f31 <= u_p_clipped - 32'sd128;
            f32 <= coeffs_rgb[1]; // G odd

            state <= S_CC5;

        end
        S_CC5: begin
            SRAM_address <= RGB_OFFSET + data_counter;
            data_counter <= data_counter + 1'b1;
            SRAM_we_n <= 1'b0;
            SRAM_write_data <= {R_even, G_even};

            if (chroma_counter > 18'd55) begin
                v_shift_register[7] <= v_data[7:0];
            end else if (loading_even) begin
                v_data <= SRAM_read_data;
                v_shift_register[7] <= SRAM_read_data[15:8];
            end else begin
                v_shift_register[7] <= v_data[7:0];
            end

            for (int i = 0; i < 7; i++) v_shift_register[i] <= v_shift_register[i+1];

            R_acc_odd <= R_acc_odd + y_odd + p1;
            G_acc_odd <= G_acc_odd + y_odd + p2 + p3;
           
            state <= S_CC6;
        end
        S_CC6: begin
            SRAM_address <= RGB_OFFSET + data_counter;
            data_counter <= data_counter + 1'b1;
            SRAM_we_n <= 1'b0;
            SRAM_write_data <= {B_even, R_odd};

            if (chroma_counter > 18'd55) begin
                u_shift_register[7] <= u_data[7:0];
            end else if (loading_even) begin
                u_data <= SRAM_read_data;
                u_shift_register[7] <= SRAM_read_data[15:8];
            end else begin
                u_shift_register[7] <= u_data[7:0];
                chroma_counter <= chroma_counter + 1'b1;
            end

            loading_even <= ~loading_even;

            for (int i = 0; i < 7; i++) u_shift_register[i] <= u_shift_register[i+1];

            f21 <= u_p_clipped - 32'sd128;
            f22 <= coeffs_rgb[3]; // B odd

            pixel_pair_counter <= pixel_pair_counter + 1'b1;

            state <= S_CC0;
        end
        S_FINISH: begin
            SRAM_address <= RGB_OFFSET + data_counter;
            data_counter <= data_counter + 1'b1;
            SRAM_we_n <= 1'b0;
            SRAM_write_data <= {G_odd, B_odd}; // final write in the row

            pixel_pair_counter <= 7'd0;
            chroma_counter <= 7'd0;
            luma_counter <= 8'd0;
            v_p_acc <= 32'd0;
            u_p_acc <= 32'd0;
            R_acc_even <= 32'd0;
            G_acc_even <= 32'd0;
            B_acc_even <= 32'd0;
            R_acc_odd <= 32'd0;
            G_acc_odd <= 32'd0;
            B_acc_odd <= 32'd0;
            for (int i = 0; i < 8; i++) begin
                v_shift_register[i] <= 8'd0;
                u_shift_register[i] <= 8'd0;
            end
            loading_even <= 1'b0;
            if (row_counter == 8'd167) begin
                state <= S_IDLE;
                M1_done <= 1'b1;
            end else begin
                row_counter <= row_counter + 1'b1;
                luma_row_offset <= luma_row_offset + 18'd112;
                chroma_row_offset <= chroma_row_offset + 18'd56;
                state <= S_LI0;
            end
        end
        default: state <= S_IDLE;
        endcase
    end
end

always_comb begin
    p1 = f11 * f12;
end

always_comb begin
    p2 = f21 * f22;
end

always_comb begin
    p3 = f31 * f32;
end

assign u_p_clipped = (u_p_acc < 32'sd0) ? 32'sd0 : (u_p_acc > 32'sd255) ? 32'sd255 : u_p_acc;
assign v_p_clipped = (v_p_acc < 32'sd0) ? 32'sd0 : (v_p_acc > 32'sd255) ? 32'sd255 : v_p_acc;

assign R_even = R_acc_even[31] ? 8'd0 : |R_acc_even[30:21] ? 8'd255 : R_acc_even[20:13];
assign G_even = G_acc_even[31] ? 8'd0 : |G_acc_even[30:21] ? 8'd255 : G_acc_even[20:13];
assign B_even = B_acc_even[31] ? 8'd0 : |B_acc_even[30:21] ? 8'd255 : B_acc_even[20:13];

assign R_odd = R_acc_odd[31] ? 8'd0 : |R_acc_odd[30:21] ? 8'd255 : R_acc_odd[20:13];
assign G_odd = G_acc_odd[31] ? 8'd0 : |G_acc_odd[30:21] ? 8'd255 : G_acc_odd[20:13];
assign B_odd = B_acc_odd[31] ? 8'd0 : |B_acc_odd[30:21] ? 8'd255 : B_acc_odd[20:13];

assign y_odd = $signed({11'd0, y_data[7:0], 13'd0}) + 32'sd4096;
assign y_even = $signed({11'd0, y_data[15:8], 13'd0}) + 32'sd4096;



endmodule

