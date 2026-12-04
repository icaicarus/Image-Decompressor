# activate waveform simulation

view wave

# format signal names in waveform

configure wave -signalnamewidth 1
configure wave -timeline 0
configure wave -timelineunits us

# add signals to waveform

add wave -divider -height 20 {Top-level signals}
add wave -bin UUT/CLOCK_50_I
add wave -bin UUT/resetn
add wave UUT/top_state
add wave -uns UUT/UART_timer

add wave -divider -height 10 {SRAM signals}
add wave -uns UUT/SRAM_address
add wave -hex UUT/SRAM_write_data
add wave -bin UUT/SRAM_we_n
add wave -hex UUT/SRAM_read_data

add wave -divider -height 10 {VGA signals}
add wave -bin UUT/VGA_unit/VGA_HSYNC_O
add wave -bin UUT/VGA_unit/VGA_VSYNC_O
add wave -uns UUT/VGA_unit/pixel_X_pos
add wave -uns UUT/VGA_unit/pixel_Y_pos
add wave -hex UUT/VGA_unit/VGA_red
add wave -hex UUT/VGA_unit/VGA_green
add wave -hex UUT/VGA_unit/VGA_blue

add wave -divider -height 10 {M2 states}
add wave UUT/M2_unit/state

add wave -divider -height 10 {Fetch S signals}
add wave -hex UUT/M2_unit/fetch_unit/BRAM_address
add wave -hex UUT/M2_unit/fetch_unit/BRAM_write_data
add wave -hex UUT/M2_unit/fetch_unit/input_shift_reg

add wave -divider -height 10 {Write S signals}
add wave -hex UUT/M2_unit/write_S_unit/BRAM_address
add wave -hex UUT/M2_unit/write_S_unit/BRAM_read_data

add wave -hex /TB/UUT/M2_unit/RAM_S/altsyncram_component/m_default/altsyncram_inst/mem_data

add wave -divider -height 10 {Compute T signals}

add wave -hex /TB/UUT/M2_unit/RAM_T/altsyncram_component/m_default/altsyncram_inst/mem_data
