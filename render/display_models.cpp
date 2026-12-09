// [fatboychoice] A unit drawn from another folder's model: the simulation's poses carried over to the drawn skeleton
// (display_models.h).
#include "display_models.h"

#include <algorithm>

#include "linalg.h"
#include "models.h"

namespace render {

void DisplayPose(const Model& model, const FrameBone* bones, size_t count, std::vector<FrameBone>* out) {
  out->clear();
  const std::vector<ModelBone>& sim = model.simBones;
  const std::vector<ModelBone>& drawn = model.bones;
  if (sim.empty() || drawn.size() < sim.size()) {
    out->assign(bones, bones + count);
    return;
  }
  const size_t ns = sim.size(), nd = drawn.size();
  const float sc = model.scale;  // (the frames' places are in world units, the skeletons' in the model's)
  // the simulation's bones: 0 at rest, 1 moved (its entry), 2 hidden (its entry as it is: a hidden bone says no pose)
  thread_local std::vector<unsigned char> state, drawnState;
  thread_local std::vector<const FrameBone*> given;
  thread_local std::vector<Vec3> place;
  thread_local std::vector<Quat> turn;  // (each drawn bone's turn from its rest, R)
  state.assign(ns, 0), given.assign(ns, nullptr);
  for (size_t k = 0; k < count; ++k)
    if (bones[k].bone < ns) state[bones[k].bone] = bones[k].hidden ? 2 : 1, given[bones[k].bone] = &bones[k];
  drawnState.assign(nd, 0), place.assign(nd, Vec3{}), turn.assign(nd, Quat{});
  auto simPlace = [&](size_t i) { return state[i] == 1 ? Vec3{given[i]->position[0], given[i]->position[1], given[i]->position[2]} : sim[i].position * sc; };
  auto simTurn = [&](size_t i) {
    return state[i] == 1 ? Quat{given[i]->orientation[0], given[i]->orientation[1], given[i]->orientation[2], given[i]->orientation[3]} : sim[i].rotation;
  };
  for (size_t j = 0; j < nd; ++j) {
    const ModelBone& d = drawn[j];
    const int p = d.parent >= 0 && static_cast<size_t>(d.parent) < j ? d.parent : -1;
    const unsigned char parentState = p >= 0 ? drawnState[static_cast<size_t>(p)] : 0;
    if (j >= ns) {  // a bone of the drawn model's own: on its parent
      if (parentState == 0) {
        place[j] = d.position * sc;
        continue;
      }
      drawnState[j] = parentState;
      const Quat R = turn[static_cast<size_t>(p)];
      place[j] = parentState == 2 ? place[static_cast<size_t>(p)] : place[static_cast<size_t>(p)] + Rotate(R, (d.position - drawn[static_cast<size_t>(p)].position) * sc);
      turn[j] = R;
      continue;
    }
    if (state[j] == 2) {  // hidden: its entry as the simulation's (its vertices at no size where that says)
      drawnState[j] = 2;
      place[j] = simPlace(j);  // (no pose: its children's own way below)
      continue;
    }
    if (state[j] == 0 && parentState != 1) {  // at rest, its parent too
      place[j] = d.position * sc;
      continue;
    }
    const ModelBone& s = sim[j];
    const Vec3 pj = simPlace(j);
    const Quat R = Mul(simTurn(j), Conjugate(s.rotation));
    Vec3 at;
    if (p < 0) {
      at = d.position * sc + (pj - s.position * sc);
    } else if (state[static_cast<size_t>(p)] != 2 && parentState != 2) {
      const size_t q = static_cast<size_t>(p);
      const Quat Rp = Mul(simTurn(q), Conjugate(sim[q].rotation));
      const Vec3 own = (pj - simPlace(q)) - Rotate(Rp, (s.position - sim[q].position) * sc);  // its own move against its parent
      at = place[q] + Rotate(turn[q], (d.position - drawn[q].position) * sc) + own;
    } else {  // (its parent hidden, and so its pose not said: the bone's own motion about the game's joint)
      at = pj + Rotate(R, (d.position - s.position) * sc);
    }
    drawnState[j] = 1;
    place[j] = at;
    turn[j] = R;
  }
  for (size_t j = 0; j < nd; ++j) {
    if (drawnState[j] == 0) continue;
    if (j < ns && state[j] == 2) {
      out->push_back(*given[j]);
      continue;
    }
    FrameBone f;
    f.bone = static_cast<uint32_t>(j);
    f.position[0] = place[j].x, f.position[1] = place[j].y, f.position[2] = place[j].z;
    if (drawnState[j] == 2) {
      f.hidden = true;
    } else {
      const Quat q = Mul(turn[j], drawn[j].rotation);
      f.orientation[0] = q.x, f.orientation[1] = q.y, f.orientation[2] = q.z, f.orientation[3] = q.w;
    }
    out->push_back(f);
  }
}

void DisplayPoses(ModelCache& models, Frame* frame) {
  if (!frame || frame->displayPosed) return;
  frame->displayPosed = true;
  if (!models.AnyDisplayModels() || !frame->blueprints) return;
  thread_local std::vector<FrameBone> in, out;
  for (FrameUnit& u : frame->units) {
    if (u.boneCount == 0 && u.nextBoneCount == 0) continue;  // (at rest: at rest in the drawn model too)
    const Model* m = models.DisplayModelOf(frame->blueprints, u.blueprint);
    if (!m) continue;
    auto carry = [&](uint32_t* first, uint32_t* count) {
      if (*count == 0 || static_cast<size_t>(*first) + *count > frame->bones.size()) return;
      in.assign(frame->bones.begin() + *first, frame->bones.begin() + *first + *count);
      DisplayPose(*m, in.data(), in.size(), &out);
      if (out.size() == in.size()) {
        std::copy(out.begin(), out.end(), frame->bones.begin() + *first);
      } else {
        *first = static_cast<uint32_t>(frame->bones.size());
        *count = static_cast<uint32_t>(out.size());
        frame->bones.insert(frame->bones.end(), out.begin(), out.end());
      }
    };
    const bool one = u.nextFirstBone == u.firstBone && u.nextBoneCount == u.boneCount;  // (no next beat: the same span)
    carry(&u.firstBone, &u.boneCount);
    if (one) u.nextFirstBone = u.firstBone, u.nextBoneCount = u.boneCount;
    else carry(&u.nextFirstBone, &u.nextBoneCount);
  }
}

}  // namespace render
