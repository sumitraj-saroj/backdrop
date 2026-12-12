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
    void setMasterVolume(float volume);
    void setPlaying(bool playing, int fadeDurationMs = 180);

    bool isAudioRunning() const;
    bool isChannelLoaded(const QString &id) const;
    bool isChannelLoading(const QString &id) const;
    QString channelError(const QString &id) const;
    size_t channelFrameCount(const QString &id) const;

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
    };

    static DecodedAudio decodeFile(const QString &filePath);
    void enqueueDecode(const QString &id, const QString &filePath, uint64_t generation);
    void decodeWorkerLoop();
    void ensureSinkStarted();
    void stopSinkIfIdle();
    void resetAudioOutput();
    static float nextNoiseSample(NoiseKind kind, NoiseState &state);

    bool m_audioOutputEnabled = true;
    mutable QMutex m_mutex;
    std::vector<Channel> m_channels;
    uint64_t m_nextGeneration = 1;
    bool m_playing = false;
    float m_masterVolume = 0.8f;
    float m_currentMasterGain = 0.0f;
    float m_masterStepPerSample = 1.0f / (0.18f * SampleRate);
    bool m_notifiedFadeOut = false;

    std::mutex m_decodeMutex;
    std::condition_variable m_decodeCv;
    std::deque<DecodeRequest> m_decodeQueue;
    bool m_decodeStop = false;
    std::thread m_decodeThread;

    std::unique_ptr<MixerDevice> m_device;
    std::unique_ptr<QAudioSink> m_sink;
};
