#pragma once

#include <QDBusAbstractAdaptor>
#include <QDBusContext>
#include <QObject>
#include <QSet>
#include <QVariantMap>

class Backend;

class MprisRootAdaptor : public QDBusAbstractAdaptor {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mpris.MediaPlayer2")
    Q_PROPERTY(bool CanQuit READ canQuit CONSTANT)
    Q_PROPERTY(bool CanRaise READ canRaise CONSTANT)
    Q_PROPERTY(bool HasTrackList READ hasTrackList CONSTANT)
    Q_PROPERTY(QString Identity READ identity CONSTANT)
    Q_PROPERTY(QString DesktopEntry READ desktopEntry CONSTANT)
    Q_PROPERTY(QStringList SupportedUriSchemes READ supportedUriSchemes CONSTANT)
    Q_PROPERTY(QStringList SupportedMimeTypes READ supportedMimeTypes CONSTANT)

public:
    explicit MprisRootAdaptor(QObject *parent);

    bool canQuit() const { return true; }
    bool canRaise() const { return true; }
    bool hasTrackList() const { return false; }
    QString identity() const { return QStringLiteral("Backdrop"); }
    QString desktopEntry() const { return QStringLiteral("backdrop"); }
    QStringList supportedUriSchemes() const { return {}; }
    QStringList supportedMimeTypes() const { return {}; }

public slots:
    void Raise();
    void Quit();
};

class MprisPlayerAdaptor : public QDBusAbstractAdaptor {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mpris.MediaPlayer2.Player")
    Q_PROPERTY(QString PlaybackStatus READ playbackStatus)
    Q_PROPERTY(double Volume READ volume WRITE setVolume)
    Q_PROPERTY(QVariantMap Metadata READ metadata)
    Q_PROPERTY(bool CanGoNext READ canGoNext CONSTANT)
    Q_PROPERTY(bool CanGoPrevious READ canGoPrevious CONSTANT)
    Q_PROPERTY(bool CanPlay READ canPlay CONSTANT)
    Q_PROPERTY(bool CanPause READ canPause CONSTANT)
    Q_PROPERTY(bool CanSeek READ canSeek CONSTANT)
    Q_PROPERTY(bool CanControl READ canControl CONSTANT)

public:
    explicit MprisPlayerAdaptor(Backend *backend, QObject *parent);

    QString playbackStatus() const;
    double volume() const;
    void setVolume(double v);
    QVariantMap metadata() const;
    bool canGoNext() const { return false; }
    bool canGoPrevious() const { return false; }
    bool canPlay() const { return true; }
    bool canPause() const { return true; }
    bool canSeek() const { return false; }
    bool canControl() const { return true; }

public slots:
    void Play();
    void Pause();
    void PlayPause();
    void Stop();

private:
    Backend *m_backend;
};

// Exposes Backdrop over MPRIS2 (org.mpris.MediaPlayer2.backdrop) so media keys
// and the Omarchy bar can pause, resume, and see the active sound mix.
class MprisController : public QObject {
    Q_OBJECT

public:
    explicit MprisController(Backend *backend, QObject *parent = nullptr);
    ~MprisController() override;

signals:
    void raiseRequested();
    void quitRequested();

private:
    void emitPropertiesChanged(const QVariantMap &changed);

    Backend *m_backend;
    bool m_registered = false;
};

// Watches other org.mpris.MediaPlayer2.* players on the session D-Bus
// without polling so Backdrop can smoothly duck while another player plays.
class MprisDuckMonitor : public QObject, protected QDBusContext {
    Q_OBJECT

public:
    explicit MprisDuckMonitor(QObject *parent = nullptr);

    void setEnabled(bool enabled);
    bool isEnabled() const { return m_enabled; }
    bool isDucking() const { return m_enabled && !m_playingOwners.isEmpty(); }

    void handlePlayerStatus(const QString &owner, const QString &playbackStatus);
    void handleOwnerVanished(const QString &owner);

signals:
    void duckingChanged(bool active);

private slots:
    void onPropertiesChanged(const QString &interfaceName, const QVariantMap &changed,
                             const QStringList &invalidated);
    void onNameOwnerChanged(const QString &service, const QString &oldOwner, const QString &newOwner);

private:
    void scanExistingPlayers();
    void queryPlayerStatus(const QString &service);

    bool m_enabled = false;
    bool m_signalsConnected = false;
    QSet<QString> m_playingOwners;
    QString m_selfBusName;
};
