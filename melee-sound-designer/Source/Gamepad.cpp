#include "Gamepad.h"
#include <SDL3/SDL.h>

Gamepad::Gamepad()
{
    SDL_SetHint (SDL_HINT_JOYSTICK_ALLOW_BACKGROUND_EVENTS, "1");
    SDL_SetHint (SDL_HINT_NO_SIGNAL_HANDLERS, "1");
    SDL_SetHint (SDL_HINT_JOYSTICK_THREAD, "1");
    ready = SDL_InitSubSystem (SDL_INIT_GAMEPAD);
    if (ready) startTimer (4);
}

Gamepad::~Gamepad()
{
    stopTimer();
    if (pad != nullptr) SDL_CloseGamepad (pad);
    if (ready) SDL_QuitSubSystem (SDL_INIT_GAMEPAD);
}

void Gamepad::close()
{
    SDL_CloseGamepad (pad);
    pad = nullptr;
    walk = power = bend = 0;
    guard = false;
    lastButtons = 0;
    name.clear();
    if (onConnectionChange) onConnectionChange ({});
}

void Gamepad::rumble (float strength, int ms)
{
    if (pad != nullptr)
        SDL_RumbleGamepad (pad, (Uint16) (strength * 65535.0f), (Uint16) (strength * strength * 65535.0f), (Uint32) ms);
}

void Gamepad::poll()
{
    if (! ready) return;
    SDL_UpdateGamepads();
    SDL_FlushEvents (SDL_EVENT_FIRST, SDL_EVENT_LAST);   // state is read directly, so nothing drains the queue otherwise

    if (pad != nullptr && ! SDL_GamepadConnected (pad)) close();
    if (pad == nullptr)
    {
        if (--scanCountdown > 0) return;
        scanCountdown = 60;
        int count = 0;
        if (auto* ids = SDL_GetGamepads (&count))
        {
            if (count > 0) pad = SDL_OpenGamepad (ids[0]);
            SDL_free (ids);
        }
        if (pad == nullptr) return;
        name = juce::String::fromUTF8 (SDL_GetGamepadName (pad));
        if (name.isEmpty()) name = "Controller";
        if (onConnectionChange) onConnectionChange (name);
    }

    const auto axis = [this] (SDL_GamepadAxis a)
    {
        const float v = (float) SDL_GetGamepadAxis (pad, a) / 32767.0f;
        return std::abs (v) < 0.16f ? 0.0f : juce::jlimit (-1.0f, 1.0f, v);
    };
    const auto button = [this] (SDL_GamepadButton b) { return SDL_GetGamepadButton (pad, b); };

    walk = axis (SDL_GAMEPAD_AXIS_LEFTX);
    power = axis (SDL_GAMEPAD_AXIS_LEFT_TRIGGER);
    guard = button (SDL_GAMEPAD_BUTTON_LEFT_SHOULDER);
    bend = axis (SDL_GAMEPAD_AXIS_RIGHTX);

    constexpr int record = numMoves;
    const bool wasSpin = (lastButtons & (1u << SpinKick)) != 0;
    const std::pair<int, bool> states[] {
        { Jab,        button (SDL_GAMEPAD_BUTTON_WEST) },
        { Cross,      button (SDL_GAMEPAD_BUTTON_NORTH) },
        { Uppercut,   button (SDL_GAMEPAD_BUTTON_RIGHT_SHOULDER) },
        { FrontKick,  button (SDL_GAMEPAD_BUTTON_SOUTH) },
        { Roundhouse, button (SDL_GAMEPAD_BUTTON_EAST) },
        { SpinKick,   axis (SDL_GAMEPAD_AXIS_RIGHT_TRIGGER) > (wasSpin ? 0.25f : 0.4f) },
        { Fall,       button (SDL_GAMEPAD_BUTTON_BACK) },
        { FromUp,     button (SDL_GAMEPAD_BUTTON_DPAD_UP) },
        { FromDown,   button (SDL_GAMEPAD_BUTTON_DPAD_DOWN) },
        { FromLeft,   button (SDL_GAMEPAD_BUTTON_DPAD_LEFT) },
        { FromRight,  button (SDL_GAMEPAD_BUTTON_DPAD_RIGHT) },
        { record,     button (SDL_GAMEPAD_BUTTON_START) },
    };
    juce::uint32 now = 0;
    for (auto& [index, down] : states)
        if (down) now |= 1u << index;

    const auto pressed = now & ~lastButtons;
    lastButtons = now;
    for (int m = 0; m < numMoves; ++m)
        if ((pressed & (1u << m)) != 0)
            if (auto& handler = moves[(size_t) m].opponent ? onDefend : onMove) handler (m);
    if ((pressed & (1u << record)) != 0 && onRecord) onRecord();
}
