#include "mixer.h"

#include <QAudioDevice>
#include <QAudioFormat>
#include <QAudioSink>
#include <QIODevice>
#include <QMediaDevices>
#include <QMetaObject>
#include <algorithm>
#include <cmath>
#include <cstring>
#include <sndfile.h>

class MixerDevice : public QIODevice {
public:
    explicit MixerDevice(AudioMixer *mixer, bool int16Output = false, QObject *parent = nullptr)
        : QIODevice(parent), m_mixer(mixer), m_int16Output(int16Output) {}

    bool isSequential() const override { return true; }
    bool atEnd() const override { return false; }

    qint64 readData(char *data, qint64 maxlen) override {
        const int sampleBytes = m_int16Output ? static_cast<int>(sizeof(int16_t)) : static_cast<int>(sizeof(float));
        const qint64 frameBytes = AudioMixer::Channels * sampleBytes;
        const int frames = static_cast<int>(maxlen / frameBytes);
        if (frames <= 0)
            return 0;

        if (!m_int16Output) {
            m_mixer->renderFrames(reinterpret_cast<float *>(data), frames);
        } else {
            m_scratch.resize(static_cast<size_t>(frames) * AudioMixer::Channels);
            m_mixer->renderFrames(m_scratch.data(), frames);
            auto *dst = reinterpret_cast<int16_t *>(data);
            for (size_t i = 0; i < m_scratch.size(); ++i) {
                const float clamped = std::clamp(m_scratch[i], -1.0f, 1.0f);
                dst[i] = static_cast<int16_t>(clamped * 32767.0f);
            }
        }
        return static_cast<qint64>(frames) * frameBytes;
    }

    qint64 writeData(const char *, qint64) override { return 0; }

    qint64 bytesAvailable() const override {
        const int sampleBytes = m_int16Output ? static_cast<int>(sizeof(int16_t)) : static_cast<int>(sizeof(float));
        return 4096 * AudioMixer::Channels * sampleBytes + QIODevice::bytesAvailable();
    }

private:
    AudioMixer *m_mixer;
    bool m_int16Output = false;
    std::vector<float> m_scratch;
};

namespace {

constexpr float kChannelFadeStep = 1.0f / (0.18f * AudioMixer::SampleRate);
constexpr float kDuckStep = 1.0f / (0.35f * AudioMixer::SampleRate);
constexpr float kSleepStep = 1.0f / (0.85f * AudioMixer::SampleRate);
constexpr int kChimeTotalSamples = static_cast<int>(AudioMixer::SampleRate * 1.4f);
constexpr float kInvInt16 = 1.0f / 32768.0f;
constexpr float kPi = 3.14159265358979323846f;

float lowPassAlphaForCutoff(float cutoffHz) {
    return std::clamp(1.0f - std::exp(-2.0f * kPi * cutoffHz / AudioMixer::SampleRate), 0.01f, 1.0f);
}

std::pair<float, float> constantPowerPanGains(float pan) {
    constexpr float kQuarterPi = 0.7853981633974483f;
    constexpr float kSqrt2 = 1.4142135623730951f;
    const float p = std::clamp(pan, -1.0f, 1.0f);
    if (p <= -0.9999f)
        return {kSqrt2, 0.0f};
    if (p >= 0.9999f)
        return {0.0f, kSqrt2};
    const float angle = (p + 1.0f) * kQuarterPi;
    return {std::cos(angle) * kSqrt2, std::sin(angle) * kSqrt2};
}

float nextWhite(uint32_t &state) {
    // xorshift32: fast, deterministic, zero-allocation PRNG for audio thread.
    uint32_t x = state;
    x ^= x << 13;
    x ^= x >> 17;
    x ^= x << 5;
    state = x;
    return (static_cast<float>(x) / 2147483648.0f) - 1.0f;
}

} // namespace

float AudioMixer::softClip(float x) {
    const float absX = std::abs(x);
    if (absX <= 0.8f)
        return x;
    const float knee = 0.8f + 0.2f * std::tanh((absX - 0.8f) / 0.2f);
    return x < 0.0f ? -knee : knee;
}

AudioMixer::AudioMixer(bool enableAudioOutput, QObject *parent)
    : QObject(parent), m_audioOutputEnabled(enableAudioOutput) {}

AudioMixer::~AudioMixer() {
    resetAudioOutput();
    {
        std::lock_guard<std::mutex> lock(m_decodeMutex);
        m_decodeStop = true;
        m_decodeQueue.clear();
    }
    m_decodeCv.notify_all();
    if (m_decodeThread.joinable())
        m_decodeThread.join();
}

void AudioMixer::registerChannel(const QString &id, const QString &filePath, NoiseKind noise) {
    QMutexLocker lock(&m_mutex);
    Channel ch;
    ch.id = id;
    ch.filePath = filePath;
    ch.noise = noise;
    ch.generation = m_nextGeneration++;
    // Give each channel distinct stereo seeds so L/R noise is uncorrelated.
    const uint32_t seed = static_cast<uint32_t>(m_channels.size() + 1) * 2654435761u;
    ch.noiseL.rng = seed ^ 0xA5A5A5A5u;
    ch.noiseR.rng = seed ^ 0x5A5A5A5Au;
    m_channels.push_back(std::move(ch));
}

void AudioMixer::removeChannel(const QString &id) {
    {
        QMutexLocker lock(&m_mutex);
        m_channels.erase(std::remove_if(m_channels.begin(), m_channels.end(),
                                        [&](const Channel &ch) { return ch.id == id; }),
                         m_channels.end());
    }
    std::lock_guard<std::mutex> decodeLock(m_decodeMutex);
    m_decodeQueue.erase(std::remove_if(m_decodeQueue.begin(), m_decodeQueue.end(),
                                       [&](const DecodeRequest &req) { return req.id == id; }),
                        m_decodeQueue.end());
}

void AudioMixer::setChannelState(const QString &id, bool active, float volume, int fadeDurationMs) {
    QString pathToLoad;
    uint64_t generation = 0;
    bool needsLoad = false;
    bool shouldStart = false;

    const float seconds = std::max(0.01f, static_cast<float>(fadeDurationMs) / 1000.0f);
    const float step = fadeDurationMs <= 0 ? 1.0f : (1.0f / (seconds * SampleRate));

    {
        QMutexLocker lock(&m_mutex);
        for (auto &ch : m_channels) {
            if (ch.id != id)
                continue;
            ch.active = active;
            ch.volume = std::clamp(volume, 0.0f, 1.0f);
            ch.fadeStep = step;
            if (active && ch.noise == NoiseKind::None && !ch.loaded && !ch.decoding) {
                ch.decoding = true;
                needsLoad = true;
                pathToLoad = ch.filePath;
                generation = ch.generation;
            }
            shouldStart = m_playing && active;
            break;
        }
    }

    if (needsLoad) {
        emit channelLoadingChanged(id, true);
        enqueueDecode(id, pathToLoad, generation, false);
    }

    if (shouldStart)
        ensureSinkStarted();
}

void AudioMixer::setChannelTone(const QString &id, float pan, float distance) {
    const float clampedPan = std::clamp(pan, -1.0f, 1.0f);
    const float clampedDist = std::clamp(distance, 0.0f, 1.0f);

    const auto [rawL, rawR] = constantPowerPanGains(clampedPan);
    const float distAtten = 1.0f - 0.25f * clampedDist;
    const float panL = rawL * distAtten;
    const float panR = rawR * distAtten;

    const float lpAlpha = clampedDist <= 0.001f
        ? 1.0f
        : lowPassAlphaForCutoff(18000.0f * std::pow(700.0f / 18000.0f, clampedDist));

    QMutexLocker lock(&m_mutex);
    for (auto &ch : m_channels) {
        if (ch.id != id)
            continue;
        ch.pan = clampedPan;
        ch.panGainL = panL;
        ch.panGainR = panR;
        ch.distance = clampedDist;
        ch.lpAlpha = lpAlpha;
        break;
    }
}

void AudioMixer::registerOneShot(const QString &id, const QString &filePath) {
    QMutexLocker lock(&m_mutex);
    for (auto &sample : m_oneShotSamples) {
        if (sample.id == id) {
            sample.filePath = filePath;
            sample.loaded = false;
            sample.decoding = false;
            sample.hasPending = false;
            sample.pcm.reset();
            return;
        }
    }
    OneShotSample sample;
    sample.id = id;
    sample.filePath = filePath;
    m_oneShotSamples.push_back(std::move(sample));
}

void AudioMixer::triggerOneShot(const QString &id, float gain, float pan) {
    const float clampedGain = std::clamp(gain, 0.0f, 1.0f);
    const float clampedPan = std::clamp(pan, -1.0f, 1.0f);
    if (clampedGain <= 0.0001f)
        return;

    const auto [rawL, rawR] = constantPowerPanGains(clampedPan);
    const float gainL = clampedGain * rawL;
    const float gainR = clampedGain * rawR;

    QString pathToLoad;
    bool needsLoad = false;
    bool shouldStart = false;

    {
        QMutexLocker lock(&m_mutex);
        for (auto &sample : m_oneShotSamples) {
            if (sample.id != id)
                continue;
            if (sample.loaded) {
                if (sample.pcm && !sample.pcm->empty()) {
                    m_activeOneShots.push_back({sample.pcm, 0, gainL, gainR});
                    shouldStart = m_playing;
                }
            } else {
                sample.hasPending = true;
                sample.pendingGain = clampedGain;
                sample.pendingPan = clampedPan;
                if (!sample.decoding) {
                    sample.decoding = true;
                    needsLoad = true;
                    pathToLoad = sample.filePath;
                }
            }
            break;
        }
    }

    if (needsLoad)
        enqueueDecode(id, pathToLoad, 0, true);

    if (shouldStart)
        ensureSinkStarted();
}

void AudioMixer::setMasterVolume(float volume) {
    QMutexLocker lock(&m_mutex);
    m_masterVolume = std::clamp(volume, 0.0f, 1.0f);
}

void AudioMixer::setWarmth(float warmth) {
    const float clamped = std::clamp(warmth, 0.0f, 1.0f);
    const float alpha = clamped <= 0.001f
        ? 1.0f
        : lowPassAlphaForCutoff(18000.0f * std::pow(1400.0f / 18000.0f, clamped));
    QMutexLocker lock(&m_mutex);
    m_warmth = clamped;
    m_warmthAlpha = alpha;
}

void AudioMixer::setDuckingFactor(float factor) {
    QMutexLocker lock(&m_mutex);
    m_targetDuckGain = std::clamp(factor, 0.1f, 1.0f);
}

void AudioMixer::setSleepFadeFactor(float factor) {
    QMutexLocker lock(&m_mutex);
    m_targetSleepGain = std::clamp(factor, 0.0f, 1.0f);
    if (factor >= 0.999f && !m_playing && m_currentMasterGain <= 0.0001f)
        m_currentSleepGain = 1.0f;
}

void AudioMixer::triggerChime() {
    bool shouldStart = false;
    {
        QMutexLocker lock(&m_mutex);
        m_chimeRemaining = kChimeTotalSamples;
        m_chimePhase1 = 0.0;
        m_chimePhase2 = 0.0;
        shouldStart = m_audioOutputEnabled;
    }
    if (shouldStart)
        ensureSinkStarted();
}

void AudioMixer::setPlaying(bool playing, int fadeDurationMs) {
    bool hasAnyActive = false;
    bool alreadySilent = false;
    std::vector<DecodeRequest> toLoad;

    {
        QMutexLocker lock(&m_mutex);
        m_playing = playing;
        const float seconds = std::max(0.01f, static_cast<float>(fadeDurationMs) / 1000.0f);
        m_masterStepPerSample = 1.0f / (seconds * SampleRate);
        m_notifiedFadeOut = false;
        alreadySilent = m_currentMasterGain <= 0.0001f;

        if (playing) {
            for (auto &ch : m_channels) {
                if (ch.active) {
                    hasAnyActive = true;
                    if (ch.noise == NoiseKind::None && !ch.loaded && !ch.decoding) {
                        ch.decoding = true;
                        toLoad.push_back({ch.id, ch.filePath, ch.generation});
                    }
                }
            }
        }
    }

    for (const auto &req : toLoad) {
        emit channelLoadingChanged(req.id, true);
        enqueueDecode(req.id, req.filePath, req.generation, false);
    }

    if (playing && hasAnyActive)
        ensureSinkStarted();
    else if (!playing && alreadySilent)
        stopSinkIfIdle();
}

bool AudioMixer::isAudioRunning() const {
    return m_sink && m_sink->state() == QAudio::ActiveState;
}

bool AudioMixer::isChannelLoaded(const QString &id) const {
    QMutexLocker lock(&m_mutex);
    for (const auto &ch : m_channels) {
        if (ch.id == id)
            return ch.noise != NoiseKind::None || ch.loaded;
    }
    return false;
}

bool AudioMixer::isChannelLoading(const QString &id) const {
    QMutexLocker lock(&m_mutex);
    for (const auto &ch : m_channels) {
        if (ch.id == id)
            return ch.decoding;
    }
    return false;
}

bool AudioMixer::isOneShotLoaded(const QString &id) const {
    QMutexLocker lock(&m_mutex);
    for (const auto &s : m_oneShotSamples) {
        if (s.id == id)
            return s.loaded;
    }
    return false;
}

int AudioMixer::activeOneShotCount() const {
    QMutexLocker lock(&m_mutex);
    return static_cast<int>(m_activeOneShots.size());
}

QString AudioMixer::channelError(const QString &id) const {
    QMutexLocker lock(&m_mutex);
    for (const auto &ch : m_channels) {
        if (ch.id == id)
            return ch.error;
    }
    return {};
}

size_t AudioMixer::channelFrameCount(const QString &id) const {
    QMutexLocker lock(&m_mutex);
    for (const auto &ch : m_channels) {
        if (ch.id == id)
            return ch.pcm.size() / Channels;
    }
    return 0;
}

float AudioMixer::channelVolume(const QString &id) const {
    QMutexLocker lock(&m_mutex);
    for (const auto &ch : m_channels) {
        if (ch.id == id)
            return ch.volume;
    }
    return 0.0f;
}

float AudioMixer::channelPan(const QString &id) const {
    QMutexLocker lock(&m_mutex);
    for (const auto &ch : m_channels) {
        if (ch.id == id)
            return ch.pan;
    }
    return 0.0f;
}

float AudioMixer::channelDistance(const QString &id) const {
    QMutexLocker lock(&m_mutex);
    for (const auto &ch : m_channels) {
        if (ch.id == id)
            return ch.distance;
    }
    return 0.0f;
}

float AudioMixer::warmth() const {
    QMutexLocker lock(&m_mutex);
    return m_warmth;
}

float AudioMixer::duckingTarget() const {
    QMutexLocker lock(&m_mutex);
    return m_targetDuckGain;
}

float AudioMixer::sleepFadeTarget() const {
    QMutexLocker lock(&m_mutex);
    return m_targetSleepGain;
}

bool AudioMixer::isChimeActive() const {
    QMutexLocker lock(&m_mutex);
    return m_chimeRemaining > 0;
}

void AudioMixer::applyLoopCrossfade(std::vector<int16_t> &pcm, int crossfadeFrames) {
    const size_t totalFrames = pcm.size() / Channels;
    if (totalFrames < 4 || crossfadeFrames < 2)
        return;

    const size_t fadeFrames = std::min(static_cast<size_t>(crossfadeFrames), totalFrames / 2);
    const size_t loopFrames = totalFrames - fadeFrames;
    constexpr double kHalfPi = 1.57079632679489661923;

    for (size_t k = 0; k < fadeFrames; ++k) {
        const double theta = (static_cast<double>(k) / static_cast<double>(fadeFrames - 1)) * kHalfPi;
        const double gainIn = std::sin(theta);
        const double gainOut = std::cos(theta);
        for (size_t c = 0; c < Channels; ++c) {
            const double head = static_cast<double>(pcm[k * Channels + c]);
            const double tail = static_cast<double>(pcm[(loopFrames + k) * Channels + c]);
            const long mixed = std::lround(head * gainIn + tail * gainOut);
            pcm[k * Channels + c] = static_cast<int16_t>(std::clamp(mixed, -32768L, 32767L));
        }
    }

    pcm.resize(loopFrames * Channels);
}

AudioMixer::DecodedAudio AudioMixer::decodeFile(const QString &filePath, bool loopCrossfade) {
    DecodedAudio result;

    if (filePath.isEmpty()) {
        result.error = tr("Sound file not found");
        return result;
    }

    SF_INFO info{};
    const QByteArray encoded = filePath.toUtf8();
    SNDFILE *sf = sf_open(encoded.constData(), SFM_READ, &info);
    if (!sf) {
        result.error = tr("Could not open sound file");
        return result;
    }

    if (info.frames <= 0 || info.channels <= 0) {
        sf_close(sf);
        result.error = tr("Sound file is empty");
        return result;
    }

    std::vector<int16_t> raw(static_cast<size_t>(info.frames) * static_cast<size_t>(info.channels));
    const sf_count_t readFrames = sf_readf_short(sf, raw.data(), info.frames);
    sf_close(sf);

    if (readFrames <= 0) {
        result.error = tr("Could not decode sound file");
        return result;
    }

    // Convert to stereo interleaved.
    std::vector<int16_t> stereo(static_cast<size_t>(readFrames) * Channels);
    if (info.channels == 1) {
        for (sf_count_t i = 0; i < readFrames; ++i) {
            stereo[static_cast<size_t>(i) * 2] = raw[static_cast<size_t>(i)];
            stereo[static_cast<size_t>(i) * 2 + 1] = raw[static_cast<size_t>(i)];
        }
    } else {
        for (sf_count_t i = 0; i < readFrames; ++i) {
            stereo[static_cast<size_t>(i) * 2] = raw[static_cast<size_t>(i) * static_cast<size_t>(info.channels)];
            stereo[static_cast<size_t>(i) * 2 + 1] = raw[static_cast<size_t>(i) * static_cast<size_t>(info.channels) + 1];
        }
    }

    // Resample linearly if source rate differs from SampleRate.
    if (info.samplerate > 0 && info.samplerate != SampleRate) {
        const double ratio = static_cast<double>(info.samplerate) / SampleRate;
        const size_t outFrames = static_cast<size_t>(static_cast<double>(readFrames) / ratio);
        result.pcm.resize(outFrames * Channels);
        for (size_t i = 0; i < outFrames; ++i) {
            const double pos = static_cast<double>(i) * ratio;
            const size_t idx0 = std::min(static_cast<size_t>(pos), static_cast<size_t>(readFrames - 1));
            const size_t idx1 = std::min(idx0 + 1, static_cast<size_t>(readFrames - 1));
            const float frac = static_cast<float>(pos - static_cast<double>(idx0));
            for (int c = 0; c < Channels; ++c) {
                const float s0 = stereo[idx0 * Channels + static_cast<size_t>(c)];
                const float s1 = stereo[idx1 * Channels + static_cast<size_t>(c)];
                result.pcm[i * Channels + static_cast<size_t>(c)] = static_cast<int16_t>(s0 + (s1 - s0) * frac);
            }
        }
    } else {
        result.pcm = std::move(stereo);
    }

    if (loopCrossfade)
        applyLoopCrossfade(result.pcm);
    return result;
}

void AudioMixer::enqueueDecode(const QString &id, const QString &filePath, uint64_t generation, bool isOneShot) {
    std::lock_guard<std::mutex> lock(m_decodeMutex);
    if (m_decodeStop)
        return;
    if (!m_decodeThread.joinable())
        m_decodeThread = std::thread(&AudioMixer::decodeWorkerLoop, this);
    m_decodeQueue.push_back({id, filePath, generation, isOneShot});
    m_decodeCv.notify_one();
}

void AudioMixer::decodeWorkerLoop() {
    for (;;) {
        DecodeRequest req;
        {
            std::unique_lock<std::mutex> lock(m_decodeMutex);
            m_decodeCv.wait(lock, [this] { return m_decodeStop || !m_decodeQueue.empty(); });
            if (m_decodeStop)
                return;
            req = std::move(m_decodeQueue.front());
            m_decodeQueue.pop_front();
        }

        // Decode off the UI/audio threads so first toggle stays responsive.
        DecodedAudio decoded = decodeFile(req.filePath, !req.isOneShot);

        {
            std::lock_guard<std::mutex> lock(m_decodeMutex);
            if (m_decodeStop)
                return;
        }

        if (req.isOneShot) {
            bool shouldTrigger = false;
            float pendingGain = 0.0f;
            float pendingPan = 0.0f;
            {
                QMutexLocker lock(&m_mutex);
                for (auto &sample : m_oneShotSamples) {
                    if (sample.id != req.id)
                        continue;
                    sample.loaded = true;
                    sample.decoding = false;
                    if (!decoded.pcm.empty())
                        sample.pcm = std::make_shared<const std::vector<int16_t>>(std::move(decoded.pcm));
                    if (sample.hasPending) {
                        sample.hasPending = false;
                        pendingGain = sample.pendingGain;
                        pendingPan = sample.pendingPan;
                        shouldTrigger = m_playing && sample.pcm && !sample.pcm->empty();
                    }
                    break;
                }
            }
            if (shouldTrigger) {
                QMetaObject::invokeMethod(this, [this, id = req.id, pendingGain, pendingPan] {
                    triggerOneShot(id, pendingGain, pendingPan);
                }, Qt::QueuedConnection);
            }
            continue;
        }

        QString errMsg;
        bool errChanged = false;
        bool updated = false;
        {
            QMutexLocker lock(&m_mutex);
            for (auto &ch : m_channels) {
                if (ch.id != req.id || ch.generation != req.generation)
                    continue;
                ch.loaded = true;
                ch.decoding = false;
                ch.pcm = std::move(decoded.pcm);
                ch.frameCursor = 0;
                updated = true;
                if (ch.error != decoded.error) {
                    ch.error = decoded.error;
                    errMsg = ch.error;
                    errChanged = true;
                }
                break;
            }
        }

        if (updated) {
            QMetaObject::invokeMethod(this, [this, id = req.id, errMsg, errChanged] {
                emit channelLoadingChanged(id, false);
                if (errChanged)
                    emit channelErrorChanged(id, errMsg);
                emit channelLoaded(id);
            }, Qt::QueuedConnection);
        }
    }
}

void AudioMixer::ensureSinkStarted() {
    if (!m_audioOutputEnabled)
        return;
    if (m_sink && m_sink->state() == QAudio::ActiveState)
        return;

    const QAudioDevice device = QMediaDevices::defaultAudioOutput();
    if (device.isNull()) {
        emit audioError(tr("No audio output device available"));
        return;
    }

    QAudioFormat format;
    format.setSampleRate(SampleRate);
    format.setChannelCount(Channels);
    format.setSampleFormat(QAudioFormat::Float);

    bool useInt16 = false;
    if (!device.isFormatSupported(format)) {
        format.setSampleFormat(QAudioFormat::Int16);
        useInt16 = true;
        if (!device.isFormatSupported(format)) {
            emit audioError(tr("Audio output device does not support 44.1 kHz stereo float"));
            return;
        }
    }

    // Reset any inactive sink before replacing its QIODevice so the old sink
    // never reads from a destroyed device.
    resetAudioOutput();

    m_device = std::make_unique<MixerDevice>(this, useInt16);
    m_device->open(QIODevice::ReadOnly | QIODevice::Unbuffered);

    m_sink = std::make_unique<QAudioSink>(device, format);
    const int sampleBytes = useInt16 ? static_cast<int>(sizeof(int16_t)) : static_cast<int>(sizeof(float));
    m_sink->setBufferSize(4096 * Channels * sampleBytes);
    m_sink->start(m_device.get());

    if (m_sink->error() != QAudio::NoError) {
        emit audioError(tr("Could not start audio output"));
        resetAudioOutput();
    } else {
        emit audioError({});
    }
}

void AudioMixer::stopSinkIfIdle() {
    if (!m_sink)
        return;
    QMutexLocker lock(&m_mutex);
    if (m_playing || m_currentMasterGain > 0.0001f || m_chimeRemaining > 0)
        return;
    lock.unlock();
    resetAudioOutput();
}

void AudioMixer::resetAudioOutput() {
    if (m_sink) {
        m_sink->stop();
        m_sink.reset();
    }
    if (m_device) {
        m_device->close();
        m_device.reset();
    }
}

float AudioMixer::nextNoiseSample(NoiseKind kind, NoiseState &s) {
    const float w = nextWhite(s.rng);
    switch (kind) {
    case NoiseKind::White:
        return w * 0.28f;
    case NoiseKind::Pink: {
        // Paul Kellet's refined pink noise filter.
        s.b0 = 0.99886f * s.b0 + w * 0.0555179f;
        s.b1 = 0.99332f * s.b1 + w * 0.0750759f;
        s.b2 = 0.96900f * s.b2 + w * 0.1538520f;
        s.b3 = 0.86650f * s.b3 + w * 0.3104856f;
        s.b4 = 0.55000f * s.b4 + w * 0.5329522f;
        s.b5 = -0.7616f * s.b5 - w * 0.0168980f;
        const float pink = (s.b0 + s.b1 + s.b2 + s.b3 + s.b4 + s.b5 + s.b6 + w * 0.5362f) * 0.085f;
        s.b6 = w * 0.115926f;
        return pink;
    }
    case NoiseKind::Brown:
        s.brown = (s.brown + 0.02f * w) / 1.02f;
        return s.brown * 2.2f;
    case NoiseKind::None:
        return 0.0f;
    }
    return 0.0f;
}

bool AudioMixer::renderFrames(float *out, int frames) {
    std::memset(out, 0, static_cast<size_t>(frames) * Channels * sizeof(float));

    bool triggerFadeOutDone = false;
    bool stillActive = false;

    {
        QMutexLocker lock(&m_mutex);
        const float targetMaster = m_playing ? m_masterVolume : 0.0f;

        for (int i = 0; i < frames; ++i) {
            if (m_currentMasterGain < targetMaster)
                m_currentMasterGain = std::min(targetMaster, m_currentMasterGain + m_masterStepPerSample);
            else if (m_currentMasterGain > targetMaster)
                m_currentMasterGain = std::max(targetMaster, m_currentMasterGain - m_masterStepPerSample);

            if (m_currentDuckGain < m_targetDuckGain)
                m_currentDuckGain = std::min(m_targetDuckGain, m_currentDuckGain + kDuckStep);
            else if (m_currentDuckGain > m_targetDuckGain)
                m_currentDuckGain = std::max(m_targetDuckGain, m_currentDuckGain - kDuckStep);

            if (m_currentSleepGain < m_targetSleepGain)
                m_currentSleepGain = std::min(m_targetSleepGain, m_currentSleepGain + kSleepStep);
            else if (m_currentSleepGain > m_targetSleepGain)
                m_currentSleepGain = std::max(m_targetSleepGain, m_currentSleepGain - kSleepStep);

            float mixL = 0.0f;
            float mixR = 0.0f;

            if (m_currentMasterGain > 0.00001f) {
                for (auto &ch : m_channels) {
                    const bool ready = (ch.noise != NoiseKind::None || ch.loaded);
                    const float targetGain = (ch.active && ready) ? ch.volume : 0.0f;
                    if (ch.currentGain < targetGain)
                        ch.currentGain = std::min(targetGain, ch.currentGain + ch.fadeStep);
                    else if (ch.currentGain > targetGain)
                        ch.currentGain = std::max(targetGain, ch.currentGain - ch.fadeStep);

                    if (ch.currentGain <= 0.00001f)
                        continue;

                    float sL = 0.0f;
                    float sR = 0.0f;
                    if (ch.noise != NoiseKind::None) {
                        sL = nextNoiseSample(ch.noise, ch.noiseL);
                        sR = nextNoiseSample(ch.noise, ch.noiseR);
                    } else if (!ch.pcm.empty()) {
                        const size_t totalFrames = ch.pcm.size() / Channels;
                        const size_t idx = ch.frameCursor * Channels;
                        sL = static_cast<float>(ch.pcm[idx]) * kInvInt16;
                        sR = static_cast<float>(ch.pcm[idx + 1]) * kInvInt16;
                        ch.frameCursor = (ch.frameCursor + 1) % totalFrames;
                    }

                    if (ch.lpAlpha < 0.999f) {
                        ch.lpL += ch.lpAlpha * (sL - ch.lpL);
                        ch.lpR += ch.lpAlpha * (sR - ch.lpR);
                        sL = ch.lpL;
                        sR = ch.lpR;
                    }

                    mixL += sL * ch.currentGain * ch.panGainL;
                    mixR += sR * ch.currentGain * ch.panGainR;
                }

                for (auto &shot : m_activeOneShots) {
                    const size_t totalFrames = shot.pcm ? shot.pcm->size() / Channels : 0;
                    if (shot.cursor < totalFrames) {
                        const size_t idx = shot.cursor * Channels;
                        mixL += static_cast<float>((*shot.pcm)[idx]) * kInvInt16 * shot.gainL;
                        mixR += static_cast<float>((*shot.pcm)[idx + 1]) * kInvInt16 * shot.gainR;
                        ++shot.cursor;
                    }
                }
            }

            if (m_warmthAlpha < 0.999f) {
                m_warmthLpL += m_warmthAlpha * (mixL - m_warmthLpL);
                m_warmthLpR += m_warmthAlpha * (mixR - m_warmthLpR);
                mixL = m_warmthLpL;
                mixR = m_warmthLpR;
            }

            constexpr float kMakeupGain = 1.65f;
            const float gain = m_currentMasterGain * m_currentDuckGain * m_currentSleepGain * kMakeupGain;
            float outL = mixL * gain;
            float outR = mixR * gain;

            if (m_chimeRemaining > 0) {
                const float t = 1.0f - static_cast<float>(m_chimeRemaining) / static_cast<float>(kChimeTotalSamples);
                const float env = std::min(1.0f, t / 0.015f) * std::exp(-t * 4.2f);
                const float chimeLevel = 0.18f * std::max(0.30f, m_masterVolume);
                const float chime = static_cast<float>(0.65 * std::sin(m_chimePhase1) + 0.35 * std::sin(m_chimePhase2))
                                    * env * chimeLevel;
                constexpr double kInc1 = 2.0 * 3.14159265358979323846 * 528.0 / SampleRate;
                constexpr double kInc2 = 2.0 * 3.14159265358979323846 * 792.0 / SampleRate;
                m_chimePhase1 += kInc1;
                m_chimePhase2 += kInc2;
                --m_chimeRemaining;
                outL += chime;
                outR += chime;
            }

            out[static_cast<size_t>(i) * 2] = softClip(outL);
            out[static_cast<size_t>(i) * 2 + 1] = softClip(outR);
        }

        m_activeOneShots.erase(
            std::remove_if(m_activeOneShots.begin(), m_activeOneShots.end(),
                           [](const ActiveOneShot &shot) {
                               return !shot.pcm || shot.cursor >= shot.pcm->size() / Channels;
                           }),
            m_activeOneShots.end());
        if (!m_playing && m_currentMasterGain <= 0.0001f)
            m_activeOneShots.clear();

        stillActive = m_playing || m_currentMasterGain > 0.0001f || m_chimeRemaining > 0;
        if (!m_playing && m_currentMasterGain <= 0.0001f && m_chimeRemaining == 0 && !m_notifiedFadeOut) {
            m_notifiedFadeOut = true;
            triggerFadeOutDone = true;
        }
    }

    if (triggerFadeOutDone) {
        // Release the PipeWire/ALSA stream on the GUI thread so idle CPU is zero.
        QMetaObject::invokeMethod(this, [this] {
            stopSinkIfIdle();
            emit fadeOutFinished();
        }, Qt::QueuedConnection);
    }

    return stillActive;
}
