cmake_minimum_required(VERSION 3.22)
project(MeleeSoundDesigner VERSION 1.0.0 LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(CMAKE_OSX_DEPLOYMENT_TARGET "10.15" CACHE STRING "")
if(APPLE)
  enable_language(OBJC OBJCXX)
endif()

include(FetchContent)
FetchContent_Declare(juce URL https://github.com/juce-framework/JUCE/archive/refs/tags/8.0.10.tar.gz DOWNLOAD_EXTRACT_TIMESTAMP TRUE)
FetchContent_Declare(sdl3 URL https://github.com/libsdl-org/SDL/archive/refs/tags/release-3.2.20.tar.gz DOWNLOAD_EXTRACT_TIMESTAMP TRUE)

# SDL is only here to read gamepads, so everything else is switched off.
set(SDL_SHARED OFF CACHE BOOL "" FORCE)
set(SDL_STATIC ON CACHE BOOL "" FORCE)
set(SDL_TEST_LIBRARY OFF CACHE BOOL "" FORCE)
set(SDL_AUDIO OFF CACHE BOOL "" FORCE)
set(SDL_VIDEO OFF CACHE BOOL "" FORCE)
set(SDL_RENDER OFF CACHE BOOL "" FORCE)
set(SDL_GPU OFF CACHE BOOL "" FORCE)
set(SDL_CAMERA OFF CACHE BOOL "" FORCE)
set(SDL_INSTALL OFF CACHE BOOL "" FORCE)
set(SDL_UNIX_CONSOLE_BUILD ON CACHE BOOL "" FORCE)
FetchContent_MakeAvailable(juce sdl3)

set(MELEE_FORMATS Standalone VST3)
if(APPLE)
  list(APPEND MELEE_FORMATS AU)
endif()

juce_add_plugin(Melee
  PRODUCT_NAME "Melee"
  COMPANY_NAME "Melee Audio"
  BUNDLE_ID com.meleeaudio.melee
  PLUGIN_MANUFACTURER_CODE Mlee
  PLUGIN_CODE Mel1
  FORMATS ${MELEE_FORMATS}
  IS_SYNTH TRUE
  NEEDS_MIDI_INPUT TRUE
  NEEDS_MIDI_OUTPUT TRUE
  VST3_CATEGORIES Instrument Synth
  AU_MAIN_TYPE kAudioUnitType_MusicDevice
  COPY_PLUGIN_AFTER_BUILD FALSE)

target_sources(Melee PRIVATE
  Source/Engine.cpp Source/Gamepad.cpp
  Source/PluginProcessor.cpp Source/PluginEditor.cpp)
target_compile_definitions(Melee PUBLIC
  JUCE_WEB_BROWSER=0 JUCE_USE_CURL=0 JUCE_VST3_CAN_REPLACE_VST2=0)
target_link_libraries(Melee
  PRIVATE juce::juce_audio_utils juce::juce_dsp SDL3::SDL3-static
  PUBLIC juce::juce_recommended_config_flags juce::juce_recommended_warning_flags)

option(MELEE_TESTS "Build the test program" OFF)
if(MELEE_TESTS)
  juce_add_console_app(MeleeTests)
  target_sources(MeleeTests PRIVATE Tests/Tests.cpp)
  target_link_libraries(MeleeTests PRIVATE Melee SDL3::SDL3-static juce::juce_audio_utils juce::juce_dsp)
  target_include_directories(MeleeTests PRIVATE Source)
  target_compile_definitions(MeleeTests PRIVATE JUCE_WEB_BROWSER=0 JUCE_USE_CURL=0)
  enable_testing()
  add_test(NAME melee COMMAND MeleeTests)
endif()
