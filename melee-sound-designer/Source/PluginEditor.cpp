#include "PluginEditor.h"

namespace
{
    const juce::Colour ground { 0xff20262b }, panel { 0xff2b3339 }, well { 0xff171c20 },
                       ink { 0xffe6e9ea }, quiet { 0xff98a5ad }, accent { 0xffd9482f }, fill { 0xff4d6370 };
    constexpr int margin = 20, rowHeight = 46, rowsTop = 224;

    void setUp (juce::Slider& s)
    {
        s.setColour (juce::Slider::textBoxOutlineColourId, juce::Colours::transparentBlack);
        s.setSliderStyle (juce::Slider::LinearBar);
        s.setWantsKeyboardFocus (false);
        s.setMouseClickGrabsKeyboardFocus (false);
    }
    void setUp (juce::Button& b)
    {
        b.setWantsKeyboardFocus (false);
        b.setMouseClickGrabsKeyboardFocus (false);
    }
}

MeleeLook::MeleeLook()
{
    setColour (juce::ResizableWindow::backgroundColourId, ground);
    setColour (juce::TextButton::buttonColourId, panel);
    setColour (juce::TextButton::buttonOnColourId, accent);
    setColour (juce::TextButton::textColourOffId, ink);
    setColour (juce::TextButton::textColourOnId, juce::Colours::white);
    setColour (juce::Slider::textBoxTextColourId, ink);
    setColour (juce::Slider::textBoxOutlineColourId, juce::Colours::transparentBlack);
    setColour (juce::Label::textColourId, ink);
}

void MeleeLook::drawLinearSlider (juce::Graphics& g, int x, int y, int w, int h, float pos, float, float, juce::Slider::SliderStyle, juce::Slider& s)
{
    const auto area = juce::Rectangle<int> (x, y, w, h).toFloat();
    g.setColour (well);
    g.fillRect (area);
    // Bars grow from zero, so pitch and timing read as up or down at a glance.
    const float zero = s.getMinimum() < 0 ? (float) x + (float) s.valueToProportionOfLength (0.0) * (float) w : (float) x;
    g.setColour (fill);
    g.fillRect (juce::Rectangle<float>::leftTopRightBottom (juce::jmin (zero, pos), area.getY(), juce::jmax (zero, pos), area.getBottom()));
}

void MeleeLook::drawButtonBackground (juce::Graphics& g, juce::Button& b, const juce::Colour& c, bool over, bool down)
{
    g.setColour (down ? c.brighter (0.25f) : over ? c.brighter (0.1f) : c);
    g.fillRoundedRectangle (b.getLocalBounds().toFloat(), 3.0f);
}

juce::Label* MeleeLook::createSliderTextBox (juce::Slider& s)
{
    auto* l = LookAndFeel_V4::createSliderTextBox (s);
    l->setFont (juce::FontOptions (13.0f));
    return l;
}

//==============================================================================
LayerRow::LayerRow (MeleeProcessor& p, int l, std::function<void (MeleeProcessor::LoadResult)> loaded)
    : processor (p), layer (l), onLoad (std::move (loaded))
{
    for (auto& s : sliders) { setUp (s); addAndMakeVisible (s); }
    setUp (slot);
    setUp (clear);
    addAndMakeVisible (slot);
    addChildComponent (clear);

    slot.onClick = [this]
    {
        chooser = std::make_unique<juce::FileChooser> ("Choose one or more recordings", juce::File(), "*.wav;*.aif;*.aiff;*.flac;*.ogg;*.mp3");
        chooser->launchAsync (juce::FileBrowserComponent::openMode | juce::FileBrowserComponent::canSelectFiles | juce::FileBrowserComponent::canSelectMultipleItems,
                              [this] (const juce::FileChooser& c)
                              {
                                  juce::StringArray paths;
                                  for (auto& f : c.getResults()) paths.add (f.getFullPathName());
                                  if (! paths.isEmpty()) load (paths);
                              });
    };
    clear.onClick = [this] { processor.setSamples (bank, layer, {}); refresh(); };
}

void LayerRow::load (const juce::StringArray& paths)
{
    const auto result = processor.setSamples (bank, layer, paths);
    refresh();
    onLoad (result);
}

void LayerRow::filesDropped (const juce::StringArray& files, int, int)
{
    dragging = false;
    juce::StringArray paths;
    for (auto& f : files)
    {
        if (juce::File (f).isDirectory())
            for (auto& child : juce::File (f).findChildFiles (juce::File::findFiles, true, "*.wav;*.aif;*.aiff;*.flac;*.ogg;*.mp3"))
                paths.add (child.getFullPathName());
        else
            paths.add (f);
    }
    if (! paths.isEmpty()) load (paths);
    repaint();
}

void LayerRow::show (int newBank)
{
    bank = newBank;
    for (size_t i = 0; i < sliders.size(); ++i)
    {
        attachments[i].reset();
        sliders[i].setVisible (bank != Shared);
        if (bank != Shared)
        {
            auto* parameter = processor.state.getParameter (MeleeProcessor::paramId (bank, layer, controlIds[i]));
            attachments[i] = std::make_unique<juce::SliderParameterAttachment> (*parameter, sliders[i]);
            sliders[i].setDoubleClickReturnValue (true, parameter->convertFrom0to1 (parameter->getDefaultValue()));
        }
    }
    refresh();
}

void LayerRow::refresh()
{
    const auto files = processor.sampleFiles (bank, layer), missing = processor.missingFiles (bank, layer);
    const auto shared = processor.sampleFiles (Shared, layer);
    const auto count = [] (int n, const char* what) { return juce::String (n) + " " + what + (n == 1 ? "" : "s"); };

    juce::String text;
    if (files.size() == 1)      text = juce::File (files[0]).getFileName();
    else if (files.size() > 1)  text = count (files.size(), "sample");
    else if (missing.isEmpty()) text = bank != Shared && moves[(size_t) bank].usesShared() && ! shared.isEmpty()
                                         ? "Shared (" + juce::String (shared.size()) + ")" : "Drop samples here";
    if (! missing.isEmpty()) text << (text.isEmpty() ? "" : ", ") << count (missing.size(), "file") << " missing";

    slot.setButtonText (text);
    auto all = files;
    all.addArray (missing);
    slot.setTooltip (all.joinIntoString ("\n"));
    slot.setColour (juce::TextButton::textColourOffId, ! missing.isEmpty() ? accent.brighter (0.4f) : files.isEmpty() ? quiet : ink);
    clear.setVisible (! files.isEmpty() || ! missing.isEmpty());
    resized();
    repaint();
}

void LayerRow::paint (juce::Graphics& g)
{
    g.setColour (ink);
    g.setFont (juce::FontOptions (16.0f));
    g.drawText (layers[(size_t) layer].name, 0, 4, nameWidth, 19, juce::Justification::centredLeft);
    g.setColour (quiet);
    g.setFont (juce::FontOptions (12.5f));
    juce::String hint = layers[(size_t) layer].hint;
    if (bank != Shared && moves[(size_t) bank].opponent)   // the same layers, heard from the other side
        hint = layer == Kiai ? "Their shout, as a warning" : layer == Reaction ? "Your own voice, when hit"
             : layer == Block ? "Forearm, when you defend" : layer == Gi ? "Their uniform, as a warning"
             : layer == Whoosh ? "The attack coming" : layer == Impact ? "Skin and bone, when you're hit" : "Low weight, when you're hit";
    g.drawText (hint, 0, 22, nameWidth, 17, juce::Justification::centredLeft);
    if (dragging) { g.setColour (accent); g.drawRect (slot.getBounds().expanded (2), 2); }
}

void LayerRow::resized()
{
    auto area = getLocalBounds().reduced (0, 7);
    area.removeFromLeft (nameWidth);
    auto slotArea = area.removeFromLeft (slotWidth);
    if (clear.isVisible()) { clear.setBounds (slotArea.removeFromRight (52)); slotArea.removeFromRight (4); }
    slot.setBounds (slotArea);
    const float w = (float) area.getWidth() / (float) sliders.size();
    for (size_t i = 0; i < sliders.size(); ++i)
        sliders[i].setBounds (area.withX (area.getX() + (int) (w * (float) i)).withWidth ((int) w).withTrimmedLeft (8));
}

//==============================================================================
MeleeEditor::MeleeEditor (MeleeProcessor& p) : AudioProcessorEditor (p), processor (p)
{
    setLookAndFeel (&look);
    setWantsKeyboardFocus (true);

    for (int b = 0; b < numBanks; ++b)
    {
        const int bank = b == 0 ? Shared : b - 1;    // Shared sits first
        auto* tab = tabs.add (new juce::TextButton (bank == Shared ? "Shared" : moves[(size_t) bank].name));
        setUp (*tab);
        tab->setTooltip (bank == Shared ? "Samples used by any strike whose own slot is empty" : moves[(size_t) bank].opponent ? "Click to hear the opponent attack" : "Click to play");
        tab->onClick = [this, bank] { select (bank); if (bank == Shared) return;
            if (moves[(size_t) bank].opponent) fight.beginAttack (bank); else attack (bank); };
        addAndMakeVisible (tab);
    }
    for (int l = 0; l < numLayers; ++l)
        addAndMakeVisible (rows.add (new LayerRow (processor, l, [this] (auto r) { report (r); })));

    for (auto* b : { &loadFolder, &record, &knockdowns, &follow }) { setUp (*b); addAndMakeVisible (b); }
    knockdowns.setClickingTogglesState (true);
    knockdowns.setTooltip ("The opponent falls when stamina runs out");
    follow.setClickingTogglesState (true);
    for (auto* b : { &knockdowns, &follow }) b->setColour (juce::TextButton::buttonOnColourId, fill);
    follow.setToggleState (true, juce::dontSendNotification);
    follow.setTooltip ("Show each move's controls as you play it");
    knockdownAttachment = std::make_unique<juce::ButtonParameterAttachment> (*processor.state.getParameter ("knockdowns"), knockdowns);

    const auto attach = [&] (juce::Slider& s, const char* id)
    {
        setUp (s);
        addAndMakeVisible (s);
        return std::make_unique<juce::SliderParameterAttachment> (*processor.state.getParameter (id), s);
    };
    guardAttachment = attach (guard, "guard");
    attacksAttachment = attach (attacks, "attacks");
    attacks.setTooltip ("How often the opponent attacks. They wait until you make a move");
    roomAttachment = attach (room, "room");
    outputAttachment = attach (output, "output");
    setUp (contact);
    addChildComponent (contact);

    message.setFont (juce::FontOptions (13.5f));
    message.setColour (juce::Label::textColourId, quiet);
    message.setJustificationType (juce::Justification::centredRight);
    status.setFont (juce::FontOptions (20.0f));
    addAndMakeVisible (message);
    addAndMakeVisible (status);
    say ("Load a folder, or drop samples on the slots. Until then you hear guide sounds.");

    loadFolder.onClick = [this]
    {
        chooser = std::make_unique<juce::FileChooser> ("Choose a folder of samples");
        chooser->launchAsync (juce::FileBrowserComponent::openMode | juce::FileBrowserComponent::canSelectDirectories,
                              [this] (const juce::FileChooser& c) { if (c.getResult().isDirectory()) report (processor.loadFolder (c.getResult())); });
    };
    record.onClick = [this] { toggleRecording(); };
    if (processor.isRecording()) record.setButtonText ("Stop recording");

    pad.onMove = [this] (int m) { attack (m); };
    pad.onDefend = [this] (int m) { defend (m); };
    pad.onRecord = [this] { toggleRecording(); };
    pad.onConnectionChange = [this] (juce::String name) { padName = name; repaint(); };
    fight.onStep = [this] { perform ({ Step, Outcome::Hit, 0.5f }); };
    fight.onKnockout = [this] { perform ({ Fall, Outcome::Hit, 0.8f }); };

    // You hear the attack coming at once; whether it lands is only known when it arrives.
    fight.onTell = [this] (int m)
    {
        processor.play ({ m, Outcome::Miss, 0.7f });
        return processor.contactMs (m) * 0.001f;
    };
    fight.onLanding = [this] (int m, bool defended)
    {
        Hit hit { m, defended ? Outcome::Block : Outcome::Hit, 0.7f };
        hit.contactOnly = true;
        processor.play (hit);
        pad.rumble (defended ? 0.3f : 1.0f, defended ? 80 : 220);
        lastHit = juce::String (defended ? "Defended: " : "You're hit: ") + juce::String (moves[(size_t) m].name).toLowerCase();
    };
    fight.onPlayerDown = [this]
    {
        processor.play ({ Fall, Outcome::Hit, 0.9f });
        lastHit = "You're down";
    };

    select (processor.selectedBank);
    setSize (1120, 688);
    lastTick = juce::Time::getMillisecondCounterHiRes();
    startTimerHz (60);
}

MeleeEditor::~MeleeEditor()
{
    stopTimer();
    setLookAndFeel (nullptr);
}

void MeleeEditor::defend (int move)
{
    fight.playerActed();
    fight.defend (move);
}

void MeleeEditor::attack (int move)
{
    fight.playerActed();
    const bool strike = moves[(size_t) move].strike;
    const bool guards = pad.guard || heldKeys.count ('G') > 0 || random.nextFloat() < (float) guard.getValue();
    Hit hit;
    hit.move = move;
    hit.outcome = fight.outcomeOf (move, guards);
    hit.power = strike ? 0.6f + 0.4f * juce::jmax (pad.power, juce::ModifierKeys::currentModifiers.isShiftDown() ? 1.0f : 0.0f) : 0.6f;
    hit.bend = pad.bend * 12.0f;
    perform (hit);
    if (follow.getToggleState() && processor.selectedBank != move) select (move);
}

void MeleeEditor::perform (const Hit& hit)
{
    processor.play (hit);
    const float seconds = processor.contactMs (hit.move) * 0.001f;
    fight.strike (hit.move, hit.outcome, hit.power, seconds);
    if (hit.move != Step)
        lastHit = juce::String (moves[(size_t) hit.move].name)
                + (! moves[(size_t) hit.move].strike ? "" : hit.outcome == Outcome::Hit ? ", hit" : hit.outcome == Outcome::Block ? ", blocked" : ", missed");
    if (hit.outcome != Outcome::Miss && hit.move != Step)
        juce::Timer::callAfterDelay (juce::roundToInt (seconds * 1000.0f), [safe = juce::Component::SafePointer<MeleeEditor> (this), hit]
        {
            if (safe != nullptr) safe->pad.rumble (hit.outcome == Outcome::Block ? 0.35f : hit.power, 110);
        });
}

void MeleeEditor::select (int bank)
{
    processor.selectedBank = bank;
    for (int i = 0; i < tabs.size(); ++i)
        tabs[i]->setToggleState ((i == 0 ? Shared : i - 1) == bank, juce::dontSendNotification);
    for (auto* r : rows) r->show (bank);
    contactAttachment.reset();
    contact.setVisible (bank != Shared);
    if (bank != Shared)
        contactAttachment = std::make_unique<juce::SliderParameterAttachment> (*processor.state.getParameter (MeleeProcessor::contactId (bank)), contact);
    repaint();
}

void MeleeEditor::toggleRecording()
{
    if (processor.isRecording())
    {
        const auto file = processor.stopRecording();
        say ("Saved " + file.getFullPathName());
    }
    else if (const auto error = processor.startRecording(); error.isNotEmpty())
        say (error);
    else
        say ("Recording...");
    record.setButtonText (processor.isRecording() ? "Stop recording" : "Record");
    record.setToggleState (processor.isRecording(), juce::dontSendNotification);
}

void MeleeEditor::report (const MeleeProcessor::LoadResult& r)
{
    juce::String s;
    s << "Loaded " << r.loaded << (r.loaded == 1 ? " sample" : " samples");
    if (! r.unmatched.isEmpty()) s << ". " << r.unmatched.size() << " skipped, no layer in the name: " << r.unmatched[0];
    if (! r.failed.isEmpty())    s << ". " << r.failed.size() << " silent or unreadable: " << juce::File (r.failed[0]).getFileName();
    say (s);
    for (auto* row : rows) row->refresh();
}

void MeleeEditor::timerCallback()
{
    const double now = juce::Time::getMillisecondCounterHiRes();
    const float dt = (float) juce::jmin (0.1, (now - lastTick) * 0.001);
    lastTick = now;

    // The app is played from the keyboard straight away. In a DAW, keys stay with the host until you click.
    if (! tookFocus && isShowing() && juce::JUCEApplicationBase::isStandaloneApp())
    {
        grabKeyboardFocus();
        tookFocus = hasKeyboardFocus (true);
    }

    float walk = pad.walk;
    if (heldKeys.count ('A') > 0) walk = -1;
    if (heldKeys.count ('D') > 0) walk = 1;
    if (std::abs (walk) > 0.0f) fight.playerActed();
    fight.update (dt, walk, knockdowns.getToggleState());
    fight.updateOpponent (dt, (float) attacks.getValue(), random.nextFloat(), random.nextFloat());

    for (Hit hit; processor.nextMidiHit (hit);)
        if (hit.move != Step)
        {
            fight.strike (hit.move, hit.outcome, hit.power, processor.contactMs (hit.move) * 0.001f);
            lastHit = juce::String (moves[(size_t) hit.move].name) + " (MIDI)";
        }

    int inReach = 0;
    for (auto& m : moves) inReach += m.strike && fight.distance <= m.reach ? 1 : 0;
    juce::String s = lastHit;
    s << "     You: " << (fight.isPlayerDown() ? "down" : juce::String (juce::roundToInt (fight.playerStamina)) + " %")
      << "     Opponent: " << (fight.isDown() ? "down" : juce::String (juce::roundToInt (fight.stamina)) + " %")
      << "     Range: " << (inReach == 6 ? "close" : inReach == 0 ? "out of reach" : "kicks only");
    if (inReach < 6 && fight.distance <= moves[Cross].reach) s = s.replace ("kicks only", "no uppercut");
    if (fight.combo > 1) s << "     " << fight.combo << " hits";
    status.setText (s, juce::dontSendNotification);
}

bool MeleeEditor::keyPressed (const juce::KeyPress& key)
{
    if (key.getModifiers().isCommandDown() || key.getModifiers().isAltDown()) return false;
    for (auto [arrow, move] : { std::pair (juce::KeyPress::upKey, (int) FromUp), { juce::KeyPress::downKey, (int) FromDown },
                                { juce::KeyPress::leftKey, (int) FromLeft }, { juce::KeyPress::rightKey, (int) FromRight } })
        if (key.getKeyCode() == arrow) { if (heldKeys.insert (arrow).second) defend (move); return true; }

    const int code = juce::CharacterFunctions::toUpperCase ((juce::juce_wchar) key.getKeyCode());
    const bool isNew = heldKeys.insert (code).second;     // ignore auto-repeat
    if (code == 'A' || code == 'D' || code == 'G') return true;
    if (code == 'R') { if (isNew) toggleRecording(); return true; }
    for (int m = 0; m < numMoves; ++m)
        if (moves[(size_t) m].key != 0 && code == moves[(size_t) m].key) { if (isNew) attack (m); return true; }
    heldKeys.erase (code);
    return false;
}

bool MeleeEditor::keyStateChanged (bool)
{
    for (auto it = heldKeys.begin(); it != heldKeys.end();)
        it = juce::KeyPress::isKeyCurrentlyDown (*it) ? std::next (it) : heldKeys.erase (it);
    return false;
}

void MeleeEditor::paint (juce::Graphics& g)
{
    g.fillAll (ground);
    g.setColour (ink);
    g.setFont (juce::FontOptions (24.0f, juce::Font::bold));
    g.drawText ("Melee", margin, 14, 90, 32, juce::Justification::centredLeft);
    g.setFont (juce::FontOptions (14.0f));
    g.setColour (padName.isEmpty() ? quiet : ink);
    g.drawText (padName.isEmpty() ? "No controller. Using the keyboard" : padName, margin + 90, 14, 300, 33, juce::Justification::centredLeft);

    // How to trigger each move, under its tab.
    g.setFont (juce::FontOptions (12.5f));
    g.setColour (quiet);
    for (int i = 0; i < tabs.size(); ++i)
    {
        const auto area = tabs[i]->getBounds().translated (0, 32).withHeight (18);
        const juce::String hint = i == 0 ? juce::String ("fallback") : padName.isEmpty() && moves[(size_t) i - 1].opponent ? juce::String (moves[(size_t) i - 1].id).fromLastOccurrenceOf ("_", false, false) + " arrow"
                                : padName.isEmpty() ? "key " + juce::String::charToString ((juce::juce_wchar) moves[(size_t) i - 1].key) : juce::String (moves[(size_t) i - 1].padButton);
        g.drawText (hint, area, juce::Justification::centred);
    }

    g.drawText ("Opponent's attacks. Press the direction you hear to defend", margin + 4 * (tabs[0]->getWidth() + 6) + 10, tabs[FromUp + 1]->getY(), 420, 32, juce::Justification::centredLeft);

    const int headings = rowsTop - 22;
    g.drawText ("Samples", margin + LayerRow::nameWidth, headings, 200, 18, juce::Justification::centredLeft);
    if (processor.selectedBank == Shared)
        g.drawFittedText ("Any strike whose own slot is empty plays the samples here, shaped by that strike's own controls.\n"
                          "Fill these first and every punch and kick works.",
                          margin + LayerRow::nameWidth + LayerRow::slotWidth + 24, rowsTop + 8, 420, 60, juce::Justification::topLeft, 3);
    else
    {
        static constexpr const char* names[] { "Level", "Pitch", "Length", "Timing", "Random", "Chance" };
        const int x = margin + LayerRow::nameWidth + LayerRow::slotWidth;
        const float w = (float) (getWidth() - margin - x) / 6.0f;
        for (int i = 0; i < 6; ++i)
            g.drawText (names[i], x + (int) (w * (float) i) + 8, headings, (int) w - 8, 18, juce::Justification::centredLeft);
    }

    const auto label = [&] (const juce::Slider& s, const char* text)
    {
        if (s.isVisible()) g.drawText (text, s.getBounds().translated (0, -20).withHeight (18).withWidth (150), juce::Justification::centredLeft);
    };
    label (contact, "Time to contact");
    label (guard, "Opponent guard");
    label (attacks, "Opponent attacks");
    label (room, "Room");
    label (output, "Output");

    g.setColour (panel);
    g.fillRect (margin, rowsTop + numLayers * rowHeight + 6, getWidth() - 2 * margin, 1);
}

void MeleeEditor::resized()
{
    record.setBounds (getWidth() - margin - 120, 16, 120, 30);
    loadFolder.setBounds (record.getX() - 158, 16, 150, 30);
    message.setBounds (410, 16, loadFolder.getX() - 420, 30);
    message.setMinimumHorizontalScale (0.7f);

    const float w = (float) (getWidth() - 2 * margin + 6) / 9.0f;   // yours on one row, the opponent's below
    for (int i = 0; i < tabs.size(); ++i)
        tabs[i]->setBounds (margin + (int) (w * (float) (i % 9)), i < 9 ? 66 : 124, (int) w - 6, 32);

    for (int i = 0; i < rows.size(); ++i)
        rows[i]->setBounds (margin, rowsTop + i * rowHeight, getWidth() - 2 * margin, rowHeight);

    const int y = rowsTop + numLayers * rowHeight + 38;
    int x = margin;
    for (auto* s : { &guard, &attacks, &room, &output, &contact }) { s->setBounds (x, y, 150, 30); x += 162; }
    follow.setBounds (getWidth() - margin - 90, y, 90, 30);
    knockdowns.setBounds (follow.getX() - 118, y, 110, 30);
    status.setBounds (margin - 5, y + 44, getWidth() - 2 * margin, 30);
}
