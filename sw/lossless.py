#
# Comp Eng 3DQ5 - Digital Systems Design - Fall 2026
# Department of Electrical and Computer Engineering
# McMaster University, Ontario, Canada
#
# This file is part of the copyrighted software model distribution for the
# course project on the hardware implementation of the .mic20 decompressor.
#

import numpy as np

class LosslessCoder:

	LUMA_ZZ_SEQUENCE = np.array([
		0, 16, 1, 2, 17, 32, 48, 33, 18, 3, 4, 19, 34, 49, 64, 80,
		65, 50, 35, 20, 5, 6, 21, 36, 51, 66, 81, 96, 112, 97, 82, 67,
		52, 37, 22, 7, 8, 23, 38, 53, 68, 83, 98, 113, 114, 99, 84, 69,
		54, 39, 24, 9, 10, 25, 40, 55, 70, 85, 100, 115, 116, 101, 86, 71,
		56, 41, 26, 11, 12, 27, 42, 57, 72, 87, 102, 117, 118, 103, 88, 73,
		58, 43, 28, 13, 14, 29, 44, 59, 74, 89, 104, 119, 120, 105, 90, 75,
		60, 45, 30, 15, 31, 46, 61, 76, 91, 106, 121, 122, 107, 92, 77, 62,
		47, 63, 78, 93, 108, 123, 124, 109, 94, 79, 95, 110, 125, 126, 111, 127
	], dtype=np.uint8)

	CHROMA_ZZ_SEQUENCE = np.array([
		0, 1, 8, 16, 9, 2, 3, 10, 17, 24, 32, 25, 18, 11, 4, 5,
		12, 19, 26, 33, 40, 48, 41, 34, 27, 20, 13, 6, 7, 14, 21, 28,
		35, 42, 49, 56, 57, 50, 43, 36, 29, 22, 15, 23, 30, 37, 44, 51,
		58, 59, 52, 45, 38, 31, 39, 46, 53, 60, 61, 54, 47, 55, 62, 63
	], dtype=np.uint8)

	def __init__(self, quant_index=0):
		self.buffer = np.int64(0)
		self.pointer = 0
		self.stream = bytearray()
		self.byte_pos = 0
		self.quant_index = quant_index

	def _write_bits(self, bits, length):
		self.buffer = (self.buffer << length) | bits
		self.pointer += length
		while self.pointer >= 8:
			self.stream.append((self.buffer >> (self.pointer - 8)) & 0xFF)
			self.pointer -= 8
			self.byte_pos += 1

	def _flush(self):
		if self.byte_pos % 2:
			self._write_bits(0, 8 - self.pointer)
		elif self.pointer > 0:
			self._write_bits(0, 16 - self.pointer)

	def _zz_traverse(self, block):
		flat = np.empty(self.block_height * self.block_width, dtype=np.int16)
		rows, cols = divmod(self.ZZ_SEQUENCE, self.block_width)
		flat[:] = block[rows, cols]

		return flat

	def _encode_block(self, flat):
		i = 0
		while i < self.block_height * self.block_width:
			j = 0
			while i + j < self.block_height * self.block_width and flat[i + j] == 0:
				j += 1
			if i + j < self.block_height * self.block_width:
				if j > 0:
					run = j
					while run >= 8:
						self._write_bits(8, 6)
						run -= 8
					if run > 0:
						self._write_bits(8 | run, 6)
				val = flat[i + j]
				if -8 <= val < 8:
					self._write_bits(16 | (val & 15), 6)
				else:
					self._write_bits(512 | (val & 511), 10)
			else:
				self._write_bits(0, 3)
			i += j + 1

	def encode_to_file(self, y_blocks, u_blocks, v_blocks, filename):
		bit_offset = [0] * 3
		segment_offsets = [0] * 3
		header_prefix = [(2026 >> 8) & 0xFF, 2026 & 0xFF, 20 & 0x3F, self.quant_index,
					(168 >> 8) & 0xFF, 168 & 0xFF, (224 >> 8) & 0xFF, 224 & 0xFF]
		self.stream = bytearray(bytearray(header_prefix) + bytearray(12))
		for c, blocks in enumerate([y_blocks, u_blocks, v_blocks]):
			self.block_height = 8 if c > 0 else 8
			self.block_width = 8 if c > 0 else 16
			self.ZZ_SEQUENCE = LosslessCoder.CHROMA_ZZ_SEQUENCE if c > 0 else LosslessCoder.LUMA_ZZ_SEQUENCE
			segment_offsets[c], bit_offset[c] = len(self.stream), self.pointer
			for block in blocks:
				self._encode_block(self._zz_traverse(block))
		self._flush()
		for c in range(3):
			offset, boffset = segment_offsets[c], bit_offset[c]
			self.stream[8 + 4 * c + 0] = (offset >> 16) & 0xFF
			self.stream[8 + 4 * c + 1] = (offset >> 8) & 0xFF
			self.stream[8 + 4 * c + 2] = offset & 0xFF
			self.stream[8 + 4 * c + 3] = boffset & 0xFF
		with open(filename, "wb") as f:
			f.write(self.stream)
		print(f"Lossless bitstream written to {filename}")

	def _read_bits(self, compressed_data, length):
		if length <= 0:
			return 0

		while self.pointer >= 16:
			if self.byte_pos + 1 < len(compressed_data):
				read_val = ((compressed_data[self.byte_pos] << 8) | compressed_data[self.byte_pos + 1]) & 0xFFFF
			else:
				read_val = 0
			self.buffer |= read_val << (self.pointer - 16)
			self.pointer -= 16
			self.byte_pos += 2
		bits = (self.buffer >> (32 - length)) & ((1 << length) - 1)
		self.buffer = (self.buffer << length) & 0xFFFFFFFF
		self.pointer += length

		return bits

	def decode_from_stream(self, compressed_data, header_data):
		yo, yb, uo, ub, vo, vb = header_data['y_offset'], header_data['y_bit'], header_data['u_offset'], header_data['u_bit'], header_data['v_offset'], header_data['v_bit']
		luma_blocks_per_row, luma_blocks_per_column = 21, 14
		chroma_blocks_per_row, chroma_blocks_per_column = 21, 14
		self.byte_pos, self.pointer, self.buffer = 0, 32, 0
		block_bits = 0
		decoded_planes = []
		seg_offsets, seg_bits = [0] * 3, [0] * 3
		for c, blocks_per_column in enumerate([luma_blocks_per_column, chroma_blocks_per_column, chroma_blocks_per_column]):
			seg_offsets[c], seg_bits[c] = yo + block_bits // 8, block_bits % 8		# there are 8 bits per byte
			self.block_height = 8 if c > 0 else 8
			self.block_width = 8 if c > 0 else 16
			self.ZZ_SEQUENCE = LosslessCoder.CHROMA_ZZ_SEQUENCE if c > 0 else LosslessCoder.LUMA_ZZ_SEQUENCE
			blocks_per_row = chroma_blocks_per_row if c > 0 else luma_blocks_per_row
			blocks = []
			for _ in range(blocks_per_row * blocks_per_column):
				block = np.zeros((self.block_height, self.block_width), dtype=np.int16)
				k = 0
				while k < self.block_height * self.block_width:
					block_bits += 3
					code = self._read_bits(compressed_data, 3)
					if code == 1:
						block_bits += 3
						run = self._read_bits(compressed_data, 3)
						end_of_run = k + (run if run else 8)
						for i in range(k, end_of_run):
							block[divmod(self.ZZ_SEQUENCE[i], self.block_width)] = 0
						k = end_of_run
					elif code >> 2 == 1:
						block_bits += 7
						code_val = ((code & 3) << 7) + self._read_bits(compressed_data, 7)
						code_val -= 512 if code_val >= 256 else 0
						block[divmod(self.ZZ_SEQUENCE[k], self.block_width)] = code_val
						k += 1
					elif code >> 1 == 1:
						block_bits += 3
						code_val = ((code & 1) << 3) + self._read_bits(compressed_data, 3)
						code_val -= 16 if code_val >= 8 else 0
						block[divmod(self.ZZ_SEQUENCE[k], self.block_width)] = code_val
						k += 1
					elif code == 0:
						end_of_run = self.block_height * self.block_width
						for i in range(k, end_of_run):
							block[divmod(self.ZZ_SEQUENCE[i], self.block_width)] = 0
						k = end_of_run
					else:
						raise ValueError("Unrecognized code in bitstream")
				blocks.append(block)
			decoded_planes.append(blocks)

		if (yo, yb) != (seg_offsets[0], seg_bits[0]):
			print(f"Y offset mismatch: header=({yo},{yb}) vs stream=({seg_offsets[0]},{seg_bits[0]})")
		if (uo, ub) != (seg_offsets[1], seg_bits[1]):
			print(f"U offset mismatch: header=({uo},{ub}) vs stream=({seg_offsets[1]},{seg_bits[1]})")
		if (vo, vb) != (seg_offsets[2], seg_bits[2]):
			print(f"V offset mismatch: header=({vo},{vb}) vs stream=({seg_offsets[2]},{seg_bits[2]})")

		return decoded_planes
