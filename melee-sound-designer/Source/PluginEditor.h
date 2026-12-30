#pragma once
#include <set>
#include "Fight.h"
#include "Gamepad.h"
#include "PluginProcessor.h"

class MeleeLook : public juce::LookAndFeel_V4
{
public:
    MeleeLook();
    void drawLinearSlider (juce::Graphics&, int, int, int, int, float, float, float, juce::Slider::SliderStyle, juce::Slider&) override;
    void drawButtonBackground (juce::Graphics&, juce::Button&, const juce::Colour&, bool, bool) override;
    juce::Font getTextButtonFont (juce::TextButton&, int) override { return juce::FontOptions (14.0f); }
    juce::Label* createSliderTextBox (juce::Slider&) override;
};

// One layer of the selected move: a slot for recordings and six controls.
class LayerRow : public juce::Component, public juce::FileDragAndDropTarget
{
public:
    LayerRow (MeleeProcessor&, int layer, std::function<void (MeleeProcessor::LoadResult)> onLoad);
    void show (int bank);
    void refresh();

    void paint (juce::Graphics&) override;
    void resized() override;
    bool isInterestedInFileDrag (const juce::StringArray&) override { return true; }
    void fileDragEnter (const juce::StringArray&, int, int) override { dragging = true; repaint(); }
    void fileDragExit (const juce::StringArray&) override { dragging = false; repaint(); }
    void filesDropped (const juce::StringArray&, int, int) override;

    static constexpr int nameWidth = 218, slotWidth = 250;
    static constexpr std::array<const char*, 6> controlIds { "level", "pitch", "length", "timing", "random", "chance" };

private:
    void load (const juce::StringArray&);

    MeleeProcessor& processor;
    const int layer;
    int bank = Shared;
    bool dragging = false;
    std::function<void (MeleeProcessor::LoadResult)> onLoad;
    juce::TextButton slot, clear { "Clear" };
    std::array<juce::Slider, 6> sliders;
    std::array<std::unique_ptr<juce::SliderParameterAttachment>, 6> attachments;
    std::unique_ptr<juce::FileChooser> chooser;
};

class MeleeEditor : public juce::AudioProcessorEditor, private juce::Timer
{
public:
    explicit MeleeEditor (MeleeProcessor&);
    ~MeleeEditor() override;

    void paint (juce::Graphics&) override;
    void resized() override;
    bool keyPressed (const juce::KeyPress&) override;
    bool keyStateChanged (bool) override;

private:
    void timerCallback() override;
    void attack (int move);
    void perform (const Hit&);
    void defend (int move);
    void select (int bank);
    void toggleRecording();
    void report (const MeleeProcessor::LoadResult&);
    void say (const juce::String& s) { message.setText (s, juce::dontSendNotification); }

    MeleeProcessor& processor;
    MeleeLook look;
    Gamepad pad;
    Fight fight;
    juce::Random random;
    juce::String padName;
    std::set<int> heldKeys;
    double lastTick = 0;
    bool tookFocus = false;

    juce::OwnedArray<juce::TextButton> tabs;
    juce::OwnedArray<LayerRow> rows;
    juce::TextButton loadFolder { "Load sample folder" }, record { "Record" }, knockdowns { "Knockdowns" }, follow { "Follow" };
    juce::Slider contact, guard, attacks, room, output;
    std::unique_ptr<juce::SliderParameterAttachment> contactAttachment, guardAttachment, attacksAttachment, roomAttachment, outputAttachment;
    std::unique_ptr<juce::ButtonParameterAttachment> knockdownAttachment;
    juce::Label message, status;
    juce::TooltipWindow tooltips { this };
    std::unique_ptr<juce::FileChooser> chooser;
    juce::String lastHit { "Ready" };
};
