#pragma once
#include <algorithm>
#include <cmath>
#include <functional>
#include <vector>
#include "Moves.h"

// The rules of the fight: distance, blocking, stamina and knockdowns. No audio and no drawing.
// Whether a strike lands is settled at the press, so the engine can schedule the whole hit at once.
class Fight
{
public:
    std::function<void()> onStep;         // a footstep while moving
    std::function<void()> onKnockout;     // stamina ran out

    Outcome outcomeOf (int move, bool opponentGuards) const
    {
        const auto& m = moves[(size_t) move];
        if (! m.strike) return Outcome::Hit;
        if (isDown() || distance > m.reach) return Outcome::Miss;
        return opponentGuards ? Outcome::Block : Outcome::Hit;
    }

    void strike (int move, Outcome o, float power, float contactSeconds)
    {
        if (move == Fall) { downFor = contactSeconds + 1.2f; pending.clear(); combo = 0; return; }
        if (moves[(size_t) move].strike) pending.push_back ({ move, o, power, contactSeconds });
    }

    // walk: -1 steps away, 1 steps in.
    void update (float dt, float walk, bool knockdowns)
    {
        const float before = distance;
        distance = std::clamp (distance - walk * dt * 0.6f, 0.2f, 1.0f);
        travelled += std::abs (distance - before);
        if (travelled > 0.2f) { travelled = 0; if (onStep) onStep(); }

        if (downFor > 0 && (downFor -= dt) <= 0) { downFor = 0; stamina = 100; }
        if ((sinceHit += dt) > 1.2f) combo = 0;

        bool knockedOut = false;
        for (auto& p : pending)
            if ((p.time -= dt) <= 0) knockedOut |= land (p, knockdowns);
        pending.erase (std::remove_if (pending.begin(), pending.end(), [] (auto& p) { return p.time <= 0; }), pending.end());
        if (knockedOut && onKnockout) onKnockout();
    }

    bool isDown() const { return downFor > 0; }
    float distance = 0.35f;               // 0.2 is chest to chest, 1 is out of reach of everything
    float stamina = 100;
    int combo = 0;

private:
    struct Pending { int move; Outcome outcome; float power, time; };

    bool land (const Pending& p, bool knockdowns)
    {
        if (p.outcome != Outcome::Hit || isDown()) return false;
        ++combo;
        sinceHit = 0;
        stamina = std::max (0.0f, stamina - moves[(size_t) p.move].damage * (0.4f + p.power));
        if (stamina > 0) return false;
        if (! knockdowns) { stamina = 100; return false; }
        return true;
    }

    std::vector<Pending> pending;
    float travelled = 0, downFor = 0, sinceHit = 10;
};
