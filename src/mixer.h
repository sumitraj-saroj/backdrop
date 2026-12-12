#pragma once

#include <QMutex>
#include <QObject>
#include <QString>
#include <condition_variable>
#include <cstdint>
#include <deque>
#include <memory>
#include <mutex>
#include <thread>
#include <vector>

class QAudioSink;
class MixerDevice;

// Low-latency float PCM mixer over a single QAudioSink stream. Decodes Ogg
// Vorbis files with libsndfile for sample-accurate gapless looping, synthesizes
// white/pink/brown noise in real time, and ramps channel and master gains per
// sample so toggles and sleep-timer fades never click or pop.
class AudioMixer : public QObject {
    Q_OBJECT

public:
    enum class NoiseKind {
        None,
        White,
        Pink,
        Brown,
    };

    static constexpr int SampleRate = 44100;
    static constexpr int Channels = 2;

    explicit AudioMixer(bool enableAudioOutput = true, QObject *parent = nullptr);
    ~AudioMixer() override;

    void registerChannel(const QString &id, const QString &filePath, NoiseKind noise = NoiseKind::None);
    void removeChannel(const QString &id);
    void setChannelState(const QString &id, bool active, float volume, int fadeDurationMs = 180);
    void setChannelTone(const QString &id, float pan, float distance);
    void registerOneShot(const QString &id, const QString &filePath);
    void triggerOneShot(const QString &id, float gain = 0.5f, float pan = 0.0f);
    void setMasterVolume(float volume);
    void setWarmth(float warmth);
    void setDuckingFactor(float factor);
    void setSleepFadeFactor(float factor);
    void triggerChime();
    void setPlaying(bool playing, int fadeDurationMs = 180);

    bool isAudioRunning() const;
    bool isChannelLoaded(const QString &id) const;
    bool isChannelLoading(const QString &id) const;
    bool isOneShotLoaded(const QString &id) const;
    int activeOneShotCount() const;
    QString channelError(const QString &id) const;
    size_t channelFrameCount(const QString &id) const;
    float channelVolume(const QString &id) const;
    float channelPan(const QString &id) const;
    float channelDistance(const QString &id) const;
    float warmth() const;
    float duckingTarget() const;
    float sleepFadeTarget() const;
    bool isChimeActive() const;

    // Renders interleaved stereo float32 frames into out (size = frames * 2).
    // Returns true if audio is still active or fading out.
    bool renderFrames(float *out, int frames);

    static float softClip(float x);
    static void applyLoopCrossfade(std::vector<int16_t> &pcm, int crossfadeFrames = SampleRate / 5);

signals:
    void audioError(const QString &message);
    void channelErrorChanged(const QString &id, const QString &message);
    void channelLoadingChanged(const QString &id, bool loading);
    void channelLoaded(const QString &id);
    void fadeOutFinished();

private:
    struct NoiseState {
        uint32_t rng = 0x12345678u;
        float b0 = 0.0f, b1 = 0.0f, b2 = 0.0f, b3 = 0.0f, b4 = 0.0f, b5 = 0.0f, b6 = 0.0f;
        float brown = 0.0f;
    };

    struct Channel {
        QString id;
        QString filePath;
        NoiseKind noise = NoiseKind::None;
        bool active = false;
        float volume = 0.5f;
        float currentGain = 0.0f;
        float fadeStep = 1.0f / (0.18f * SampleRate);
        float pan = 0.0f;
        float panGainL = 1.0f;
        float panGainR = 1.0f;
        float distance = 0.0f;
        float lpAlpha = 1.0f;
        float lpL = 0.0f;
        float lpR = 0.0f;
        bool loaded = false;
        bool decoding = false;
        uint64_t generation = 0;
        QString error;
        std::vector<int16_t> pcm; // interleaved stereo at SampleRate
        size_t frameCursor = 0;
        NoiseState noiseL;
        NoiseState noiseR;
    };

    struct DecodedAudio {
        std::vector<int16_t> pcm;
        QString error;
    };

    struct DecodeRequest {
        QString id;
        QString filePath;
        uint64_t generation = 0;
        bool isOneShot = false;
    };

    struct OneShotSample {
        QString id;
        QString filePath;
        bool loaded = false;
        bool decoding = false;
        bool hasPending = false;
        float pendingGain = 0.5f;
        float pendingPan = 0.0f;
        std::shared_ptr<const std::vector<int16_t>> pcm;
    };

    struct ActiveOneShot {
        std::shared_ptr<const std::vector<int16_t>> pcm;
        size_t cursor = 0;
        float gainL = 0.5f;
        float gainR = 0.5f;
    };

    static DecodedAudio decodeFile(const QString &filePath, bool loopCrossfade = true);
    void enqueueDecode(const QString &id, const QString &filePath, uint64_t generation, bool isOneShot = false);
    void decodeWorkerLoop();
    void ensureSinkStarted();
    void stopSinkIfIdle();
    void resetAudioOutput();
    static float nextNoiseSample(NoiseKind kind, NoiseState &state);

    bool m_audioOutputEnabled = true;
    mutable QMutex m_mutex;
    std::vector<Channel> m_channels;
    std::vector<OneShotSample> m_oneShotSamples;
    std::vector<ActiveOneShot> m_activeOneShots;
    uint64_t m_nextGeneration = 1;
    bool m_playing = false;
    float m_masterVolume = 0.8f;
    float m_currentMasterGain = 0.0f;
    float m_masterStepPerSample = 1.0f / (0.18f * SampleRate);
    float m_warmth = 0.0f;
    float m_warmthAlpha = 1.0f;
    float m_warmthLpL = 0.0f;
    float m_warmthLpR = 0.0f;
    float m_targetDuckGain = 1.0f;
    float m_currentDuckGain = 1.0f;
    float m_targetSleepGain = 1.0f;
    float m_currentSleepGain = 1.0f;
    int m_chimeRemaining = 0;
    double m_chimePhase1 = 0.0;
    double m_chimePhase2 = 0.0;
    bool m_notifiedFadeOut = false;

    std::mutex m_decodeMutex;
    std::condition_variable m_decodeCv;
    std::deque<DecodeRequest> m_decodeQueue;
    bool m_decodeStop = false;
    std::thread m_decodeThread;

    std::unique_ptr<MixerDevice> m_device;
    std::unique_ptr<QAudioSink> m_sink;
};
