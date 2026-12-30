// (TODO 261) A photo's file: PNG with its rows filtered and deflated (SavePngPixels, for the tests' screenshots, stores
// them as they are: 3 bytes a pixel), or JPEG. Both our own code over the tree's zlib, the same on Windows and Linux.
#pragma once
#include <cstdint>
#include <string>

namespace moho::ui {

// Pixels: 0xAARRGGBB rows from the top; alpha not looked at. False when the file cannot be written (or there is no
// memory for it). They take a while: call them on a thread of their own.
// PNG, 8 bits RGB, lossless. Uses up to four threads, a quarter of the processor's at most.
bool SavePhotoPng(const std::string& hostPath, const uint32_t* pixels, int width, int height);
// JPEG, baseline, colour at full size (4:4:4); quality 1..100. At most 65535 across and down (the format's limit).
bool SavePhotoJpeg(const std::string& hostPath, const uint32_t* pixels, int width, int height, int quality);

}  // namespace moho::ui
