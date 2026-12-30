#include "PluginProcessor.h"
#include "PluginEditor.h"

juce::String MeleeProcessor::paramId (int move, int layer, const char* what)
{
    return juce::String (moves[(size_t) move].id) + "_" + layers[(size_t) layer].id + "_" + what;
}

juce::AudioProcessorValueTreeState::ParameterLayout MeleeProcessor::createLayout()
{
    using Range = juce::NormalisableRange<float>;
    using Attributes = juce::AudioParameterFloatAttributes;
    juce::AudioProcessorValueTreeState::ParameterLayout layout;

    const auto percent = Attributes().withStringFromValueFunction ([] (float v, int) { return juce::String (juce::roundToInt (v * 100.0f)) + " %"; })
                                     .withValueFromStringFunction ([] (const juce::String& s) { return s.getFloatValue() / 100.0f; });
    const auto unit = [] (const char* suffix, int places)
    {
        return Attributes().withStringFromValueFunction ([=] (float v, int) { return juce::String (v, places) + " " + suffix; });
    };
    const auto add = [] (auto& target, const juce::String& id, const juce::String& name, Range range, float value, const Attributes& a)
    {
        target.add (std::make_unique<juce::AudioParameterFloat> (juce::ParameterID (id, 1), name, range, value, a));
    };
    const auto addTo = [&] (juce::AudioProcessorParameterGroup& g, const juce::String& id, const juce::String& name, Range range, float value, const Attributes& a)
    {
        g.addChild (std::make_unique<juce::AudioParameterFloat> (juce::ParameterID (id, 1), name, range, value, a));
    };

    for (int m = 0; m < numMoves; ++m)
    {
        const auto& move = moves[(size_t) m];
        auto group = std::make_unique<juce::AudioProcessorParameterGroup> (move.id, move.name, "|");
        const juce::String prefix = juce::String (move.name) + " ";
        addTo (*group, contactId (m), prefix + "contact", { 0, move.opponent ? 2000.0f : 800.0f, 1 }, move.contactMs, unit ("ms", 0));

        for (int l = 0; l < numLayers; ++l)
        {
            const auto& layer = layers[(size_t) l];
            const juce::String name = prefix + layer.name + " ";
            // Chance defaults keep the voices from firing on every strike, but a fall or step should not be hit and miss.
            addTo (*group, paramId (m, l, "level"),  name + "level",  { 0, 1 }, layer.level, percent);
            addTo (*group, paramId (m, l, "pitch"),  name + "pitch",  { -24, 24, 0.1f }, layer.atContact ? 0.0f : move.tellPitch, unit ("st", 1));
            addTo (*group, paramId (m, l, "length"), name + "length", { 0.05f, 1 }, 1, percent);
            addTo (*group, paramId (m, l, "timing"), name + "timing", { -200, 400, 1 }, layer.timingMs, unit ("ms", 0));
            addTo (*group, paramId (m, l, "random"), name + "random", { 0, 1 }, 0.3f, percent);
            addTo (*group, paramId (m, l, "chance"), name + "chance", { 0, 1 }, move.usesShared() ? layer.chance : 1.0f, percent);
        }
        layout.add (std::move (group));
    }
    add (layout, "guard", "Opponent guard", { 0, 1 }, 0.15f, percent);
    add (layout, "attacks", "Opponent attacks", { 0, 1 }, 0.35f, percent);
    add (layout, "room", "Room", { 0, 1 }, 0.12f, percent);
    add (layout, "output", "Output", { -36, 12, 0.1f }, 0, unit ("dB", 1));
    layout.add (std::make_unique<juce::AudioParameterBool> (juce::ParameterID ("knockdowns", 1), "Knockdowns", true));
    return layout;
}

MeleeProcessor::MeleeProcessor()
    : AudioProcessor (BusesProperties().withOutput ("Output", juce::AudioChannelSet::stereo(), true)),
      state (*this, nullptr, "MELEE", createLayout())
{
    for (int m = 0; m < numMoves; ++m)
    {
        contact[(size_t) m] = state.getRawParameterValue (contactId (m));
        for (int l = 0; l < numLayers; ++l)
        {
            const auto get = [&] (const char* what) { return state.getRawParameterValue (paramId (m, l, what)); };
            raw[(size_t) m][(size_t) l] = { get ("level"), get ("pitch"), get ("length"), get ("timing"), get ("random"), get ("chance") };
        }
    }
    room = state.getRawParameterValue ("room");
    output = state.getRawParameterValue ("output");
    startTimer (1000);
}

MeleeProcessor::~MeleeProcessor()
{
    stopTimer();
    stopRecording();
}

juce::AudioProcessorEditor* MeleeProcessor::createEditor() { return new MeleeEditor (*this); }

//== Audio thread ===============================================================
void MeleeProcessor::prepareToPlay (double sampleRate, int)
{
    engine.prepare (sampleRate);
}

void MeleeProcessor::trigger (const Hit& hit, int offset)
{
    EventPatch patch;
    const auto m = (size_t) hit.move;
    for (size_t l = 0; l < numLayers; ++l)
    {
        const auto& r = raw[m][l];
        patch.params[l] = { r.level->load(), r.pitch->load(), r.length->load(), r.timing->load(), r.random->load(), r.chance->load() };
    }
    patch.contactMs = contact[m]->load();
    patch.guideSounds = filledSlots.load() == 0;

    const juce::SpinLock::ScopedLockType lock (liveLock);   // only ever held for a pointer swap
    for (size_t l = 0; l < numLayers; ++l)
        patch.samples[l] = live[m][l] != nullptr || ! moves[m].usesShared() ? live[m][l] : live[Shared][l];
    engine.trigger (patch, hit, offset);
}

void MeleeProcessor::processBlock (juce::AudioBuffer<float>& buffer, juce::MidiBuffer& midi)
{
    juce::ScopedNoDenormals noDenormals;
    buffer.clear();
    const int numSamples = buffer.getNumSamples();

    for (const auto m : midi)
    {
        const auto message = m.getMessage();
        Hit hit;
        if (message.isNoteOn() && moveForNote (message.getNoteNumber(), hit.move, hit.outcome, hit.contactOnly))
        {
            hit.power = message.getFloatVelocity();
            trigger (hit, m.samplePosition);
            fromMidi.push (hit);
        }
    }
    midi.clear();

    // Controller hits also leave as MIDI, so a performance can be recorded and edited in a DAW.
    for (auto& off : noteOffs)
        if (off.note >= 0 && (off.samples -= numSamples) <= 0)
        {
            midi.addEvent (juce::MidiMessage::noteOff (1, off.note), 0);
            off.note = -1;
        }
    for (Hit hit; toAudio.pop (hit);)
    {
        trigger (hit, 0);
        const int note = noteFor (hit.move, hit.outcome, hit.contactOnly);
        for (auto& off : noteOffs)
            if (off.note == note) { midi.addEvent (juce::MidiMessage::noteOff (1, note), 0); off.note = -1; }
        for (auto& off : noteOffs)
            if (off.note < 0)
            {
                midi.addEvent (juce::MidiMessage::noteOn (1, note, juce::jlimit (0.01f, 1.0f, hit.power)), 0);
                off = { note, (int) (getSampleRate() * 0.1) };
                break;
            }
    }

    engine.render (buffer, room->load(), juce::Decibels::decibelsToGain (output->load()));

    const juce::SpinLock::ScopedTryLockType lock (writerLock);
    if (lock.isLocked() && writer != nullptr)
        writer->write (buffer.getArrayOfReadPointers(), numSamples);
}

//== Message thread =============================================================
void MeleeProcessor::play (const Hit& hit) { toAudio.push (hit); }
bool MeleeProcessor::nextMidiHit (Hit& hit) { return fromMidi.pop (hit); }

void MeleeProcessor::install (int bank, int layer, SampleSet::Ptr set)
{
    const juce::ScopedLock poolGuard (poolLock);   // some hosts restore state off the message thread
    if (set != nullptr) pool.add (set);
    {
        const juce::SpinLock::ScopedLockType lock (liveLock);
        std::swap (live[(size_t) bank][(size_t) layer], set);
    }
    int filled = 0;
    for (auto& b : live) for (auto& s : b) filled += s != nullptr ? 1 : 0;
    filledSlots = filled;
}

void MeleeProcessor::timerCallback()
{
    const juce::ScopedLock poolGuard (poolLock);
    for (int i = pool.size(); --i >= 0;)
        if (pool.getObjectPointerUnchecked (i)->getReferenceCount() == 1)
            pool.remove (i);
}

MeleeProcessor::LoadResult MeleeProcessor::setSamples (int bank, int layer, const juce::StringArray& paths)
{
    LoadResult result;
    auto set = SampleSet::load (paths, result.failed);
    result.loaded = set != nullptr ? set->samples.size() : 0;
    if (set != nullptr || paths.isEmpty())   // a bad drop leaves the slot as it was
    {
        install (bank, layer, set);
        missing[(size_t) bank][(size_t) layer].clear();
    }
    return result;
}

juce::StringArray MeleeProcessor::sampleFiles (int bank, int layer) const
{
    const juce::ScopedLock poolGuard (poolLock);
    const auto& set = live[(size_t) bank][(size_t) layer];
    return set != nullptr ? set->files : juce::StringArray();
}

bool MeleeProcessor::matchFileName (const juce::String& relativePath, int& bank, int& layer)
{
    // "Jab/Whoosh 01.wav", "jab_whoosh_01.wav" and "JabWhoosh01.wav" all become the words "jab whoosh".
    const auto path = relativePath.upToLastOccurrenceOf (".", false, false);
    juce::String spaced;
    juce::juce_wchar previous = 0;
    for (auto c : path)
    {
        if (juce::CharacterFunctions::isUpperCase (c) && juce::CharacterFunctions::isLowerCase (previous)) spaced << ' ';
        spaced << (juce::CharacterFunctions::isLetter (c) ? juce::String::charToString (c).toLowerCase() : juce::String (" "));
        previous = c;
    }
    auto words = juce::StringArray::fromTokens (spaced, " ", "");
    words.removeEmptyStrings();
    for (int i = 0; i + 1 < words.size(); ++i)   // "body fall" names the move, not the Body layer
        if (words[i] == "body" && words[i + 1].startsWith ("fall")) { words.set (i, "bodyfall"); words.remove (i + 1); }

    bank = Shared;
    layer = -1;
    // Directions only count next to "opponent", so "jab_left_01" is still a jab.
    if (words.contains ("opponent") || words.contains ("opp"))
        for (int m = FromUp; m <= FromRight; ++m)
            if (words.contains (juce::String (moves[(size_t) m].id).fromLastOccurrenceOf ("_", false, false)))
                bank = m;
    const bool opponent = bank != Shared;
    for (auto& word : words)   // later words win, so the file name outranks its folder
    {
        for (int m = 0; m < numMoves && ! opponent; ++m)
            if (word.startsWith (moves[(size_t) m].id) || (m == Step && word.startsWith ("footstep")) || (m == Fall && word == "bodyfall"))
                bank = m;
        for (int l = 0; l < numLayers; ++l)
        {
            const auto names = juce::StringArray::fromTokens (juce::String (layers[(size_t) l].id) + " " + layers[(size_t) l].words, " ", "");
            // "kick" and "punch" often just name the move, so they never override a clearer word.
            const bool weak = word == "kick" || word == "punch";
            if ((names.contains (word) || names.contains (word.trimCharactersAtEnd ("s"))) && ! (weak && layer >= 0))
                layer = l;
        }
    }
    if (layer < 0 && (bank == Fall || bank == Step)) layer = Impact;
    if (layer < 0 && opponent) layer = Whoosh;
    return layer >= 0;
}

MeleeProcessor::LoadResult MeleeProcessor::loadFolder (const juce::File& folder)
{
    juce::AudioFormatManager formats;
    formats.registerBasicFormats();
    std::array<std::array<juce::StringArray, numLayers>, numBanks> found;
    LoadResult total;

    auto files = folder.findChildFiles (juce::File::findFiles, true, formats.getWildcardForAllFormats());
    files.sort();
    for (auto& f : files)
    {
        int bank, layer;
        const auto relative = f.getRelativePathFrom (folder);
        if (matchFileName (relative, bank, layer)) found[(size_t) bank][(size_t) layer].add (f.getFullPathName());
        else                                       total.unmatched.add (relative);
    }
    for (int b = 0; b < numBanks; ++b)
        for (int l = 0; l < numLayers; ++l)
            if (auto& paths = found[(size_t) b][(size_t) l]; ! paths.isEmpty())
            {
                const auto r = setSamples (b, l, paths);
                total.loaded += r.loaded;
                total.failed.addArray (r.failed);
            }
    return total;
}

juce::String MeleeProcessor::startRecording()
{
    if (getSampleRate() <= 0) return "Audio is not running yet";
    const auto folder = juce::File::getSpecialLocation (juce::File::userDocumentsDirectory).getChildFile ("Melee Recordings");
    if (const auto r = folder.createDirectory(); r.failed()) return r.getErrorMessage();
    recordingFile = folder.getNonexistentChildFile ("Fight " + juce::Time::getCurrentTime().formatted ("%Y-%m-%d %H.%M.%S"), ".wav");

    std::unique_ptr<juce::OutputStream> stream = recordingFile.createOutputStream();
    if (stream == nullptr) return "Could not write to " + folder.getFullPathName();
    juce::WavAudioFormat wav;
    auto w = wav.createWriterFor (stream, juce::AudioFormatWriterOptions().withSampleRate (getSampleRate()).withNumChannels (2).withBitsPerSample (24));
    if (w == nullptr) return "Could not start a WAV file";

    diskThread.startThread();
    auto threaded = std::make_unique<juce::AudioFormatWriter::ThreadedWriter> (w.release(), diskThread, 1 << 17);
    {
        const juce::SpinLock::ScopedLockType lock (writerLock);
        writer = std::move (threaded);
    }
    recording = true;
    return {};
}

juce::File MeleeProcessor::stopRecording()
{
    if (! recording) return {};
    std::unique_ptr<juce::AudioFormatWriter::ThreadedWriter> finished;
    {
        const juce::SpinLock::ScopedLockType lock (writerLock);
        std::swap (finished, writer);
    }
    finished.reset();   // flushes
    diskThread.stopThread (2000);
    recording = false;
    return recordingFile;
}

//== State ======================================================================
void MeleeProcessor::getStateInformation (juce::MemoryBlock& data)
{
    auto tree = state.copyState();
    tree.removeChild (tree.getChildWithName ("SAMPLES"), nullptr);
    juce::ValueTree samples ("SAMPLES");
    for (int b = 0; b < numBanks; ++b)
        for (int l = 0; l < numLayers; ++l)
        {
            // Missing files are kept too, so saving while a drive is unplugged loses nothing.
            auto paths = sampleFiles (b, l);
            paths.addArray (missing[(size_t) b][(size_t) l]);
            for (auto& path : paths)
                samples.appendChild ({ "FILE", { { "bank", b == Shared ? "shared" : moves[(size_t) b].id }, { "layer", layers[(size_t) l].id }, { "path", path } } }, nullptr);
        }
    tree.appendChild (samples, nullptr);
    if (auto xml = tree.createXml()) copyXmlToBinary (*xml, data);
}

void MeleeProcessor::setStateInformation (const void* data, int size)
{
    const auto xml = getXmlFromBinary (data, size);
    if (xml == nullptr || ! xml->hasTagName (state.state.getType())) return;
    auto tree = juce::ValueTree::fromXml (*xml);
    const auto samples = tree.getChildWithName ("SAMPLES");
    tree.removeChild (samples, nullptr);
    state.replaceState (tree);

    for (int b = 0; b < numBanks; ++b)
        for (int l = 0; l < numLayers; ++l)
        {
            juce::StringArray paths, failed;
            for (const auto& f : samples)
                if (f["bank"].toString() == (b == Shared ? "shared" : moves[(size_t) b].id) && f["layer"].toString() == layers[(size_t) l].id)
                    paths.add (f["path"].toString());
            install (b, l, SampleSet::load (paths, failed));
            missing[(size_t) b][(size_t) l] = failed;
        }
}

juce::AudioProcessor* JUCE_CALLTYPE createPluginFilter() { return new MeleeProcessor(); }
