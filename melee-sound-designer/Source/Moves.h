#pragma once
#include <array>

// Everything specific to the fight lives in these tables. To add a move or a layer,
// add it to the enum and the table; parameters, slots, MIDI notes and the window follow.

enum Move { Jab, Cross, Uppercut, FrontKick, Roundhouse, SpinKick, Fall, Step,
            FromUp, FromDown, FromLeft, FromRight,   // the opponent's attacks, by where they come from
            numMoves };
constexpr int Shared = numMoves;          // sample bank used when a strike has no sample of its own
constexpr int numBanks = numMoves + 1;

enum class Outcome { Hit, Miss, Block };

struct MoveInfo
{
    const char* name;
    const char* id;          // parameter prefix, and the word looked for in file names
    const char* padButton;
    char key;                // 0 for none
    float contactMs;         // default time from press to contact
    float reach;             // how far away the opponent can be, 0..1
    float damage;
    bool strike;             // your punches and kicks: can miss or be blocked
    bool opponent = false;   // their attacks: heard coming, then landing or defended
    float pan = 0;           // -1..1
    float tellPitch = 0;     // default pitch of the layers you hear coming, in semitones

    bool usesShared() const { return strike || opponent; }   // plays the Shared bank when a slot is empty
};

inline const std::array<MoveInfo, numMoves> moves {{
    { "Jab",        "jab",   "X / Square",   'J',  90.0f, 0.50f,  6.0f, true  },
    { "Cross",      "cross", "Y / Triangle", 'I', 130.0f, 0.55f, 11.0f, true  },
    { "Uppercut",   "upper", "RB / R1",      'O', 160.0f, 0.40f, 14.0f, true  },
    { "Front kick", "front", "A / Cross",    'K', 170.0f, 0.75f, 12.0f, true  },
    { "Roundhouse", "round", "B / Circle",   'L', 210.0f, 0.70f, 17.0f, true  },
    { "Spin kick",  "spin",  "RT / R2",      'P', 330.0f, 0.80f, 24.0f, true  },
    { "Body fall",  "fall",  "View / Share", 'N', 420.0f, 0.0f,   0.0f, false },
    { "Footstep",   "step",  "Left stick",   'M',   0.0f, 0.0f,   0.0f, false },
    // Speakers can't place a sound above or below you, so up and down are told apart by pitch.
    { "From up",    "opp_up",    "D-pad up",    0, 800.0f, 0.0f, 12.0f, false, true,  0.0f,  7.0f },
    { "From down",  "opp_down",  "D-pad down",  0, 800.0f, 0.0f, 12.0f, false, true,  0.0f, -7.0f },
    { "From left",  "opp_left",  "D-pad left",  0, 800.0f, 0.0f, 12.0f, false, true, -0.9f,  0.0f },
    { "From right", "opp_right", "D-pad right", 0, 800.0f, 0.0f, 12.0f, false, true,  0.9f,  0.0f },
}};

enum Layer { Whoosh, Gi, Kiai, Impact, Body, Block, Reaction, numLayers };

struct LayerInfo
{
    const char* name;
    const char* id;
    const char* words;       // other words recognised in file names
    const char* hint;
    bool atContact;          // otherwise it starts with the press
    bool onHit, onMiss, onBlock;
    float level, timingMs, chance;   // defaults
};

inline const std::array<LayerInfo, numLayers> layers {{
    { "Whoosh",   "whoosh",   "swing swish swoosh air",      "Air. Peak lands on contact",   false, true,  true,  true,  0.7f,  0.0f, 1.0f },
    { "Gi",       "gi",       "cloth snap foley",            "Uniform snap, from the press", false, true,  true,  true,  0.6f,  0.0f, 1.0f },
    { "Kiai",     "kiai",     "shout voice yell",            "Your shout, from the press",   false, true,  true,  true,  0.7f,  0.0f, 0.35f },
    { "Impact",   "impact",   "hit smack punch kick slap",   "Skin and bone, on a hit",      true,  true,  false, false, 0.8f,  0.0f, 1.0f },
    { "Body",     "body",     "thud low weight",             "Low weight, on a hit",         true,  true,  false, false, 0.75f, 0.0f, 1.0f },
    { "Block",    "block",    "parry guard",                 "Forearm, when blocked",        true,  false, false, true,  0.8f,  0.0f, 1.0f },
    { "Reaction", "reaction", "grunt pain breath ugh",       "Opponent's voice, on a hit",   true,  true,  false, false, 0.7f, 60.0f, 0.6f },
}};

inline bool layerPlays (int layer, Outcome o)
{
    const auto& l = layers[(size_t) layer];
    return o == Outcome::Hit ? l.onHit : o == Outcome::Miss ? l.onMiss : l.onBlock;
}

// MIDI: hits from C2 (36). Each octave above plays the same moves another way:
// +12 swing only (a miss, or an opponent's attack coming), +24 blocked,
// +36 only the landing of a hit, +48 only the landing of a block.
constexpr int firstNote = 36;
static_assert (numMoves <= 12, "each octave holds one note per move");
inline int noteFor (int move, Outcome o, bool contactOnly = false)
{
    const int octave = ! contactOnly ? (int) o : o == Outcome::Block ? 4 : 3;
    return firstNote + move + 12 * octave;
}
inline bool moveForNote (int note, int& move, Outcome& outcome, bool& contactOnly)
{
    const int n = note - firstNote;
    if (n < 0 || n >= 60 || n % 12 >= numMoves) return false;
    move = n % 12;
    contactOnly = n >= 36;
    outcome = ! contactOnly ? (Outcome) (n / 12) : n >= 48 ? Outcome::Block : Outcome::Hit;
    return true;
}
