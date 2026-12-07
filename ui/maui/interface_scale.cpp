// [supcom-fork] OURS (2026-12-06): the interface's scale (maui/interface_scale.h).
#include "maui/interface_scale.h"

#include <atomic>
#include <cmath>

namespace moho::ui {
namespace {
std::atomic<float> g_scale{1.0f};
std::atomic<unsigned> g_serial{0};
std::atomic<int> g_windowW{0}, g_windowH{0};
}  // namespace

float InterfaceScale(int head) {
  (void)head;  // (2026-12-06: both heads, the second monitor's too)
  return g_scale.load();
}

void SetInterfaceScale(float scale) {
  if (!std::isfinite(scale)) scale = 1.0f;
  scale = std::fmin(3.0f, std::fmax(0.5f, scale));
  if (std::fabs(scale - g_scale.load()) < 1e-4f) return;
  g_scale.store(scale);
  g_serial.fetch_add(1);
}

unsigned InterfaceScaleSerial() { return g_serial.load(); }

void NoteWindowSize(int width, int height) {
  g_windowW.store(width);
  g_windowH.store(height);
}

bool WindowSize(int* width, int* height) {
  *width = g_windowW.load(), *height = g_windowH.load();
  return *width > 0 && *height > 0;
}

}  // namespace moho::ui
