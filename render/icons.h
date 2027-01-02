// Strategic icons: the small symbols that stand for units seen from far away. Each unit's blueprint
// names its symbol (StrategicIconName), says from which distance it shows (Display.Mesh.IconFadeInZoom)
// and which symbol lies on top where several overlap (StrategicIconSortPriority, 0 on top).
//
// The symbols are the game's own little pictures (/textures/ui/common/game/strategicicons/<name>_rest.dds,
// 12 to 32 pixels). They are drawn the way the original does it: on the finished picture, over
// everything, pixel for pixel, their grey parts in the army's colour. All symbols a game uses are
// kept in one texture, so a whole army's are one draw call.
#pragma once
#include <functional>
#include <memory>
#include <string>
#include <unordered_map>
#include <vector>

#include "gfx.h"
#include "linalg.h"
#include "view.h"

namespace moho {
class Vfs;
}

namespace render {

class StrategicIcons {
 public:
  StrategicIcons(gfx::Device* device, const moho::Vfs* vfs) : device_(device), vfs_(vfs) {}
  bool Init(std::string* error);

  // What a kind of unit shows.
  struct Kind {
    int icon = -1;       // which symbol (-1: none: the blueprint names none, or its file is missing)
    float fadeIn = 130;  // the zoom from which the symbol shows ([iconzoom] Measure: the view's depth of the ground under it)
    int priority = 128;  // 0 lies on top, 255 at the bottom
    int iconSelected = -1;  // the symbol of a selected unit (<name>_selected.dds; -1: the plain one)
    int iconBlip = -1;      // the symbol without its detail ("icon_land2_generic" for "icon_land2_directfire"):
                            // what a unit known by radar alone shows; -1: the plain one
    // the ring under a selected unit: half its extent along the unit's own x and z (the blueprint's
    // SelectionSizeX, SelectionSizeZ)
    float selectionX = 0.5f, selectionZ = 0.5f;
    bool selectionGiven = false;  // the blueprint says SelectionSizeX and Z (else the brackets go by the mesh)
    // the brackets' share of the selection square (SelectionThickness; 0: the game's 0.2), and where
    // the square's centre lies in the unit's own frame (SelectionCenterOffsetX / Y / Z)
    float selectionThickness = 0;
    float selectionOffset[3] = {0, 0, 0};
    // its life bar, in world units as the blueprint says them (LifeBarSize, LifeBarHeight,
    // LifeBarOffset): how wide, how high, and how far from the unit's middle toward the eye it
    // lies. Where the blueprint says none: by the selection's size.
    float lifeBarSize = 1, lifeBarHeight = 0.075f, lifeBarOffset = 0.5f;
    // [nobar125] (2026-12-26, the players' "Cybran drones have HP again") LifeBarRender = false: it never shows bars, as the
    // original (the Cybran build drone, the four beacons)
    bool lifeBarNone = false;
    // A weapon of it shows its firing cycle (the blueprint's RenderFireClock: artillery, battleships,
    // missile launchers): its "work" is that cycle, which the original shows only on the unit under
    // the mouse or selected, not always as a build's.
    bool fireClock = false;
    // [reloadbars] (TODO 272) ... and one of these weapons is a slow gun or launcher of indirect fire (RangeCategory
    // UWRC_IndirectFire, a shot in 3 s or slower): "Reload Bars: Always" (World::reloadBars) shows its cycle at any time. Not the
    // two ships that launch every 2 s (the bar would only flicker), the sniper bots and the satellite (direct fire).
    // `reload`: its seconds from shot to shot, 0 for any other kind. The game's script stops the clock a tick before its end
    // (0.99 of 10 s) and leaves it there, so a loaded gun would keep a bar for good: Reloading leaves the last quarter second
    // out (more than one tick, as a gun quickened by its neighbours has the shorter clock).
    float reload = 0;
    bool Reloading(float progress) const { return reload > 0 && progress < 1 - 0.25f / reload; }
    // [cmdring] (ours, 2026-12-11) A commander: the blueprint's Categories hold COMMAND and not SUBCOMMANDER (any support
    // commander, preset or not, by its category: it keeps the plain icon it shares with the commander). Its symbol gets
    // the highlight ring while commanderHighlight is on.
    bool commander = false;
    // [ui8] (ours, 2026-12-20, the players' 15.12 point 20) One of the small build drones (the Cybran ura0001 / ura0002, the
    // UEF uea0001 / uea0003 / xea3204): World's drone display (droneMode) fades its symbol and keeps its bars away.
    bool drone = false;
    // [ui8] (ours, 2026-12-20, the players' 16.12 look-alike icons) Two kinds that the original draws with the symbol of another
    // of their class (the Cybran Brick and the Loyalist; the UEF Cooper torpedo boat and the destroyers): a short gold bar under
    // the symbol tells them apart; 0 none.
    uint8_t variant = 0;
    // [glassicons] (TODO 363) its symbol in the icon set that is on (UseSet), and the one a radar blip of it shows; -1: the set
    // has none, the game's own symbol is drawn
    int glass = -1, glassBlip = -1;
    std::string symbol, symbolBlip, unit;  // (by which the set is asked: the symbols' names, the blueprint's id)
  };
  // [glassicons] (ours, 2027-01-01, TODO 363, the mod "Reforged Icons") Another set of symbols, `folder` in the game's files: sheet.dds
  // (masks, 128 x 128 a cell, four to a cell, one a colour channel) and icons.txt (which masks make which symbol: work/iconset363/pack.py
  // writes both). Its symbols are put together here in the army's colour: a glowing edge, dark glass, a bright sign. "": the game's own
  // symbols, drawn as ever. A symbol the set does not know stays the game's own. `effects`: a light band and a flicker on selected
  // units' symbols, and a short flicker as a symbol comes into the picture. Cheap when nothing changed: asked every frame.
  void UseSet(const std::string& folder, int effects);
  int glassDrawn = 0;  // (tests) the set's symbols in the last Draw
  // How many pixels further down a unit's bars go so that they lie under its symbol of the set, not on its sign (0: none is drawn there)
  float BarDrop(const Kind* kind, Vec3 position, Vec3 barAt) const;
  // The kind a unit blueprint file describes ("/units/uel0201/uel0201_unit.bp"); read once.
  // Never null.
  const Kind* ForBlueprint(const std::string& blueprintPath);
  // [pick] A radar blip's symbol, as the original's: one of strategicIcons.lua's four GenericIcons by the unit's
  // Physics.MotionType ("": by its icon's name), else that name's own generic; -1 when the game's files have none.
  int BlipIcon(const std::string& name, const std::string& motion);
  // Says what the kind of that blueprint file shows, in place of reading the file (the values the
  // simulation has). `icon` empty: none; `fadeIn`, `selectionX`, `selectionZ` 0: not said.
  void Define(const std::string& blueprintPath, const std::string& icon, int priority, float fadeIn, float selectionX, float selectionZ,
              float lifeBarSize = 0, float lifeBarHeight = 0, float lifeBarOffset = 0, float selectionThickness = 0,
              const float* selectionOffset = nullptr, bool lifeBarNone = false);

  // Empties the list; `view` is what the frame is seen with.
  void Begin(const View& view);
  // A unit of that kind at that place in the world, of an army with that colour (rgb in 0..1).
  // Nothing is listed while the unit is nearer than its kind's distance, or out of the picture.
  // `selected`: its selected form, where the game's files have one.
  // `blip`: the unit is known by radar alone: its symbol at any distance, without its detail unless
  // `known` (the army has seen it before and knows what it is).
  void Add(const Kind* kind, Vec3 position, Vec3 color, bool selected = false, bool blip = false, bool known = false, float dim = 1.0f);
  // [iconzoom] (the second test, 2026-11-04: "drones seem to be faded their icons at certain viewing distance then pop
  // to full color at others") Where a unit at that place stands against its kind's fadeIn, as the original measures it
  // (CWldSession::RenderStrategicIcons 0x85c6a1..0x85c6e0): the depth along the camera's view of the ground (or the water)
  // under it, times the camera's LOD scale - not its distance from the eye, which grew toward the picture's edges and
  // shrank by an aircraft's height, so that one zoom showed some symbols of a kind and not others, a drone circling its
  // builder going in and out of its fade as it flew. The ground's height from `groundHeight` (none: the place itself).
  float Measure(Vec3 position) const;
  // How far a unit of that kind at that place has come in (0..1), by Measure and fadeShare: what Add draws it with (its
  // outline gives way to it by the same).
  float ComeIn(const Kind* kind, Vec3 position) const;
  // A life bar at a place in the world, as the original draws it: black, `widthPixels` wide and
  // `thick` high, `fraction` (0..1) of it filled, green down to red by how full; `drop` screen
  // pixels below the place (under the unit). Drawn with the symbols.
  // `kind` 1: the bar of a unit's work instead (a build, an upgrade, an enhancement: how far it
  // is), filled in orange; 2: the bar of its shield (how much of it is left), filled in pale blue.
  void AddBar(Vec3 position, float fraction, float widthPixels, int kind = 0, float drop = 0, float thick = 4);
  // How many bars have been added this frame; and the point under those added since `from` (a count
  // before them): the middle of their width and the lower edge of the lowest, in pixels, as Draw lays
  // them out. False when none of them was added (off the screen).
  size_t BarCount() const { return bars_.size(); }
  bool BarsAnchor(size_t from, float* x, float* y) const;
  // A mark over a place in the world, whatever the distance and whether the symbols are shown or
  // not: the game's pause picture over a paused unit. `icon` from MarkIcon; `lift`: screen pixels
  // above the place.
  int MarkIcon(const std::string& name) { return Icon(name); }
  void AddMark(int icon, Vec3 position, float lift);
  // A picture from anywhere in the game's files, for AddUnder (`path` whole); -1 when it is not there.
  // `size`: made that many pixels across first (averaged down; 0: as it is), since symbols are
  // drawn pixel for pixel.
  int Picture(const std::string& path, int size = 0) { return Load(path + " at " + std::to_string(size), path, size); }
  // [depositmarks] (fix-ui2) The same picture made CLEAR: its colours brighter and a dark outline round its shape (1 pixel at 8 across
  // and smaller, 2 above), so that it reads on any ground; the picture is that much wider and higher.
  int PictureClear(const std::string& path, int size = 0) { return Load(path + " clear at " + std::to_string(size), path, size, true); }
  float Pixel() const { return pixel_; }  // this frame's scale: screen pixels a symbol's pixel takes
  // A picture on a place in the world UNDER all the symbols, at its own size, `alpha` 0..1 of it
  // there: the icon the original shows on a mass or hydrocarbon deposit from far up (a unit's
  // symbol on the spot covers it). Shown whether the symbols are or not.
  // [glassicons] `glass` (SetSymbol): the set's symbol in its place, in `color` (0xBBGGRR), `big` times its size; -1: the picture `icon`
  void AddUnder(int icon, Vec3 position, float alpha, int glass = -1, uint32_t color = 0xffffffu, float big = 1);
  // (the set's symbol of that name, -1: no set is on or it has none: deposit_mass, deposit_hydrocarbon)
  int SetSymbol(const std::string& name) { return GlassOf(name, std::string()); }
  // [holo] (the interface's own StrategicIcons, without a device: ui/draw/portrait.cpp) The set's symbol for a name or a unit's id as plain
  // pixels, 0xAARRGGBB, `cell` pixels each way (32 units of the drawings); false: the set has none.
  bool SetPicture(const std::string& name, const std::string& unit, const float color[3], int cell, std::vector<uint32_t>* pixels);
  // [shoticons] (engine batch 5, players' report PR-06) A projectile's mark seen from far out, as the original draws them
  // over the picture (its world view's projectile icons, FA exe 0x867d90, READ 2026-12-12): `icon` >= 0 (Picture) that
  // picture at its own size, in its own colours; -1 a filled square `size` symbol pixels across in `color` (0xAABBGGRR).
  // Drawn over the symbols and the bars, whether the symbols are shown or not. Cleared by Begin.
  // [shotglow] (PR-19) a picture's `icon` is drawn in its own colours (the original's PrimBatcherPS: the texture times
  // white); `glow` > 0: the original's pulsing glow on it (UI_RenProjectileGlow), here a soft halo of the picture's own
  // colours under it at that strength (0..1).
  void AddShot(Vec3 position, int icon, float size, uint32_t color, float glow = 0);
  int shotsDrawn = 0;  // [shoticons] (tests) the projectile marks in the last Draw
  int shotPictures = 0, shotGlows = 0;  // [shotglow] (tests) of them, the pictures and the halos drawn in the last Draw
  // [shotglow] (PR-19, the minimap) a projectile's mark drawn into plain pixels (0xAARRGGBB rows from the top), its middle
  // at (x, y) as Blit's: `icon` >= 0 that picture at its own size in its own colours, -1 a square `size` pixels across
  // in `color` (0xAABBGGRR, as AddShot's).
  void BlitShot(int icon, float size, uint32_t color, int x, int y, uint32_t* pixels, int width, int height) const;
  // The same symbol drawn into plain pixels (0xAARRGGBB rows from the top, `width` x `height`), its
  // middle at (x, y): for pictures made without the graphics card (a minimap).
  void Blit(const Kind* kind, Vec3 color, bool selected, int x, int y, uint32_t* pixels, int width, int height, bool blip = false, bool known = false, float dim = 1.0f) const;
  // Draws the list into the current pass, which must be the window's.
  void Draw();

  // How many screen pixels one pixel of a symbol covers. 0: chosen from the picture's height (ScreenScale) times the
  // player's playerScale.
  float scale = 0;
  // The player's options (the game's "Scale strategic icons", ui_StrategicIconScale, and "Always Show Strategic
  // Icons", ui_AlwaysRenderStrategicIcons): where `scale` is 0, the symbols are drawn this many times the screen's size
  // (ScreenScale) ([iconsize] 2026-12-10: a player's report on the live ui-53, the icons too small, worst on large
  // monitors: until then the larger of the two, so 150% did nothing on a 4K screen; now every step makes
  // them bigger on every screen; Options 100% to 300%); and the symbols at every distance, close up over the models too
  // (no coming in by the blueprint's IconFadeInZoom).
  float playerScale = 1;
  // [iconsize] The screen's own size for the symbols at that picture height: h / 1080 (1440 lines 1.33, 2160 lines 2,
  // 2880 lines 2.67), and never below what it was before (1 up to 1889 lines, then floor(h / 1080 + 0.25)). Symbols
  // drawn at a size that is not a whole number of pixels per symbol pixel are scaled sharply (each symbol pixel a flat
  // square, only the screen pixel on its edge blended: the shader), every symbol on whole screen pixels, so none
  // shimmers as the camera moves.
  static float ScreenScale(int height);
  // [iconsize] The life, work and shield bars' scale this frame: the screen's (ScreenScale), but as thick as before the
  // player's size went past 200% (the larger of the screen's and the player's up to 2): a 300% icon size does not make
  // them three times as thick.
  float BarPixel() const { return barPixel_; }
  bool always = false;
  // [ui8] (ours, 2026-12-20; the Options' Pause Icon Size and Projectile Marks) How large the pause mark over a paused unit is, as a
  // share of the original's (1: as the original, a mark at twice its picture's size), and how large the projectiles' marks seen from
  // far out are (1: as the original). Set per game by WorldLooks: 1 in a Vanilla game.
  float markScale = 1.0f, shotScale = 1.0f;
  // A symbol comes in over this share of its zoom, ending at the zoom (0.1: from 90% of it). [iconzoom] 0: at once, as
  // the original (RenderStrategicIcons compares the zoom with IconFadeInZoom and draws the symbol whole or not at all);
  // was 0.1, which left a kind whose zoom differs from its neighbours' (the UEF drones' 175 against most units' 130)
  // half see-through while the camera rested in that band. Viewer: --icon-fade <share>.
  float fadeShare = 0;
  // [iconzoom] The ground's height at a place (x, z; the water's level where it is higher), for Measure; none: the place's
  // own height is taken (the viewer without a map).
  std::function<float(float, float)> groundHeight;
  int drawn = 0;  // symbols in the last Draw
  bool showSymbols = true;  // false: Draw leaves the symbols out (the life bars are still drawn)
  // [cmdring] (ours, 2026-12-11; the Options' Commander Highlight, console ui_CommanderHighlight) 0 off; 1 a ring of our
  // own drawing (gold, a dark edge: kept out of the army's colour by the shader's grey rule) around every commander's
  // symbol, own and enemy, on the screen and on the minimap (not on a radar blip whose kind is not known); 2 that, and a
  // gold ring on the ground under a commander seen close up (World's). Set per game: off in a Vanilla game.
  int commanderHighlight = 0;
  bool fineBars = false;  // [field] (ours, TODO 367) the bars under units in cells, on dark glass
  int ringsDrawn = 0;  // [cmdring] (tests) the commanders' rings in the last Draw

 private:
  bool OnScreen(Vec3 position, float* x, float* y) const;
  struct Rect {
    int x = 0, y = 0, width = 0, height = 0;  // in the shared texture
  };
  struct Listed {
    float x, y;  // the centre, in screen pixels
    int icon;
    uint32_t color;  // 0xAABBGGRR; alpha: how far it has come in
    int priority;
    bool ring = false;  // [cmdring] the commander's highlight ring drawn under it
    uint8_t tag = 0;    // [ui8] Kind::variant: a short bright bar under the symbol (0: none)
    int glass = -1;     // [glassicons] the set's symbol drawn in place of `icon` (-1: none), and whether the unit is selected
    bool lit = false;
    float big = 1;      // (AddUnder's)
  };
  struct Vertex {
    float x, y, u, v;
    uint32_t color;
  };
  struct Bar {
    float x, y, width, fraction;
    int kind;  // 0 life, 1 work, 2 shield
    float thick;
  };
  std::vector<Bar> bars_;
  struct Shot {  // [shoticons]
    float x, y;
    int icon;
    float size;
    uint32_t color;
    float glow;  // [shotglow] the halo's strength (0: none) and the halo's picture
    int halo;
  };
  // [shotglow] each picture's halo (made once from it: GlowOf), -1 where none could be made
  std::unordered_map<int, int> glowOf_;
  int GlowOf(int icon);
  std::vector<Shot> shots_;
  // [supcom-fork] (Add's, AddBar's and AddMark's own: what each lists, in `out`; false: nothing, as they list nothing)
  bool MakeListed(Listed* out, const Kind* kind, Vec3 position, Vec3 color, bool selected, bool blip, bool known, float dim) const;
  bool MakeBar(Bar* out, Vec3 position, float fraction, float widthPixels, int kind, float drop, float thick) const;
  bool MakeMark(Listed* out, int icon, Vec3 position, float lift) const;
  static bool AnchorOf(const std::vector<Bar>& bars, size_t from, float pixel, float* x, float* y);  // (BarsAnchor's own)

 public:
  // [supcom-fork] (G3: 50,000 units) Symbols, bars and marks listed apart, for a caller that lists its units on several
  // threads at once (World::AddFrame's unit listing): each thread lists into its own (AddTo, AddBarTo, AddMarkTo: Add,
  // AddBar and AddMark themselves, the same values; BarsAnchorIn: BarsAnchor among its own bars), and the frame's thread
  // takes them in the units' order (Take): the frame's lists are then as the calls in that order would have left them.
  struct Apart {
    std::vector<Listed> listed, marks;
    std::vector<Bar> bars;
    void Clear() { listed.clear(), marks.clear(), bars.clear(); }
  };
  void AddTo(Apart* to, const Kind* kind, Vec3 position, Vec3 color, bool selected = false, bool blip = false, bool known = false, float dim = 1.0f) const;
  void AddBarTo(Apart* to, Vec3 position, float fraction, float widthPixels, int kind = 0, float drop = 0, float thick = 4) const;
  void AddMarkTo(Apart* to, int icon, Vec3 position, float lift) const;
  bool BarsAnchorIn(const Apart& in, size_t from, float* x, float* y) const { return AnchorOf(in.bars, from, barPixel_, x, y); }
  void Take(const Apart& from, size_t listed0, size_t listed1, size_t bars0, size_t bars1, size_t marks0, size_t marks1);
  size_t ListedCount() const { return listed_.size(); }
  size_t MarkCount() const { return marks_.size(); }
  // (checks: MOHO64UI_CHECK_UNIT_LIST) whether the frame's symbols, bars and marks from those places on are `from`'s in
  // those stretches and no more, every field
  bool SameAs(size_t listedAt, size_t barsAt, size_t marksAt, const Apart& from, size_t listed0, size_t listed1, size_t bars0, size_t bars1,
              size_t marks0, size_t marks1) const;
  // (checks) the frame's symbols, bars and marks from those places on copied to `to`; and the frame's lists cut back to
  // those lengths: the check takes the workers' lists again as an unchecked frame takes them, and compares
  void CopyApart(size_t listedFrom, size_t barsFrom, size_t marksFrom, Apart* to) const;
  void Cut(size_t listed, size_t bars, size_t marks);

 private:
  int Icon(const std::string& name, const char* suffix = "_rest");
  int Load(const std::string& key, const std::string& path, int size = 0, bool clear = false);  // into the symbols' texture; known by `key`
  // ([cmdring] Load's own: rgba rows put into the shared texture; the rect's index, -1 when there is no room)
  int Place(const std::string& what, const uint8_t* pixels, int width, int height);
  // [glassicons] One symbol of the set by its masks (-1: none), and the symbols made from them at one size: 16 x 16 cells, a texture 16
  // cells across; in a cell red: what is lit in the army's colour (edge, brackets), green: the bright sign, blue: the dark glass and
  // the dark line round it all, alpha: the glow.
  // `gold`: its edge gold, whatever the army's colour (the T3 extractor's: seen from far out which extractors are upgraded)
  struct Masks { int body = -1, rim = -1, sign = -1, marks = -1, brackets = -1; bool gold = false; };
  struct GlassSheet {
    int cell = 0;                  // pixels across a cell (32 units)
    std::vector<uint8_t> pixels;   // (16 cells)^2, rgba
    std::vector<Rect> bounds;      // by symbol: where in its cell there is anything
    std::vector<int> low;          // by symbol: the row under its lowest lit pixel (the glow aside)
  };
  static constexpr int kGlassRow = 16, kGlassUnits = 32;
  int GlassOf(const std::string& symbol, const std::string& unit);
  void GlassFor(Kind* kind);
  std::string NameOf(int icon) const;
  void BlitGlass(int glass, Vec3 color, bool selected, int x, int y, uint32_t* pixels, int width, int height, float dim) const;
  void MakeGlass(size_t which, GlassSheet* sheet) const;
  void SizeGlass(GlassSheet* sheet, int cell) const;
  void GlassColour(const uint8_t* mask, float down, const float army[3], bool lit, float band, bool gold, float out[4]) const;
  std::string setFolder_;
  bool setOn_ = false, glassChanged_ = false;
  int setEffects_ = 2;  // (UseSet's: 0 nothing moves, 1 selected units' symbols, 2 every symbol, the others' fainter)
  int setRow_ = 0;                                    // cells a row of the sheet
  std::vector<uint8_t> setPixels_;
  int setWidth_ = 0, setHeight_ = 0;
  std::unordered_map<std::string, Masks> setIcons_, setUnits_;
  std::unordered_map<std::string, int> glassByMasks_;  // (the same five masks are one symbol)
  std::vector<Masks> glass_;
  GlassSheet glassScreen_, glassMap_;                 // for the picture, and for the minimap (Blit)
  gfx::Texture glassTexture_;
  std::vector<float> glassLast_, glassSince_;         // by symbol: when it was last in the picture, and since when it is
  int ringIcon_ = -1;  // [cmdring] the highlight ring, drawn here at Init (no file)

  gfx::Device* device_;
  const moho::Vfs* vfs_;
  gfx::Pipeline pipeline_;
  gfx::Buffer buffer_;
  // the shared texture: symbols are added in rows as they are first asked for
  static constexpr int kAtlasSize = 512;
  std::vector<uint8_t> atlasPixels_;
  gfx::Texture atlas_;
  bool atlasChanged_ = false;
  int rowX_ = 1, rowY_ = 1, rowHeight_ = 0;
  std::vector<Rect> rects_;
  std::unordered_map<std::string, int> iconByName_;
  std::unordered_map<std::string, std::unique_ptr<Kind>> kinds_;
  struct Said {  // what Define was told, until a unit of that kind is first shown
    std::string icon;
    int priority = 0;
    float fadeIn = 0, selectionX = 0, selectionZ = 0, lifeBarSize = 0, lifeBarHeight = 0, lifeBarOffset = 0;
    float selectionThickness = 0;
    float selectionOffset[3] = {0, 0, 0};
    bool lifeBarNone = false;
  };
  std::unordered_map<std::string, Said> said_;

  View view_;
  float pixel_ = 1;  // this frame's scale
  float barPixel_ = 1;  // [iconsize] this frame's scale of the bars (BarPixel)
  std::vector<Listed> listed_, marks_, under_;
  std::vector<uint32_t> order_;
  std::vector<Vertex> vertices_;
};

}  // namespace render
