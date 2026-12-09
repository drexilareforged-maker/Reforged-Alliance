// [fatboychoice] (2026-12-09, game ui-51; requested: the Fatboy's community model made each player's own choice, the original's
// model by default) A unit drawn with another folder's model than the game's own, the player's own choice: only the
// picture. The simulation poses the game's own skeleton for every player and every replay (its blueprint's mesh, read
// from the game's files); the renderer draws the other folder's meshes and textures (ModelCache::SetDisplayModels, the
// table /reforged-art/display_models.bp) on that folder's own skeleton, posed from the simulation's.
//
// The pose carried over, bone by bone (both skeletons list the same bones first: names, order, parents; a drawn bone
// past them rides on its parent). For a bone with the simulation's pose P (rotation r, place p, in the unit's frame) and
// rest S (rs, ps), and the drawn model's rest D (rd, pd), in the unit's frame:
//   - its turn from rest, R = r rs^-1, is the drawn bone's too: rotation R rd (the same turn about the same axes of the
//     unit: a turret's yaw about its own pivot, a barrel's pitch about its own);
//   - its place rides on its drawn parent as the drawn rest has it, turned with that parent, plus the bone's own move
//     against its parent in the simulation beyond what the parent's motion carried it (a barrel's recoil, an arm
//     raised): p_drawn = p_drawn(parent) + R(parent) (pd - pd(parent)) + [(p - p(parent)) - R(parent) (ps - ps(parent))].
// So each drawn bone moves about its own joint as the game's bone moves about the game's, not the game's matrices laid on
// the drawn mesh as they are (which would swing the drawn turret about the game's pivot, off its mount). A bone the
// simulation hides is hidden in the drawn model (its entry as it is), and a drawn bone of its own past the game's
// skeleton shows, hides and moves with its parent.
#pragma once
#include <cstddef>
#include <vector>

#include "frame.h"

namespace render {

struct Model;
class ModelCache;

// The units of `frame` that are drawn from another folder (ModelCache::DisplayModelOf): their bones' spans (this beat's
// and the next's) carried over to the drawn models' skeletons, in place where the count stays (else appended to
// frame->bones, the spans moved there). Once a frame (Frame::displayPosed); nothing at all while no unit is drawn from
// another folder.
void DisplayPoses(ModelCache& models, Frame* frame);

// One pose: `count` bones of the simulation's skeleton (rising order, FrameBone as the frames give it) as the bones of
// `model`'s own skeleton, into `out` (rising order). `model.simBones` empty: `out` is the pose as it is.
void DisplayPose(const Model& model, const FrameBone* bones, size_t count, std::vector<FrameBone>* out);

}  // namespace render
