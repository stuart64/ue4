#include "Engine.h"

SampleSet::Ptr SampleSet::load (const juce::StringArray& paths, juce::StringArray& failed)
{
    juce::AudioFormatManager formats;
    formats.registerBasicFormats();
    Ptr set = new SampleSet();

    for (auto& path : paths)
    {
        std::unique_ptr<juce::AudioFormatReader> reader (juce::File::isAbsolutePath (path) ? formats.createReaderFor (juce::File (path)) : nullptr);
        if (reader == nullptr || reader->lengthInSamples < 2 || reader->sampleRate <= 0)
        {
            failed.add (path);
            continue;
        }

        // Far longer than any hit; stops a mis-dropped music file from filling memory.
        const int length = (int) juce::jmin (reader->lengthInSamples, (juce::int64) (reader->sampleRate * 15.0));
        auto s = std::make_unique<Sample>();
        s->rate = reader->sampleRate;
        s->audio.setSize (juce::jlimit (1, 2, (int) reader->numChannels), length);
        reader->read (&s->audio, 0, length, 0, true, true);

        float peak = 0;
        const auto at = [&] (int i)
        {
            float v = 0;
            for (int c = 0; c < s->audio.getNumChannels(); ++c) v = juce::jmax (v, std::abs (s->audio.getSample (c, i)));
            return v;
        };
        for (int i = 0; i < length; ++i)
            if (const float v = at (i); v > peak) { peak = v; s->peak = i; }
        if (peak < 1.0e-5f) { failed.add (path); continue; }   // silent file

        while (at (s->onset) < peak * 0.04f) ++s->onset;
        s->onset = juce::jmax (0, s->onset - (int) (s->rate * 0.001));
        set->samples.add (s.release());
        set->files.add (path);
    }
    return set->samples.isEmpty() ? nullptr : set;
}

//==============================================================================
void Voice::start (const LayerParams& p, int layer, SampleSet::Ptr source, int index, const Hit& hit,
                   double startSeconds, double contactSeconds, double sampleRate, int offset, juce::Random& r)
{
    set = source;
    sample = set != nullptr ? set->samples[index] : nullptr;
    n = 0;
    fadeIn = 0;

    const auto vary = [&] (float amount) { return (r.nextFloat() * 2.0f - 1.0f) * amount * p.random; };
    const double ratio = std::pow (2.0, (p.pitch + hit.bend + vary (3.0f)) / 12.0);
    gain = p.level * p.level * juce::Decibels::decibelsToGain (vary (4.0f)) * (0.4f + hit.power);
    double begin = startSeconds;

    // Balance rather than a hard pan: the far side drops away but never quite vanishes.
    const float pan = moves[(size_t) hit.move].pan;
    panL = pan > 0 ? 1.0f - pan : 1.0f;
    panR = pan < 0 ? 1.0f + pan : 1.0f;

    if (sample != nullptr)
    {
        increment = sample->rate / sampleRate * ratio;
        position = sample->onset;
        if (layer == Whoosh && contactSeconds > 0)
        {
            // Put the loudest moment of the recording on contact, starting late or part way in as needed.
            const double toPeak = sample->peak / increment / sampleRate;
            begin = contactSeconds + p.timingMs * 0.001 - toPeak;
            position = 0;
            if (begin < 0)
            {
                position = -begin * increment * sampleRate;
                begin = 0;
                fadeIn = (int) (0.005 * sampleRate);
            }
        }
        const double remaining = (sample->audio.getNumSamples() - 1 - position) / increment;
        length = (int) (remaining * p.length);
        fadeOut = p.length < 0.99f ? juce::jmax (1, (int) (length * 0.6)) : juce::jmax (1, juce::jmin (length, (int) (0.003 * sampleRate)));
    }
    else
    {
        guideSwells = ! layers[(size_t) layer].atContact;
        length = (int) (juce::jmax (0.03, guideSwells ? contactSeconds : 0.12) * sampleRate);
        fadeOut = length;
        fadeIn = 0;
        guidePole = 0;
        guideCoefficient = (float) juce::jmin (1.0, (guideSwells ? 6000.0 : layer == Block ? 9000.0 : 2200.0) * ratio * ratio / sampleRate);
        gain *= guideSwells ? 0.25f : 1.1f;
        noise.setSeed (r.nextInt64());
    }

    delay = offset + juce::roundToInt (juce::jmax (0.0, begin) * sampleRate);
    active = length > 0 && gain > 1.0e-5f;
    if (! active) stop();
}

void Voice::render (float* left, float* right, int numSamples)
{
    int i = juce::jmin (delay, numSamples);
    delay -= i;

    const float* source[2] {};
    int size = 0;
    if (sample != nullptr)
    {
        source[0] = sample->audio.getReadPointer (0);
        source[1] = sample->audio.getReadPointer (sample->audio.getNumChannels() - 1);
        size = sample->audio.getNumSamples();
    }

    for (; i < numSamples; ++i, ++n)
    {
        if (n >= length) { stop(); return; }

        float env = gain;
        if (n < fadeIn) env *= (float) n / (float) fadeIn;
        if (const int left_ = length - n; left_ < fadeOut)
        {
            const float f = (float) left_ / (float) fadeOut;
            env *= sample != nullptr && fadeOut < length / 2 ? f : f * f;
        }

        if (sample == nullptr)
        {
            if (guideSwells) env = gain * std::pow ((float) n / (float) length, 2.0f);
            guidePole += (noise.nextFloat() * 2.0f - 1.0f - guidePole) * guideCoefficient;
            left[i] += guidePole * env * panL;
            right[i] += guidePole * env * panR;
            continue;
        }

        const int p = (int) position;
        const float f = (float) (position - p);
        const int before = juce::jmax (0, p - 1), next = juce::jmin (size - 1, p + 1), after = juce::jmin (size - 1, p + 2);
        const auto read = [&] (const float* d)   // four-point Hermite
        {
            const float c1 = 0.5f * (d[next] - d[before]);
            const float c2 = d[before] - 2.5f * d[p] + 2.0f * d[next] - 0.5f * d[after];
            const float c3 = 0.5f * (d[after] - d[before]) + 1.5f * (d[p] - d[next]);
            return ((c3 * f + c2) * f + c1) * f + d[p];
        };
        left[i] += read (source[0]) * env * panL;
        right[i] += read (source[1]) * env * panR;
        position += increment;
    }
}

//==============================================================================
void Engine::prepare (double sampleRate)
{
    sr = sampleRate;
    for (auto& v : voices) v.stop();
    for (auto& a : lastPick) a.fill (-1);
    juce::Reverb::Parameters p;
    p.roomSize = 0.45f;
    p.damping = 0.5f;
    p.dryLevel = 0.0f;
    p.wetLevel = 0.5f;
    reverb.setSampleRate (sampleRate);
    reverb.setParameters (p);
    reverb.reset();
    wet.setSize (2, 512);
    smoothRoom.reset (sampleRate, 0.03);
    smoothGain.reset (sampleRate, 0.03);
}

void Engine::trigger (const EventPatch& patch, const Hit& hit, int offset)
{
    const double contact = hit.contactOnly ? 0.0 : patch.contactMs * 0.001;

    for (int layer = 0; layer < numLayers; ++layer)
    {
        const auto& p = patch.params[(size_t) layer];
        const auto& set = patch.samples[(size_t) layer];
        const bool guide = set == nullptr && patch.guideSounds && (layer == Whoosh || layer == Impact || layer == Block);
        if (hit.contactOnly && ! layers[(size_t) layer].atContact) continue;
        if (! layerPlays (layer, hit.outcome) || (set == nullptr && ! guide) || random.nextFloat() >= p.chance)
            continue;

        int pick = 0;
        if (set != nullptr)
        {
            auto& last = lastPick[(size_t) hit.move][(size_t) layer];
            const int count = set->samples.size();
            pick = random.nextInt (count);
            if (count > 1 && pick == last) pick = (pick + 1 + random.nextInt (count - 1)) % count;
            last = pick;
        }

        auto* voice = &voices[0];
        for (auto& v : voices)
        {
            if (! v.isActive()) { voice = &v; break; }
            if (v.age < voice->age) voice = &v;
        }
        voice->age = ++counter;
        voice->start (p, layer, set, pick, hit, (layers[(size_t) layer].atContact ? contact : 0.0) + p.timingMs * 0.001,
                      contact, sr, offset, random);
    }
}

void Engine::render (juce::AudioBuffer<float>& buffer, float room, float outputGain)
{
    smoothRoom.setTargetValue (room);
    smoothGain.setTargetValue (outputGain);

    // Fixed-size chunks, so nothing is allocated however large the host's block is.
    for (int start = 0; start < buffer.getNumSamples(); start += wet.getNumSamples())
    {
        const int num = juce::jmin (wet.getNumSamples(), buffer.getNumSamples() - start);
        auto* l = buffer.getWritePointer (0, start);
        auto* r = buffer.getWritePointer (1, start);
        for (auto& v : voices)
            if (v.isActive()) v.render (l, r, num);

        wet.copyFrom (0, 0, l, num);
        wet.copyFrom (1, 0, r, num);
        reverb.processStereo (wet.getWritePointer (0), wet.getWritePointer (1), num);

        const auto clip = [] (float x)   // untouched below 0.8, then rounds off before full scale
        {
            const float a = std::abs (x);
            return a < 0.8f ? x : std::copysign (0.8f + 0.19f * std::tanh ((a - 0.8f) / 0.19f), x);
        };
        for (int i = 0; i < num; ++i)
        {
            const float w = smoothRoom.getNextValue(), g = smoothGain.getNextValue();
            l[i] = clip ((l[i] + wet.getSample (0, i) * w) * g);
            r[i] = clip ((r[i] + wet.getSample (1, i) * w) * g);
        }
    }
}

int Engine::activeVoices() const
{
    return (int) std::count_if (voices.begin(), voices.end(), [] (auto& v) { return v.isActive(); });
}
