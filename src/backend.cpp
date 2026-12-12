#include "backend.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QStandardPaths>
#include <algorithm>

SoundModel::SoundModel(QObject *parent) : QAbstractListModel(parent) {
    m_items = {
        {"rain", "rain.ogg", "nature", AudioMixer::NoiseKind::None, false, 0.65, {}},
        {"thunderstorm", "thunderstorm.ogg", "nature", AudioMixer::NoiseKind::None, false, 0.55, {}},
        {"wind", "wind.ogg", "nature", AudioMixer::NoiseKind::None, false, 0.55, {}},
        {"ocean", "ocean.ogg", "nature", AudioMixer::NoiseKind::None, false, 0.60, {}},
        {"forest", "forest.ogg", "nature", AudioMixer::NoiseKind::None, false, 0.55, {}},
        {"campfire", "campfire.ogg", "nature", AudioMixer::NoiseKind::None, false, 0.60, {}},
        {"cafe", "cafe.ogg", "nature", AudioMixer::NoiseKind::None, false, 0.50, {}},
        {"crickets", "crickets.ogg", "nature", AudioMixer::NoiseKind::None, false, 0.50, {}},
        {"river", "river.ogg", "nature", AudioMixer::NoiseKind::None, false, 0.60, {}},
        {"white_noise", {}, "noise", AudioMixer::NoiseKind::White, false, 0.45, {}},
        {"pink_noise", {}, "noise", AudioMixer::NoiseKind::Pink, false, 0.50, {}},
        {"brown_noise", {}, "noise", AudioMixer::NoiseKind::Brown, false, 0.55, {}},
    };
}

int SoundModel::rowCount(const QModelIndex &parent) const {
    return parent.isValid() ? 0 : static_cast<int>(m_items.size());
}

QVariant SoundModel::data(const QModelIndex &index, int role) const {
    if (!index.isValid() || index.row() < 0 || index.row() >= static_cast<int>(m_items.size()))
        return {};
    const SoundItem &item = m_items[static_cast<size_t>(index.row())];
    switch (role) {
    case IdRole:
        return item.id;
    case NameRole:
        return translatedName(item.id);
    case GroupRole:
        return item.group;
    case GroupLabelRole:
        return translatedGroup(item.group);
    case ActiveRole:
        return item.active;
    case VolumeRole:
        return item.volume;
    case ErrorRole:
        return item.error;
    default:
        return {};
    }
}

QHash<int, QByteArray> SoundModel::roleNames() const {
    return {
        {IdRole, "soundId"},
        {NameRole, "name"},
        {GroupRole, "group"},
        {GroupLabelRole, "groupLabel"},
        {ActiveRole, "active"},
        {VolumeRole, "volume"},
        {ErrorRole, "error"},
    };
}

int SoundModel::indexOf(const QString &id) const {
    for (size_t i = 0; i < m_items.size(); ++i) {
        if (m_items[i].id == id)
            return static_cast<int>(i);
    }
    return -1;
}

void SoundModel::notifyRow(int row, const QList<int> &roles) {
    if (row < 0 || row >= static_cast<int>(m_items.size()))
        return;
    const QModelIndex idx = index(row, 0);
    emit dataChanged(idx, idx, roles);
}

void SoundModel::notifyAllNames() {
    if (m_items.empty())
        return;
    emit dataChanged(index(0, 0), index(static_cast<int>(m_items.size()) - 1, 0), {NameRole, GroupLabelRole});
}

QString SoundModel::translatedName(const QString &id) {
    if (id == "rain") return tr("Rain");
    if (id == "thunderstorm") return tr("Thunderstorm");
    if (id == "wind") return tr("Wind");
    if (id == "ocean") return tr("Ocean Waves");
    if (id == "forest") return tr("Forest Birds");
    if (id == "campfire") return tr("Campfire");
    if (id == "cafe") return tr("Cafe Chatter");
    if (id == "crickets") return tr("Night Crickets");
    if (id == "river") return tr("Flowing River");
    if (id == "white_noise") return tr("White Noise");
    if (id == "pink_noise") return tr("Pink Noise");
    if (id == "brown_noise") return tr("Brown Noise");
    return id;
}

QString SoundModel::translatedGroup(const QString &group) {
    if (group == "nature") return tr("Nature");
    if (group == "noise") return tr("Noise");
    return group;
}

Backend::Backend(const QString &stateFile, const QString &soundsDir, bool enableAudioOutput, QObject *parent)
    : QObject(parent),
      m_mixer(enableAudioOutput, this),
      m_stateFile(stateFile.isEmpty() ? defaultStatePath() : stateFile),
      m_soundsDir(resolveSoundsDirectory(soundsDir)) {
    for (const auto &item : m_model.items()) {
        const QString fullPath = item.fileName.isEmpty() ? QString() : QDir(m_soundsDir).filePath(item.fileName);
        m_mixer.registerChannel(item.id, fullPath, item.noise);
    }

    connect(&m_mixer, &AudioMixer::audioError, this, [this](const QString &message) {
        if (m_statusError != message) {
            m_statusError = message;
            emit statusErrorChanged();
        }
    });

    connect(&m_mixer, &AudioMixer::channelErrorChanged, this, [this](const QString &id, const QString &message) {
        const int row = m_model.indexOf(id);
        if (row >= 0) {
            m_model.items()[static_cast<size_t>(row)].error = message;
            m_model.notifyRow(row, {SoundModel::ErrorRole});
        }
    });

    m_saveTimer.setSingleShot(true);
    m_saveTimer.setInterval(250);
    connect(&m_saveTimer, &QTimer::timeout, this, &Backend::saveStateNow);

    m_sleepTimer.setInterval(1000);
    connect(&m_sleepTimer, &QTimer::timeout, this, [this] {
        if (m_sleepRemainingSeconds <= 1) {
            m_sleepTimer.stop();
            m_sleepRemainingSeconds = 0;
            emit sleepTimerChanged();
            pauseWithFade(5000);
            return;
        }
        --m_sleepRemainingSeconds;
        emit sleepTimerChanged();
    });

    loadState();
    syncMixerAll();

    if (m_autoplay && activeCount() > 0)
        play();
}

Backend::~Backend() {
    if (m_saveTimer.isActive()) {
        m_saveTimer.stop();
        saveStateNow();
    }
}

int Backend::activeCount() const {
    int count = 0;
    for (const auto &item : m_model.items()) {
        if (item.active)
            ++count;
    }
    return count;
}

QString Backend::activeSummary() const {
    QStringList names;
    for (const auto &item : m_model.items()) {
        if (item.active)
            names << SoundModel::translatedName(item.id);
    }
    return names.join(", ");
}

void Backend::togglePlayback() {
    if (m_playing)
        pause();
    else
        play();
}

void Backend::play() {
    if (activeCount() == 0 && !m_model.items().empty()) {
        m_model.items()[0].active = true;
        m_model.notifyRow(0, {SoundModel::ActiveRole});
        m_mixer.setChannelState(m_model.items()[0].id, true, static_cast<float>(m_model.items()[0].volume));
        emit activeCountChanged();
        scheduleSave();
    }

    if (m_playing)
        return;

    m_playing = true;
    m_mixer.setPlaying(true, 180);
    emit playingChanged();
}

void Backend::pause() {
    pauseWithFade(180);
}

void Backend::pauseWithFade(int fadeMs) {
    if (!m_playing)
        return;
    m_playing = false;
    m_mixer.setPlaying(false, fadeMs);
    emit playingChanged();
}

void Backend::stopAll() {
    cancelSleepTimer();
    bool anyChanged = false;
    for (size_t i = 0; i < m_model.items().size(); ++i) {
        auto &item = m_model.items()[i];
        if (item.active) {
            item.active = false;
            m_mixer.setChannelState(item.id, false, static_cast<float>(item.volume));
            m_model.notifyRow(static_cast<int>(i), {SoundModel::ActiveRole});
            anyChanged = true;
        }
    }
    if (m_playing) {
        m_playing = false;
        m_mixer.setPlaying(false, 180);
        emit playingChanged();
    }
    if (anyChanged) {
        emit activeCountChanged();
        scheduleSave();
    }
}

void Backend::toggleSound(const QString &id) {
    const int row = m_model.indexOf(id);
    if (row < 0)
        return;
    auto &item = m_model.items()[static_cast<size_t>(row)];
    item.active = !item.active;
    m_mixer.setChannelState(item.id, item.active, static_cast<float>(item.volume));
    m_model.notifyRow(row, {SoundModel::ActiveRole});
    emit activeCountChanged();
    scheduleSave();

    // Turning a sound on starts playback so toggling gives immediate feedback.
    if (item.active && !m_playing) {
        m_playing = true;
        m_mixer.setPlaying(true, 180);
        emit playingChanged();
    } else if (!item.active && activeCount() == 0 && m_playing) {
        m_playing = false;
        m_mixer.setPlaying(false, 180);
        emit playingChanged();
    }
}

void Backend::setSoundVolume(const QString &id, double volume) {
    const int row = m_model.indexOf(id);
    if (row < 0)
        return;
    const double clamped = std::clamp(volume, 0.0, 1.0);
    auto &item = m_model.items()[static_cast<size_t>(row)];
    if (qFuzzyCompare(item.volume, clamped))
        return;
    item.volume = clamped;
    m_mixer.setChannelState(item.id, item.active, static_cast<float>(item.volume));
    m_model.notifyRow(row, {SoundModel::VolumeRole});
    scheduleSave();
}

void Backend::setMasterVolume(double volume) {
    const double clamped = std::clamp(volume, 0.0, 1.0);
    if (qFuzzyCompare(m_masterVolume, clamped))
        return;
    m_masterVolume = clamped;
    m_mixer.setMasterVolume(static_cast<float>(m_masterVolume));
    emit masterVolumeChanged();
    scheduleSave();
}

void Backend::setAutoplay(bool enabled) {
    if (m_autoplay == enabled)
        return;
    m_autoplay = enabled;
    emit autoplayChanged();
    scheduleSave();
}

void Backend::startSleepTimer(int minutes) {
    const int clamped = std::clamp(minutes, 1, 480);
    m_sleepRemainingSeconds = clamped * 60;
    m_sleepTimer.start();
    emit sleepTimerChanged();
    if (!m_playing)
        play();
}

void Backend::cancelSleepTimer() {
    if (m_sleepRemainingSeconds == 0 && !m_sleepTimer.isActive())
        return;
    m_sleepTimer.stop();
    m_sleepRemainingSeconds = 0;
    emit sleepTimerChanged();
}

void Backend::setWindowSize(int width, int height) {
    if (width < 320 || height < 400)
        return;
    if (m_windowWidth == width && m_windowHeight == height)
        return;
    m_windowWidth = width;
    m_windowHeight = height;
    emit windowSizeChanged();
    scheduleSave();
}

void Backend::retranslate() {
    m_model.notifyAllNames();
    emit activeCountChanged();
}

QByteArray Backend::statusJson() const {
    QJsonArray active;
    for (const auto &item : m_model.items()) {
        if (item.active) {
            active.append(QJsonObject{
                {"id", item.id},
                {"name", SoundModel::translatedName(item.id)},
                {"volume", item.volume},
            });
        }
    }
    const QJsonObject root{
        {"playing", m_playing},
        {"masterVolume", m_masterVolume},
        {"autoplay", m_autoplay},
        {"sleepRemainingSeconds", m_sleepRemainingSeconds},
        {"activeCount", activeCount()},
        {"activeSounds", active},
    };
    return QJsonDocument(root).toJson(QJsonDocument::Compact);
}

QString Backend::defaultStatePath() {
    const QString xdg = qEnvironmentVariable("XDG_CONFIG_HOME");
    const QString base = xdg.isEmpty() ? QDir::homePath() + "/.config" : xdg;
    return base + "/backdrop/state.json";
}

QString Backend::resolveSoundsDirectory(const QString &overrideDir) {
    if (!overrideDir.isEmpty())
        return overrideDir;
    if (const QString env = qEnvironmentVariable("BACKDROP_SOUNDS_DIR"); !env.isEmpty())
        return env;

    const QString appDir = QCoreApplication::applicationDirPath();
    const QStringList candidates = {
        QDir::cleanPath(appDir + "/../share/backdrop/sounds"),
        QDir::cleanPath(appDir + "/../sounds"),
        QDir::current().filePath("sounds"),
        QStringLiteral("/usr/share/backdrop/sounds"),
    };
    for (const QString &dir : candidates) {
        if (QDir(dir).exists("rain.ogg"))
            return dir;
    }
    return candidates.first();
}

void Backend::loadState() {
    QFile file(m_stateFile);
    if (!file.open(QIODevice::ReadOnly))
        return;

    QJsonParseError err{};
    const QJsonDocument doc = QJsonDocument::fromJson(file.readAll(), &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject())
        return;

    const QJsonObject root = doc.object();
    if (root.contains("masterVolume") && root["masterVolume"].isDouble())
        m_masterVolume = std::clamp(root["masterVolume"].toDouble(), 0.0, 1.0);
    if (root.contains("autoplay") && root["autoplay"].isBool())
        m_autoplay = root["autoplay"].toBool();
    if (root.contains("windowWidth") && root["windowWidth"].isDouble())
        m_windowWidth = std::clamp(root["windowWidth"].toInt(), 360, 2000);
    if (root.contains("windowHeight") && root["windowHeight"].isDouble())
        m_windowHeight = std::clamp(root["windowHeight"].toInt(), 420, 2000);

    if (root.contains("sounds") && root["sounds"].isObject()) {
        const QJsonObject soundsObj = root["sounds"].toObject();
        for (size_t i = 0; i < m_model.items().size(); ++i) {
            auto &item = m_model.items()[i];
            if (!soundsObj.contains(item.id) || !soundsObj[item.id].isObject())
                continue;
            const QJsonObject obj = soundsObj[item.id].toObject();
            if (obj.contains("active") && obj["active"].isBool())
                item.active = obj["active"].toBool();
            if (obj.contains("volume") && obj["volume"].isDouble())
                item.volume = std::clamp(obj["volume"].toDouble(), 0.0, 1.0);
        }
    }
}

void Backend::scheduleSave() {
    m_saveTimer.start();
}

void Backend::saveStateNow() {
    const QFileInfo info(m_stateFile);
    if (!QDir().mkpath(info.absolutePath()))
        return;

    QJsonObject soundsObj;
    for (const auto &item : m_model.items()) {
        soundsObj[item.id] = QJsonObject{
            {"active", item.active},
            {"volume", item.volume},
        };
    }

    const QJsonObject root{
        {"version", 1},
        {"masterVolume", m_masterVolume},
        {"autoplay", m_autoplay},
        {"windowWidth", m_windowWidth},
        {"windowHeight", m_windowHeight},
        {"sounds", soundsObj},
    };

    QSaveFile file(m_stateFile);
    file.setDirectWriteFallback(false);
    if (!file.open(QIODevice::WriteOnly))
        return;
    file.write(QJsonDocument(root).toJson(QJsonDocument::Indented));
    file.commit();
}

void Backend::syncMixerAll() {
    m_mixer.setMasterVolume(static_cast<float>(m_masterVolume));
    for (const auto &item : m_model.items())
        m_mixer.setChannelState(item.id, item.active, static_cast<float>(item.volume));
}
