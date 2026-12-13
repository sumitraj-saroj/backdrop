#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocalServer>
#include <QLocalSocket>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickItem>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QRegularExpression>
#include <QTemporaryDir>
#include <QWheelEvent>
#include <QtTest>
#include <cmath>
#include <sndfile.h>

#include "backend.h"
#include "cli.h"
#include "mixer.h"
#include "theme.h"
#include "translator.h"

namespace {

bool write(const QString &path, const QByteArray &contents) {
    QFile file(path);
    return file.open(QIODevice::WriteOnly) && file.write(contents) == contents.size();
}

int lines(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? file.readAll().count('\n') : 0;
}

// The window's item with this objectName. What a Repeater, ListView or Loader
// makes isn't a QObject child of the window, so findChild never finds it; walk
// the items instead. Popups aren't items: find those with findChild.
QQuickItem *item(QQuickItem *from, const QString &name) {
    for (auto *child : from->childItems()) {
        if (child->objectName() == name)
            return child;
        if (auto *found = item(child, name))
            return found;
    }
    return nullptr;
}

// A hyprctl that answers with response.json beside it and counts its calls.
QString fakeHyprctl(const QString &directory) {
    const QString command = directory + "/hyprctl";
    write(command, "#!/bin/bash\necho >> '" + directory.toUtf8() + "/calls'\ncat '" + directory.toUtf8()
                       + "/response.json'\n");
    QFile::setPermissions(command, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    return command;
}

QJsonObject readCatalog(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(file.readAll()).object() : QJsonObject();
}

// The placeholders in a text, sorted: %1 to %99, and the count (%n, %Ln).
QStringList placeholders(const QString &text) {
    static const QRegularExpression placeholder("%L?(?:[1-9][0-9]?|n)");
    QStringList found;
    for (auto it = placeholder.globalMatch(text); it.hasNext();)
        found << it.next().captured();
    found.sort();
    return found;
}

// Every text the sources hand to qsTr() or tr(), and whether a call passes it
// a count. It walks the code a token at a time, so a string never hides a
// comment or the other way round, C++'s adjacent literals join, and QML's
// single quotes count. A text that isn't a literal can't be in a catalog.
QMap<QString, bool> translatables(const QString &folder, QStringList *problems) {
    QMap<QString, bool> found;
    for (const QFileInfo &info : QDir(folder).entryInfoList({"*.qml", "*.js", "*.cpp", "*.h"}, QDir::Files)) {
        QFile file(info.filePath());
        if (!file.open(QIODevice::ReadOnly))
            continue;
        const QString code = QString::fromUtf8(file.readAll());
        qsizetype i = 0;
        auto literal = [&](QString *text) {
            const QChar quote = code[i++];
            for (; i < code.size() && code[i] != quote; ++i) {
                if (code[i] == '\\' && i + 1 < code.size()) {
                    const QChar escaped = code[++i];
                    const int digits = escaped == 'u' ? 4 : escaped == 'x' ? 2 : 0;
                    bool hex = false;
                    const ushort unit = code.mid(i + 1, digits).toUShort(&hex, 16);
                    if (digits && hex) {
                        *text += QChar(unit);
                        i += digits;
                    } else {
                        *text += escaped == 'n' ? QChar('\n') : escaped == 't' ? QChar('\t') : escaped;
                    }
                } else {
                    *text += code[i];
                }
            }
            ++i;
        };
        auto skipSpace = [&] {
            while (i < code.size() && code[i].isSpace())
                ++i;
        };
        while (i < code.size()) {
            const QChar c = code[i];
            if (code.mid(i, 2) == "//") {
                i = code.indexOf('\n', i);
                if (i < 0)
                    break;
            } else if (code.mid(i, 2) == "/*") {
                i = code.indexOf("*/", i + 2);
                if (i < 0)
                    break;
                i += 2;
            } else if (c == '"' || c == '\'') {
                QString skipped;
                literal(&skipped);
            } else if (c.isLetter() || c == '_') {
                const qsizetype start = i;
                while (i < code.size() && (code[i].isLetterOrNumber() || code[i] == '_'))
                    ++i;
                const QString word = code.mid(start, i - start);
                skipSpace();
                if ((word != "qsTr" && word != "tr") || i >= code.size() || code[i] != '(')
                    continue;
                ++i;
                skipSpace();
                if (i >= code.size() || (code[i] != '"' && code[i] != '\'')) {
                    *problems << info.fileName() + ": not a literal: " + code.mid(start, 40);
                    continue;
                }
                QString text;
                do {
                    literal(&text);
                    skipSpace();
                } while (i < code.size() && code[i] == '"');
                // The arguments after the text, to the call's closing parenthesis.
                int depth = 0, commas = 0;
                while (i < code.size()) {
                    const QChar d = code[i];
                    if (d == '"' || d == '\'') {
                        QString skipped;
                        literal(&skipped);
                        continue;
                    }
                    if (d == '(' || d == '[' || d == '{')
                        ++depth;
                    else if ((d == ')' || d == ']' || d == '}') && depth-- == 0)
                        break;
                    else if (d == ',' && depth == 0)
                        ++commas;
                    ++i;
                }
                found[text] = found.value(text) || commas >= 2;
            } else {
                ++i;
            }
        }
    }
    return found;
}

} // namespace

class BackdropTests : public QObject {
    Q_OBJECT

private slots:
    void initTestCase() { QQuickStyle::setStyle("Material"); }

    void backendStatePersistenceAndRecovery() {
        QTemporaryDir dir;
        const QString statePath = dir.filePath("state.json");
        const QString soundsDir = QFileInfo(QFINDTESTDATA("../sounds/rain.ogg")).absolutePath();

        {
            Backend backend(statePath, soundsDir, false);
            QCOMPARE(backend.sounds()->rowCount(), 16);
            QVERIFY(!backend.playing());
            QCOMPARE(backend.activeCount(), 0);

            backend.toggleSound("rain");
            backend.toggleSound("brown_noise");
            backend.setSoundVolume("rain", 0.42);
            backend.setMasterVolume(0.75);
            backend.setWindowSize(500, 700);
            backend.saveStateNow();

            QVERIFY(backend.playing());
            QCOMPARE(backend.activeCount(), 2);
        }

        // Restores mix paused by default when autoplay is false.
        {
            Backend restored(statePath, soundsDir, false);
            QVERIFY(!restored.playing());
            QCOMPARE(restored.activeCount(), 2);
            QCOMPARE(restored.masterVolume(), 0.75);
            QCOMPARE(restored.windowWidth(), 500);
            QCOMPARE(restored.windowHeight(), 700);
            restored.setAutoplay(true);
            restored.saveStateNow();
        }

        // Starts playing automatically when autoplay is enabled.
        {
            Backend autoplayed(statePath, soundsDir, false);
            QVERIFY(autoplayed.autoplay());
            QVERIFY(autoplayed.playing());
            QCOMPARE(autoplayed.activeCount(), 2);
        }

        // Corrupt JSON falls back cleanly without crashing.
        QVERIFY(write(statePath, "{not valid json!!!"));
        Backend recovered(statePath, soundsDir, false);
        QVERIFY(!recovered.playing());
        QCOMPARE(recovered.activeCount(), 0);
        QCOMPARE(recovered.masterVolume(), 0.8);
    }

    void backendSleepTimerAndStopAll() {
        QTemporaryDir dir;
        const QString soundsDir = QFileInfo(QFINDTESTDATA("../sounds/rain.ogg")).absolutePath();
        Backend backend(dir.filePath("state.json"), soundsDir, false);

        backend.startSleepTimer(15);
        QVERIFY(backend.sleepTimerActive());
        QCOMPARE(backend.sleepRemainingSeconds(), 15 * 60);
        QVERIFY(backend.playing());
        QCOMPARE(backend.activeCount(), 1);

        backend.stopAll();
        QVERIFY(!backend.sleepTimerActive());
        QVERIFY(!backend.playing());
        QCOMPARE(backend.activeCount(), 0);
    }

    void mixerRendersNoiseLoopsAndFades() {
        const QString rainPath = QFileInfo(QFINDTESTDATA("../sounds/rain.ogg")).absoluteFilePath();
        AudioMixer mixer(false);
        mixer.registerChannel("rain", rainPath, AudioMixer::NoiseKind::None);
        mixer.registerChannel("missing", "/nonexistent/backdrop_missing.ogg", AudioMixer::NoiseKind::None);
        mixer.registerChannel("pink", {}, AudioMixer::NoiseKind::Pink);
        mixer.setMasterVolume(0.8f);

        // Missing file reports error cleanly without crashing.
        mixer.setChannelState("missing", true, 0.5f);
        QTRY_VERIFY(!mixer.channelError("missing").isEmpty());

        // Real Ogg Vorbis + real-time Pink noise mix with smooth fade-in.
        mixer.setChannelState("rain", true, 0.6f);
        mixer.setChannelState("pink", true, 0.4f);
        QTRY_VERIFY(mixer.isChannelLoaded("rain"));
        QVERIFY(mixer.channelError("rain").isEmpty());
        mixer.setPlaying(true, 50);

        std::vector<float> buf(4096 * 2, 0.0f);
        QVERIFY(mixer.renderFrames(buf.data(), 4096));

        float peak = 0.0f;
        for (float s : buf) {
            QVERIFY(std::isfinite(s));
            QVERIFY(std::abs(s) <= 1.0f);
            peak = std::max(peak, std::abs(s));
        }
        QVERIFY(peak > 0.01f);

        // Fade out reaches silence smoothly.
        mixer.setPlaying(false, 20);
        for (int i = 0; i < 4; ++i)
            mixer.renderFrames(buf.data(), 1024);
        QVERIFY(!mixer.renderFrames(buf.data(), 1024));
    }

    void softClipIsContinuous() {
        // Linear up to |x| <= 0.8.
        for (float x : {-0.8f, -0.4f, 0.0f, 0.4f, 0.8f})
            QCOMPARE(AudioMixer::softClip(x), x);

        // Odd symmetry, monotonicity, and bounded output.
        QVERIFY(AudioMixer::softClip(10.0f) > 0.99f && AudioMixer::softClip(10.0f) <= 1.0f);
        QVERIFY(AudioMixer::softClip(-10.0f) < -0.99f && AudioMixer::softClip(-10.0f) >= -1.0f);

        // Continuity across [-2.0, 2.0], including both +/-0.8 knees.
        constexpr float step = 0.001f;
        float prev = AudioMixer::softClip(-2.0f);
        for (int i = -1999; i <= 2000; ++i) {
            const float x = static_cast<float>(i) * step;
            const float y = AudioMixer::softClip(x);
            QVERIFY(std::isfinite(y));
            QVERIFY(y >= prev);
            QVERIFY(std::abs(y - prev) <= step + 1e-5f);
            QVERIFY(std::abs(AudioMixer::softClip(-x) + y) < 1e-6f);
            prev = y;
        }
    }

    void loopCrossfadeHasNoJumpAtWrapPoint() {
        QTemporaryDir dir;
        const QString wavPath = dir.filePath("step.wav");
        constexpr int totalFrames = AudioMixer::SampleRate; // 1.0 s
        std::vector<int16_t> samples(static_cast<size_t>(totalFrames) * AudioMixer::Channels);
        // Smooth ramp from +16000 down to -16000: continuous everywhere except the wrap point.
        for (int i = 0; i < totalFrames; ++i) {
            const double t = static_cast<double>(i) / static_cast<double>(totalFrames - 1);
            const auto val = static_cast<int16_t>(std::lround(16000.0 * (1.0 - 2.0 * t)));
            samples[static_cast<size_t>(i) * 2] = val;
            samples[static_cast<size_t>(i) * 2 + 1] = val;
        }
        SF_INFO sfInfo{};
        sfInfo.samplerate = AudioMixer::SampleRate;
        sfInfo.channels = AudioMixer::Channels;
        sfInfo.format = SF_FORMAT_WAV | SF_FORMAT_PCM_16;
        SNDFILE *sf = sf_open(wavPath.toUtf8().constData(), SFM_WRITE, &sfInfo);
        QVERIFY(sf != nullptr);
        QCOMPARE(sf_writef_short(sf, samples.data(), totalFrames), static_cast<sf_count_t>(totalFrames));
        sf_close(sf);

        AudioMixer mixer(false);
        mixer.registerChannel("step", wavPath, AudioMixer::NoiseKind::None);
        mixer.setMasterVolume(1.0f);
        mixer.setChannelState("step", true, 1.0f);
        QTRY_VERIFY(mixer.isChannelLoaded("step"));
        QVERIFY(mixer.channelError("step").isEmpty());
        const size_t loopFrames = mixer.channelFrameCount("step");
        QCOMPARE(loopFrames, static_cast<size_t>(AudioMixer::SampleRate - AudioMixer::SampleRate / 5));

        mixer.setPlaying(true, 10);
        // Render 0.3s to let fade-in settle, then render across multiple loop wraps.
        std::vector<float> warmup(static_cast<size_t>(AudioMixer::SampleRate / 3) * 2);
        QVERIFY(mixer.renderFrames(warmup.data(), AudioMixer::SampleRate / 3));

        std::vector<float> loopBuf(loopFrames * 2 * 2);
        QVERIFY(mixer.renderFrames(loopBuf.data(), static_cast<int>(loopFrames * 2)));

        float maxJump = 0.0f;
        for (size_t i = 2; i < loopBuf.size(); ++i)
            maxJump = std::max(maxJump, std::abs(loopBuf[i] - loopBuf[i - 2]));
        QVERIFY2(maxJump < 0.01f, qPrintable(QString("Loop sample jump too large: %1").arg(maxJump)));

        // Verify real bundled loops (cafe.ogg and wind.ogg) also wrap cleanly.
        for (const char *name : {"cafe.ogg", "wind.ogg"}) {
            AudioMixer oggMixer(false);
            const QString path = QFileInfo(QFINDTESTDATA(QString("../sounds/") + name)).absoluteFilePath();
            oggMixer.registerChannel(name, path, AudioMixer::NoiseKind::None);
            oggMixer.setMasterVolume(0.8f);
            oggMixer.setChannelState(name, true, 0.8f);
            QTRY_VERIFY(oggMixer.isChannelLoaded(name));
            const size_t frames = oggMixer.channelFrameCount(name);
            QVERIFY(frames > 10000);
            oggMixer.setPlaying(true, 10);

            // Advance near the end of the first loop, then render across the wrap boundary.
            const int preFrames = static_cast<int>(frames - 64);
            std::vector<float> pre(static_cast<size_t>(preFrames) * 2);
            oggMixer.renderFrames(pre.data(), preFrames);
            std::vector<float> wrap(128 * 2);
            oggMixer.renderFrames(wrap.data(), 128);

            // Check the exact wrap boundary (frames 63 -> 64) and surrounding samples.
            float wrapJump = 0.0f;
            for (size_t i = 2; i < wrap.size(); ++i)
                wrapJump = std::max(wrapJump, std::abs(wrap[i] - wrap[i - 2]));
            QVERIFY2(wrapJump < 0.15f, qPrintable(QString("%1 wrap jump too large: %2").arg(name).arg(wrapJump)));
        }
    }

    void firstToggleDecodesOffMainThread() {
        const QString riverPath = QFileInfo(QFINDTESTDATA("../sounds/river.ogg")).absoluteFilePath();
        AudioMixer mixer(false);
        mixer.registerChannel("river", riverPath, AudioMixer::NoiseKind::None);
        QSignalSpy loadingSpy(&mixer, &AudioMixer::channelLoadingChanged);
        QSignalSpy loadedSpy(&mixer, &AudioMixer::channelLoaded);

        QElapsedTimer timer;
        timer.start();
        mixer.setChannelState("river", true, 0.7f);
        mixer.setPlaying(true, 50);
        const qint64 elapsedMs = timer.elapsed();

        // Toggling must return immediately instead of blocking on Vorbis decoding.
        QVERIFY2(elapsedMs < 25, qPrintable(QString("setChannelState blocked for %1 ms").arg(elapsedMs)));
        QVERIFY(!mixer.isChannelLoaded("river"));
        QVERIFY(mixer.isChannelLoading("river"));

        // Rendering while still decoding stays silent/finite and never crashes.
        std::vector<float> buf(512 * 2, 0.0f);
        QVERIFY(mixer.renderFrames(buf.data(), 512));

        QTRY_COMPARE_WITH_TIMEOUT(loadedSpy.count(), 1, 5000);
        QVERIFY(mixer.isChannelLoaded("river"));
        QVERIFY(!mixer.isChannelLoading("river"));
        QCOMPARE(loadingSpy.count(), 2);
        QCOMPARE(loadingSpy.at(0).at(1).toBool(), true);
        QCOMPARE(loadingSpy.at(1).at(1).toBool(), false);
        QVERIFY(mixer.channelError("river").isEmpty());
        QVERIFY(mixer.channelFrameCount("river") > 0);
    }

    void cliServerHandlesToggleAndStatus() {
        QTemporaryDir dir;
        const QString soundsDir = QFileInfo(QFINDTESTDATA("../sounds/rain.ogg")).absolutePath();
        Backend backend(dir.filePath("state.json"), soundsDir, false);
        const QString sockName = dir.filePath("ipc.sock");
        CliServer server(&backend, sockName);
        QVERIFY(server.isListening());

        QLocalSocket client;
        client.connectToServer(sockName);
        QTRY_COMPARE(client.state(), QLocalSocket::ConnectedState);
        client.write("toggle\n");
        client.flush();
        QTRY_VERIFY(client.bytesAvailable() > 0);
        const QJsonObject reply = QJsonDocument::fromJson(client.readAll()).object();
        QVERIFY(reply["playing"].toBool());
        QCOMPARE(reply["activeCount"].toInt(), 1);
    }

    void backendPresetsAndCliPreset() {
        QTemporaryDir dir;
        const QString statePath = dir.filePath("state.json");
        const QString soundsDir = QFileInfo(QFINDTESTDATA("../sounds/rain.ogg")).absolutePath();

        {
            Backend backend(statePath, soundsDir, false);
            QVERIFY(backend.presets().size() >= 4);
            QVERIFY(backend.applyPresetByIndex(0));
            QCOMPARE(backend.currentPreset(), QString("Deep Focus"));
            QVERIFY(backend.playing());
            QCOMPARE(backend.activeCount(), 2);

            backend.toggleSound("wind");
            QVERIFY(backend.savePreset("My Mix"));
            QCOMPARE(backend.currentPreset(), QString("My Mix"));
            backend.saveStateNow();
        }

        // Saved preset persists and can be applied via CLI IPC.
        Backend restored(statePath, soundsDir, false);
        const QString sockName = dir.filePath("preset.sock");
        CliServer server(&restored, sockName);
        QVERIFY(server.isListening());

        QLocalSocket client;
        client.connectToServer(sockName);
        QTRY_COMPARE(client.state(), QLocalSocket::ConnectedState);
        client.write("preset:My Mix\n");
        client.flush();
        QTRY_VERIFY(client.bytesAvailable() > 0);
        const QJsonObject reply = QJsonDocument::fromJson(client.readAll()).object();
        QCOMPARE(reply["currentPreset"].toString(), QString("My Mix"));
        QCOMPARE(reply["activeCount"].toInt(), 3);

        restored.deletePreset("My Mix");
        QVERIFY(restored.currentPreset().isEmpty());
    }

    void backendSoloAndActiveOnlyFilter() {
        QTemporaryDir dir;
        const QString soundsDir = QFileInfo(QFINDTESTDATA("../sounds/rain.ogg")).absolutePath();
        Backend backend(dir.filePath("state.json"), soundsDir, false);

        backend.toggleSound("rain");
        backend.toggleSound("wind");
        backend.toggleSound("campfire");
        QCOMPARE(backend.activeCount(), 3);

        // Active-only filter shows only the 3 active sounds.
        backend.setActiveOnly(true);
        QVERIFY(backend.activeOnly());
        QCOMPARE(backend.sounds()->rowCount(), 3);

        // Solo isolates wind, then restores all 3 on second solo.
        backend.soloSound("wind");
        QCOMPARE(backend.soloedSoundId(), QString("wind"));
        QCOMPARE(backend.activeCount(), 1);
        QCOMPARE(backend.sounds()->rowCount(), 1);

        backend.soloSound("wind");
        QVERIFY(backend.soloedSoundId().isEmpty());
        QCOMPARE(backend.activeCount(), 3);
        QCOMPARE(backend.sounds()->rowCount(), 3);
    }

    void backendCustomSoundsPersistence() {
        QTemporaryDir dir;
        const QString statePath = dir.filePath("state.json");
        const QString soundsDir = QFileInfo(QFINDTESTDATA("../sounds/rain.ogg")).absolutePath();
        const QString sampleOgg = QFileInfo(QFINDTESTDATA("../sounds/rain.ogg")).absoluteFilePath();

        QString addedId;
        {
            Backend backend(statePath, soundsDir, false);
            QCOMPARE(backend.sounds()->rowCount(), 16);
            QVERIFY(!backend.addCustomSound("/nonexistent/audio.ogg"));
            QVERIFY(backend.addCustomSound(sampleOgg));
            QCOMPARE(backend.sounds()->rowCount(), 17);
            addedId = backend.sounds()->data(backend.sounds()->index(16, 0), SoundModel::IdRole).toString();
            QVERIFY(addedId.startsWith("custom_"));
            // Custom sound displays its human name (not raw custom_<hex> ID) in summary & JSON.
            QCOMPARE(backend.activeSummary(), QString("rain"));
            QVERIFY(!backend.statusJson().contains("custom_name_leak"));
            const QJsonObject st = QJsonDocument::fromJson(backend.statusJson()).object();
            QCOMPARE(st["activeSounds"].toArray().first().toObject()["name"].toString(), QString("rain"));
            backend.saveStateNow();
        }

        // Custom sound reloads on next launch and can be cleanly removed.
        Backend restored(statePath, soundsDir, false);
        QCOMPARE(restored.sounds()->rowCount(), 17);
        restored.removeCustomSound(addedId);
        QCOMPARE(restored.sounds()->rowCount(), 16);
    }

    void themeFallsBack() {
        QTemporaryDir dir;
        Theme theme(dir.path());
        QCOMPARE(theme.accent(), QColor("#FFD60A"));
        QCOMPARE(theme.accentForeground(), QColor("black"));
        QVERIFY(!theme.light());
        QCOMPARE(theme.radius(), 0);
    }

    void themeReadsThePalette() {
        QTemporaryDir dir;
        QVERIFY(QDir(dir.path()).mkpath("theme"));
        QVERIFY(write(dir.path() + "/theme/colors.toml", "mode = \"light\"\n"
                                                         "theme_type = \"dark\"\n"
                                                         "accent = \"#112233\"\n"
                                                         "bg = #fafafa # paper\n"
                                                         "foreground = '#202020'\n"
                                                         "color1 = \"#aa0000\"\n"));

        Theme theme(dir.path());
        QCOMPARE(theme.accent(), QColor("#112233"));
        QCOMPARE(theme.accentForeground(), QColor("white"));
        QCOMPARE(theme.background(), QColor("#fafafa"));
        QCOMPARE(theme.foreground(), QColor("#202020"));
        QCOMPARE(theme.colors().value("red").value<QColor>(), QColor("#aa0000"));
        QVERIFY(theme.light());
    }

    void themeAsksHyprlandAgainOnlyWhenItReloads() {
        // The fake Hyprland lives outside the theme directory, whose changes
        // the Theme also follows.
        QTemporaryDir dir, hypr;
        const QString command = fakeHyprctl(hypr.path());
        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":4}"));
        QLocalServer events;
        QVERIFY(events.listen(hypr.filePath("events.sock")));

        // Once on start, and once more when the event socket connects.
        Theme theme(dir.path(), nullptr, command, events.fullServerName());
        QTRY_VERIFY(events.hasPendingConnections());
        QLocalSocket *hyprland = events.nextPendingConnection();
        QTRY_COMPARE(lines(hypr.filePath("calls")), 2);
        QTRY_COMPARE(theme.radius(), 4);

        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":10}"));
        QTest::qWait(300);
        QCOMPARE(lines(hypr.filePath("calls")), 2);
        // Events arrive in pieces; only a whole configreloaded line counts.
        hyprland->write("activewindow>>kitty,~\nconfigrel");
        hyprland->flush();
        QTest::qWait(100);
        QCOMPARE(lines(hypr.filePath("calls")), 2);
        hyprland->write("oaded>>\n");
        QTRY_COMPARE(theme.radius(), 10);
        QCOMPARE(lines(hypr.filePath("calls")), 3);
    }

    void themeReachesHyprlandOnceItListens() {
        QTemporaryDir dir, hypr;
        const QString command = fakeHyprctl(hypr.path());
        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":4}"));
        Theme theme(dir.path(), nullptr, command, hypr.filePath("events.sock"));
        QTRY_COMPARE(theme.radius(), 4);

        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":8}"));
        QLocalServer events;
        QVERIFY(events.listen(hypr.filePath("events.sock")));
        QTRY_VERIFY_WITH_TIMEOUT(events.hasPendingConnections(), 5000);
        QTRY_COMPARE(theme.radius(), 8);
    }

    void translatorFallsBackToEnglish() {
        QTemporaryDir dir;
        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.language(), QString("en"));
        QVERIFY(translator.translate("Main", "Save").isNull());
    }

    void translatorFollowsTheLanguageFile() {
        QTemporaryDir dir;
        QVERIFY(write(dir.path() + "/language", "pt-BR\n"));
        QVERIFY(write(dir.path() + "/pt.json", R"({"Save": "Guardar", "Open": "Abrir"})"));
        QVERIFY(write(dir.path() + "/pt-BR.json", R"({"Save": "Salvar"})"));

        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.language(), QString("pt-BR"));
        QCOMPARE(translator.translate("Main", "Save"), QString("Salvar"));
        QCOMPARE(translator.translate("Main", "Open"), QString("Abrir"));
        QVERIFY(translator.translate("Main", "Quit").isNull());
    }

    void translatorSeesAFirstPick() {
        // Before the first pick there is no ~/.config/omarchy to watch.
        QTemporaryDir dir;
        QVERIFY(write(dir.path() + "/da.json", R"({"Save": "Gem"})"));
        Translator translator(dir.path() + "/omarchy/language", dir.path());
        QVERIFY(QDir(dir.path()).mkpath("omarchy"));
        QVERIFY(write(dir.path() + "/omarchy/language", "da\n"));
        QTRY_COMPARE(translator.translate("Main", "Save"), QString("Gem"));
    }

    void translatorPicksPluralForms() {
        QTemporaryDir dir;
        QVERIFY(write(dir.path() + "/language", "ru\n"));
        QVERIFY(write(dir.path() + "/en.json", R"({"%n clips": {"one": "%n clip", "other": "%n clips"},
                                                   "%n files": {"one": "%n file", "other": "%n files"}})"));
        QVERIFY(write(dir.path() + "/ru.json", R"({"%n clips": {"one": "%n клип", "few": "%n клипа", "many": "%n клипов", "other": "%n клипа"}})"));

        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.translate("Main", "%n clips", nullptr, 21), QString("%n клип"));
        QCOMPARE(translator.translate("Main", "%n clips", nullptr, 22), QString("%n клипа"));
        QCOMPARE(translator.translate("Main", "%n clips", nullptr, 25), QString("%n клипов"));
        // An untranslated counted string falls back to English, with English rules.
        QCOMPARE(translator.translate("Main", "%n files", nullptr, 21), QString("%n files"));
    }

    void englishCatalogListsEveryString() {
        // en.json is what translators work from: every text the sources
        // translate is in it, as itself or, when counted, as its English
        // plural forms, and nothing else is.
        const QString sources = QFileInfo(QFINDTESTDATA("../src/Main.qml")).absolutePath();
        QStringList problems;
        const QMap<QString, bool> used = translatables(sources, &problems);
        const QJsonObject english = readCatalog(sources + "/i18n/en.json");
        for (auto it = used.begin(); it != used.end(); ++it) {
            const QJsonValue value = english.value(it.key());
            if (value.isUndefined())
                problems << "missing from en.json: " + it.key();
            else if (it.value() && (value.toObject().keys() != QStringList{"one", "other"}
                                    || value.toObject().value("other").toString() != it.key()))
                problems << "counted, so needs its one and other forms: " + it.key();
            else if (!it.value() && value.toString() != it.key())
                problems << "should be itself: " + it.key();
        }
        for (const QString &key : english.keys())
            if (!used.contains(key))
                problems << "in en.json but no source translates it: " + key;
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join('\n')));
    }

    void catalogsMatchTheEnglishOne() {
        // A catalog may lack a string (it shows in English meanwhile), but what
        // it has translates something in en.json, with the same placeholders,
        // and a counted string has every form its language uses.
        const QString folder = QFileInfo(QFINDTESTDATA("../src/i18n/en.json")).absolutePath();
        const QJsonObject english = readCatalog(folder + "/en.json");
        QStringList problems;
        for (const QFileInfo &file : QDir(folder).entryInfoList({"*.json"}, QDir::Files)) {
            const QString code = file.completeBaseName();
            const QJsonObject catalog = readCatalog(file.filePath());
            if (catalog.isEmpty())
                problems << code + ": not a JSON object, or empty";
            // Some languages reach a form only at a million ("many" in French).
            QSet<QString> categories{"other", Translator::pluralCategory(code, 1000000)};
            for (long long n = 0; n <= 1000; ++n)
                categories << Translator::pluralCategory(code, n);
            for (auto it = catalog.begin(); it != catalog.end(); ++it) {
                const QString where = code + ": " + it.key() + ": ";
                const QJsonValue source = english.value(it.key());
                if (source.isUndefined()) {
                    problems << where + "not in en.json";
                } else if (source.isString()) {
                    if (!it.value().isString() || it.value().toString().isEmpty())
                        problems << where + "needs a translation";
                    else if (placeholders(it.value().toString()) != placeholders(it.key()))
                        problems << where + "has other placeholders than the English";
                } else {
                    const QJsonObject forms = it.value().toObject();
                    const QStringList wanted = placeholders(source.toObject().value("other").toString());
                    for (const QString &category : categories)
                        if (forms.value(category).toString().isEmpty())
                            problems << where + "needs its " + category + " form";
                    // A form other than "other" may say its number in words.
                    for (auto form = forms.begin(); form != forms.end(); ++form) {
                        const QStringList has = placeholders(form.value().toString());
                        QStringList needed = wanted;
                        if (form.key() != "other")
                            needed.removeIf([&](const QString &p) { return p.endsWith('n') && !has.contains(p); });
                        if (has != needed)
                            problems << where + form.key() + " has other placeholders than the English";
                    }
                }
            }
        }
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join('\n')));
    }

    void windowLoadsAndAnswersTheKeyboard() {
        // A temp language, state, and theme, so the test never depends on the desktop's.
        QTemporaryDir dir;
        const QString soundsDir = QFileInfo(QFINDTESTDATA("../sounds/rain.ogg")).absolutePath();
        Translator translator(dir.path() + "/language");
        QCoreApplication::installTranslator(&translator);
        Theme theme(dir.path());
        Backend backend(dir.filePath("state.json"), soundsDir, false);

        QQmlApplicationEngine engine;
        QStringList warnings;
        connect(&engine, &QQmlEngine::warnings, this, [&](const QList<QQmlError> &errors) {
            for (const auto &error : errors)
                warnings << error.toString();
        });
        engine.rootContext()->setContextProperty("translator", &translator);
        engine.rootContext()->setContextProperty("theme", &theme);
        engine.rootContext()->setContextProperty("backend", &backend);
        engine.load(QUrl("qrc:/Main.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        QVERIFY(QTest::qWaitForWindowExposed(window));
        window->requestActivate();
        QVERIFY(QTest::qWaitForWindowActive(window));

        auto *statusLabel = item(window->contentItem(), "statusLabel");
        QVERIFY(statusLabel);
        QCOMPARE(statusLabel->property("text").toString(), QString("No sounds active"));

        // Space starts playback with the first sound active.
        QTest::keyClick(window, Qt::Key_Space);
        QVERIFY(backend.playing());
        QCOMPARE(backend.activeCount(), 1);
        QCOMPARE(statusLabel->property("text").toString(), QString("1 sound active"));

        // The circular play button icon reads on the accent.
        auto *playIcon = item(window->contentItem(), "playIcon");
        QVERIFY(playIcon);
        QCOMPARE(playIcon->property("color").value<QColor>(), theme.accentForeground());

        // T opens the sleep timer popup, Escape closes it.
        auto *sleepPopup = window->findChild<QObject *>("sleepPopup");
        QVERIFY(sleepPopup);
        QTest::keyClick(window, 't');
        QTRY_VERIFY(sleepPopup->property("opened").toBool());
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!sleepPopup->property("visible").toBool());

        // ? opens the shortcuts overlay, Escape closes it.
        auto *help = window->findChild<QObject *>("help");
        QVERIFY(help);
        QTest::keyClick(window, '?');
        QTRY_VERIFY(help->property("opened").toBool());
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!help->property("visible").toBool());

        // X stops and clears all active sounds.
        QTest::keyClick(window, 'x');
        QVERIFY(!backend.playing());
        QCOMPARE(backend.activeCount(), 0);

        // M mutes/unmutes master, Shift+M toggles mini mode.
        QVERIFY(!backend.muted());
        QTest::keyClick(window, 'm');
        QVERIFY(backend.muted());
        QTest::keyClick(window, 'm');
        QVERIFY(!backend.muted());

        auto *miniBar = item(window->contentItem(), "miniBar");
        QVERIFY(miniBar);
        QVERIFY(!miniBar->property("visible").toBool());
        QTest::keyClick(window, 'm', Qt::ShiftModifier);
        QVERIFY(backend.miniMode());
        QVERIFY(miniBar->property("visible").toBool());
        QTest::keyClick(window, 'm', Qt::ShiftModifier);
        QVERIFY(!backend.miniMode());
        QVERIFY(!miniBar->property("visible").toBool());

        // '/' opens command palette; typing filters and Enter toggles Rain; '1' toggles layer 1 off.
        auto *palette = window->findChild<QObject *>("commandPalette");
        QVERIFY(palette);
        QTest::keyClick(window, '/');
        QTRY_VERIFY(palette->property("opened").toBool());
        for (const char ch : std::string("rain"))
            QTest::keyClick(window, ch);
        QTest::keyClick(window, Qt::Key_Return);
        QTRY_VERIFY(!palette->property("visible").toBool());
        QVERIFY(backend.activeCount() >= 1);
        QTest::keyClick(window, '1');
        QCOMPARE(backend.activeCount(), 0);

        // Responsive sizing (380, 600, 900, 1400 px wide and 440 px short) with zero QML warnings.
        auto *narrowTab = item(window->contentItem(), "narrowMixTab");
        QVERIFY(narrowTab);
        for (const QSize &sz : {QSize(380, 720), QSize(600, 440), QSize(900, 680), QSize(1400, 840)}) {
            window->resize(sz);
            QTest::qWait(40);
            QCOMPARE(narrowTab->isVisible(), sz.width() < 760);
        }

        // O opens focusPopup, B opens breathingPopup, N toggles sleepMode.
        auto *focusPopup = window->findChild<QObject *>("focusPopup");
        auto *breathingPopup = window->findChild<QObject *>("breathingPopup");
        auto *sleepOverlay = item(window->contentItem(), "sleepOverlay");
        QVERIFY(focusPopup && breathingPopup && sleepOverlay);
        QTest::keyClick(window, 'o');
        QTRY_VERIFY(focusPopup->property("opened").toBool());
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!focusPopup->property("visible").toBool());

        QTest::keyClick(window, 'b');
        QTRY_VERIFY(breathingPopup->property("opened").toBool());
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!breathingPopup->property("visible").toBool());

        QTest::keyClick(window, 'n');
        QVERIFY(backend.sleepMode());
        QVERIFY(sleepOverlay->property("visible").toBool());
        QTest::keyClick(window, Qt::Key_Escape);
        QVERIFY(!backend.sleepMode());
        QVERIFY(!sleepOverlay->property("visible").toBool());

        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
        QCoreApplication::removeTranslator(&translator);
    }

    void layerLaneSliderKeyboardWheelAndRtl() {
        QTemporaryDir dir;
        const QString soundsDir = QFileInfo(QFINDTESTDATA("../sounds/rain.ogg")).absolutePath();
        Translator translator(dir.path() + "/language");
        QCoreApplication::installTranslator(&translator);
        Theme theme(dir.path());
        Backend backend(dir.filePath("state.json"), soundsDir, false);
        backend.toggleSound("rain");
        backend.setSoundVolume("rain", 0.50);

        QQmlApplicationEngine engine;
        QStringList warnings;
        connect(&engine, &QQmlEngine::warnings, this, [&](const QList<QQmlError> &errors) {
            for (const auto &error : errors)
                warnings << error.toString();
        });
        engine.rootContext()->setContextProperty("translator", &translator);
        engine.rootContext()->setContextProperty("theme", &theme);
        engine.rootContext()->setContextProperty("backend", &backend);
        engine.load(QUrl("qrc:/Main.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        QVERIFY(QTest::qWaitForWindowExposed(window));
        window->requestActivate();
        QVERIFY(QTest::qWaitForWindowActive(window));

        QQuickItem *lane = nullptr;
        QTRY_VERIFY((lane = item(window->contentItem(), "layerLane_rain")) != nullptr);
        lane->forceActiveFocus();
        QTRY_VERIFY(lane->hasActiveFocus());

        // Keyboard stepping: Right (+5%), Left (-5%), L (+5%), H (-5%), Home (0%), End (100%), Return (mute layer).
        QTest::keyClick(window, Qt::Key_Right);
        QCOMPARE(backend.activeLayers().first().toMap()["volume"].toDouble(), 0.55);
        QTest::keyClick(window, Qt::Key_Left);
        QCOMPARE(backend.activeLayers().first().toMap()["volume"].toDouble(), 0.50);
        QTest::keyClick(window, Qt::Key_L);
        QCOMPARE(backend.activeLayers().first().toMap()["volume"].toDouble(), 0.55);
        QTest::keyClick(window, Qt::Key_H);
        QCOMPARE(backend.activeLayers().first().toMap()["volume"].toDouble(), 0.50);
        QTest::keyClick(window, Qt::Key_Home);
        QCOMPARE(backend.activeLayers().first().toMap()["volume"].toDouble(), 0.0);
        QTest::keyClick(window, Qt::Key_End);
        QCOMPARE(backend.activeLayers().first().toMap()["volume"].toDouble(), 1.0);
        QTest::keyClick(window, Qt::Key_Return);
        QVERIFY(backend.activeLayers().first().toMap()["muted"].toBool());
        QTest::keyClick(window, Qt::Key_Return);
        QVERIFY(!backend.activeLayers().first().toMap()["muted"].toBool());

        // Wheel fine-tune down on lane adjusts volume.
        const QPointF lanePos = lane->mapToScene(QPointF(lane->width() * 0.4, lane->height() * 0.5));
        QWheelEvent nudgeDown(lanePos, window->mapToGlobal(lanePos), QPoint(0, 0), QPoint(0, -120),
                              Qt::NoButton, Qt::NoModifier, Qt::NoScrollPhase, false);
        QCoreApplication::sendEvent(window, &nudgeDown);
        QTRY_VERIFY(backend.activeLayers().first().toMap()["volume"].toDouble() < 0.99);

        // Horizontal click on fader jumps volume proportionally (~25%).
        auto *fader = item(lane, "laneFader_rain");
        QVERIFY(fader);
        const QPoint clickPt = lane->mapToScene(QPointF(lane->width() * 0.25, lane->height() * 0.5)).toPoint();
        QTest::mouseClick(window, Qt::LeftButton, Qt::NoModifier, clickPt);
        const double clickedVol = backend.activeLayers().first().toMap()["volume"].toDouble();
        QVERIFY2(clickedVol > 0.15 && clickedVol < 0.35, qPrintable(QString::number(clickedVol)));

        // Switch to Arabic (RTL): verify fillTrack anchors to the right edge of LayerLane.
        QVERIFY(write(dir.path() + "/language", "ar\n"));
        QTRY_COMPARE(QGuiApplication::layoutDirection(), Qt::RightToLeft);
        QTest::qWait(40);
        QTRY_VERIFY((lane = item(window->contentItem(), "layerLane_rain")) != nullptr);
        QCOMPARE(lane->property("rightToLeft").toBool(), true);
        QQuickItem *fillTrack = item(lane, "laneFill_rain");
        QVERIFY(fillTrack);
        QVERIFY(fillTrack->width() > 0 && fillTrack->width() < lane->width());
        QVERIFY(std::abs((fillTrack->x() + fillTrack->width()) - lane->width()) < 2.0);

        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
        QCoreApplication::removeTranslator(&translator);
        QGuiApplication::setLayoutDirection(Qt::LeftToRight);
    }

    void backendRedesignCategoriesMuteAndState() {
        QTemporaryDir dir;
        const QString statePath = dir.filePath("state.json");
        const QString soundsDir = QFileInfo(QFINDTESTDATA("../sounds/rain.ogg")).absolutePath();

        // Old state without "muted" key loads cleanly with muted=false.
        QVERIFY(write(statePath, R"({"version":1,"masterVolume":0.75})"));
        {
            Backend backend(statePath, soundsDir, false);
            QVERIFY(!backend.muted());
            QCOMPARE(backend.masterVolume(), 0.75);

            // SoundCatalog exposes the 8 categories cleanly and presets expose layer lists.
            QSet<QString> categories;
            for (const QVariant &v : backend.soundCatalog())
                categories.insert(v.toMap()["category"].toString());
            for (const char *expected : {"weather", "water", "fire", "nature", "places", "machines", "noise"})
                QVERIFY2(categories.contains(QString::fromLatin1(expected)), expected);
            QVERIFY(!backend.presets().first().toMap()["layers"].toList().isEmpty());

            // Master mute & layer mute state round-trip.
            backend.toggleSound("rain");
            backend.toggleSound("cafe");
            backend.toggleSoundMute("rain");
            QVERIFY(backend.activeLayers().first().toMap()["muted"].toBool());
            backend.toggleMute();
            QVERIFY(backend.muted());
            backend.saveStateNow();
        }
        {
            Backend reloaded(statePath, soundsDir, false);
            QVERIFY(reloaded.muted());
            QVERIFY(reloaded.activeLayers().first().toMap()["muted"].toBool());
            reloaded.toggleActiveLayer(2);
            QCOMPARE(reloaded.activeCount(), 1);
        }
    }

    void gridScrollsWithMouseWheelAndTouchpad() {
        QTemporaryDir dir;
        const QString soundsDir = QFileInfo(QFINDTESTDATA("../sounds/rain.ogg")).absolutePath();
        Translator translator(dir.path() + "/language");
        QCoreApplication::installTranslator(&translator);
        Theme theme(dir.path());
        Backend backend(dir.filePath("state.json"), soundsDir, false);

        QQmlApplicationEngine engine;
        engine.rootContext()->setContextProperty("translator", &translator);
        engine.rootContext()->setContextProperty("theme", &theme);
        engine.rootContext()->setContextProperty("backend", &backend);
        engine.load(QUrl("qrc:/Main.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        QVERIFY(QTest::qWaitForWindowExposed(window));
        window->requestActivate();
        QVERIFY(QTest::qWaitForWindowActive(window));

        auto *soundGrid = item(window->contentItem(), "soundList");
        QVERIFY(soundGrid);
        QTRY_VERIFY(soundGrid->property("contentHeight").toReal() > soundGrid->height());
        QCOMPARE(soundGrid->property("contentY").toReal(), 0.0);

        const QPointF center = soundGrid->mapToScene(QPointF(soundGrid->width() * 0.5, soundGrid->height() * 0.5));
        const QPointF globalCenter = window->mapToGlobal(center);

        // Mouse wheel down (no pixelDelta).
        QWheelEvent mouseDown(center, globalCenter, QPoint(0, 0), QPoint(0, -120),
                              Qt::NoButton, Qt::NoModifier, Qt::NoScrollPhase, false);
        QCoreApplication::sendEvent(window, &mouseDown);
        QTRY_VERIFY(soundGrid->property("contentY").toReal() >= 105.0);
        const qreal afterMouseDown = soundGrid->property("contentY").toReal();

        // Touchpad pixel-delta scroll down (ScrollBegin then ScrollUpdate).
        QWheelEvent touchBegin(center, globalCenter, QPoint(0, 0), QPoint(0, 0),
                               Qt::NoButton, Qt::NoModifier, Qt::ScrollBegin, false);
        QCoreApplication::sendEvent(window, &touchBegin);
        QWheelEvent touchDown(center, globalCenter, QPoint(0, -60), QPoint(0, -60),
                              Qt::NoButton, Qt::NoModifier, Qt::ScrollUpdate, false);
        QCoreApplication::sendEvent(window, &touchDown);
        QTRY_VERIFY(soundGrid->property("contentY").toReal() > afterMouseDown + 50.0);
        const qreal afterTouchDown = soundGrid->property("contentY").toReal();

        // Touchpad pixel-delta scroll up.
        QWheelEvent touchUp(center, globalCenter, QPoint(0, 40), QPoint(0, 40),
                            Qt::NoButton, Qt::NoModifier, Qt::ScrollUpdate, false);
        QCoreApplication::sendEvent(window, &touchUp);
        QTRY_VERIFY(soundGrid->property("contentY").toReal() < afterTouchDown - 30.0);

        // Mouse wheel up back toward top.
        QWheelEvent mouseUp(center, globalCenter, QPoint(0, 0), QPoint(0, 240),
                            Qt::NoButton, Qt::NoModifier, Qt::NoScrollPhase, false);
        QCoreApplication::sendEvent(window, &mouseUp);
        QTRY_VERIFY(soundGrid->property("contentY").toReal() < 5.0);

        QCoreApplication::removeTranslator(&translator);
    }

    void smoothPresetCrossfadeRampsOverOneSecond() {
        AudioMixer mixer(false);
        mixer.registerChannel("white", {}, AudioMixer::NoiseKind::White);
        mixer.setMasterVolume(1.0f);
        mixer.setPlaying(true, 5);

        std::vector<float> warmup(1024 * 2, 0.0f);
        mixer.renderFrames(warmup.data(), 1024);

        // Ramp white noise up over 1000 ms.
        mixer.setChannelState("white", true, 1.0f, 1000);
        auto measureRms = [&](int frames) {
            std::vector<float> buf(static_cast<size_t>(frames) * 2, 0.0f);
            mixer.renderFrames(buf.data(), frames);
            double sumSq = 0.0;
            for (float s : buf)
                sumSq += static_cast<double>(s) * s;
            return std::sqrt(sumSq / static_cast<double>(buf.size()));
        };

        const double earlyRms = measureRms(2048);
        std::vector<float> midSkip((AudioMixer::SampleRate / 2) * 2, 0.0f);
        mixer.renderFrames(midSkip.data(), AudioMixer::SampleRate / 2);
        const double midRms = measureRms(4096);
        std::vector<float> endSkip((AudioMixer::SampleRate / 2) * 2, 0.0f);
        mixer.renderFrames(endSkip.data(), AudioMixer::SampleRate / 2);
        const double fullRms = measureRms(4096);

        QVERIFY(earlyRms < midRms);
        QVERIFY(midRms < fullRms);
        QVERIFY(midRms > fullRms * 0.35 && midRms < fullRms * 0.75);
    }

    void favoritesRecentsMiniModeAndReduceMotion() {
        QTemporaryDir dir;
        const QString statePath = dir.filePath("state.json");
        const QString soundsDir = QFileInfo(QFINDTESTDATA("../sounds/rain.ogg")).absolutePath();

        // Old state.json without Phase 1 keys loads with safe defaults.
        QVERIFY(write(statePath, R"({"version":1,"masterVolume":0.7})"));
        {
            Backend backend(statePath, soundsDir, false);
            QVERIFY(!backend.reduceMotion());
            QVERIFY(!backend.miniMode());
            QCOMPARE(backend.masterVolume(), 0.7);

            // Favorite pins preset to top.
            backend.togglePresetFavorite("Sleep");
            QCOMPARE(backend.presets().first().toMap()["name"].toString(), QString("Sleep"));
            QVERIFY(backend.presets().first().toMap()["favorite"].toBool());

            // Custom mix paused gets recorded in recents; preset also gets recorded.
            backend.toggleSound("wind");
            backend.toggleSound("cafe");
            backend.pause();
            QCOMPARE(backend.recentMixes().size(), 1);
            QVERIFY(backend.applyPreset("Deep Focus"));
            QCOMPARE(backend.recentMixes().size(), 2);
            QCOMPARE(backend.recentMixes().first().toMap()["label"].toString(), QString("Deep Focus"));

            // Apply previous recent custom mix (index 1).
            QVERIFY(backend.applyRecentMix(1));
            QCOMPARE(backend.activeCount(), 2);
            QVERIFY(backend.currentPreset().isEmpty());

            backend.setReduceMotion(true);
            backend.setMiniMode(true);
            const QJsonObject st = QJsonDocument::fromJson(backend.statusJson()).object();
            QVERIFY(st["reduceMotion"].toBool());
            QVERIFY(st["miniMode"].toBool());
            backend.saveStateNow();
        }

        // Persisted flags, pinned favorite, and recents reload cleanly.
        Backend restored(statePath, soundsDir, false);
        QVERIFY(restored.reduceMotion());
        QVERIFY(restored.miniMode());
        QCOMPARE(restored.presets().first().toMap()["name"].toString(), QString("Sleep"));
        QVERIFY(restored.presets().first().toMap()["favorite"].toBool());
        QCOMPARE(restored.recentMixes().size(), 2);

        restored.clearRecentMixes();
        QCOMPARE(restored.recentMixes().size(), 0);

        // CLI IPC "mini" toggles miniMode via CliServer.
        const QString sockName = dir.filePath("mini.sock");
        CliServer server(&restored, sockName);
        QVERIFY(server.isListening());
        QLocalSocket client;
        client.connectToServer(sockName);
        QTRY_COMPARE(client.state(), QLocalSocket::ConnectedState);
        client.write("mini\n");
        client.flush();
        QTRY_VERIFY(client.bytesAvailable() > 0);
        const QJsonObject miniReply = QJsonDocument::fromJson(client.readAll()).object();
        QVERIFY(!miniReply["miniMode"].toBool());
        QVERIFY(!restored.miniMode());

        // When no server is listening, --mini sets launchMini instead of failing.
        char arg0[] = "backdrop";
        char arg1[] = "--mini";
        char *argv[] = {arg0, arg1};
        bool launchMini = false;
        const auto guiLaunch = handleCliArguments(2, argv, dir.filePath("absent.sock"), &launchMini);
        QVERIFY(!guiLaunch.has_value());
        QVERIFY(launchMini);
    }

    void driftModeStaysWithinRangeAndRestoresUserVolume() {
        QTemporaryDir dir;
        const QString statePath = dir.filePath("state.json");
        const QString soundsDir = QFileInfo(QFINDTESTDATA("../sounds/rain.ogg")).absolutePath();

        {
            Backend backend(statePath, soundsDir, false);
            QVERIFY(!backend.driftMode());
            backend.toggleSound("rain");
            backend.setSoundVolume("rain", 0.50);
            backend.setDriftMode(true);
            QVERIFY(backend.driftMode());

            for (int i = 0; i < 20; ++i) {
                backend.applyDriftStep();
                const float gain = backend.mixer()->channelVolume("rain");
                QVERIFY2(gain >= 0.45f - 1e-5f && gain <= 0.55f + 1e-5f,
                         qPrintable(QString("Drift gain out of range: %1").arg(gain)));
                // User's saved slider volume stays untouched.
                QCOMPARE(backend.sounds()->data(backend.sounds()->index(0, 0), SoundModel::VolumeRole).toDouble(), 0.50);
            }

            backend.setDriftMode(false);
            QCOMPARE(backend.mixer()->channelVolume("rain"), 0.50f);
            backend.setDriftMode(true);
            backend.saveStateNow();
        }

        Backend restored(statePath, soundsDir, false);
        QVERIFY(restored.driftMode());
    }

    void oneShotsDecodeAndMixCleanly() {
        const QString thunderPath = QFileInfo(QFINDTESTDATA("../sounds/oneshots/distant_thunder.ogg")).absoluteFilePath();
        AudioMixer mixer(false);
        mixer.registerOneShot("distant_thunder", thunderPath);
        mixer.setMasterVolume(0.8f);
        mixer.setPlaying(true, 10);

        mixer.triggerOneShot("distant_thunder", 0.6f, -0.5f);
        QTRY_VERIFY_WITH_TIMEOUT(mixer.isOneShotLoaded("distant_thunder"), 5000);
        QTRY_VERIFY(mixer.activeOneShotCount() == 1);

        std::vector<float> buf(AudioMixer::SampleRate * 2, 0.0f);
        QVERIFY(mixer.renderFrames(buf.data(), AudioMixer::SampleRate));
        float peak = 0.0f;
        for (float s : buf) {
            QVERIFY(std::isfinite(s));
            QVERIFY(std::abs(s) <= 1.0f);
            peak = std::max(peak, std::abs(s));
        }
        QVERIFY(peak > 0.01f);

        // Render past end of 5-second clip and confirm active one-shot is cleaned up.
        std::vector<float> drain(AudioMixer::SampleRate * 5 * 2, 0.0f);
        mixer.renderFrames(drain.data(), AudioMixer::SampleRate * 5);
        QCOMPARE(mixer.activeOneShotCount(), 0);

        QTemporaryDir dir;
        const QString statePath = dir.filePath("state.json");
        const QString soundsDir = QFileInfo(QFINDTESTDATA("../sounds/rain.ogg")).absolutePath();
        {
            Backend backend(statePath, soundsDir, false);
            QVERIFY(!backend.oneShotsEnabled());
            QCOMPARE(backend.oneShotsIntensity(), 0.5);
            backend.setOneShotsEnabled(true);
            backend.setOneShotsIntensity(0.8);
            backend.setOneShotEventEnabled("bird_call", false);
            backend.saveStateNow();
        }
        Backend restored(statePath, soundsDir, false);
        QVERIFY(restored.oneShotsEnabled());
        QCOMPARE(restored.oneShotsIntensity(), 0.8);
        QCOMPARE(restored.oneShotEvents().value("bird_call").toBool(), false);
        QCOMPARE(restored.oneShotEvents().value("distant_thunder").toBool(), true);
    }

    void surpriseMeAndShareMixImportExportAndCli() {
        QTemporaryDir dir;
        const QString soundsDir = QFileInfo(QFINDTESTDATA("../sounds/rain.ogg")).absolutePath();
        Backend backend(dir.filePath("state.json"), soundsDir, false);

        backend.surpriseMe();
        QVERIFY(backend.playing());
        QVERIFY(backend.activeCount() >= 2 && backend.activeCount() <= 4);

        const QString exported = backend.exportMixString();
        QVERIFY(exported.startsWith("backdrop://"));

        // Invalid imports return false and preserve existing active mix.
        const int prevCount = backend.activeCount();
        QVERIFY(!backend.importMixString(""));
        QVERIFY(!backend.importMixString("http://rain:50"));
        QVERIFY(!backend.importMixString("backdrop://nonexistent_sound:50"));
        QCOMPARE(backend.activeCount(), prevCount);

        // Valid import ignores unknown sounds and clamps volumes cleanly.
        QVERIFY(backend.importMixString("backdrop://rain:55,unknown_sound:99,wind:30,bad:-5"));
        QCOMPARE(backend.activeCount(), 2);
        QCOMPARE(backend.exportMixString(), QString("backdrop://rain:55,wind:30"));

        // CLI IPC supports --random and --import.
        const QString sockName = dir.filePath("living.sock");
        CliServer server(&backend, sockName);
        QVERIFY(server.isListening());
        QLocalSocket client;
        client.connectToServer(sockName);
        QTRY_COMPARE(client.state(), QLocalSocket::ConnectedState);
        client.write("import:backdrop://cafe:42\n");
        client.flush();
        QTRY_VERIFY(client.bytesAvailable() > 0);
        const QJsonObject reply = QJsonDocument::fromJson(client.readAll()).object();
        QCOMPARE(reply["activeCount"].toInt(), 1);
        QCOMPARE(reply["activeSounds"].toArray().first().toObject()["id"].toString(), QString("cafe"));
    }

    void panDistanceWarmthAndNewSounds() {
        // Constant-power panning isolates L/R channels.
        {
            AudioMixer mixer(false);
            mixer.registerChannel("white", {}, AudioMixer::NoiseKind::White);
            mixer.setMasterVolume(0.8f);
            mixer.setChannelState("white", true, 0.7f, 0);
            mixer.setChannelTone("white", -1.0f, 0.0f);
            mixer.setPlaying(true, 10);

            std::vector<float> buf(4096 * 2, 0.0f);
            mixer.renderFrames(buf.data(), 4096);
            double sumL = 0.0, sumR = 0.0;
            for (size_t i = 0; i < 4096; ++i) {
                sumL += std::abs(buf[i * 2]);
                sumR += std::abs(buf[i * 2 + 1]);
            }
            QVERIFY(sumL > 10.0);
            QCOMPARE(sumR, 0.0);

            mixer.setChannelTone("white", 1.0f, 0.0f);
            mixer.renderFrames(buf.data(), 4096);
            sumL = 0.0;
            sumR = 0.0;
            for (size_t i = 0; i < 4096; ++i) {
                sumL += std::abs(buf[i * 2]);
                sumR += std::abs(buf[i * 2 + 1]);
            }
            QCOMPARE(sumL, 0.0);
            QVERIFY(sumR > 10.0);
        }

        // Distance and global warmth attenuate high-frequency slope energy.
        auto hfEnergy = [](float distance, float warmth) {
            AudioMixer mixer(false);
            mixer.registerChannel("white", {}, AudioMixer::NoiseKind::White);
            mixer.setMasterVolume(0.8f);
            mixer.setChannelState("white", true, 0.7f, 0);
            mixer.setChannelTone("white", 0.0f, distance);
            mixer.setWarmth(warmth);
            mixer.setPlaying(true, 10);

            std::vector<float> warmup(2048 * 2);
            mixer.renderFrames(warmup.data(), 2048);
            std::vector<float> buf(4096 * 2);
            mixer.renderFrames(buf.data(), 4096);
            double diff = 0.0;
            for (size_t i = 1; i < 4096; ++i)
                diff += std::abs(buf[i * 2] - buf[(i - 1) * 2]);
            return diff;
        };
        const double bright = hfEnergy(0.0f, 0.0f);
        const double farAway = hfEnergy(1.0f, 0.0f);
        const double warm = hfEnergy(0.0f, 1.0f);
        QVERIFY(farAway < bright * 0.4);
        QVERIFY(warm < bright * 0.5);

        // Backend persists pan, distance, warmth, and loads new Phase 3 audio files cleanly.
        QTemporaryDir dir;
        const QString statePath = dir.filePath("state.json");
        const QString soundsDir = QFileInfo(QFINDTESTDATA("../sounds/rain.ogg")).absolutePath();
        {
            Backend backend(statePath, soundsDir, false);
            backend.setSoundPan("train", -0.6);
            backend.setSoundDistance("train", 0.45);
            backend.setWarmth(0.35);
            for (const char *id : {"train", "keyboard", "rain_window", "shore_waves"}) {
                backend.toggleSound(id);
                QTRY_VERIFY_WITH_TIMEOUT(backend.mixer()->isChannelLoaded(id), 5000);
                QVERIFY(backend.mixer()->channelError(id).isEmpty());
            }
            backend.saveStateNow();
        }
        Backend restored(statePath, soundsDir, false);
        QCOMPARE(restored.warmth(), 0.35);
        QCOMPARE(restored.mixer()->channelPan("train"), -0.6f);
        QCOMPARE(restored.mixer()->channelDistance("train"), 0.45f);
    }

    void mprisDuckingStateAndMixerGain() {
        QTemporaryDir dir;
        const QString soundsDir = QFileInfo(QFINDTESTDATA("../sounds/rain.ogg")).absolutePath();
        Backend backend(dir.filePath("state.json"), soundsDir, false);

        QVERIFY(!backend.duckingEnabled());
        QVERIFY(!backend.duckingActive());
        QCOMPARE(backend.mixer()->duckingTarget(), 1.0f);

        backend.setDuckingEnabled(true);
        QVERIFY(backend.duckingEnabled());

        backend.duckMonitor()->handlePlayerStatus(":1.99", "Playing");
        QVERIFY(backend.duckingActive());
        QCOMPARE(backend.mixer()->duckingTarget(), 0.35f);

        backend.duckMonitor()->handlePlayerStatus(":1.99", "Paused");
        QVERIFY(!backend.duckingActive());
        QCOMPARE(backend.mixer()->duckingTarget(), 1.0f);

        backend.duckMonitor()->handlePlayerStatus(":1.100", "Playing");
        QVERIFY(backend.duckingActive());
        backend.duckMonitor()->handleOwnerVanished(":1.100");
        QVERIFY(!backend.duckingActive());

        backend.duckMonitor()->handlePlayerStatus(":1.101", "Playing");
        QVERIFY(backend.duckingActive());
        backend.setDuckingEnabled(false);
        QVERIFY(!backend.duckingActive());
        QCOMPARE(backend.mixer()->duckingTarget(), 1.0f);
    }

    void focusSessionCyclesPresetsChimeAndCli() {
        QTemporaryDir dir;
        const QString statePath = dir.filePath("state.json");
        const QString soundsDir = QFileInfo(QFINDTESTDATA("../sounds/rain.ogg")).absolutePath();

        {
            Backend backend(statePath, soundsDir, false);
            backend.setFocusNotifyEnabled(false);
            backend.setFocusChimeEnabled(true);
            backend.setFocusLongBreakInterval(2);
            backend.setFocusWorkMinutes(30);
            backend.setFocusBreakMinutes(5);
            backend.setFocusLongBreakMinutes(15);

            backend.startFocusSession();
            QVERIFY(backend.focusActive());
            QCOMPARE(backend.focusStage(), QString("work"));
            QCOMPARE(backend.focusCycle(), 1);
            QCOMPARE(backend.focusRemainingSeconds(), 30 * 60);
            QCOMPARE(backend.currentPreset(), QString("Deep Focus"));

            backend.advanceFocusStage();
            QCOMPARE(backend.focusStage(), QString("break"));
            QCOMPARE(backend.focusRemainingSeconds(), 5 * 60);
            QCOMPARE(backend.currentPreset(), QString("Sleep"));
            QVERIFY(backend.mixer()->isChimeActive());

            std::vector<float> buf(2048 * 2, 0.0f);
            QVERIFY(backend.mixer()->renderFrames(buf.data(), 2048));
            float chimePeak = 0.0f;
            for (float s : buf) {
                QVERIFY(std::isfinite(s));
                chimePeak = std::max(chimePeak, std::abs(s));
            }
            QVERIFY(chimePeak > 0.01f);

            backend.advanceFocusStage();
            QCOMPARE(backend.focusStage(), QString("work"));
            QCOMPARE(backend.focusCycle(), 2);

            backend.advanceFocusStage();
            QCOMPARE(backend.focusStage(), QString("long_break"));
            QCOMPARE(backend.focusRemainingSeconds(), 15 * 60);

            // CLI IPC focus commands.
            const QString sockName = dir.filePath("focus.sock");
            CliServer server(&backend, sockName);
            QVERIFY(server.isListening());
            QLocalSocket client;
            client.connectToServer(sockName);
            QTRY_COMPARE(client.state(), QLocalSocket::ConnectedState);
            client.write("focus:stop\n");
            client.flush();
            QTRY_VERIFY(client.bytesAvailable() > 0);
            const QJsonObject reply = QJsonDocument::fromJson(client.readAll()).object();
            QVERIFY(!reply["focusActive"].toBool());
            QCOMPARE(reply["focusStage"].toString(), QString("idle"));

            backend.saveStateNow();
        }

        Backend restored(statePath, soundsDir, false);
        QCOMPARE(restored.focusWorkMinutes(), 30);
        QCOMPARE(restored.focusLongBreakInterval(), 2);
        QVERIFY(!restored.focusNotifyEnabled());
    }

    void gentleSleepFadeSleepModeAndWakeMe() {
        QTemporaryDir dir;
        const QString statePath = dir.filePath("state.json");
        const QString soundsDir = QFileInfo(QFINDTESTDATA("../sounds/rain.ogg")).absolutePath();

        {
            Backend backend(statePath, soundsDir, false);
            backend.setSleepGentleFadeMinutes(30);
            backend.startSleepTimer(60);
            QCOMPARE(backend.mixer()->sleepFadeTarget(), 1.0f);

            // Midway through final 30-minute gentle fade window -> ~50% gain.
            backend.m_sleepRemainingSeconds = 15 * 60;
            backend.updateSleepFade();
            QVERIFY(std::abs(backend.mixer()->sleepFadeTarget() - 0.5f) < 0.02f);

            backend.cancelSleepTimer();
            QCOMPARE(backend.mixer()->sleepFadeTarget(), 1.0f);

            backend.setSleepMode(true);
            QVERIFY(backend.sleepMode());
            backend.setSleepMode(false);

            backend.setWakeEnabled(true);
            backend.setWakeTime(6, 45);
            backend.stopAll();
            QVERIFY(!backend.playing());
            backend.triggerWakeAlarm();
            QVERIFY(backend.playing());
            QCOMPARE(backend.mixer()->sleepFadeTarget(), 1.0f);
            backend.saveStateNow();
        }

        Backend restored(statePath, soundsDir, false);
        QCOMPARE(restored.sleepGentleFadeMinutes(), 30);
        QVERIFY(restored.wakeEnabled());
        QCOMPARE(restored.wakeHour(), 6);
        QCOMPARE(restored.wakeMinute(), 45);
    }

    void windowAwarePresetsAndHyprlandActiveWindowEvents() {
        QTemporaryDir dir;
        const QString hyprctlPath = dir.filePath("hyprctl");
        QVERIFY(write(hyprctlPath,
                      "#!/bin/sh\n"
                      "if [ \"$2\" = \"activewindow\" ]; then\n"
                      "  printf '{\"class\":\"code\",\"title\":\"main.cpp\"}\\n'\n"
                      "else\n"
                      "  printf '{\"int\":8}\\n'\n"
                      "fi\n"));
        QVERIFY(QFile::setPermissions(hyprctlPath,
                                      QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner));

        const QString eventSock = dir.filePath("socket2.sock");
        QLocalServer hyprServer;
        QVERIFY(hyprServer.listen(eventSock));
        QLocalSocket *serverSide = nullptr;
        QObject::connect(&hyprServer, &QLocalServer::newConnection, &hyprServer, [&] {
            serverSide = hyprServer.nextPendingConnection();
        });

        const QString statePath = dir.filePath("state.json");
        const QString soundsDir = QFileInfo(QFINDTESTDATA("../sounds/rain.ogg")).absolutePath();
        {
            Theme theme(dir.filePath("omarchy"), nullptr, hyprctlPath, eventSock);
            QTRY_VERIFY(serverSide != nullptr);

            Backend backend(statePath, soundsDir, false);
            QVERIFY(!backend.windowRulesEnabled());
            QVERIFY(backend.windowRules().isEmpty());

            QObject::connect(&theme, &Theme::activeWindowClassChanged, &backend, &Backend::handleActiveWindowClass);
            QObject::connect(&backend, &Backend::windowRulesChanged, &theme, [&] {
                theme.setWatchActiveWindow(backend.windowRulesEnabled());
            });

            QVERIFY(backend.addWindowRule("code", "Deep Focus"));
            QVERIFY(backend.addWindowRule("firefox", "Rainy Cafe"));
            QCOMPARE(backend.windowRules().size(), 2);

            // Disabled: activewindow events do not switch presets.
            serverSide->write("activewindow>>firefox,Docs\n");
            serverSide->flush();
            QTRY_COMPARE(theme.activeWindowClass(), QString("firefox"));
            QVERIFY(backend.currentPreset().isEmpty());

            // Enabling queries hyprctl -j activewindow ("code") and applies matching preset.
            backend.setWindowRulesEnabled(true);
            QTRY_COMPARE(theme.activeWindowClass(), QString("code"));
            QCOMPARE(backend.currentPreset(), QString("Deep Focus"));

            // Subsequent socket2 activewindow event switches to matching rule.
            serverSide->write("activewindow>>firefox,Reading,Extra\n");
            serverSide->flush();
            QTRY_COMPARE(theme.activeWindowClass(), QString("firefox"));
            QCOMPARE(backend.currentPreset(), QString("Rainy Cafe"));

            // Unmatched window leaves current preset unchanged.
            serverSide->write("activewindow>>kitty,zsh\n");
            serverSide->flush();
            QTRY_COMPARE(theme.activeWindowClass(), QString("kitty"));
            QCOMPARE(backend.currentPreset(), QString("Rainy Cafe"));

            backend.removeWindowRule("firefox");
            QCOMPARE(backend.windowRules().size(), 1);
            backend.saveStateNow();
        }

        Backend restored(statePath, soundsDir, false);
        QVERIFY(restored.windowRulesEnabled());
        QCOMPARE(restored.windowRules().size(), 1);
        QCOMPARE(restored.windowRules().first().toMap()["windowClass"].toString(), QString("code"));
        QCOMPARE(restored.windowRules().first().toMap()["presetName"].toString(), QString("Deep Focus"));
    }

    void lockAndSleepAwarenessPausesAndResumes() {
        QTemporaryDir dir;
        const QString statePath = dir.filePath("state.json");
        const QString soundsDir = QFileInfo(QFINDTESTDATA("../sounds/rain.ogg")).absolutePath();

        {
            Backend backend(statePath, soundsDir, false);
            QVERIFY(!backend.pauseOnLock());
            backend.toggleSound("rain");
            QVERIFY(backend.playing());

            // Off by default: lock events do nothing.
            backend.lockMonitor()->handleLock();
            QVERIFY(backend.playing());

            backend.setPauseOnLock(true);
            QVERIFY(backend.pauseOnLock());

            // Lock pauses, unlock resumes.
            backend.lockMonitor()->handleLock();
            QVERIFY(!backend.playing());
            backend.lockMonitor()->handleUnlock();
            QVERIFY(backend.playing());

            // PrepareForSleep pauses and resumes.
            backend.lockMonitor()->handlePrepareForSleep(true);
            QVERIFY(!backend.playing());
            backend.lockMonitor()->handlePrepareForSleep(false);
            QVERIFY(backend.playing());

            // LockedHint property change pauses and resumes.
            backend.lockMonitor()->handleLockedHint(true);
            QVERIFY(!backend.playing());
            backend.lockMonitor()->handleLockedHint(false);
            QVERIFY(backend.playing());

            // If user already paused before lock, unlock must stay paused.
            backend.pause();
            QVERIFY(!backend.playing());
            backend.lockMonitor()->handleLock();
            backend.lockMonitor()->handleUnlock();
            QVERIFY(!backend.playing());

            backend.saveStateNow();
        }

        Backend restored(statePath, soundsDir, false);
        QVERIFY(restored.pauseOnLock());
    }

    void presetNextAndPrevCyclingAndCli() {
        QTemporaryDir dir;
        const QString soundsDir = QFileInfo(QFINDTESTDATA("../sounds/rain.ogg")).absolutePath();
        Backend backend(dir.filePath("state.json"), soundsDir, false);
        QVERIFY(backend.presets().size() >= 4);

        const QString first = backend.presets().first().toMap()["name"].toString();
        const QString second = backend.presets().at(1).toMap()["name"].toString();
        const QString last = backend.presets().last().toMap()["name"].toString();

        // From no active preset: next -> first, prev from first -> wraps to last.
        QVERIFY(backend.applyNextPreset());
        QCOMPARE(backend.currentPreset(), first);
        QVERIFY(backend.applyPreviousPreset());
        QCOMPARE(backend.currentPreset(), last);
        QVERIFY(backend.applyNextPreset());
        QCOMPARE(backend.currentPreset(), first);

        // CLI IPC supports preset-next and preset-prev.
        const QString sockName = dir.filePath("preset-cycle.sock");
        CliServer server(&backend, sockName);
        QVERIFY(server.isListening());

        auto sendIpc = [&](const QByteArray &cmd, QJsonObject &out) {
            QLocalSocket client;
            client.connectToServer(sockName);
            QTRY_COMPARE(client.state(), QLocalSocket::ConnectedState);
            client.write(cmd + "\n");
            client.flush();
            QTRY_VERIFY(client.bytesAvailable() > 0);
            out = QJsonDocument::fromJson(client.readAll()).object();
        };

        QJsonObject nextReply;
        sendIpc("preset-next", nextReply);
        QCOMPARE(nextReply["currentPreset"].toString(), second);
        QJsonObject prevReply;
        sendIpc("preset-prev", prevReply);
        QCOMPARE(prevReply["currentPreset"].toString(), first);
    }
};

QTEST_MAIN(BackdropTests)
#include "backdrop_tests.moc"
