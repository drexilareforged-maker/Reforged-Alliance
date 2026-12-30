#include "draw/photo_file.h"

#include <zlib.h>

#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdlib>
#include <cstring>
#include <exception>
#include <thread>
#include <vector>

#include "core/hostfs.h"

namespace moho::ui {
namespace {

// (Measured 2026-12-29 on a 5120x2880 photo, 44.2 MB stored: level 1 27.6 MB, 4 26.7 MB in twice the time, 9 26.6 MB.)
constexpr int kPngLevel = 1, kPngStrategy = Z_FILTERED;

void Be32(std::string& s, uint32_t v) {
  for (int i = 3; i >= 0; --i) s += static_cast<char>(v >> (8 * i));
}
void Be16(std::string& s, int v) { s += static_cast<char>(v >> 8), s += static_cast<char>(v); }

// --- PNG ---

void RowRgb(const uint32_t* from, int width, uint8_t* to) {
  for (int x = 0; x < width; ++x, to += 3) {
    const uint32_t c = from[x];
    to[0] = static_cast<uint8_t>(c >> 16), to[1] = static_cast<uint8_t>(c >> 8), to[2] = static_cast<uint8_t>(c);
  }
}

// A row by one of PNG's filters (1 left, 2 above, 3 their mean, 4 Paeth) into `out`; `now` and `above` have 3 zero bytes
// before them. Returns the sum of the differences' sizes: the row with the smallest is likely to pack best.
uint64_t FilterRow(int filter, const uint8_t* now, const uint8_t* above, size_t n, uint8_t* out) {
  uint32_t sum = 0;  // (at most 128 a byte: enough for rows of 33 million bytes)
  for (size_t i = 0; i < n; ++i) {
    const int a = now[static_cast<ptrdiff_t>(i) - 3], b = above[i], c = above[static_cast<ptrdiff_t>(i) - 3];
    int guess = 0;
    if (filter == 1) guess = a;
    else if (filter == 2) guess = b;
    else if (filter == 3) guess = (a + b) >> 1;
    else {
      const int pa = std::abs(b - c), pb = std::abs(a - c), pc = std::abs(a + b - 2 * c);
      guess = pa <= pb && pa <= pc ? a : pb <= pc ? b : c;
    }
    const uint8_t d = static_cast<uint8_t>(now[i] - guess);
    out[i] = d;
    sum += static_cast<uint32_t>(std::abs(static_cast<int>(static_cast<int8_t>(d))));
  }
  return sum;
}

// Some rows of the picture as a piece of one deflate stream (its bytes end at a byte's edge, so pieces made on different
// threads join up), with the Adler-32 and the number of the bytes that went in.
struct Piece {
  std::string packed;
  uLong adler = 1;
  size_t raw = 0;
  bool ok = false;
};
void PackRows(const uint32_t* pixels, int width, int from, int to, bool last, Piece* piece) {
  const size_t n = static_cast<size_t>(width) * 3;
  std::vector<uint8_t> above(n + 3, 0), now(n + 3, 0), best(n + 1), trial(n + 1);
  auto row = [&](int y) { return pixels + static_cast<size_t>(y) * static_cast<size_t>(width); };
  if (from > 0) RowRgb(row(from - 1), width, above.data() + 3);
  z_stream z = {};
  if (deflateInit2(&z, kPngLevel, Z_DEFLATED, -15, 8, kPngStrategy) != Z_OK) return;
  std::vector<uint8_t> out(1 << 18);
  bool ok = true;
  auto feed = [&](int flush) {
    do {
      z.next_out = out.data(), z.avail_out = static_cast<uInt>(out.size());
      if (deflate(&z, flush) == Z_STREAM_ERROR) ok = false;
      piece->packed.append(reinterpret_cast<const char*>(out.data()), out.size() - z.avail_out);
    } while (ok && z.avail_out == 0);
  };
  try {
    for (int y = from; y < to && ok; ++y) {
      RowRgb(row(y), width, now.data() + 3);
      uint64_t least = ~uint64_t{0};
      for (int filter = 1; filter <= 4; ++filter) {
        trial[0] = static_cast<uint8_t>(filter);
        const uint64_t sum = FilterRow(filter, now.data() + 3, above.data() + 3, n, trial.data() + 1);
        if (sum < least) least = sum, best.swap(trial);
      }
      piece->adler = adler32(piece->adler, best.data(), static_cast<uInt>(best.size()));
      piece->raw += best.size();
      z.next_in = best.data(), z.avail_in = static_cast<uInt>(best.size());
      feed(Z_NO_FLUSH);
      above.swap(now);
    }
    if (ok) feed(last ? Z_FINISH : Z_SYNC_FLUSH);
  } catch (const std::exception&) {  // (no memory)
    ok = false;
  }
  deflateEnd(&z);
  piece->ok = ok;
}

// --- JPEG (ITU T.81, baseline; the tables of its annex K) ---

const uint8_t kZigzag[64] = {0,  1,  8,  16, 9,  2,  3,  10, 17, 24, 32, 25, 18, 11, 4,  5,  12, 19, 26, 33, 40, 48,
                             41, 34, 27, 20, 13, 6,  7,  14, 21, 28, 35, 42, 49, 56, 57, 50, 43, 36, 29, 22, 15, 23,
                             30, 37, 44, 51, 58, 59, 52, 45, 38, 31, 39, 46, 53, 60, 61, 54, 47, 55, 62, 63};
const uint8_t kQuant[2][64] = {
    {16, 11, 10, 16, 24, 40, 51, 61, 12, 12, 14, 19, 26, 58, 60, 55, 14, 13, 16, 24, 40, 57, 69, 56, 14, 17, 22, 29, 51, 87, 80, 62,
     18, 22, 37, 56, 68, 109, 103, 77, 24, 35, 55, 64, 81, 104, 113, 92, 49, 64, 78, 87, 103, 121, 120, 101, 72, 92, 95, 98, 112, 100, 103, 99},
    {17, 18, 24, 47, 99, 99, 99, 99, 18, 21, 26, 66, 99, 99, 99, 99, 24, 26, 56, 99, 99, 99, 99, 99, 47, 66, 99, 99, 99, 99, 99, 99,
     99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99}};

// A picture's own Huffman table (annex K.2) from how often each symbol comes: smaller files than the standard's tables.
struct Huffman {
  uint8_t counts[17] = {};       // codes of each length 1..16
  std::vector<uint8_t> symbols;  // in the order of their codes
  uint16_t code[256] = {};
  uint8_t length[256] = {};
  void Build(const uint64_t seen[256]) {
    uint64_t freq[257];
    int size[257] = {}, next[257];
    for (int i = 0; i < 257; ++i) freq[i] = i < 256 ? seen[i] : 1, next[i] = -1;  // (256 keeps the code of all ones free)
    for (;;) {
      int a = -1, b = -1;
      for (int i = 0; i < 257; ++i)
        if (freq[i] && (a < 0 || freq[i] <= freq[a])) a = i;
      for (int i = 0; i < 257; ++i)
        if (freq[i] && i != a && (b < 0 || freq[i] <= freq[b])) b = i;
      if (b < 0) break;
      freq[a] += freq[b], freq[b] = 0;
      for (++size[a]; next[a] >= 0; ++size[a]) a = next[a];
      next[a] = b;
      for (++size[b]; next[b] >= 0; ++size[b]) b = next[b];
    }
    int bits[258] = {};
    for (int i = 0; i < 257; ++i) ++bits[size[i]];
    bits[0] = 0;
    for (int i = 257; i > 16; --i)  // no code longer than 16
      while (bits[i] > 0) {
        int j = i - 2;
        while (bits[j] == 0) --j;
        bits[i] -= 2, ++bits[i - 1], bits[j + 1] += 2, --bits[j];
      }
    int longest = 16;
    while (longest > 0 && !bits[longest]) --longest;
    --bits[longest];  // (the kept one goes)
    for (int i = 1; i <= 16; ++i) counts[i] = static_cast<uint8_t>(bits[i]);
    for (int s = 1; s <= 257; ++s)
      for (int i = 0; i < 256; ++i)
        if (size[i] == s) symbols.push_back(static_cast<uint8_t>(i));
    int at = 0, value = 0;
    for (int l = 1; l <= 16; ++l, value <<= 1)
      for (int k = 0; k < counts[l]; ++k, ++at, ++value) code[symbols[at]] = static_cast<uint16_t>(value), length[symbols[at]] = static_cast<uint8_t>(l);
  }
};

int BitsOf(int v) {
  int n = 0;
  for (v = std::abs(v); v; v >>= 1) ++n;
  return n;
}

// The cosine transform of a line of eight: output u is the sum of at[u][x] * input x.
struct Cosines {
  float at[8][8];
  Cosines() {
    for (int u = 0; u < 8; ++u)
      for (int x = 0; x < 8; ++x)
        at[u][x] = static_cast<float>((u ? 0.5 : std::sqrt(0.125)) * std::cos((2 * x + 1) * u * 3.14159265358979323846 / 16));
  }
};

}  // namespace

bool SavePhotoPng(const std::string& hostPath, const uint32_t* pixels, int width, int height) try {
  if (width <= 0 || height <= 0) return false;
  constexpr int kRows = 128;  // a piece's
  const int pieces = (height + kRows - 1) / kRows;
  std::vector<Piece> made(static_cast<size_t>(pieces));
  std::atomic<int> next{0};
  auto work = [&] {
    try {
      for (int i = next++; i < pieces; i = next++) PackRows(pixels, width, i * kRows, std::min(height, (i + 1) * kRows), i + 1 == pieces, &made[static_cast<size_t>(i)]);
    } catch (const std::exception&) {  // (no memory: the piece stays not ok)
    }
  };
  // (a quarter of the processor's threads: a game with other players runs on meanwhile)
  const int helpers = std::max(1, std::min(4, static_cast<int>(std::thread::hardware_concurrency() / 4))) - 1;
  std::vector<std::thread> threads;
  try {
    for (int i = 0; i < helpers; ++i) threads.emplace_back(work);
  } catch (const std::exception&) {  // (no more threads: those there are do it)
  }
  work();
  for (std::thread& t : threads) t.join();

  std::string out = "\x89PNG\r\n\x1a\n";
  auto chunk = [&](const char* type, const char* data, size_t n) {
    Be32(out, static_cast<uint32_t>(n));
    const size_t at = out.size();
    out.append(type, 4).append(data, n);
    Be32(out, static_cast<uint32_t>(crc32(0, reinterpret_cast<const Bytef*>(out.data() + at), static_cast<uInt>(n + 4))));
  };
  size_t all = 0;
  uLong adler = 1;
  for (const Piece& p : made) {
    if (!p.ok) return false;
    all += p.packed.size() + 12;
    adler = adler32_combine(adler, p.adler, static_cast<z_off_t>(p.raw));
  }
  out.reserve(all + 100);
  std::string head;
  Be32(head, static_cast<uint32_t>(width)), Be32(head, static_cast<uint32_t>(height));
  head += std::string("\x08\x02\x00\x00\x00", 5);  // 8 bits, RGB
  chunk("IHDR", head.data(), head.size());
  made.front().packed.insert(0, "\x78\x9c", 2);  // (zlib's head and end round the pieces; an IDAT each)
  Be32(made.back().packed, static_cast<uint32_t>(adler));
  for (Piece& p : made) {
    chunk("IDAT", p.packed.data(), p.packed.size());
    std::string().swap(p.packed);
  }
  chunk("IEND", "", 0);
  return hostfs::WriteFile(hostPath, out);
} catch (const std::exception&) {
  return false;
}

bool SavePhotoJpeg(const std::string& hostPath, const uint32_t* pixels, int width, int height, int quality) try {
  if (width <= 0 || height <= 0 || width > 65535 || height > 65535) return false;
  quality = std::max(1, std::min(100, quality));
  const int scale = quality < 50 ? 5000 / quality : 200 - quality * 2;  // (the usual meaning of a JPEG's quality)
  uint8_t quant[2][64];
  float over[2][64];
  for (int t = 0; t < 2; ++t)
    for (int i = 0; i < 64; ++i) {
      quant[t][i] = static_cast<uint8_t>(std::max(1, std::min(255, (kQuant[t][i] * scale + 50) / 100)));
      over[t][i] = 1.0f / quant[t][i];
    }
  static const Cosines cosines;

  // each block as its symbols: (symbol, the value's bits) pairs, 2 bytes the value; counted for the tables, then coded
  struct Token {
    uint8_t table, symbol;
    uint16_t bits;
  };
  std::vector<Token> tokens;
  tokens.reserve(static_cast<size_t>(width) * static_cast<size_t>(height) / 3);
  uint64_t seen[4][256] = {};
  auto token = [&](int table, int symbol, int value) {
    const int n = symbol & 15;
    tokens.push_back({static_cast<uint8_t>(table), static_cast<uint8_t>(symbol), static_cast<uint16_t>((value < 0 ? value - 1 : value) & ((1 << n) - 1))});
    ++seen[table][symbol];
  };
  int before[3] = {0, 0, 0};
  float block[3][64];
  for (int by = 0; by < height; by += 8)
    for (int bx = 0; bx < width; bx += 8) {
      for (int y = 0; y < 8; ++y) {
        const uint32_t* row = pixels + static_cast<size_t>(std::min(by + y, height - 1)) * static_cast<size_t>(width);
        for (int x = 0; x < 8; ++x) {
          const uint32_t c = row[std::min(bx + x, width - 1)];  // (past the edge: the edge's pixel again)
          const float r = static_cast<float>((c >> 16) & 0xff), g = static_cast<float>((c >> 8) & 0xff), b = static_cast<float>(c & 0xff);
          block[0][y * 8 + x] = 0.299f * r + 0.587f * g + 0.114f * b - 128;
          block[1][y * 8 + x] = -0.168735892f * r - 0.331264108f * g + 0.5f * b;
          block[2][y * 8 + x] = 0.5f * r - 0.418687589f * g - 0.081312411f * b;
        }
      }
      for (int k = 0; k < 3; ++k) {
        const int t = k ? 1 : 0;
        float half[64] = {}, whole[64] = {};
        for (int y = 0; y < 8; ++y)
          for (int x = 0; x < 8; ++x)
            for (int u = 0; u < 8; ++u) half[y * 8 + u] += block[k][y * 8 + x] * cosines.at[u][x];
        for (int v = 0; v < 8; ++v)
          for (int y = 0; y < 8; ++y)
            for (int u = 0; u < 8; ++u) whole[v * 8 + u] += half[y * 8 + u] * cosines.at[v][y];
        int value[64];
        for (int i = 0; i < 64; ++i) {
          const float q = whole[i] * over[t][i];
          value[i] = static_cast<int>(q < 0 ? q - 0.5f : q + 0.5f);
        }
        const int step = value[0] - before[k];
        before[k] = value[0];
        token(t, BitsOf(step), step);
        int zeros = 0;
        for (int i = 1; i < 64; ++i) {
          const int v = std::max(-1023, std::min(1023, value[kZigzag[i]]));  // (baseline's largest)
          if (!v) {
            ++zeros;
            continue;
          }
          for (; zeros > 15; zeros -= 16) token(2 + t, 0xf0, 0);
          token(2 + t, zeros << 4 | BitsOf(v), v);
          zeros = 0;
        }
        if (zeros) token(2 + t, 0, 0);
      }
    }

  std::string out("\xff\xd8\xff\xe0\x00\x10JFIF\x00\x01\x01\x00\x00\x01\x00\x01\x00\x00", 20);
  for (int t = 0; t < 2; ++t) {
    out += "\xff\xdb", Be16(out, 67), out += static_cast<char>(t);
    for (int i = 0; i < 64; ++i) out += static_cast<char>(quant[t][kZigzag[i]]);
  }
  out += "\xff\xc0", Be16(out, 17), out += '\x08', Be16(out, height), Be16(out, width), out += '\x03';
  for (int k = 0; k < 3; ++k) out += static_cast<char>(k + 1), out += '\x11', out += static_cast<char>(k ? 1 : 0);  // (1x1: 4:4:4)
  Huffman tables[4];
  for (int t = 0; t < 4; ++t) {
    tables[t].Build(seen[t]);
    out += "\xff\xc4", Be16(out, 19 + static_cast<int>(tables[t].symbols.size()));
    out += static_cast<char>((t >= 2 ? 0x10 : 0) | (t & 1));
    for (int i = 1; i <= 16; ++i) out += static_cast<char>(tables[t].counts[i]);
    out.append(tables[t].symbols.begin(), tables[t].symbols.end());
  }
  out += "\xff\xda", Be16(out, 12), out += '\x03';
  for (int k = 0; k < 3; ++k) out += static_cast<char>(k + 1), out += static_cast<char>(k ? 0x11 : 0);
  out += std::string("\x00\x3f\x00", 3);
  uint64_t held = 0;
  int count = 0;
  auto put = [&](uint32_t bits, int n) {
    held = held << n | bits, count += n;
    while (count >= 8) {
      const char c = static_cast<char>(held >> (count -= 8));
      out += c;
      if (c == '\xff') out += '\0';
    }
  };
  for (const Token& k : tokens) {
    put(tables[k.table].code[k.symbol], tables[k.table].length[k.symbol]);
    put(k.bits, k.symbol & 15);
  }
  if (count) put(0x7f, 7);  // (the last byte filled with ones)
  out += "\xff\xd9";
  return hostfs::WriteFile(hostPath, out);
} catch (const std::exception&) {
  return false;
}

}  // namespace moho::ui
