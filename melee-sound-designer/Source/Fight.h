#pragma once
#include <algorithm>
#include <cmath>
#include <functional>
#include <vector>
#include "Moves.h"

// The rules of the fight: distance, blocking, stamina, knockdowns and the opponent's own attacks. No audio and no drawing.
// Whether a strike lands is settled at the press, so the engine can schedule the whole hit at once.
class Fight
{
public:
    std::function<void()> onStep;         // a footstep while moving
    std::function<void()> onKnockout;     // the opponent's stamina ran out
    std::function<float (int move)> onTell;                  // an attack begins: returns seconds until it lands
    std::function<void (int move, bool defended)> onLanding;
    std::function<void()> onPlayerDown;

    Outcome outcomeOf (int move, bool opponentGuards) const
    {
        const auto& m = moves[(size_t) move];
        if (! m.strike) return Outcome::Hit;
        if (isDown() || distance > m.reach) return Outcome::Miss;
        return opponentGuards && opening <= 0 ? Outcome::Block : Outcome::Hit;
    }

    void strike (int move, Outcome o, float power, float contactSeconds)
    {
        if (move == Fall) { downFor = contactSeconds + 1.2f; pending.clear(); combo = 0; return; }
        if (moves[(size_t) move].strike) pending.push_back ({ move, o, power, contactSeconds });
    }

    // The opponent only fights while you do, so an open window never makes noise by itself.
    void playerActed() { sinceInput = 0; }

    void beginAttack (int move)
    {
        if (incoming >= 0 || isDown() || playerDownFor > 0) return;
        incoming = move;
        answer = -1;
        landsIn = onTell ? onTell (move) : 0.8f;
    }

    // Your first answer counts, so mashing every direction doesn't work.
    void defend (int move) { if (incoming >= 0 && answer < 0) answer = move; }

    // aggression: 0 never attacks, 1 attacks almost without pause. dice: 0..1, fresh each call.
    void updateOpponent (float dt, float aggression, float dice, float dice2)
    {
        sinceInput += dt;
        opening = std::max (0.0f, opening - dt);
        if (playerDownFor > 0 && (playerDownFor -= dt) <= 0) { playerDownFor = 0; playerStamina = 100; }

        if (incoming >= 0)
        {
            if (isDown()) { incoming = -1; return; }     // you got there first
            if ((landsIn -= dt) > 0) return;
            const int move = incoming;
            const bool defended = answer == move;
            incoming = -1;
            if (defended) opening = 1.0f;                // no guard for a moment: hit back
            else          playerStamina = std::max (0.0f, playerStamina - moves[(size_t) move].damage);
            if (onLanding) onLanding (move, defended);
            if (playerStamina <= 0) { playerDownFor = 2.0f; if (onPlayerDown) onPlayerDown(); }
            return;
        }
        if (aggression <= 0 || sinceInput > 8.0f || isDown() || playerDownFor > 0) { wait = 1.0f; return; }
        if ((wait -= dt * (0.15f + aggression * 1.35f)) > 0) return;
        wait = 0.5f + dice;
        beginAttack (FromUp + std::min (3, (int) (dice2 * 4.0f)));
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
    float playerStamina = 100;
    float opening = 0;                    // seconds left in which the opponent can't block
    bool isPlayerDown() const { return playerDownFor > 0; }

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
    int incoming = -1, answer = -1;
    float landsIn = 0, wait = 1, sinceInput = 100, playerDownFor = 0;
    float travelled = 0, downFor = 0, sinceHit = 10;
};
