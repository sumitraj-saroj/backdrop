#include "mpris.h"
#include "backend.h"

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusPendingCall>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>

namespace {
constexpr auto kMprisPath = "/org/mpris/MediaPlayer2";
constexpr auto kMprisService = "org.mpris.MediaPlayer2.backdrop";
} // namespace

MprisRootAdaptor::MprisRootAdaptor(QObject *parent) : QDBusAbstractAdaptor(parent) {}

void MprisRootAdaptor::Raise() {
    if (auto *ctrl = qobject_cast<MprisController *>(parent()))
        emit ctrl->raiseRequested();
}

void MprisRootAdaptor::Quit() {
    if (auto *ctrl = qobject_cast<MprisController *>(parent()))
        emit ctrl->quitRequested();
}

MprisPlayerAdaptor::MprisPlayerAdaptor(Backend *backend, QObject *parent)
    : QDBusAbstractAdaptor(parent), m_backend(backend) {}

QString MprisPlayerAdaptor::playbackStatus() const {
    if (m_backend->playing())
        return QStringLiteral("Playing");
    return m_backend->activeCount() > 0 ? QStringLiteral("Paused") : QStringLiteral("Stopped");
}

double MprisPlayerAdaptor::volume() const {
    return m_backend->masterVolume();
}

void MprisPlayerAdaptor::setVolume(double v) {
    m_backend->setMasterVolume(v);
}

QVariantMap MprisPlayerAdaptor::metadata() const {
    const QString summary = m_backend->activeSummary();
    return {
        {QStringLiteral("mpris:trackid"), QVariant::fromValue(QDBusObjectPath(QStringLiteral("/io/omarchy/backdrop/mix")))},
        {QStringLiteral("xesam:title"), summary.isEmpty() ? QStringLiteral("Backdrop") : summary},
        {QStringLiteral("xesam:artist"), QStringList{QStringLiteral("Backdrop")}},
    };
}

void MprisPlayerAdaptor::Play() {
    m_backend->play();
}

void MprisPlayerAdaptor::Pause() {
    m_backend->pause();
}

void MprisPlayerAdaptor::PlayPause() {
    m_backend->togglePlayback();
}

void MprisPlayerAdaptor::Stop() {
    m_backend->stopAll();
}

MprisController::MprisController(Backend *backend, QObject *parent)
    : QObject(parent), m_backend(backend) {
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return;

    new MprisRootAdaptor(this);
    auto *player = new MprisPlayerAdaptor(backend, this);

    if (bus.registerObject(kMprisPath, this) && bus.registerService(kMprisService)) {
        m_registered = true;
        connect(m_backend, &Backend::playingChanged, this, [this, player] {
            emitPropertiesChanged({{QStringLiteral("PlaybackStatus"), player->playbackStatus()}});
        });
        connect(m_backend, &Backend::activeCountChanged, this, [this, player] {
            emitPropertiesChanged({
                {QStringLiteral("PlaybackStatus"), player->playbackStatus()},
                {QStringLiteral("Metadata"), player->metadata()},
            });
        });
        connect(m_backend, &Backend::masterVolumeChanged, this, [this, player] {
            emitPropertiesChanged({{QStringLiteral("Volume"), player->volume()}});
        });
    }
}

MprisController::~MprisController() {
    if (m_registered) {
        QDBusConnection bus = QDBusConnection::sessionBus();
        bus.unregisterService(kMprisService);
        bus.unregisterObject(kMprisPath);
    }
}

void MprisController::emitPropertiesChanged(const QVariantMap &changed) {
    if (!m_registered)
        return;
    QDBusMessage signal = QDBusMessage::createSignal(
        kMprisPath,
        QStringLiteral("org.freedesktop.DBus.Properties"),
        QStringLiteral("PropertiesChanged"));
    signal << QStringLiteral("org.mpris.MediaPlayer2.Player") << changed << QStringList();
    QDBusConnection::sessionBus().send(signal);
}

MprisDuckMonitor::MprisDuckMonitor(QObject *parent) : QObject(parent) {}

void MprisDuckMonitor::setEnabled(bool enabled) {
    if (m_enabled == enabled)
        return;
    const bool wasDucking = isDucking();
    m_enabled = enabled;

    QDBusConnection bus = QDBusConnection::sessionBus();
    if (m_enabled) {
        if (bus.isConnected() && !m_signalsConnected) {
            m_selfBusName = bus.baseService();
            bus.connect(QString(), QStringLiteral("/org/mpris/MediaPlayer2"),
                        QStringLiteral("org.freedesktop.DBus.Properties"),
                        QStringLiteral("PropertiesChanged"),
                        this, SLOT(onPropertiesChanged(QString,QVariantMap,QStringList)));
            bus.connect(QStringLiteral("org.freedesktop.DBus"), QStringLiteral("/org/freedesktop/DBus"),
                        QStringLiteral("org.freedesktop.DBus"), QStringLiteral("NameOwnerChanged"),
                        this, SLOT(onNameOwnerChanged(QString,QString,QString)));
            m_signalsConnected = true;
        }
        scanExistingPlayers();
    } else {
        if (bus.isConnected() && m_signalsConnected) {
            bus.disconnect(QString(), QStringLiteral("/org/mpris/MediaPlayer2"),
                           QStringLiteral("org.freedesktop.DBus.Properties"),
                           QStringLiteral("PropertiesChanged"),
                           this, SLOT(onPropertiesChanged(QString,QVariantMap,QStringList)));
            bus.disconnect(QStringLiteral("org.freedesktop.DBus"), QStringLiteral("/org/freedesktop/DBus"),
                           QStringLiteral("org.freedesktop.DBus"), QStringLiteral("NameOwnerChanged"),
                           this, SLOT(onNameOwnerChanged(QString,QString,QString)));
            m_signalsConnected = false;
        }
        m_playingOwners.clear();
    }

    if (wasDucking != isDucking())
        emit duckingChanged(isDucking());
}

void MprisDuckMonitor::handlePlayerStatus(const QString &owner, const QString &playbackStatus) {
    if (!m_enabled || owner.isEmpty() || owner == m_selfBusName)
        return;
    const bool wasDucking = isDucking();
    if (playbackStatus == QLatin1String("Playing"))
        m_playingOwners.insert(owner);
    else
        m_playingOwners.remove(owner);
    if (wasDucking != isDucking())
        emit duckingChanged(isDucking());
}

void MprisDuckMonitor::handleOwnerVanished(const QString &owner) {
    if (owner.isEmpty())
        return;
    const bool wasDucking = isDucking();
    m_playingOwners.remove(owner);
    if (wasDucking != isDucking())
        emit duckingChanged(isDucking());
}

void MprisDuckMonitor::onPropertiesChanged(const QString &interfaceName, const QVariantMap &changed,
                                           const QStringList &) {
    if (!m_enabled || interfaceName != QLatin1String("org.mpris.MediaPlayer2.Player"))
        return;
    if (!changed.contains(QStringLiteral("PlaybackStatus")))
        return;
    const QString sender = calledFromDBus() ? message().service() : QString();
    handlePlayerStatus(sender, changed.value(QStringLiteral("PlaybackStatus")).toString());
}

void MprisDuckMonitor::onNameOwnerChanged(const QString &service, const QString &oldOwner, const QString &newOwner) {
    if (!m_enabled || !service.startsWith(QLatin1String("org.mpris.MediaPlayer2.")))
        return;
    if (service == QLatin1String(kMprisService) || service.startsWith(QStringLiteral("org.mpris.MediaPlayer2.backdrop")))
        return;
    if (!oldOwner.isEmpty() && newOwner.isEmpty())
        handleOwnerVanished(oldOwner);
    else if (!newOwner.isEmpty())
        queryPlayerStatus(newOwner);
}

void MprisDuckMonitor::scanExistingPlayers() {
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected() || !bus.interface())
        return;
    const QStringList names = bus.interface()->registeredServiceNames().value();
    for (const QString &service : names) {
        if (!service.startsWith(QLatin1String("org.mpris.MediaPlayer2.")))
            continue;
        if (service == QLatin1String(kMprisService) || service.startsWith(QStringLiteral("org.mpris.MediaPlayer2.backdrop")))
            continue;
        queryPlayerStatus(service);
    }
}

void MprisDuckMonitor::queryPlayerStatus(const QString &service) {
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return;
    QDBusMessage call = QDBusMessage::createMethodCall(
        service,
        QStringLiteral("/org/mpris/MediaPlayer2"),
        QStringLiteral("org.freedesktop.DBus.Properties"),
        QStringLiteral("Get"));
    call << QStringLiteral("org.mpris.MediaPlayer2.Player") << QStringLiteral("PlaybackStatus");
    auto *watcher = new QDBusPendingCallWatcher(bus.asyncCall(call), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, service] {
        watcher->deleteLater();
        QDBusPendingReply<QDBusVariant> reply = *watcher;
        if (reply.isError() || !m_enabled)
            return;
        const QString status = reply.value().variant().toString();
        if (status != QLatin1String("Playing"))
            return;
        QDBusConnection busConn = QDBusConnection::sessionBus();
        const QString owner = service.startsWith(':')
            ? service
            : (busConn.interface() ? busConn.interface()->serviceOwner(service).value() : service);
        handlePlayerStatus(owner.isEmpty() ? service : owner, status);
    });
}
