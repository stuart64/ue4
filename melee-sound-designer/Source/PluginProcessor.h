#pragma once
#include <juce_audio_utils/juce_audio_utils.h>
#include "Engine.h"

class MeleeProcessor : public juce::AudioProcessor, private juce::Timer
{
public:
    MeleeProcessor();
    ~MeleeProcessor() override;

    //== Playing. Message thread only.
    void play (const Hit&);
    bool nextMidiHit (Hit&);              // hits that came in as MIDI, so the window can show them
    float contactMs (int move) const { return contact[(size_t) move]->load(); }

    //== Samples. Message thread only. `bank` is a Move or Shared.
    struct LoadResult { int loaded = 0; juce::StringArray failed, unmatched; };
    LoadResult setSamples (int bank, int layer, const juce::StringArray& paths);
    LoadResult loadFolder (const juce::File&);      // replaces every slot the folder has files for
    juce::StringArray sampleFiles (int bank, int layer) const;
    juce::StringArray missingFiles (int bank, int layer) const { return missing[(size_t) bank][(size_t) layer]; }
    static bool matchFileName (const juce::String& relativePath, int& bank, int& layer);

    //== Recording to WAV.
    juce::String startRecording();         // returns an error, or nothing
    juce::File stopRecording();
    bool isRecording() const { return recording; }

    static juce::String paramId (int move, int layer, const char* what);
    static juce::String contactId (int move) { return juce::String (moves[(size_t) move].id) + "_contact"; }

    juce::AudioProcessorValueTreeState state;
    int selectedBank = Shared;

    //== AudioProcessor
    void prepareToPlay (double, int) override;
    void releaseResources() override {}
    using juce::AudioProcessor::processBlock;
    void processBlock (juce::AudioBuffer<float>&, juce::MidiBuffer&) override;
    bool isBusesLayoutSupported (const BusesLayout& l) const override { return l.getMainOutputChannelSet() == juce::AudioChannelSet::stereo(); }
    juce::AudioProcessorEditor* createEditor() override;
    bool hasEditor() const override { return true; }
    const juce::String getName() const override { return JucePlugin_Name; }
    bool acceptsMidi() const override { return true; }
    bool producesMidi() const override { return true; }
    double getTailLengthSeconds() const override { return 2.0; }
    int getNumPrograms() override { return 1; }
    int getCurrentProgram() override { return 0; }
    void setCurrentProgram (int) override {}
    const juce::String getProgramName (int) override { return {}; }
    void changeProgramName (int, const juce::String&) override {}
    void getStateInformation (juce::MemoryBlock&) override;
    void setStateInformation (const void*, int) override;

private:
    template <typename T, int size> struct Fifo   // one writer, one reader
    {
        juce::AbstractFifo fifo { size };
        std::array<T, (size_t) size> items;
        void push (const T& x) { const auto s = fifo.write (1); if (s.blockSize1 > 0) items[(size_t) s.startIndex1] = x; }
        bool pop (T& x) { const auto s = fifo.read (1); if (s.blockSize1 == 0) return false; x = items[(size_t) s.startIndex1]; return true; }
    };
    struct NoteOff { int note = -1, samples = 0; };

    static juce::AudioProcessorValueTreeState::ParameterLayout createLayout();
    void trigger (const Hit&, int offset);
    void install (int bank, int layer, SampleSet::Ptr);
    void timerCallback() override;

    Engine engine;
    Fifo<Hit, 64> toAudio, fromMidi;
    std::array<NoteOff, 32> noteOffs;

    using Raw = std::atomic<float>*;
    struct RawLayer { Raw level, pitch, length, timing, random, chance; };
    std::array<std::array<RawLayer, numLayers>, numMoves> raw;
    std::array<Raw, numMoves> contact;
    Raw room, output;

    // `live` is what the audio thread reads. `pool` keeps every set alive until no voice uses it,
    // so memory is only ever freed on the message thread.
    std::array<std::array<SampleSet::Ptr, numLayers>, numBanks> live;
    juce::SpinLock liveLock;
    juce::ReferenceCountedArray<SampleSet> pool;
    juce::CriticalSection poolLock;
    std::atomic<int> filledSlots { 0 };
    std::array<std::array<juce::StringArray, numLayers>, numBanks> missing;

    juce::TimeSliceThread diskThread { "Melee recorder" };
    std::unique_ptr<juce::AudioFormatWriter::ThreadedWriter> writer;
    juce::SpinLock writerLock;
    juce::File recordingFile;
    bool recording = false;
};
