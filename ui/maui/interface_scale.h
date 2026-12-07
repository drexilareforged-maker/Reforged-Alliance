// [supcom-fork] OURS (2026-12-06, the user: "let's work on the ui scaling"): the interface's scale.
//
// The original draws its interface at fixed pixel sizes, so at 1440p or 4K it is small. With a scale s, the game's
// scripts lay the interface out on a screen s times smaller (the root frame of head 0 is the window's size / s) and
// everything they draw is made s times bigger on the way to the window: rectangles and pictures by the drawing
// (draw/scaled_target.h), text drawn again from a font s times bigger so that it stays sharp (maui/font.cpp), the
// mouse divided by s on the way in (app/run_window.cpp), and the world view's questions to the renderer turned into
// the window's own pixels (maui/scaled_world_source.h). The scripts themselves are not changed.
//
// The player's option reforged_ui_scale (the Options' "Interface Scale"); the command line's --ui-scale <s> before it. Both
// heads are scaled (the second monitor's window too), and the mouse pointer with them (app/run_window.cpp).
#pragma once

namespace moho::ui {

// The scale of a head's interface (1: the original's pixels).
float InterfaceScale(int head = 0);
// Set the scale (kept within 0.5 .. 3; anything not a number: 1). The window takes it up at its next frame
// (it lays the interface out again, as after a resize).
void SetInterfaceScale(float scale);
// A number that changes whenever the scale does (the window compares it each frame).
unsigned InterfaceScaleSerial();
// The first head's window's size in pixels, as the interface manager was last given it (UiManager::Resize notes it):
// what the world view's sizes stand for in the renderer's pixels (maui/scaled_world_source.h). False before any.
void NoteWindowSize(int width, int height);
bool WindowSize(int* width, int* height);

}  // namespace moho::ui
