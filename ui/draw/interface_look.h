// [iface] (ours, 2027-01-01, TODO 366, the mod "Reforged Interface") The game's interface in Reforged's look: for each of the game's interface pictures
// (/textures/ui/<skin>/...) the mod's list says what is drawn in its place (a piece of a frame, a button, a sign), and it is drawn here at the very size
// it is shown at, in the colour of the player's faction. All of it is our own drawing; a picture the list leaves to the "holo" kind is the player's own
// one in that colour. Off unless the mod is on. No picture of the game is changed or kept on disk.
#pragma once
#include <string>

#include "draw.h"

namespace moho::ui {

// The folder of the look (look.txt and signs.txt in it; empty: off) and the skin whose colour the pictures all skins share take ("uef", "cybran", "aeon",
// "seraphim"). Given again, the files are read again.
void SetInterfaceLook(const Vfs* vfs, const std::string& folder, const std::string& skin);
bool InterfaceLook();

// What is drawn for the picture at `vpath`, `width` x `height` of the window's pixels (`scale` of them to one of the interface's), the file's border of
// `border` pixels left out. Null: as the game has it. The picture given may be smaller than asked for (a straight piece of a frame): it is stretched.
const Image* InterfacePicture(const Vfs* vfs, const std::string& vpath, int border, int width, int height, float scale);

// What moves in it (the console's ui_IconEffects, one switch for all of Reforged's looks): 0 nothing, 1 the button under the mouse or chosen, 2 all of it: a
// light that runs down the whole interface along the edges of its panels, and over each button and sign by itself.
void SetInterfaceEffects(int effects);
// The light over the picture just drawn at `at` (InterfacePicture's arguments, the picture shown whole), and how much of the picture itself shows (a chosen
// button's short flicker; 1: all of it).
void DrawInterfaceLight(DrawTarget& target, const Vfs* vfs, const std::string& vpath, int border, int width, int height, const Rect& at, uint32_t tint);
float InterfaceFlicker(const std::string& vpath, const Rect& at);

// A plain coloured rectangle of a script's (our own windows are made of them): drawn as the list has that colour (a window's glass, a button), or a dark grey
// one in the faction's night colour. False: as the script has it.
bool DrawInterfaceFill(DrawTarget& target, Rect at, uint32_t colour, float alpha);
// The same for the ground of a text field or a list: its colour, black too.
uint32_t InterfaceGround(uint32_t colour);

// The colour a text is written in: the scripts' pure green, red and orange in the look's own (the same one while the look is off or the list does not name it).
uint32_t InterfaceWriting(uint32_t colour);

// The font drawn for a font of the game's scripts (the same one while the look is off or the list does not name it).
const std::string& InterfaceFont(const std::string& family);

}  // namespace moho::ui
