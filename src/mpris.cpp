#include "mpris.h"
#include "backend.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusObjectPath>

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
