// [holo] (ours, 2027-01-01, TODO 364, the mod "Reforged Portraits") The unit portraits as holograms: each of the game's pictures under
// /textures/ui/common/icons/units/, as the player's own game has it, drawn in its faction's colour on dark glass with a lit edge, two corners
// cut as the launcher's buttons. Made here when it is drawn, at the size it is shown at; no picture of the game is changed or kept on disk.
#pragma once
#include <string>

#include "draw.h"

namespace moho::ui {

// On or off (the console's ui_UnitHolograms; off unless the mod is on), whether anything moves (ui_IconEffects), and the folder of the set of map
// symbols that is on (ui_IconSet; empty: the game's own).
void SetPortraitLook(bool on, bool effects, const std::string& iconSet);
bool PortraitLook();
bool PortraitEffects();

enum class PortraitKind { None, Unit, Ground, GroundOver, GroundDown };  // (Ground...: the land, sea, air and amphibious backs of a button)
PortraitKind PortraitKindOf(const std::string& vpath);

// The picture at `vpath` in that look, `width` x `height` pixels, its border (`border` pixels of the file on each side) left out. Null: it is
// no portrait, or it cannot be read (the picture as it is then).
const Image* PortraitPicture(const Vfs* vfs, const std::string& vpath, int border, int width, int height);

// The map symbol at `vpath` (.../strategicicons/<name>_rest.dds: the corner of a build button, the unit's panel) as the set that is on draws it, for
// the unit whose portrait is `portrait` (may be empty), a square of `cell` pixels with the symbol's frame in the middle. Null: no set is on, or it has
// no such symbol.
// `drawn`: the part of that square the symbol fills, in pixels.
bool SymbolSetOn();
const Image* SymbolPicture(const Vfs* vfs, const std::string& vpath, const std::string& portrait, int cell, Rect* drawn);

}  // namespace moho::ui
