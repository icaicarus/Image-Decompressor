#
# Comp Eng 3DQ5 - Digital Systems Design - Fall 2026
# Department of Electrical and Computer Engineering
# McMaster University, Ontario, Canada
#
# This file is part of the copyrighted software model distribution for the
# course project on the hardware implementation of the .mic20 decompressor.
#

import numpy as np

class Downsampler:
	def _downsample_row(self, row, coeffs):
		cols = len(row)
		center = len(coeffs) // 2
		offsets = np.arange(-center, center + 1)
		indices = np.clip(np.arange(0, cols, 2)[:, None] + offsets, 0, cols - 1)
		values = row[indices]
		downsampled = np.dot(values, coeffs)
		downsampled += 512
		downsampled = np.floor(downsampled / 1024)
		downsampled = np.clip(downsampled, 0, 255).astype(np.uint8)
		return downsampled

	def horizontal_downsample(self, image_plane):
		coeffs = np.array([0, -13, 0, 37, 0, -88, 0, 320, 512, 320, 0, -88, 0, 37, 0, -13, 0], dtype=np.int32)
		return np.array([self._downsample_row(row, coeffs) for row in image_plane], dtype=np.uint8)


class Upsampler:
	def _upsample_row(self, even_samples, coeffs):
		upsampled = np.empty(len(even_samples) * 2, dtype=np.int32)
		upsampled[0::2] = even_samples
		center = len(coeffs) // 2
		offsets = np.arange(-center + 1, center + 1)
		indices = np.clip(np.arange(len(even_samples))[:, None] + offsets, 0, len(even_samples) - 1)
		values = even_samples[indices]
		odd_samples = np.dot(values, coeffs)
		odd_samples = np.floor(odd_samples / 512)
		upsampled[1::2] = np.clip(odd_samples, 0, 255).astype(np.uint8)
		return upsampled

	def horizontal_upsample(self, downsampled_plane):
		coeffs = np.array([-6, -21, 59, 224, 224, 59, -21, -6], dtype=np.int32)
		return np.array([self._upsample_row(row, coeffs) for row in downsampled_plane], dtype=np.uint8)
