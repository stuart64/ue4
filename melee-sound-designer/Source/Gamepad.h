#pragma once
#include <juce_events/juce_events.h>
#include <functional>
#include "Moves.h"

struct SDL_Gamepad;

// Reads the first connected controller. JUCE has no gamepad support, so this uses SDL.
// Polled rather than event driven, so several plugin windows can share one controller.
class Gamepad : private juce::Timer
{
public:
    Gamepad();
    ~Gamepad() override;

    std::function<void (int move)> onMove;
    std::function<void (int move)> onDefend;    // FromUp, FromDown, FromLeft or FromRight
    std::function<void()> onRecord;
    std::function<void (juce::String name)> onConnectionChange;   // empty when unplugged

    float walk = 0;          // -1..1
    float power = 0;         // left trigger, 0..1
    bool guard = false;
    float bend = 0;          // right stick, -1..1
    juce::String name;

    void rumble (float strength, int ms);
    void poll();

private:
    void timerCallback() override { poll(); }
    void close();

    SDL_Gamepad* pad = nullptr;
    juce::uint32 lastButtons = 0;
    int scanCountdown = 0;
    bool ready = false;
};
