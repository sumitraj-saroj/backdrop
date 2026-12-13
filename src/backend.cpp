#include "backend.h"

#include <QClipboard>
#include <QCoreApplication>
#include <QDateTime>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QStyleHints>
#if QT_VERSION >= QT_VERSION_CHECK(6, 12, 0)
#include <QAccessibilityHints>
#endif
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRandomGenerator>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUuid>
#include <algorithm>
#include <sndfile.h>

SoundModel::SoundModel(QObject *parent) : QAbstractListModel(parent) {
    m_items = {
        {"rain", "rain.ogg", "nature", AudioMixer::NoiseKind::None, false, false, 0.65, 0.0, 0.0, {}, false, false, {}, {}},
        {"thunderstorm", "thunderstorm.ogg", "nature", AudioMixer::NoiseKind::None, false, false, 0.55, 0.0, 0.0, {}, false, false, {}, {}},
        {"wind", "wind.ogg", "nature", AudioMixer::NoiseKind::None, false, false, 0.55, 0.0, 0.0, {}, false, false, {}, {}},
        {"ocean", "ocean.ogg", "nature", AudioMixer::NoiseKind::None, false, false, 0.60, 0.0, 0.0, {}, false, false, {}, {}},
        {"forest", "forest.ogg", "nature", AudioMixer::NoiseKind::None, false, false, 0.55, 0.0, 0.0, {}, false, false, {}, {}},
        {"campfire", "campfire.ogg", "nature", AudioMixer::NoiseKind::None, false, false, 0.60, 0.0, 0.0, {}, false, false, {}, {}},
        {"cafe", "cafe.ogg", "nature", AudioMixer::NoiseKind::None, false, false, 0.50, 0.0, 0.0, {}, false, false, {}, {}},
        {"crickets", "crickets.ogg", "nature", AudioMixer::NoiseKind::None, false, false, 0.50, 0.0, 0.0, {}, false, false, {}, {}},
        {"river", "river.ogg", "nature", AudioMixer::NoiseKind::None, false, false, 0.60, 0.0, 0.0, {}, false, false, {}, {}},
        {"train", "train.ogg", "nature", AudioMixer::NoiseKind::None, false, false, 0.55, 0.0, 0.0, {}, false, false, {}, {}},
        {"keyboard", "keyboard.ogg", "nature", AudioMixer::NoiseKind::None, false, false, 0.50, 0.0, 0.0, {}, false, false, {}, {}},
        {"rain_window", "rain_window.ogg", "nature", AudioMixer::NoiseKind::None, false, false, 0.60, 0.0, 0.0, {}, false, false, {}, {}},
        {"shore_waves", "shore_waves.ogg", "nature", AudioMixer::NoiseKind::None, false, false, 0.60, 0.0, 0.0, {}, false, false, {}, {}},
        {"white_noise", {}, "noise", AudioMixer::NoiseKind::White, false, false, 0.45, 0.0, 0.0, {}, false, false, {}, {}},
        {"pink_noise", {}, "noise", AudioMixer::NoiseKind::Pink, false, false, 0.50, 0.0, 0.0, {}, false, false, {}, {}},
        {"brown_noise", {}, "noise", AudioMixer::NoiseKind::Brown, false, false, 0.55, 0.0, 0.0, {}, false, false, {}, {}},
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
        return item.custom ? item.customName : translatedName(item.id);
    case GroupRole:
        return item.group;
    case GroupLabelRole:
        return translatedGroup(item.group);
    case CategoryRole:
        return categoryForId(item.id, item.custom);
    case CategoryLabelRole:
        return translatedCategory(categoryForId(item.id, item.custom));
    case ActiveRole:
        return item.active;
    case VolumeRole:
        return item.volume;
    case ErrorRole:
        return item.error;
    case CustomRole:
        return item.custom;
    case MutedRole:
        return item.muted;
    case IconKeyRole:
        return item.custom ? QStringLiteral("custom") : item.id;
    case LoadingRole:
        return item.loading;
    case PanRole:
        return item.pan;
    case DistanceRole:
        return item.distance;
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
        {CategoryRole, "category"},
        {CategoryLabelRole, "categoryLabel"},
        {ActiveRole, "active"},
        {VolumeRole, "volume"},
        {ErrorRole, "error"},
        {CustomRole, "custom"},
        {MutedRole, "muted"},
        {IconKeyRole, "iconKey"},
        {LoadingRole, "loading"},
        {PanRole, "pan"},
        {DistanceRole, "distance"},
    };
}

int SoundModel::indexOf(const QString &id) const {
    for (size_t i = 0; i < m_items.size(); ++i) {
        if (m_items[i].id == id)
            return static_cast<int>(i);
    }
    return -1;
}

void SoundModel::appendItem(SoundItem item) {
    const int row = static_cast<int>(m_items.size());
    beginInsertRows(QModelIndex(), row, row);
    m_items.push_back(std::move(item));
    endInsertRows();
}

void SoundModel::removeRow(int row) {
    if (row < 0 || row >= static_cast<int>(m_items.size()))
        return;
    beginRemoveRows(QModelIndex(), row, row);
    m_items.erase(m_items.begin() + row);
    endRemoveRows();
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
    emit dataChanged(index(0, 0), index(static_cast<int>(m_items.size()) - 1, 0),
                     {NameRole, GroupLabelRole, CategoryLabelRole});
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
    if (id == "train") return tr("Train");
    if (id == "keyboard") return tr("Keyboard Typing");
    if (id == "rain_window") return tr("Rain on Window");
    if (id == "shore_waves") return tr("Shore Waves");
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

QString SoundModel::categoryForId(const QString &id, bool custom) {
    if (custom) return QStringLiteral("yours");
    if (id == "ocean" || id == "river" || id == "shore_waves") return QStringLiteral("water");
    if (id == "rain" || id == "rain_window" || id == "thunderstorm" || id == "wind") return QStringLiteral("weather");
    if (id == "campfire") return QStringLiteral("fire");
    if (id == "forest" || id == "crickets") return QStringLiteral("nature");
    if (id == "cafe") return QStringLiteral("places");
    if (id == "train" || id == "keyboard") return QStringLiteral("machines");
    if (id == "white_noise" || id == "pink_noise" || id == "brown_noise") return QStringLiteral("noise");
    return QStringLiteral("yours");
}

QString SoundModel::translatedCategory(const QString &category) {
    if (category == "water") return tr("Water");
    if (category == "weather") return tr("Weather");
    if (category == "fire") return tr("Fire & Warmth");
    if (category == "nature") return tr("Nature");
    if (category == "places") return tr("Places");
    if (category == "machines") return tr("Machines");
    if (category == "noise") return tr("Noise");
    if (category == "yours") return tr("Yours");
    return category;
}

SoundFilterModel::SoundFilterModel(QObject *parent) : QSortFilterProxyModel(parent) {
    setDynamicSortFilter(true);
}

void SoundFilterModel::setActiveOnly(bool enabled) {
    if (m_activeOnly == enabled)
        return;
    beginFilterChange();
    m_activeOnly = enabled;
    endFilterChange();
}

bool SoundFilterModel::filterAcceptsRow(int sourceRow, const QModelIndex &sourceParent) const {
    if (!m_activeOnly)
        return true;
    const QModelIndex idx = sourceModel()->index(sourceRow, 0, sourceParent);
    return idx.data(SoundModel::ActiveRole).toBool();
}

Backend::Backend(const QString &stateFile, const QString &soundsDir, bool enableAudioOutput, QObject *parent)
    : QObject(parent),
      m_mixer(enableAudioOutput, this),
      m_duckMonitor(this),
      m_lockMonitor(this),
      m_picker(this),
      m_stateFile(stateFile.isEmpty() ? defaultStatePath() : stateFile),
      m_soundsDir(resolveSoundsDirectory(soundsDir)),
      m_customSoundsDir(stateFile.isEmpty() ? defaultCustomSoundsDir() : QFileInfo(stateFile).absolutePath() + "/custom") {
    m_filterModel.setSourceModel(&m_model);
    m_activeLayerModel.setSourceModel(&m_model);
    m_activeLayerModel.setActiveOnly(true);
    connect(&m_model, &QAbstractItemModel::dataChanged, this, &Backend::activeLayersChanged);
    connect(&m_model, &QAbstractItemModel::rowsInserted, this, &Backend::activeLayersChanged);
    connect(&m_model, &QAbstractItemModel::rowsRemoved, this, &Backend::activeLayersChanged);
    connect(this, &Backend::activeCountChanged, this, &Backend::activeLayersChanged);
    connect(this, &Backend::activeLayersChanged, this, &Backend::soundCatalogChanged);
#if QT_VERSION >= QT_VERSION_CHECK(6, 12, 0)
    if (auto *hints = QGuiApplication::styleHints()) {
        if (auto *acc = hints->accessibility())
            connect(acc, &QAccessibilityHints::motionPreferenceChanged, this, &Backend::reduceMotionChanged);
    }
#endif
    for (const auto &item : m_model.items()) {
        const QString fullPath = item.fileName.isEmpty() ? QString() : QDir(m_soundsDir).filePath(item.fileName);
        m_mixer.registerChannel(item.id, fullPath, item.noise);
    }

    m_oneShotEvents = {
        {QStringLiteral("distant_thunder"), true},
        {QStringLiteral("bird_call"), true},
        {QStringLiteral("cricket_burst"), true},
    };
    const QDir oneShotsDir(QDir(m_soundsDir).filePath(QStringLiteral("oneshots")));
    m_mixer.registerOneShot(QStringLiteral("distant_thunder"), oneShotsDir.filePath(QStringLiteral("distant_thunder.ogg")));
    m_mixer.registerOneShot(QStringLiteral("bird_call"), oneShotsDir.filePath(QStringLiteral("bird_call.ogg")));
    m_mixer.registerOneShot(QStringLiteral("cricket_burst"), oneShotsDir.filePath(QStringLiteral("cricket_burst.ogg")));

    connect(&m_picker, &PortalFilePicker::filePicked, this, &Backend::addCustomSound);
    connect(&m_picker, &PortalFilePicker::errorOccurred, this, [this](const QString &message) {
        if (m_statusError != message) {
            m_statusError = message;
            emit statusErrorChanged();
        }
    });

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

    connect(&m_mixer, &AudioMixer::channelLoadingChanged, this, [this](const QString &id, bool loading) {
        const int row = m_model.indexOf(id);
        if (row >= 0) {
            auto &item = m_model.items()[static_cast<size_t>(row)];
            if (item.loading != loading) {
                item.loading = loading;
                m_model.notifyRow(row, {SoundModel::LoadingRole});
            }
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
            m_sleepTotalSeconds = 0;
            emit sleepTimerChanged();
            pauseWithFade(5000);
            return;
        }
        --m_sleepRemainingSeconds;
        updateSleepFade();
        emit sleepTimerChanged();
    });

    m_focusTimer.setInterval(1000);
    connect(&m_focusTimer, &QTimer::timeout, this, [this] {
        if (m_focusRemainingSeconds <= 1) {
            advanceFocusStage();
            return;
        }
        --m_focusRemainingSeconds;
        emit focusChanged();
    });

    m_wakeTimer.setSingleShot(true);
    connect(&m_wakeTimer, &QTimer::timeout, this, &Backend::triggerWakeAlarm);

    connect(&m_mixer, &AudioMixer::fadeOutFinished, this, [this] {
        if (!m_sleepTimer.isActive())
            m_mixer.setSleepFadeFactor(1.0f);
    });

    m_driftTimer.setInterval(5000);
    connect(&m_driftTimer, &QTimer::timeout, this, &Backend::applyDriftStep);

    m_oneShotTimer.setSingleShot(true);
    connect(&m_oneShotTimer, &QTimer::timeout, this, [this] {
        triggerRandomOneShot();
        scheduleNextOneShot();
    });

    connect(&m_duckMonitor, &MprisDuckMonitor::duckingChanged, this, [this](bool active) {
        m_mixer.setDuckingFactor(active ? 0.35f : 1.0f);
        emit duckingChanged();
    });

    connect(&m_lockMonitor, &SessionLockMonitor::lockedChanged, this, [this](bool locked) {
        if (!m_pauseOnLock)
            return;
        if (locked) {
            if (m_playing) {
                m_pausedByLock = true;
                pauseWithFade(180);
            }
        } else if (m_pausedByLock) {
            m_pausedByLock = false;
            if (!m_playing && activeCount() > 0)
                play();
        }
    });

    loadState();
    if (m_presets.empty())
        seedDefaultPresets();
    m_duckMonitor.setEnabled(m_duckingEnabled);
    m_lockMonitor.setEnabled(m_pauseOnLock);
    syncMixerAll();

    if (m_autoplay && activeCount() > 0)
        play();
    syncLivingSoundTimers();
    scheduleWakeAlarm();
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
            names << (item.custom ? item.customName : SoundModel::translatedName(item.id));
    }
    return names.join(", ");
}

QVariantList Backend::soundCatalog() const {
    QVariantList list;
    list.reserve(static_cast<qsizetype>(m_model.items().size()));
    for (const auto &item : m_model.items()) {
        const QString cat = SoundModel::categoryForId(item.id, item.custom);
        list.append(QVariantMap{
            {"soundId", item.id},
            {"name", item.custom ? item.customName : SoundModel::translatedName(item.id)},
            {"iconKey", item.custom ? QStringLiteral("custom") : item.id},
            {"category", cat},
            {"categoryLabel", SoundModel::translatedCategory(cat)},
            {"active", item.active},
            {"muted", item.muted},
            {"volume", item.volume},
            {"custom", item.custom},
            {"loading", item.loading},
        });
    }
    return list;
}

QVariantList Backend::activeLayers() const {
    QVariantList list;
    for (const auto &item : m_model.items()) {
        if (!item.active)
            continue;
        const QString cat = SoundModel::categoryForId(item.id, item.custom);
        list.append(QVariantMap{
            {"soundId", item.id},
            {"name", item.custom ? item.customName : SoundModel::translatedName(item.id)},
            {"iconKey", item.custom ? QStringLiteral("custom") : item.id},
            {"category", cat},
            {"categoryLabel", SoundModel::translatedCategory(cat)},
            {"volume", item.volume},
            {"muted", item.muted},
            {"pan", item.pan},
            {"distance", item.distance},
            {"loading", item.loading},
            {"custom", item.custom},
            {"error", item.error},
        });
    }
    return list;
}

bool Backend::effectiveReduceMotion() const {
    if (m_reduceMotion)
        return true;
#if QT_VERSION >= QT_VERSION_CHECK(6, 12, 0)
    if (const auto *hints = QGuiApplication::styleHints()) {
        if (const auto *acc = hints->accessibility())
            return acc->motionPreference() == Qt::MotionPreference::ReducedMotion;
    }
#endif
    return false;
}

QVariantList Backend::presets() const {
    QVariantList list;
    list.reserve(static_cast<qsizetype>(m_presets.size()));
    for (const auto &p : m_presets) {
        QVariantList layers;
        for (auto it = p.volumes.begin(); it != p.volumes.end(); ++it) {
            layers.append(QVariantMap{
                {"id", it.key()},
                {"volume", it.value()},
            });
        }
        list.append(QVariantMap{
            {"name", p.name},
            {"soundCount", static_cast<int>(p.volumes.size())},
            {"favorite", p.favorite},
            {"layers", layers},
        });
    }
    return list;
}

QVariantList Backend::recentMixes() const {
    QVariantList list;
    list.reserve(static_cast<qsizetype>(m_recentMixes.size()));
    for (int i = 0; i < static_cast<int>(m_recentMixes.size()); ++i) {
        const auto &r = m_recentMixes[static_cast<size_t>(i)];
        list.append(QVariantMap{
            {"index", i},
            {"label", r.label},
            {"soundCount", static_cast<int>(r.volumes.size())},
        });
    }
    return list;
}

QVariantList Backend::windowRules() const {
    QVariantList list;
    list.reserve(static_cast<qsizetype>(m_windowRules.size()));
    for (const auto &rule : m_windowRules) {
        list.append(QVariantMap{
            {"windowClass", rule.windowClass},
            {"presetName", rule.presetName},
        });
    }
    return list;
}

void Backend::seedDefaultPresets() {
    m_presets = {
        {tr("Deep Focus"), {{"rain", 0.55}, {"brown_noise", 0.40}}, false},
        {tr("Rainy Cafe"), {{"rain", 0.50}, {"cafe", 0.45}}, false},
        {tr("Campfire Night"), {{"campfire", 0.65}, {"crickets", 0.45}, {"wind", 0.30}}, false},
        {tr("Sleep"), {{"ocean", 0.55}, {"pink_noise", 0.35}}, false},
    };
}

void Backend::sortPresets() {
    std::stable_partition(m_presets.begin(), m_presets.end(),
                          [](const SoundPreset &p) { return p.favorite; });
}

void Backend::applyMixVolumes(const QHash<QString, double> &volumes, int fadeMs) {
    for (size_t i = 0; i < m_model.items().size(); ++i) {
        auto &item = m_model.items()[i];
        const auto it = volumes.constFind(item.id);
        const bool active = it != volumes.constEnd();
        item.active = active;
        item.muted = false;
        if (active)
            item.volume = std::clamp(it.value(), 0.0, 1.0);
        m_mixer.setChannelState(item.id, item.active && !item.muted, static_cast<float>(item.volume), fadeMs);
        m_model.notifyRow(static_cast<int>(i), {SoundModel::ActiveRole, SoundModel::MutedRole, SoundModel::VolumeRole});
    }

    if (!m_soloedSoundId.isEmpty()) {
        m_soloedSoundId.clear();
        m_preSoloActive.clear();
        emit soloChanged();
    }
    emit activeCountChanged();

    if (!m_playing && activeCount() > 0) {
        m_playing = true;
        m_mixer.setPlaying(true, 180);
        emit playingChanged();
    }
    syncLivingSoundTimers();
}

void Backend::recordRecentMix(const QString &labelOverride) {
    QHash<QString, double> vols;
    for (const auto &item : m_model.items()) {
        if (item.active)
            vols.insert(item.id, item.volume);
    }
    if (vols.isEmpty())
        return;

    const QString label = !labelOverride.isEmpty() ? labelOverride
                        : !m_currentPreset.isEmpty() ? m_currentPreset
                                                     : activeSummary();
    if (label.isEmpty())
        return;

    auto sameMix = [&](const RecentMix &existing) {
        if (existing.volumes.size() != vols.size())
            return false;
        for (auto it = vols.constBegin(); it != vols.constEnd(); ++it) {
            const auto found = existing.volumes.constFind(it.key());
            if (found == existing.volumes.constEnd() || std::abs(found.value() - it.value()) > 0.005)
                return false;
        }
        return true;
    };

    m_recentMixes.erase(std::remove_if(m_recentMixes.begin(), m_recentMixes.end(), sameMix),
                        m_recentMixes.end());
    m_recentMixes.insert(m_recentMixes.begin(), RecentMix{label, vols});
    constexpr size_t kMaxRecentMixes = 5;
    if (m_recentMixes.size() > kMaxRecentMixes)
        m_recentMixes.resize(kMaxRecentMixes);
    emit recentMixesChanged();
}

bool Backend::applyPreset(const QString &name) {
    const QString trimmed = name.trimmed();
    for (const auto &preset : m_presets) {
        if (preset.name.compare(trimmed, Qt::CaseInsensitive) != 0)
            continue;

        if (activeCount() > 0 && m_currentPreset.isEmpty())
            recordRecentMix();

        // Smoothly crossfade active channels over ~1 s when applying a preset.
        applyMixVolumes(preset.volumes, 1000);
        m_currentPreset = preset.name;
        recordRecentMix(preset.name);
        emit presetsChanged();
        scheduleSave();
        return true;
    }
    return false;
}

bool Backend::applyPresetByIndex(int index) {
    if (index < 0 || index >= static_cast<int>(m_presets.size()))
        return false;
    return applyPreset(m_presets[static_cast<size_t>(index)].name);
}

bool Backend::applyNextPreset() {
    if (m_presets.empty())
        return false;
    int current = -1;
    for (int i = 0; i < static_cast<int>(m_presets.size()); ++i) {
        if (m_presets[static_cast<size_t>(i)].name.compare(m_currentPreset, Qt::CaseInsensitive) == 0) {
            current = i;
            break;
        }
    }
    const int next = current < 0 ? 0 : (current + 1) % static_cast<int>(m_presets.size());
    return applyPreset(m_presets[static_cast<size_t>(next)].name);
}

bool Backend::applyPreviousPreset() {
    if (m_presets.empty())
        return false;
    int current = -1;
    for (int i = 0; i < static_cast<int>(m_presets.size()); ++i) {
        if (m_presets[static_cast<size_t>(i)].name.compare(m_currentPreset, Qt::CaseInsensitive) == 0) {
            current = i;
            break;
        }
    }
    const int count = static_cast<int>(m_presets.size());
    const int prev = current < 0 ? (count - 1) : (current - 1 + count) % count;
    return applyPreset(m_presets[static_cast<size_t>(prev)].name);
}

void Backend::setWindowRulesEnabled(bool enabled) {
    if (m_windowRulesEnabled == enabled)
        return;
    m_windowRulesEnabled = enabled;
    emit windowRulesChanged();
    scheduleSave();
}

bool Backend::addWindowRule(const QString &windowClass, const QString &presetName) {
    const QString cls = windowClass.trimmed();
    const QString preset = presetName.trimmed();
    if (cls.isEmpty() || preset.isEmpty())
        return false;
    for (auto &rule : m_windowRules) {
        if (rule.windowClass.compare(cls, Qt::CaseInsensitive) == 0) {
            rule.windowClass = cls;
            rule.presetName = preset;
            emit windowRulesChanged();
            scheduleSave();
            return true;
        }
    }
    m_windowRules.push_back(WindowRule{cls, preset});
    emit windowRulesChanged();
    scheduleSave();
    return true;
}

void Backend::removeWindowRule(const QString &windowClass) {
    const QString cls = windowClass.trimmed();
    const auto prevSize = m_windowRules.size();
    m_windowRules.erase(std::remove_if(m_windowRules.begin(), m_windowRules.end(),
                                       [&](const WindowRule &r) {
                                           return r.windowClass.compare(cls, Qt::CaseInsensitive) == 0;
                                       }),
                        m_windowRules.end());
    if (m_windowRules.size() == prevSize)
        return;
    emit windowRulesChanged();
    scheduleSave();
}

void Backend::handleActiveWindowClass(const QString &windowClass) {
    if (!m_windowRulesEnabled)
        return;
    const QString cls = windowClass.trimmed();
    if (cls.isEmpty())
        return;
    for (const auto &rule : m_windowRules) {
        if (rule.windowClass.compare(cls, Qt::CaseInsensitive) == 0) {
            if (m_currentPreset.compare(rule.presetName, Qt::CaseInsensitive) != 0)
                applyPreset(rule.presetName);
            return;
        }
    }
}

void Backend::setPauseOnLock(bool enabled) {
    if (m_pauseOnLock == enabled)
        return;
    m_pauseOnLock = enabled;
    m_lockMonitor.setEnabled(m_pauseOnLock);
    if (!m_pauseOnLock)
        m_pausedByLock = false;
    emit pauseOnLockChanged();
    scheduleSave();
}

bool Backend::savePreset(const QString &name) {
    const QString trimmed = name.trimmed();
    if (trimmed.isEmpty() || activeCount() == 0)
        return false;

    QHash<QString, double> vols;
    for (const auto &item : m_model.items()) {
        if (item.active)
            vols.insert(item.id, item.volume);
    }

    bool updated = false;
    for (auto &preset : m_presets) {
        if (preset.name.compare(trimmed, Qt::CaseInsensitive) == 0) {
            preset.name = trimmed;
            preset.volumes = vols;
            updated = true;
            break;
        }
    }
    if (!updated) {
        m_presets.push_back(SoundPreset{trimmed, vols, false});
        sortPresets();
    }

    m_currentPreset = trimmed;
    emit presetsChanged();
    scheduleSave();
    return true;
}

void Backend::deletePreset(const QString &name) {
    const auto prevSize = m_presets.size();
    m_presets.erase(std::remove_if(m_presets.begin(), m_presets.end(),
                                   [&](const SoundPreset &p) { return p.name == name; }),
                    m_presets.end());
    if (m_presets.size() == prevSize)
        return;
    if (m_currentPreset == name)
        m_currentPreset.clear();
    emit presetsChanged();
    scheduleSave();
}

void Backend::togglePresetFavorite(const QString &name) {
    for (auto &preset : m_presets) {
        if (preset.name == name) {
            preset.favorite = !preset.favorite;
            sortPresets();
            emit presetsChanged();
            scheduleSave();
            return;
        }
    }
}

bool Backend::applyRecentMix(int index) {
    if (index < 0 || index >= static_cast<int>(m_recentMixes.size()))
        return false;
    const RecentMix chosen = m_recentMixes[static_cast<size_t>(index)];
    if (activeCount() > 0 && m_currentPreset.isEmpty())
        recordRecentMix();

    applyMixVolumes(chosen.volumes, 1000);
    m_currentPreset.clear();
    for (const auto &preset : m_presets) {
        if (preset.name == chosen.label && preset.volumes == chosen.volumes) {
            m_currentPreset = preset.name;
            break;
        }
    }
    recordRecentMix(chosen.label);
    emit presetsChanged();
    scheduleSave();
    return activeCount() > 0;
}

void Backend::clearRecentMixes() {
    if (m_recentMixes.empty())
        return;
    m_recentMixes.clear();
    emit recentMixesChanged();
    scheduleSave();
}

void Backend::pickCustomSound() {
    m_picker.pickAudioFile(tr("Add custom sound"));
}

bool Backend::addCustomSound(const QString &sourcePath) {
    const QFileInfo srcInfo(sourcePath);
    if (!srcInfo.exists() || !srcInfo.isFile()) {
        m_statusError = tr("Could not open sound file");
        emit statusErrorChanged();
        return false;
    }

    // Validate libsndfile can decode the file before copying it.
    SF_INFO sfInfo{};
    const QByteArray encoded = sourcePath.toUtf8();
    SNDFILE *sf = sf_open(encoded.constData(), SFM_READ, &sfInfo);
    if (!sf) {
        m_statusError = tr("Unsupported audio file");
        emit statusErrorChanged();
        return false;
    }
    sf_close(sf);

    if (!QDir().mkpath(m_customSoundsDir))
        return false;

    const QString id = QStringLiteral("custom_") + QUuid::createUuid().toString(QUuid::Id128).left(8);
    const QString ext = srcInfo.suffix().isEmpty() ? QStringLiteral("ogg") : srcInfo.suffix().toLower();
    const QString destPath = QDir(m_customSoundsDir).filePath(id + "." + ext);
    if (!QFile::copy(sourcePath, destPath)) {
        m_statusError = tr("Could not copy sound file");
        emit statusErrorChanged();
        return false;
    }

    SoundItem item;
    item.id = id;
    item.group = QStringLiteral("custom");
    item.custom = true;
    item.customName = srcInfo.completeBaseName();
    item.customPath = destPath;
    item.active = true;
    item.volume = 0.65;

    m_mixer.registerChannel(item.id, item.customPath, AudioMixer::NoiseKind::None);
    m_mixer.setChannelState(item.id, true, static_cast<float>(item.volume));
    m_model.appendItem(std::move(item));

    if (!m_statusError.isEmpty()) {
        m_statusError.clear();
        emit statusErrorChanged();
    }
    if (!m_soloedSoundId.isEmpty()) {
        m_soloedSoundId.clear();
        m_preSoloActive.clear();
        emit soloChanged();
    }
    if (!m_currentPreset.isEmpty()) {
        m_currentPreset.clear();
        emit presetsChanged();
    }
    emit activeCountChanged();
    if (!m_playing) {
        m_playing = true;
        m_mixer.setPlaying(true, 180);
        emit playingChanged();
    }
    scheduleSave();
    return true;
}

void Backend::removeCustomSound(const QString &id) {
    const int row = m_model.indexOf(id);
    if (row < 0)
        return;
    const SoundItem item = m_model.items()[static_cast<size_t>(row)];
    if (!item.custom)
        return;

    m_mixer.removeChannel(id);
    m_model.removeRow(row);
    if (!item.customPath.isEmpty())
        QFile::remove(item.customPath);

    if (m_soloedSoundId == id) {
        m_soloedSoundId.clear();
        m_preSoloActive.clear();
        emit soloChanged();
    }
    if (activeCount() == 0) {
        if (m_filterModel.activeOnly()) {
            m_filterModel.setActiveOnly(false);
            emit activeOnlyChanged();
        }
        if (m_playing) {
            m_playing = false;
            m_mixer.setPlaying(false, 180);
            emit playingChanged();
        }
    }
    emit activeCountChanged();
    syncLivingSoundTimers();
    scheduleSave();
}

void Backend::togglePlayback() {
    if (m_playing)
        pause();
    else
        play();
}

void Backend::play() {
    m_pausedByLock = false;
    if (activeCount() == 0 && !m_model.items().empty()) {
        m_model.items()[0].active = true;
        m_model.notifyRow(0, {SoundModel::ActiveRole});
        m_mixer.setChannelState(m_model.items()[0].id, true, static_cast<float>(m_model.items()[0].volume));
        emit activeCountChanged();
        scheduleSave();
    }

    if (m_playing)
        return;

    updateSleepFade();
    m_playing = true;
    m_mixer.setPlaying(true, 180);
    emit playingChanged();
    syncLivingSoundTimers();
}

void Backend::pause() {
    if (activeCount() > 0 && m_currentPreset.isEmpty()) {
        recordRecentMix();
        scheduleSave();
    }
    pauseWithFade(180);
}

void Backend::pauseWithFade(int fadeMs) {
    if (!m_playing)
        return;
    m_playing = false;
    m_mixer.setPlaying(false, fadeMs);
    emit playingChanged();
    syncLivingSoundTimers();
}

void Backend::stopAll() {
    m_pausedByLock = false;
    cancelSleepTimer();
    if (activeCount() > 0 && m_currentPreset.isEmpty())
        recordRecentMix();
    bool anyChanged = false;
    for (size_t i = 0; i < m_model.items().size(); ++i) {
        auto &item = m_model.items()[i];
        if (item.active) {
            item.active = false;
            item.muted = false;
            m_mixer.setChannelState(item.id, false, static_cast<float>(item.volume));
            m_model.notifyRow(static_cast<int>(i), {SoundModel::ActiveRole, SoundModel::MutedRole});
            anyChanged = true;
        }
    }
    if (m_playing) {
        m_playing = false;
        m_mixer.setPlaying(false, 180);
        emit playingChanged();
    }
    syncLivingSoundTimers();
    if (anyChanged) {
        if (!m_soloedSoundId.isEmpty()) {
            m_soloedSoundId.clear();
            m_preSoloActive.clear();
            emit soloChanged();
        }
        if (m_filterModel.activeOnly()) {
            m_filterModel.setActiveOnly(false);
            emit activeOnlyChanged();
        }
        if (!m_currentPreset.isEmpty()) {
            m_currentPreset.clear();
            emit presetsChanged();
        }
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
    if (item.active)
        item.muted = false;
    m_mixer.setChannelState(item.id, item.active && !item.muted, static_cast<float>(item.volume));
    m_model.notifyRow(row, {SoundModel::ActiveRole, SoundModel::MutedRole});
    if (!m_soloedSoundId.isEmpty()) {
        m_soloedSoundId.clear();
        m_preSoloActive.clear();
        emit soloChanged();
    }
    if (!m_currentPreset.isEmpty()) {
        m_currentPreset.clear();
        emit presetsChanged();
    }
    if (activeCount() == 0 && m_filterModel.activeOnly()) {
        m_filterModel.setActiveOnly(false);
        emit activeOnlyChanged();
    }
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
    syncLivingSoundTimers();
}

void Backend::toggleActiveLayer(int oneBasedIndex) {
    if (oneBasedIndex < 1)
        return;
    int seen = 0;
    for (const auto &item : m_model.items()) {
        if (!item.active)
            continue;
        ++seen;
        if (seen == oneBasedIndex) {
            toggleSound(item.id);
            return;
        }
    }
}

void Backend::toggleSoundMute(const QString &id) {
    const int row = m_model.indexOf(id);
    if (row < 0)
        return;
    setSoundMuted(id, !m_model.items()[static_cast<size_t>(row)].muted);
}

void Backend::setSoundMuted(const QString &id, bool muted) {
    const int row = m_model.indexOf(id);
    if (row < 0)
        return;
    auto &item = m_model.items()[static_cast<size_t>(row)];
    if (item.muted == muted)
        return;
    item.muted = muted;
    m_mixer.setChannelState(item.id, item.active && !item.muted, static_cast<float>(item.volume));
    m_model.notifyRow(row, {SoundModel::MutedRole});
    scheduleSave();
}

void Backend::soloSound(const QString &id) {
    const int row = m_model.indexOf(id);
    if (row < 0)
        return;

    if (m_soloedSoundId == id) {
        // Restore the previous active mix.
        m_soloedSoundId.clear();
        for (size_t i = 0; i < m_model.items().size(); ++i) {
            auto &item = m_model.items()[i];
            const bool shouldBeActive = m_preSoloActive.contains(item.id);
            if (item.active != shouldBeActive) {
                item.active = shouldBeActive;
                m_mixer.setChannelState(item.id, item.active && !item.muted, static_cast<float>(item.volume));
                m_model.notifyRow(static_cast<int>(i), {SoundModel::ActiveRole});
            }
        }
        m_preSoloActive.clear();
        emit soloChanged();
        emit activeCountChanged();
        if (activeCount() == 0) {
            if (m_filterModel.activeOnly()) {
                m_filterModel.setActiveOnly(false);
                emit activeOnlyChanged();
            }
            if (m_playing) {
                m_playing = false;
                m_mixer.setPlaying(false, 180);
                emit playingChanged();
            }
        }
        scheduleSave();
        syncLivingSoundTimers();
        return;
    }

    if (m_soloedSoundId.isEmpty()) {
        m_preSoloActive.clear();
        for (const auto &item : m_model.items()) {
            if (item.active)
                m_preSoloActive.insert(item.id);
        }
    }

    if (!m_currentPreset.isEmpty()) {
        m_currentPreset.clear();
        emit presetsChanged();
    }
    m_soloedSoundId = id;
    for (size_t i = 0; i < m_model.items().size(); ++i) {
        auto &item = m_model.items()[i];
        const bool shouldBeActive = (item.id == id);
        if (item.active != shouldBeActive) {
            item.active = shouldBeActive;
            m_mixer.setChannelState(item.id, item.active && !item.muted, static_cast<float>(item.volume));
            m_model.notifyRow(static_cast<int>(i), {SoundModel::ActiveRole});
        }
    }
    if (m_model.items()[static_cast<size_t>(row)].muted) {
        m_model.items()[static_cast<size_t>(row)].muted = false;
        m_mixer.setChannelState(id, true, static_cast<float>(m_model.items()[static_cast<size_t>(row)].volume));
        m_model.notifyRow(row, {SoundModel::MutedRole});
    }
    emit soloChanged();
    emit activeCountChanged();
    if (!m_playing) {
        m_playing = true;
        m_mixer.setPlaying(true, 180);
        emit playingChanged();
    }
    syncLivingSoundTimers();
    scheduleSave();
}

void Backend::setActiveOnly(bool enabled) {
    if (enabled && activeCount() == 0)
        enabled = false;
    if (m_filterModel.activeOnly() == enabled)
        return;
    m_filterModel.setActiveOnly(enabled);
    emit activeOnlyChanged();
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
    m_mixer.setChannelState(item.id, item.active && !item.muted, static_cast<float>(item.volume));
    m_model.notifyRow(row, {SoundModel::VolumeRole});
    scheduleSave();
}

void Backend::setSoundPan(const QString &id, double pan) {
    const int row = m_model.indexOf(id);
    if (row < 0)
        return;
    const double clamped = std::clamp(pan, -1.0, 1.0);
    auto &item = m_model.items()[static_cast<size_t>(row)];
    if (qFuzzyCompare(item.pan + 2.0, clamped + 2.0))
        return;
    item.pan = clamped;
    m_mixer.setChannelTone(item.id, static_cast<float>(item.pan), static_cast<float>(item.distance));
    m_model.notifyRow(row, {SoundModel::PanRole});
    scheduleSave();
}

void Backend::setSoundDistance(const QString &id, double distance) {
    const int row = m_model.indexOf(id);
    if (row < 0)
        return;
    const double clamped = std::clamp(distance, 0.0, 1.0);
    auto &item = m_model.items()[static_cast<size_t>(row)];
    if (qFuzzyCompare(item.distance + 1.0, clamped + 1.0))
        return;
    item.distance = clamped;
    m_mixer.setChannelTone(item.id, static_cast<float>(item.pan), static_cast<float>(item.distance));
    m_model.notifyRow(row, {SoundModel::DistanceRole});
    scheduleSave();
}

void Backend::setMasterVolume(double volume) {
    const double clamped = std::clamp(volume, 0.0, 1.0);
    const bool changed = !qFuzzyCompare(m_masterVolume, clamped);
    if (!changed && !m_muted)
        return;
    m_masterVolume = clamped;
    if (m_muted && clamped > 0.001) {
        m_muted = false;
        emit mutedChanged();
    }
    m_mixer.setMasterVolume(m_muted ? 0.0f : static_cast<float>(m_masterVolume));
    if (changed)
        emit masterVolumeChanged();
    scheduleSave();
}

void Backend::setMuted(bool muted) {
    if (m_muted == muted)
        return;
    m_muted = muted;
    m_mixer.setMasterVolume(m_muted ? 0.0f : static_cast<float>(m_masterVolume));
    emit mutedChanged();
    scheduleSave();
}

void Backend::toggleMute() {
    setMuted(!m_muted);
}

void Backend::setWarmth(double warmth) {
    const double clamped = std::clamp(warmth, 0.0, 1.0);
    if (qFuzzyCompare(m_warmth + 1.0, clamped + 1.0))
        return;
    m_warmth = clamped;
    m_mixer.setWarmth(static_cast<float>(m_warmth));
    emit warmthChanged();
    scheduleSave();
}

void Backend::setDuckingEnabled(bool enabled) {
    if (m_duckingEnabled == enabled)
        return;
    m_duckingEnabled = enabled;
    m_duckMonitor.setEnabled(m_duckingEnabled);
    m_mixer.setDuckingFactor(m_duckMonitor.isDucking() ? 0.35f : 1.0f);
    emit duckingChanged();
    scheduleSave();
}

void Backend::setAutoplay(bool enabled) {
    if (m_autoplay == enabled)
        return;
    m_autoplay = enabled;
    emit autoplayChanged();
    scheduleSave();
}

void Backend::setKeepPlayingOnClose(bool enabled) {
    if (m_keepPlayingOnClose == enabled)
        return;
    m_keepPlayingOnClose = enabled;
    emit keepPlayingOnCloseChanged();
    scheduleSave();
}

void Backend::setReduceMotion(bool enabled) {
    if (m_reduceMotion == enabled)
        return;
    m_reduceMotion = enabled;
    emit reduceMotionChanged();
    scheduleSave();
}

void Backend::setMiniMode(bool enabled) {
    if (m_miniMode == enabled)
        return;
    m_miniMode = enabled;
    emit miniModeChanged();
    scheduleSave();
}

void Backend::toggleMiniMode() {
    setMiniMode(!m_miniMode);
}

QVariantMap Backend::oneShotEvents() const {
    QVariantMap map;
    for (auto it = m_oneShotEvents.begin(); it != m_oneShotEvents.end(); ++it)
        map.insert(it.key(), it.value());
    return map;
}

void Backend::setDriftMode(bool enabled) {
    if (m_driftMode == enabled)
        return;
    m_driftMode = enabled;
    if (!m_driftMode) {
        for (const auto &item : m_model.items()) {
            if (item.active && !item.muted)
                m_mixer.setChannelState(item.id, true, static_cast<float>(item.volume), 1000);
        }
    }
    syncLivingSoundTimers();
    emit driftModeChanged();
    scheduleSave();
}

void Backend::setOneShotsEnabled(bool enabled) {
    if (m_oneShotsEnabled == enabled)
        return;
    m_oneShotsEnabled = enabled;
    syncLivingSoundTimers();
    emit oneShotsChanged();
    scheduleSave();
}

void Backend::setOneShotsIntensity(double intensity) {
    const double clamped = std::clamp(intensity, 0.0, 1.0);
    if (qFuzzyCompare(m_oneShotsIntensity, clamped))
        return;
    m_oneShotsIntensity = clamped;
    syncLivingSoundTimers();
    emit oneShotsChanged();
    scheduleSave();
}

void Backend::setOneShotEventEnabled(const QString &eventId, bool enabled) {
    if (!m_oneShotEvents.contains(eventId) || m_oneShotEvents.value(eventId) == enabled)
        return;
    m_oneShotEvents[eventId] = enabled;
    syncLivingSoundTimers();
    emit oneShotsChanged();
    scheduleSave();
}

void Backend::triggerOneShotNow(const QString &eventId) {
    if (!m_oneShotEvents.contains(eventId))
        return;
    const double gain = std::clamp(0.32 + 0.43 * m_oneShotsIntensity, 0.1, 0.85);
    const double pan = (QRandomGenerator::global()->generateDouble() * 1.4) - 0.7;
    m_mixer.triggerOneShot(eventId, static_cast<float>(gain), static_cast<float>(pan));
}

void Backend::surpriseMe() {
    // Curated compatible sound groups so random mixes always sound cohesive.
    static const QList<QStringList> groups = {
        {QStringLiteral("rain"), QStringLiteral("thunderstorm"), QStringLiteral("cafe"), QStringLiteral("brown_noise")},
        {QStringLiteral("rain_window"), QStringLiteral("train"), QStringLiteral("keyboard"), QStringLiteral("cafe")},
        {QStringLiteral("forest"), QStringLiteral("river"), QStringLiteral("wind"), QStringLiteral("crickets")},
        {QStringLiteral("campfire"), QStringLiteral("crickets"), QStringLiteral("wind"), QStringLiteral("river")},
        {QStringLiteral("shore_waves"), QStringLiteral("ocean"), QStringLiteral("wind"), QStringLiteral("pink_noise")},
        {QStringLiteral("rain"), QStringLiteral("wind"), QStringLiteral("white_noise"), QStringLiteral("brown_noise")},
    };

    if (activeCount() > 0 && m_currentPreset.isEmpty())
        recordRecentMix();

    auto *rng = QRandomGenerator::global();
    QStringList pool = groups[rng->bounded(groups.size())];
    std::shuffle(pool.begin(), pool.end(), *rng);
    const int count = 2 + rng->bounded(3); // 2 to 4 sounds

    QHash<QString, double> vols;
    for (int i = 0; i < std::min(count, static_cast<int>(pool.size())); ++i) {
        const double vol = std::round((0.35 + rng->generateDouble() * 0.32) * 100.0) / 100.0;
        vols.insert(pool[i], vol);
    }

    applyMixVolumes(vols, 1000);
    m_currentPreset.clear();
    recordRecentMix();
    emit presetsChanged();
    scheduleSave();
}

QString Backend::exportMixString() const {
    QStringList parts;
    for (const auto &item : m_model.items()) {
        if (item.active && !item.custom) {
            const int pct = std::clamp(qRound(item.volume * 100.0), 1, 100);
            parts << (item.id + ":" + QString::number(pct));
        }
    }
    if (parts.isEmpty())
        return {};
    return QStringLiteral("backdrop://") + parts.join(',');
}

void Backend::copyMixToClipboard() const {
    const QString text = exportMixString();
    if (!text.isEmpty() && QGuiApplication::clipboard())
        QGuiApplication::clipboard()->setText(text);
}

bool Backend::importMixString(const QString &mixString) {
    QString trimmed = mixString.trimmed();
    if (!trimmed.startsWith(QStringLiteral("backdrop://"), Qt::CaseInsensitive))
        return false;
    trimmed.remove(0, 11);
    if (trimmed.isEmpty())
        return false;

    QHash<QString, double> parsed;
    const QStringList tokens = trimmed.split(',', Qt::SkipEmptyParts);
    for (const QString &token : tokens) {
        const QStringList pair = token.split(':');
        if (pair.size() != 2)
            continue;
        const QString id = pair[0].trimmed();
        if (m_model.indexOf(id) < 0)
            continue;
        bool ok = false;
        const double pct = pair[1].trimmed().toDouble(&ok);
        if (!ok || !std::isfinite(pct) || pct <= 0.0)
            continue;
        parsed.insert(id, std::clamp(pct, 0.0, 100.0) / 100.0);
    }

    if (parsed.isEmpty())
        return false;

    if (activeCount() > 0 && m_currentPreset.isEmpty())
        recordRecentMix();

    applyMixVolumes(parsed, 1000);
    m_currentPreset.clear();
    recordRecentMix();
    emit presetsChanged();
    scheduleSave();
    return true;
}

void Backend::syncLivingSoundTimers() {
    if (m_playing && m_driftMode && activeCount() > 0) {
        if (!m_driftTimer.isActive())
            m_driftTimer.start();
    } else {
        m_driftTimer.stop();
    }

    const bool anyEvent = std::any_of(m_oneShotEvents.constBegin(), m_oneShotEvents.constEnd(),
                                      [](bool on) { return on; });
    if (m_playing && m_oneShotsEnabled && anyEvent) {
        if (!m_oneShotTimer.isActive())
            scheduleNextOneShot();
    } else {
        m_oneShotTimer.stop();
    }
}

void Backend::applyDriftStep() {
    if (!m_playing || !m_driftMode)
        return;
    auto *rng = QRandomGenerator::global();
    for (const auto &item : m_model.items()) {
        if (!item.active || item.muted)
            continue;
        const double factor = 0.90 + 0.20 * rng->generateDouble();
        const double target = std::clamp(item.volume * factor, 0.0, 1.0);
        m_mixer.setChannelState(item.id, true, static_cast<float>(target), 4000);
    }
}

void Backend::scheduleNextOneShot() {
    if (!m_playing || !m_oneShotsEnabled)
        return;
    // Higher intensity yields shorter gaps: ~4-10s at 1.0, ~10-22s at 0.5, ~22-38s at 0.0.
    const int minMs = static_cast<int>(22000.0 - 18000.0 * m_oneShotsIntensity);
    const int spanMs = static_cast<int>(16000.0 - 10000.0 * m_oneShotsIntensity);
    const int delay = minMs + QRandomGenerator::global()->bounded(std::max(1000, spanMs));
    m_oneShotTimer.start(delay);
}

void Backend::triggerRandomOneShot() {
    if (!m_playing || !m_oneShotsEnabled)
        return;
    QStringList enabled;
    for (auto it = m_oneShotEvents.constBegin(); it != m_oneShotEvents.constEnd(); ++it) {
        if (it.value())
            enabled << it.key();
    }
    if (enabled.isEmpty())
        return;
    auto *rng = QRandomGenerator::global();
    const QString &chosen = enabled[rng->bounded(enabled.size())];
    const double baseGain = 0.25 + 0.45 * m_oneShotsIntensity;
    const double gain = std::clamp(baseGain * (0.75 + 0.35 * rng->generateDouble()), 0.1, 0.85);
    const double pan = (rng->generateDouble() * 1.5) - 0.75;
    m_mixer.triggerOneShot(chosen, static_cast<float>(gain), static_cast<float>(pan));
}

void Backend::startSleepTimer(int minutes) {
    const int clamped = std::clamp(minutes, 1, 480);
    m_sleepTotalSeconds = clamped * 60;
    m_sleepRemainingSeconds = m_sleepTotalSeconds;
    updateSleepFade();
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
    m_sleepTotalSeconds = 0;
    m_mixer.setSleepFadeFactor(1.0f);
    emit sleepTimerChanged();
}

void Backend::setSleepGentleFadeMinutes(int minutes) {
    const int clamped = std::clamp(minutes, 0, 60);
    if (m_sleepGentleFadeMinutes == clamped)
        return;
    m_sleepGentleFadeMinutes = clamped;
    updateSleepFade();
    emit sleepConfigChanged();
    scheduleSave();
}

void Backend::setSleepMode(bool enabled) {
    if (m_sleepMode == enabled)
        return;
    m_sleepMode = enabled;
    emit sleepModeChanged();
}

void Backend::setWakeEnabled(bool enabled) {
    if (m_wakeEnabled == enabled)
        return;
    m_wakeEnabled = enabled;
    scheduleWakeAlarm();
    emit wakeChanged();
    scheduleSave();
}

void Backend::setWakeTime(int hour, int minute) {
    const int h = std::clamp(hour, 0, 23);
    const int m = std::clamp(minute, 0, 59);
    if (m_wakeHour == h && m_wakeMinute == m)
        return;
    m_wakeHour = h;
    m_wakeMinute = m;
    scheduleWakeAlarm();
    emit wakeChanged();
    scheduleSave();
}

void Backend::updateSleepFade() {
    if (m_sleepGentleFadeMinutes <= 0 || m_sleepRemainingSeconds <= 0 || m_sleepTotalSeconds <= 0) {
        m_mixer.setSleepFadeFactor(1.0f);
        return;
    }
    const int fadeWindow = std::min(m_sleepTotalSeconds, m_sleepGentleFadeMinutes * 60);
    if (m_sleepRemainingSeconds >= fadeWindow) {
        m_mixer.setSleepFadeFactor(1.0f);
        return;
    }
    const double ratio = static_cast<double>(m_sleepRemainingSeconds) / static_cast<double>(std::max(1, fadeWindow));
    m_mixer.setSleepFadeFactor(static_cast<float>(std::clamp(ratio, 0.05, 1.0)));
}

void Backend::scheduleWakeAlarm() {
    m_wakeTimer.stop();
    if (!m_wakeEnabled)
        return;
    const QDateTime now = QDateTime::currentDateTime();
    QDateTime target(now.date(), QTime(m_wakeHour, m_wakeMinute, 0));
    if (target <= now)
        target = target.addDays(1);
    const qint64 delayMs = now.msecsTo(target);
    if (delayMs > 0)
        m_wakeTimer.start(static_cast<int>(std::min<qint64>(delayMs, 86400000LL)));
}

void Backend::triggerWakeAlarm() {
    cancelSleepTimer();
    m_mixer.setSleepFadeFactor(1.0f);
    if (activeCount() == 0 && !m_model.items().empty()) {
        m_model.items()[0].active = true;
        m_model.notifyRow(0, {SoundModel::ActiveRole});
        m_mixer.setChannelState(m_model.items()[0].id, true, static_cast<float>(m_model.items()[0].volume));
        emit activeCountChanged();
        scheduleSave();
    }
    if (!m_playing) {
        m_playing = true;
        m_mixer.setPlaying(true, 5000);
        emit playingChanged();
        syncLivingSoundTimers();
    }
    if (m_wakeEnabled)
        scheduleWakeAlarm();
}

void Backend::startFocusSession() {
    m_focusStage = QStringLiteral("work");
    m_focusCycle = 1;
    m_focusRemainingSeconds = m_focusWorkMinutes * 60;
    if (!m_focusWorkPreset.isEmpty())
        applyPreset(m_focusWorkPreset);
    else if (!m_playing)
        play();
    m_focusTimer.start();
    emit focusChanged();
}

void Backend::stopFocusSession() {
    if (!focusActive())
        return;
    m_focusTimer.stop();
    m_focusStage = QStringLiteral("idle");
    m_focusRemainingSeconds = 0;
    m_focusCycle = 0;
    emit focusChanged();
}

void Backend::skipFocusStage() {
    if (!focusActive())
        return;
    advanceFocusStage();
}

void Backend::advanceFocusStage() {
    if (m_focusStage == QLatin1String("work")) {
        if (m_focusCycle >= m_focusLongBreakInterval) {
            m_focusStage = QStringLiteral("long_break");
            m_focusRemainingSeconds = m_focusLongBreakMinutes * 60;
            m_focusCycle = 0;
        } else {
            m_focusStage = QStringLiteral("break");
            m_focusRemainingSeconds = m_focusBreakMinutes * 60;
        }
        if (!m_focusBreakPreset.isEmpty())
            applyPreset(m_focusBreakPreset);
    } else {
        m_focusStage = QStringLiteral("work");
        m_focusCycle = std::min(m_focusCycle + 1, m_focusLongBreakInterval);
        m_focusRemainingSeconds = m_focusWorkMinutes * 60;
        if (!m_focusWorkPreset.isEmpty())
            applyPreset(m_focusWorkPreset);
    }

    if (m_focusChimeEnabled)
        m_mixer.triggerChime();

    if (m_focusNotifyEnabled) {
        if (m_focusStage == QLatin1String("work")) {
            sendDesktopNotification(tr("Focus session"),
                                    tr("Work session started (%1 min)").arg(m_focusWorkMinutes));
        } else if (m_focusStage == QLatin1String("long_break")) {
            sendDesktopNotification(tr("Long break"),
                                    tr("Take a %1 minute break").arg(m_focusLongBreakMinutes));
        } else {
            sendDesktopNotification(tr("Break"),
                                    tr("Take a %1 minute break").arg(m_focusBreakMinutes));
        }
    }
    emit focusChanged();
}

void Backend::sendDesktopNotification(const QString &title, const QString &body) {
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return;
    QDBusMessage call = QDBusMessage::createMethodCall(
        QStringLiteral("org.freedesktop.Notifications"),
        QStringLiteral("/org/freedesktop/Notifications"),
        QStringLiteral("org.freedesktop.Notifications"),
        QStringLiteral("Notify"));
    call << QStringLiteral("Backdrop")
         << static_cast<uint>(0)
         << QStringLiteral("backdrop")
         << title
         << body
         << QStringList()
         << QVariantMap()
         << 4000;
    bus.asyncCall(call);
}

void Backend::setFocusWorkMinutes(int minutes) {
    const int clamped = std::clamp(minutes, 1, 120);
    if (m_focusWorkMinutes == clamped)
        return;
    m_focusWorkMinutes = clamped;
    emit focusConfigChanged();
    scheduleSave();
}

void Backend::setFocusBreakMinutes(int minutes) {
    const int clamped = std::clamp(minutes, 1, 60);
    if (m_focusBreakMinutes == clamped)
        return;
    m_focusBreakMinutes = clamped;
    emit focusConfigChanged();
    scheduleSave();
}

void Backend::setFocusLongBreakMinutes(int minutes) {
    const int clamped = std::clamp(minutes, 1, 60);
    if (m_focusLongBreakMinutes == clamped)
        return;
    m_focusLongBreakMinutes = clamped;
    emit focusConfigChanged();
    scheduleSave();
}

void Backend::setFocusLongBreakInterval(int interval) {
    const int clamped = std::clamp(interval, 2, 8);
    if (m_focusLongBreakInterval == clamped)
        return;
    m_focusLongBreakInterval = clamped;
    emit focusConfigChanged();
    scheduleSave();
}

void Backend::setFocusWorkPreset(const QString &name) {
    if (m_focusWorkPreset == name)
        return;
    m_focusWorkPreset = name;
    emit focusConfigChanged();
    scheduleSave();
}

void Backend::setFocusBreakPreset(const QString &name) {
    if (m_focusBreakPreset == name)
        return;
    m_focusBreakPreset = name;
    emit focusConfigChanged();
    scheduleSave();
}

void Backend::setFocusChimeEnabled(bool enabled) {
    if (m_focusChimeEnabled == enabled)
        return;
    m_focusChimeEnabled = enabled;
    emit focusConfigChanged();
    scheduleSave();
}

void Backend::setFocusNotifyEnabled(bool enabled) {
    if (m_focusNotifyEnabled == enabled)
        return;
    m_focusNotifyEnabled = enabled;
    emit focusConfigChanged();
    scheduleSave();
}

void Backend::setWindowSize(int width, int height) {
    if (m_miniMode || width < 360 || height < 380)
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
    emit activeLayersChanged();
    emit presetsChanged();
    emit recentMixesChanged();
}

QByteArray Backend::statusJson() const {
    QJsonArray active;
    for (const auto &item : m_model.items()) {
        if (item.active) {
            active.append(QJsonObject{
                {"id", item.id},
                {"name", item.custom ? item.customName : SoundModel::translatedName(item.id)},
                {"volume", item.volume},
                {"pan", item.pan},
                {"distance", item.distance},
            });
        }
    }
    const QJsonObject root{
        {"playing", m_playing},
        {"masterVolume", m_masterVolume},
        {"muted", m_muted},
        {"warmth", m_warmth},
        {"duckingEnabled", m_duckingEnabled},
        {"duckingActive", m_duckMonitor.isDucking()},
        {"autoplay", m_autoplay},
        {"keepPlayingOnClose", m_keepPlayingOnClose},
        {"reduceMotion", m_reduceMotion},
        {"miniMode", m_miniMode},
        {"driftMode", m_driftMode},
        {"oneShotsEnabled", m_oneShotsEnabled},
        {"oneShotsIntensity", m_oneShotsIntensity},
        {"sleepRemainingSeconds", m_sleepRemainingSeconds},
        {"sleepGentleFadeMinutes", m_sleepGentleFadeMinutes},
        {"sleepMode", m_sleepMode},
        {"wakeEnabled", m_wakeEnabled},
        {"wakeHour", m_wakeHour},
        {"wakeMinute", m_wakeMinute},
        {"focusActive", focusActive()},
        {"focusStage", m_focusStage},
        {"focusRemainingSeconds", m_focusRemainingSeconds},
        {"focusCycle", m_focusCycle},
        {"focusLongBreakInterval", m_focusLongBreakInterval},
        {"activeCount", activeCount()},
        {"currentPreset", m_currentPreset},
        {"windowRulesEnabled", m_windowRulesEnabled},
        {"pauseOnLock", m_pauseOnLock},
        {"activeSounds", active},
    };
    return QJsonDocument(root).toJson(QJsonDocument::Compact);
}

QString Backend::defaultStatePath() {
    const QString xdg = qEnvironmentVariable("XDG_CONFIG_HOME");
    const QString base = xdg.isEmpty() ? QDir::homePath() + "/.config" : xdg;
    return base + "/backdrop/state.json";
}

QString Backend::defaultCustomSoundsDir() {
    const QString xdg = qEnvironmentVariable("XDG_DATA_HOME");
    const QString base = xdg.isEmpty() ? QDir::homePath() + "/.local/share" : xdg;
    return base + "/backdrop/custom";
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
    if (root.contains("muted") && root["muted"].isBool())
        m_muted = root["muted"].toBool();
    if (root.contains("warmth") && root["warmth"].isDouble())
        m_warmth = std::clamp(root["warmth"].toDouble(), 0.0, 1.0);
    if (root.contains("duckingEnabled") && root["duckingEnabled"].isBool())
        m_duckingEnabled = root["duckingEnabled"].toBool();
    if (root.contains("autoplay") && root["autoplay"].isBool())
        m_autoplay = root["autoplay"].toBool();
    if (root.contains("keepPlayingOnClose") && root["keepPlayingOnClose"].isBool())
        m_keepPlayingOnClose = root["keepPlayingOnClose"].toBool();
    if (root.contains("reduceMotion") && root["reduceMotion"].isBool())
        m_reduceMotion = root["reduceMotion"].toBool();
    if (root.contains("miniMode") && root["miniMode"].isBool())
        m_miniMode = root["miniMode"].toBool();
    if (root.contains("driftMode") && root["driftMode"].isBool())
        m_driftMode = root["driftMode"].toBool();
    if (root.contains("oneShotsEnabled") && root["oneShotsEnabled"].isBool())
        m_oneShotsEnabled = root["oneShotsEnabled"].toBool();
    if (root.contains("oneShotsIntensity") && root["oneShotsIntensity"].isDouble())
        m_oneShotsIntensity = std::clamp(root["oneShotsIntensity"].toDouble(), 0.0, 1.0);
    if (root.contains("oneShotEvents") && root["oneShotEvents"].isObject()) {
        const QJsonObject evObj = root["oneShotEvents"].toObject();
        for (auto it = m_oneShotEvents.begin(); it != m_oneShotEvents.end(); ++it) {
            if (evObj.contains(it.key()) && evObj[it.key()].isBool())
                it.value() = evObj[it.key()].toBool();
        }
    }
    if (root.contains("sleepGentleFadeMinutes") && root["sleepGentleFadeMinutes"].isDouble())
        m_sleepGentleFadeMinutes = std::clamp(root["sleepGentleFadeMinutes"].toInt(), 0, 60);
    if (root.contains("wakeEnabled") && root["wakeEnabled"].isBool())
        m_wakeEnabled = root["wakeEnabled"].toBool();
    if (root.contains("wakeHour") && root["wakeHour"].isDouble())
        m_wakeHour = std::clamp(root["wakeHour"].toInt(), 0, 23);
    if (root.contains("wakeMinute") && root["wakeMinute"].isDouble())
        m_wakeMinute = std::clamp(root["wakeMinute"].toInt(), 0, 59);
    if (root.contains("focusWorkMinutes") && root["focusWorkMinutes"].isDouble())
        m_focusWorkMinutes = std::clamp(root["focusWorkMinutes"].toInt(), 1, 120);
    if (root.contains("focusBreakMinutes") && root["focusBreakMinutes"].isDouble())
        m_focusBreakMinutes = std::clamp(root["focusBreakMinutes"].toInt(), 1, 60);
    if (root.contains("focusLongBreakMinutes") && root["focusLongBreakMinutes"].isDouble())
        m_focusLongBreakMinutes = std::clamp(root["focusLongBreakMinutes"].toInt(), 1, 60);
    if (root.contains("focusLongBreakInterval") && root["focusLongBreakInterval"].isDouble())
        m_focusLongBreakInterval = std::clamp(root["focusLongBreakInterval"].toInt(), 2, 8);
    if (root.contains("focusWorkPreset") && root["focusWorkPreset"].isString())
        m_focusWorkPreset = root["focusWorkPreset"].toString();
    if (root.contains("focusBreakPreset") && root["focusBreakPreset"].isString())
        m_focusBreakPreset = root["focusBreakPreset"].toString();
    if (root.contains("focusChimeEnabled") && root["focusChimeEnabled"].isBool())
        m_focusChimeEnabled = root["focusChimeEnabled"].toBool();
    if (root.contains("focusNotifyEnabled") && root["focusNotifyEnabled"].isBool())
        m_focusNotifyEnabled = root["focusNotifyEnabled"].toBool();
    if (root.contains("windowWidth") && root["windowWidth"].isDouble())
        m_windowWidth = std::clamp(root["windowWidth"].toInt(), 360, 2000);
    if (root.contains("windowHeight") && root["windowHeight"].isDouble())
        m_windowHeight = std::clamp(root["windowHeight"].toInt(), 420, 2000);

    if (root.contains("customSounds") && root["customSounds"].isArray()) {
        for (const QJsonValue &val : root["customSounds"].toArray()) {
            if (!val.isObject())
                continue;
            const QJsonObject cObj = val.toObject();
            const QString id = cObj["id"].toString();
            const QString name = cObj["name"].toString();
            const QString path = cObj["path"].toString();
            if (id.isEmpty() || name.isEmpty() || path.isEmpty() || !QFile::exists(path))
                continue;
            SoundItem item;
            item.id = id;
            item.group = QStringLiteral("custom");
            item.custom = true;
            item.customName = name;
            item.customPath = path;
            item.active = cObj["active"].toBool(false);
            item.volume = std::clamp(cObj["volume"].toDouble(0.65), 0.0, 1.0);
            item.pan = std::clamp(cObj["pan"].toDouble(0.0), -1.0, 1.0);
            item.distance = std::clamp(cObj["distance"].toDouble(0.0), 0.0, 1.0);
            m_mixer.registerChannel(item.id, item.customPath, AudioMixer::NoiseKind::None);
            m_model.appendItem(std::move(item));
        }
    }

    if (root.contains("sounds") && root["sounds"].isObject()) {
        const QJsonObject soundsObj = root["sounds"].toObject();
        for (size_t i = 0; i < m_model.items().size(); ++i) {
            auto &item = m_model.items()[i];
            if (!soundsObj.contains(item.id) || !soundsObj[item.id].isObject())
                continue;
            const QJsonObject obj = soundsObj[item.id].toObject();
            if (obj.contains("active") && obj["active"].isBool())
                item.active = obj["active"].toBool();
            if (obj.contains("muted") && obj["muted"].isBool())
                item.muted = obj["muted"].toBool();
            if (obj.contains("volume") && obj["volume"].isDouble())
                item.volume = std::clamp(obj["volume"].toDouble(), 0.0, 1.0);
            if (obj.contains("pan") && obj["pan"].isDouble())
                item.pan = std::clamp(obj["pan"].toDouble(), -1.0, 1.0);
            if (obj.contains("distance") && obj["distance"].isDouble())
                item.distance = std::clamp(obj["distance"].toDouble(), 0.0, 1.0);
        }
    }

    if (root.contains("presets") && root["presets"].isArray()) {
        m_presets.clear();
        for (const QJsonValue &val : root["presets"].toArray()) {
            if (!val.isObject())
                continue;
            const QJsonObject pObj = val.toObject();
            const QString pName = pObj["name"].toString().trimmed();
            const QJsonObject pVols = pObj["volumes"].toObject();
            if (pName.isEmpty() || pVols.isEmpty())
                continue;
            SoundPreset preset;
            preset.name = pName;
            preset.favorite = pObj["favorite"].toBool(false);
            for (auto it = pVols.begin(); it != pVols.end(); ++it) {
                if (it.value().isDouble())
                    preset.volumes.insert(it.key(), std::clamp(it.value().toDouble(), 0.0, 1.0));
            }
            if (!preset.volumes.isEmpty())
                m_presets.push_back(std::move(preset));
        }
        sortPresets();
    }
    if (root.contains("recentMixes") && root["recentMixes"].isArray()) {
        m_recentMixes.clear();
        for (const QJsonValue &val : root["recentMixes"].toArray()) {
            if (!val.isObject())
                continue;
            const QJsonObject rObj = val.toObject();
            const QString rLabel = rObj["label"].toString().trimmed();
            const QJsonObject rVols = rObj["volumes"].toObject();
            if (rLabel.isEmpty() || rVols.isEmpty())
                continue;
            RecentMix mix;
            mix.label = rLabel;
            for (auto it = rVols.begin(); it != rVols.end(); ++it) {
                if (it.value().isDouble())
                    mix.volumes.insert(it.key(), std::clamp(it.value().toDouble(), 0.0, 1.0));
            }
            if (!mix.volumes.isEmpty())
                m_recentMixes.push_back(std::move(mix));
            if (m_recentMixes.size() >= 5)
                break;
        }
    }
    if (root.contains("currentPreset") && root["currentPreset"].isString())
        m_currentPreset = root["currentPreset"].toString();
    if (root.contains("windowRulesEnabled") && root["windowRulesEnabled"].isBool())
        m_windowRulesEnabled = root["windowRulesEnabled"].toBool();
    if (root.contains("windowRules") && root["windowRules"].isArray()) {
        m_windowRules.clear();
        for (const QJsonValue &val : root["windowRules"].toArray()) {
            if (!val.isObject())
                continue;
            const QJsonObject rObj = val.toObject();
            const QString cls = rObj["windowClass"].toString().trimmed();
            const QString preset = rObj["presetName"].toString().trimmed();
            if (!cls.isEmpty() && !preset.isEmpty())
                m_windowRules.push_back(WindowRule{cls, preset});
        }
    }
    if (root.contains("pauseOnLock") && root["pauseOnLock"].isBool())
        m_pauseOnLock = root["pauseOnLock"].toBool();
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
            {"muted", item.muted},
            {"volume", item.volume},
            {"pan", item.pan},
            {"distance", item.distance},
        };
    }

    QJsonArray presetsArr;
    for (const auto &preset : m_presets) {
        QJsonObject vols;
        for (auto it = preset.volumes.begin(); it != preset.volumes.end(); ++it)
            vols[it.key()] = it.value();
        presetsArr.append(QJsonObject{
            {"name", preset.name},
            {"favorite", preset.favorite},
            {"volumes", vols},
        });
    }

    QJsonArray recentArr;
    for (const auto &mix : m_recentMixes) {
        QJsonObject vols;
        for (auto it = mix.volumes.begin(); it != mix.volumes.end(); ++it)
            vols[it.key()] = it.value();
        recentArr.append(QJsonObject{
            {"label", mix.label},
            {"volumes", vols},
        });
    }

    QJsonArray customArr;
    for (const auto &item : m_model.items()) {
        if (!item.custom)
            continue;
        customArr.append(QJsonObject{
            {"id", item.id},
            {"name", item.customName},
            {"path", item.customPath},
            {"active", item.active},
            {"volume", item.volume},
            {"pan", item.pan},
            {"distance", item.distance},
        });
    }

    QJsonObject oneShotEventsObj;
    for (auto it = m_oneShotEvents.constBegin(); it != m_oneShotEvents.constEnd(); ++it)
        oneShotEventsObj[it.key()] = it.value();

    QJsonArray windowRulesArr;
    for (const auto &rule : m_windowRules) {
        windowRulesArr.append(QJsonObject{
            {"windowClass", rule.windowClass},
            {"presetName", rule.presetName},
        });
    }

    const QJsonObject root{
        {"version", 1},
        {"masterVolume", m_masterVolume},
        {"muted", m_muted},
        {"warmth", m_warmth},
        {"duckingEnabled", m_duckingEnabled},
        {"pauseOnLock", m_pauseOnLock},
        {"windowRulesEnabled", m_windowRulesEnabled},
        {"windowRules", windowRulesArr},
        {"autoplay", m_autoplay},
        {"keepPlayingOnClose", m_keepPlayingOnClose},
        {"reduceMotion", m_reduceMotion},
        {"miniMode", m_miniMode},
        {"driftMode", m_driftMode},
        {"oneShotsEnabled", m_oneShotsEnabled},
        {"oneShotsIntensity", m_oneShotsIntensity},
        {"oneShotEvents", oneShotEventsObj},
        {"sleepGentleFadeMinutes", m_sleepGentleFadeMinutes},
        {"wakeEnabled", m_wakeEnabled},
        {"wakeHour", m_wakeHour},
        {"wakeMinute", m_wakeMinute},
        {"focusWorkMinutes", m_focusWorkMinutes},
        {"focusBreakMinutes", m_focusBreakMinutes},
        {"focusLongBreakMinutes", m_focusLongBreakMinutes},
        {"focusLongBreakInterval", m_focusLongBreakInterval},
        {"focusWorkPreset", m_focusWorkPreset},
        {"focusBreakPreset", m_focusBreakPreset},
        {"focusChimeEnabled", m_focusChimeEnabled},
        {"focusNotifyEnabled", m_focusNotifyEnabled},
        {"windowWidth", m_windowWidth},
        {"windowHeight", m_windowHeight},
        {"currentPreset", m_currentPreset},
        {"presets", presetsArr},
        {"recentMixes", recentArr},
        {"customSounds", customArr},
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
    m_mixer.setMasterVolume(m_muted ? 0.0f : static_cast<float>(m_masterVolume));
    m_mixer.setWarmth(static_cast<float>(m_warmth));
    for (const auto &item : m_model.items()) {
        m_mixer.setChannelState(item.id, item.active && !item.muted, static_cast<float>(item.volume));
        m_mixer.setChannelTone(item.id, static_cast<float>(item.pan), static_cast<float>(item.distance));
    }
}
