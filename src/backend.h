#pragma once

#include <QAbstractListModel>
#include <QObject>
#include <QSet>
#include <QSortFilterProxyModel>
#include <QString>
#include <QTimer>
#include <vector>

#include "mixer.h"
#include "mpris.h"
#include "portalfilepicker.h"
#include "sessionlock.h"

struct SoundItem {
    QString id;
    QString fileName;
    QString group; // "nature", "noise", or "custom"
    AudioMixer::NoiseKind noise = AudioMixer::NoiseKind::None;
    bool active = false;
    bool loading = false;
    double volume = 0.6;
    double pan = 0.0;
    double distance = 0.0;
    QString error;
    bool custom = false;
    bool muted = false;
    QString customName;
    QString customPath;
};

class SoundModel : public QAbstractListModel {
    Q_OBJECT

public:
    enum Roles {
        IdRole = Qt::UserRole + 1,
        NameRole,
        GroupRole,
        GroupLabelRole,
        CategoryRole,
        CategoryLabelRole,
        ActiveRole,
        VolumeRole,
        ErrorRole,
        CustomRole,
        MutedRole,
        IconKeyRole,
        LoadingRole,
        PanRole,
        DistanceRole,
    };

    explicit SoundModel(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override;
    QHash<int, QByteArray> roleNames() const override;

    std::vector<SoundItem> &items() { return m_items; }
    const std::vector<SoundItem> &items() const { return m_items; }
    int indexOf(const QString &id) const;
    void appendItem(SoundItem item);
    void removeRow(int row);
    void notifyRow(int row, const QList<int> &roles = {});
    void notifyAllNames();

    static QString translatedName(const QString &id);
    static QString translatedGroup(const QString &group);
    static QString categoryForId(const QString &id, bool custom);
    static QString translatedCategory(const QString &category);

private:
    std::vector<SoundItem> m_items;
};

class SoundFilterModel : public QSortFilterProxyModel {
    Q_OBJECT

public:
    explicit SoundFilterModel(QObject *parent = nullptr);
    void setActiveOnly(bool enabled);
    bool activeOnly() const { return m_activeOnly; }

protected:
    bool filterAcceptsRow(int sourceRow, const QModelIndex &sourceParent) const override;

private:
    bool m_activeOnly = false;
};

struct SoundPreset {
    QString name;
    QHash<QString, double> volumes; // active soundId -> volume
    bool favorite = false;
};

struct RecentMix {
    QString label;
    QHash<QString, double> volumes;
};

struct WindowRule {
    QString windowClass;
    QString presetName;
};

class Backend : public QObject {
    Q_OBJECT
    friend class BackdropTests;
    Q_PROPERTY(QAbstractItemModel *sounds READ sounds CONSTANT)
    Q_PROPERTY(QAbstractItemModel *activeLayerModel READ activeLayerModel CONSTANT)
    Q_PROPERTY(QVariantList soundCatalog READ soundCatalog NOTIFY soundCatalogChanged)
    Q_PROPERTY(QVariantList activeLayers READ activeLayers NOTIFY activeLayersChanged)
    Q_PROPERTY(bool playing READ playing NOTIFY playingChanged)
    Q_PROPERTY(double masterVolume READ masterVolume NOTIFY masterVolumeChanged)
    Q_PROPERTY(bool muted READ muted NOTIFY mutedChanged)
    Q_PROPERTY(bool autoplay READ autoplay NOTIFY autoplayChanged)
    Q_PROPERTY(bool keepPlayingOnClose READ keepPlayingOnClose NOTIFY keepPlayingOnCloseChanged)
    Q_PROPERTY(bool activeOnly READ activeOnly NOTIFY activeOnlyChanged)
    Q_PROPERTY(QString soloedSoundId READ soloedSoundId NOTIFY soloChanged)
    Q_PROPERTY(int activeCount READ activeCount NOTIFY activeCountChanged)
    Q_PROPERTY(int sleepRemainingSeconds READ sleepRemainingSeconds NOTIFY sleepTimerChanged)
    Q_PROPERTY(bool sleepTimerActive READ sleepTimerActive NOTIFY sleepTimerChanged)
    Q_PROPERTY(QString statusError READ statusError NOTIFY statusErrorChanged)
    Q_PROPERTY(int windowWidth READ windowWidth NOTIFY windowSizeChanged)
    Q_PROPERTY(int windowHeight READ windowHeight NOTIFY windowSizeChanged)
    Q_PROPERTY(QString activeSummary READ activeSummary NOTIFY activeCountChanged)
    Q_PROPERTY(QVariantList presets READ presets NOTIFY presetsChanged)
    Q_PROPERTY(QString currentPreset READ currentPreset NOTIFY presetsChanged)
    Q_PROPERTY(QVariantList recentMixes READ recentMixes NOTIFY recentMixesChanged)
    Q_PROPERTY(bool reduceMotion READ reduceMotion NOTIFY reduceMotionChanged)
    Q_PROPERTY(bool effectiveReduceMotion READ effectiveReduceMotion NOTIFY reduceMotionChanged)
    Q_PROPERTY(bool miniMode READ miniMode NOTIFY miniModeChanged)
    Q_PROPERTY(bool driftMode READ driftMode NOTIFY driftModeChanged)
    Q_PROPERTY(bool oneShotsEnabled READ oneShotsEnabled NOTIFY oneShotsChanged)
    Q_PROPERTY(double oneShotsIntensity READ oneShotsIntensity NOTIFY oneShotsChanged)
    Q_PROPERTY(QVariantMap oneShotEvents READ oneShotEvents NOTIFY oneShotsChanged)
    Q_PROPERTY(double warmth READ warmth NOTIFY warmthChanged)
    Q_PROPERTY(bool duckingEnabled READ duckingEnabled NOTIFY duckingChanged)
    Q_PROPERTY(bool duckingActive READ duckingActive NOTIFY duckingChanged)
    Q_PROPERTY(bool focusActive READ focusActive NOTIFY focusChanged)
    Q_PROPERTY(QString focusStage READ focusStage NOTIFY focusChanged)
    Q_PROPERTY(int focusRemainingSeconds READ focusRemainingSeconds NOTIFY focusChanged)
    Q_PROPERTY(int focusCycle READ focusCycle NOTIFY focusChanged)
    Q_PROPERTY(int focusWorkMinutes READ focusWorkMinutes NOTIFY focusConfigChanged)
    Q_PROPERTY(int focusBreakMinutes READ focusBreakMinutes NOTIFY focusConfigChanged)
    Q_PROPERTY(int focusLongBreakMinutes READ focusLongBreakMinutes NOTIFY focusConfigChanged)
    Q_PROPERTY(int focusLongBreakInterval READ focusLongBreakInterval NOTIFY focusConfigChanged)
    Q_PROPERTY(QString focusWorkPreset READ focusWorkPreset NOTIFY focusConfigChanged)
    Q_PROPERTY(QString focusBreakPreset READ focusBreakPreset NOTIFY focusConfigChanged)
    Q_PROPERTY(bool focusChimeEnabled READ focusChimeEnabled NOTIFY focusConfigChanged)
    Q_PROPERTY(bool focusNotifyEnabled READ focusNotifyEnabled NOTIFY focusConfigChanged)
    Q_PROPERTY(int sleepGentleFadeMinutes READ sleepGentleFadeMinutes NOTIFY sleepConfigChanged)
    Q_PROPERTY(bool sleepMode READ sleepMode NOTIFY sleepModeChanged)
    Q_PROPERTY(bool wakeEnabled READ wakeEnabled NOTIFY wakeChanged)
    Q_PROPERTY(int wakeHour READ wakeHour NOTIFY wakeChanged)
    Q_PROPERTY(int wakeMinute READ wakeMinute NOTIFY wakeChanged)
    Q_PROPERTY(bool windowRulesEnabled READ windowRulesEnabled NOTIFY windowRulesChanged)
    Q_PROPERTY(QVariantList windowRules READ windowRules NOTIFY windowRulesChanged)
    Q_PROPERTY(bool pauseOnLock READ pauseOnLock NOTIFY pauseOnLockChanged)

public:
    explicit Backend(const QString &stateFile = {}, const QString &soundsDir = {},
                     bool enableAudioOutput = true, QObject *parent = nullptr);
    ~Backend() override;

    QAbstractItemModel *sounds() { return &m_filterModel; }
    QAbstractItemModel *activeLayerModel() { return &m_activeLayerModel; }
    QVariantList soundCatalog() const;
    QVariantList activeLayers() const;
    bool playing() const { return m_playing; }
    double masterVolume() const { return m_masterVolume; }
    bool muted() const { return m_muted; }
    bool autoplay() const { return m_autoplay; }
    bool keepPlayingOnClose() const { return m_keepPlayingOnClose; }
    bool activeOnly() const { return m_filterModel.activeOnly(); }
    QString soloedSoundId() const { return m_soloedSoundId; }
    int activeCount() const;
    int sleepRemainingSeconds() const { return m_sleepRemainingSeconds; }
    bool sleepTimerActive() const { return m_sleepRemainingSeconds > 0; }
    QString statusError() const { return m_statusError; }
    int windowWidth() const { return m_windowWidth; }
    int windowHeight() const { return m_windowHeight; }
    QString activeSummary() const;
    QVariantList presets() const;
    QString currentPreset() const { return m_currentPreset; }
    QVariantList recentMixes() const;
    bool reduceMotion() const { return m_reduceMotion; }
    bool effectiveReduceMotion() const;
    bool miniMode() const { return m_miniMode; }
    bool driftMode() const { return m_driftMode; }
    bool oneShotsEnabled() const { return m_oneShotsEnabled; }
    double oneShotsIntensity() const { return m_oneShotsIntensity; }
    QVariantMap oneShotEvents() const;
    double warmth() const { return m_warmth; }
    bool duckingEnabled() const { return m_duckingEnabled; }
    bool duckingActive() const { return m_duckMonitor.isDucking(); }
    bool focusActive() const { return m_focusStage != QLatin1String("idle"); }
    QString focusStage() const { return m_focusStage; }
    int focusRemainingSeconds() const { return m_focusRemainingSeconds; }
    int focusCycle() const { return m_focusCycle; }
    int focusWorkMinutes() const { return m_focusWorkMinutes; }
    int focusBreakMinutes() const { return m_focusBreakMinutes; }
    int focusLongBreakMinutes() const { return m_focusLongBreakMinutes; }
    int focusLongBreakInterval() const { return m_focusLongBreakInterval; }
    QString focusWorkPreset() const { return m_focusWorkPreset; }
    QString focusBreakPreset() const { return m_focusBreakPreset; }
    bool focusChimeEnabled() const { return m_focusChimeEnabled; }
    bool focusNotifyEnabled() const { return m_focusNotifyEnabled; }
    int sleepGentleFadeMinutes() const { return m_sleepGentleFadeMinutes; }
    bool sleepMode() const { return m_sleepMode; }
    bool wakeEnabled() const { return m_wakeEnabled; }
    int wakeHour() const { return m_wakeHour; }
    int wakeMinute() const { return m_wakeMinute; }
    bool windowRulesEnabled() const { return m_windowRulesEnabled; }
    QVariantList windowRules() const;
    bool pauseOnLock() const { return m_pauseOnLock; }
    AudioMixer *mixer() { return &m_mixer; }
    MprisDuckMonitor *duckMonitor() { return &m_duckMonitor; }
    SessionLockMonitor *lockMonitor() { return &m_lockMonitor; }

    Q_INVOKABLE void togglePlayback();
    Q_INVOKABLE void play();
    Q_INVOKABLE void pause();
    Q_INVOKABLE void stopAll();
    Q_INVOKABLE void toggleSound(const QString &id);
    Q_INVOKABLE void toggleActiveLayer(int oneBasedIndex);
    Q_INVOKABLE void toggleSoundMute(const QString &id);
    Q_INVOKABLE void setSoundMuted(const QString &id, bool muted);
    Q_INVOKABLE void soloSound(const QString &id);
    Q_INVOKABLE void setSoundVolume(const QString &id, double volume);
    Q_INVOKABLE void setSoundPan(const QString &id, double pan);
    Q_INVOKABLE void setSoundDistance(const QString &id, double distance);
    Q_INVOKABLE void setMasterVolume(double volume);
    Q_INVOKABLE void setMuted(bool muted);
    Q_INVOKABLE void toggleMute();
    Q_INVOKABLE void setWarmth(double warmth);
    Q_INVOKABLE void setDuckingEnabled(bool enabled);
    Q_INVOKABLE void setAutoplay(bool enabled);
    Q_INVOKABLE void setKeepPlayingOnClose(bool enabled);
    Q_INVOKABLE void setActiveOnly(bool enabled);
    Q_INVOKABLE void setReduceMotion(bool enabled);
    Q_INVOKABLE void setMiniMode(bool enabled);
    Q_INVOKABLE void toggleMiniMode();
    Q_INVOKABLE void setDriftMode(bool enabled);
    Q_INVOKABLE void setOneShotsEnabled(bool enabled);
    Q_INVOKABLE void setOneShotsIntensity(double intensity);
    Q_INVOKABLE void setOneShotEventEnabled(const QString &eventId, bool enabled);
    Q_INVOKABLE void triggerOneShotNow(const QString &eventId);
    Q_INVOKABLE void surpriseMe();
    Q_INVOKABLE QString exportMixString() const;
    Q_INVOKABLE void copyMixToClipboard() const;
    Q_INVOKABLE bool importMixString(const QString &mixString);
    Q_INVOKABLE void startSleepTimer(int minutes);
    Q_INVOKABLE void cancelSleepTimer();
    Q_INVOKABLE void setSleepGentleFadeMinutes(int minutes);
    Q_INVOKABLE void setSleepMode(bool enabled);
    Q_INVOKABLE void setWakeEnabled(bool enabled);
    Q_INVOKABLE void setWakeTime(int hour, int minute);
    Q_INVOKABLE void startFocusSession();
    Q_INVOKABLE void stopFocusSession();
    Q_INVOKABLE void skipFocusStage();
    Q_INVOKABLE void setFocusWorkMinutes(int minutes);
    Q_INVOKABLE void setFocusBreakMinutes(int minutes);
    Q_INVOKABLE void setFocusLongBreakMinutes(int minutes);
    Q_INVOKABLE void setFocusLongBreakInterval(int interval);
    Q_INVOKABLE void setFocusWorkPreset(const QString &name);
    Q_INVOKABLE void setFocusBreakPreset(const QString &name);
    Q_INVOKABLE void setFocusChimeEnabled(bool enabled);
    Q_INVOKABLE void setFocusNotifyEnabled(bool enabled);
    Q_INVOKABLE void setWindowSize(int width, int height);
    Q_INVOKABLE bool applyPreset(const QString &name);
    Q_INVOKABLE bool applyPresetByIndex(int index);
    Q_INVOKABLE bool applyNextPreset();
    Q_INVOKABLE bool applyPreviousPreset();
    Q_INVOKABLE bool savePreset(const QString &name);
    Q_INVOKABLE void deletePreset(const QString &name);
    Q_INVOKABLE void togglePresetFavorite(const QString &name);
    Q_INVOKABLE void setWindowRulesEnabled(bool enabled);
    Q_INVOKABLE bool addWindowRule(const QString &windowClass, const QString &presetName);
    Q_INVOKABLE void removeWindowRule(const QString &windowClass);
    Q_INVOKABLE void handleActiveWindowClass(const QString &windowClass);
    Q_INVOKABLE void setPauseOnLock(bool enabled);
    Q_INVOKABLE bool applyRecentMix(int index);
    Q_INVOKABLE void clearRecentMixes();
    Q_INVOKABLE void pickCustomSound();
    Q_INVOKABLE bool addCustomSound(const QString &sourcePath);
    Q_INVOKABLE void removeCustomSound(const QString &id);
    Q_INVOKABLE void retranslate();

    QByteArray statusJson() const;
    void saveStateNow();

    static QString defaultStatePath();
    static QString defaultCustomSoundsDir();
    static QString resolveSoundsDirectory(const QString &overrideDir = {});

signals:
    void soundCatalogChanged();
    void activeLayersChanged();
    void playingChanged();
    void masterVolumeChanged();
    void mutedChanged();
    void autoplayChanged();
    void keepPlayingOnCloseChanged();
    void activeOnlyChanged();
    void soloChanged();
    void activeCountChanged();
    void sleepTimerChanged();
    void statusErrorChanged();
    void windowSizeChanged();
    void presetsChanged();
    void recentMixesChanged();
    void reduceMotionChanged();
    void miniModeChanged();
    void driftModeChanged();
    void oneShotsChanged();
    void warmthChanged();
    void duckingChanged();
    void focusChanged();
    void focusConfigChanged();
    void sleepConfigChanged();
    void sleepModeChanged();
    void wakeChanged();
    void windowRulesChanged();
    void pauseOnLockChanged();

private:
    void loadState();
    void seedDefaultPresets();
    void sortPresets();
    void applyMixVolumes(const QHash<QString, double> &volumes, int fadeMs);
    void recordRecentMix(const QString &labelOverride = {});
    void syncLivingSoundTimers();
    void applyDriftStep();
    void scheduleNextOneShot();
    void triggerRandomOneShot();
    void updateSleepFade();
    void scheduleWakeAlarm();
    void triggerWakeAlarm();
    void advanceFocusStage();
    void sendDesktopNotification(const QString &title, const QString &body);
    void scheduleSave();
    void syncMixerAll();
    void pauseWithFade(int fadeMs);

    SoundModel m_model;
    SoundFilterModel m_filterModel;
    SoundFilterModel m_activeLayerModel;
    AudioMixer m_mixer;
    MprisDuckMonitor m_duckMonitor;
    SessionLockMonitor m_lockMonitor;
    PortalFilePicker m_picker;
    QString m_stateFile;
    QString m_soundsDir;
    QString m_customSoundsDir;
    bool m_playing = false;
    double m_masterVolume = 0.8;
    bool m_muted = false;
    double m_warmth = 0.0;
    bool m_duckingEnabled = false;
    bool m_autoplay = false;
    bool m_keepPlayingOnClose = false;
    bool m_reduceMotion = false;
    bool m_miniMode = false;
    bool m_driftMode = false;
    bool m_oneShotsEnabled = false;
    double m_oneShotsIntensity = 0.5;
    QHash<QString, bool> m_oneShotEvents;
    QString m_soloedSoundId;
    QSet<QString> m_preSoloActive;
    int m_sleepRemainingSeconds = 0;
    int m_sleepTotalSeconds = 0;
    int m_sleepGentleFadeMinutes = 0;
    bool m_sleepMode = false;
    bool m_wakeEnabled = false;
    int m_wakeHour = 7;
    int m_wakeMinute = 0;
    QString m_focusStage = QStringLiteral("idle");
    int m_focusRemainingSeconds = 0;
    int m_focusCycle = 0;
    int m_focusWorkMinutes = 25;
    int m_focusBreakMinutes = 5;
    int m_focusLongBreakMinutes = 15;
    int m_focusLongBreakInterval = 4;
    QString m_focusWorkPreset = QStringLiteral("Deep Focus");
    QString m_focusBreakPreset = QStringLiteral("Sleep");
    bool m_focusChimeEnabled = true;
    bool m_focusNotifyEnabled = true;
    QString m_statusError;
    int m_windowWidth = 1120;
    int m_windowHeight = 810;
    std::vector<SoundPreset> m_presets;
    std::vector<RecentMix> m_recentMixes;
    std::vector<WindowRule> m_windowRules;
    bool m_windowRulesEnabled = false;
    bool m_pauseOnLock = false;
    bool m_pausedByLock = false;
    QString m_currentPreset;

    QTimer m_saveTimer;
    QTimer m_sleepTimer;
    QTimer m_driftTimer;
    QTimer m_oneShotTimer;
    QTimer m_focusTimer;
    QTimer m_wakeTimer;
};
