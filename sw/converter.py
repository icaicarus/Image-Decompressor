#
# Comp Eng 3DQ5 - Digital Systems Design - Fall 2026
# Department of Electrical and Computer Engineering
# McMaster University, Ontario, Canada
#
# This file is part of the copyrighted software model distribution for the
# course project on the hardware implementation of the .mic20 decompressor.
#

import numpy as np

class RGB_YUV_Converter:
	def rgb_to_yuv(self, image):
		matrix = np.array([
			[2154, 5554, 483],
			[-1147, -2949, 4096],
			[4096, -3768, -328]
		], dtype=np.int32)
		offsets = np.array([0, 128, 128])
		yuv = image.reshape(-1, 3) @ matrix.T
		yuv += ((offsets * 2) << 12)
		yuv = np.floor(yuv / 8192)
		yuv = np.clip(yuv, 0, 255)
		return yuv.reshape(image.shape)

class YUV_RGB_Converter:
	def yuv_to_rgb(self, Y, U, V):
		yuv = np.stack([Y, U, V], axis=-1).astype(np.int32)
		offsets = np.array([0, 128, 128])
		yuv -= offsets
		matrix = np.array([
			[8192, 0, 12083],
			[8192, -1352, -4678],
			[8192, 15409, 0]
		], dtype=np.int32)
		rgb = yuv @ matrix.T + 4096
		rgb = np.floor(rgb / 8192)
		return np.clip(rgb, 0, 255).astype(np.uint8)
