#include "sessionlock.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusPendingCall>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>

namespace {
constexpr auto kLogin1Service = "org.freedesktop.login1";
constexpr auto kLogin1ManagerPath = "/org/freedesktop/login1";
constexpr auto kLogin1ManagerIface = "org.freedesktop.login1.Manager";
constexpr auto kLogin1AutoSessionPath = "/org/freedesktop/login1/session/auto";
constexpr auto kLogin1SessionIface = "org.freedesktop.login1.Session";
constexpr auto kDbusPropertiesIface = "org.freedesktop.DBus.Properties";
} // namespace

SessionLockMonitor::SessionLockMonitor(QObject *parent) : QObject(parent) {}

SessionLockMonitor::~SessionLockMonitor() {
    setEnabled(false);
}

void SessionLockMonitor::setEnabled(bool enabled) {
    if (m_enabled == enabled)
        return;
    m_enabled = enabled;

    QDBusConnection bus = QDBusConnection::systemBus();
    if (m_enabled) {
        if (bus.isConnected() && !m_signalsConnected) {
            bus.connect(QString::fromLatin1(kLogin1Service),
                        QString::fromLatin1(kLogin1ManagerPath),
                        QString::fromLatin1(kLogin1ManagerIface),
                        QStringLiteral("PrepareForSleep"),
                        this, SLOT(onPrepareForSleep(bool)));
            connectSessionPath(QString::fromLatin1(kLogin1AutoSessionPath));
            m_signalsConnected = true;
            resolveConcreteSession();
        }
    } else {
        if (bus.isConnected() && m_signalsConnected) {
            bus.disconnect(QString::fromLatin1(kLogin1Service),
                           QString::fromLatin1(kLogin1ManagerPath),
                           QString::fromLatin1(kLogin1ManagerIface),
                           QStringLiteral("PrepareForSleep"),
                           this, SLOT(onPrepareForSleep(bool)));
            disconnectSessionPath(QString::fromLatin1(kLogin1AutoSessionPath));
            if (!m_concreteSessionPath.isEmpty())
                disconnectSessionPath(m_concreteSessionPath);
            m_signalsConnected = false;
        }
        m_concreteSessionPath.clear();
        m_locked = false;
    }
}

void SessionLockMonitor::connectSessionPath(const QString &path) {
    QDBusConnection bus = QDBusConnection::systemBus();
    if (!bus.isConnected() || path.isEmpty())
        return;
    bus.connect(QString::fromLatin1(kLogin1Service), path,
                QString::fromLatin1(kLogin1SessionIface), QStringLiteral("Lock"),
                this, SLOT(onLock()));
    bus.connect(QString::fromLatin1(kLogin1Service), path,
                QString::fromLatin1(kLogin1SessionIface), QStringLiteral("Unlock"),
                this, SLOT(onUnlock()));
    bus.connect(QString::fromLatin1(kLogin1Service), path,
                QString::fromLatin1(kDbusPropertiesIface), QStringLiteral("PropertiesChanged"),
                this, SLOT(onPropertiesChanged(QString,QVariantMap,QStringList)));
}

void SessionLockMonitor::disconnectSessionPath(const QString &path) {
    QDBusConnection bus = QDBusConnection::systemBus();
    if (!bus.isConnected() || path.isEmpty())
        return;
    bus.disconnect(QString::fromLatin1(kLogin1Service), path,
                   QString::fromLatin1(kLogin1SessionIface), QStringLiteral("Lock"),
                   this, SLOT(onLock()));
    bus.disconnect(QString::fromLatin1(kLogin1Service), path,
                   QString::fromLatin1(kLogin1SessionIface), QStringLiteral("Unlock"),
                   this, SLOT(onUnlock()));
    bus.disconnect(QString::fromLatin1(kLogin1Service), path,
                   QString::fromLatin1(kDbusPropertiesIface), QStringLiteral("PropertiesChanged"),
                   this, SLOT(onPropertiesChanged(QString,QVariantMap,QStringList)));
}

void SessionLockMonitor::resolveConcreteSession() {
    QDBusConnection bus = QDBusConnection::systemBus();
    if (!bus.isConnected())
        return;
    QDBusMessage call = QDBusMessage::createMethodCall(
        QString::fromLatin1(kLogin1Service),
        QString::fromLatin1(kLogin1ManagerPath),
        QString::fromLatin1(kLogin1ManagerIface),
        QStringLiteral("GetSession"));
    call << QStringLiteral("auto");
    auto *watcher = new QDBusPendingCallWatcher(bus.asyncCall(call), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher] {
        watcher->deleteLater();
        QDBusPendingReply<QDBusObjectPath> reply = *watcher;
        if (reply.isError() || !m_enabled)
            return;
        const QString resolved = reply.value().path();
        if (resolved.isEmpty() || resolved == QLatin1String(kLogin1AutoSessionPath)
            || resolved == m_concreteSessionPath)
            return;
        if (!m_concreteSessionPath.isEmpty())
            disconnectSessionPath(m_concreteSessionPath);
        m_concreteSessionPath = resolved;
        connectSessionPath(m_concreteSessionPath);
    });
}

void SessionLockMonitor::setLockedState(bool locked) {
    if (!m_enabled || m_locked == locked)
        return;
    m_locked = locked;
    emit lockedChanged(m_locked);
}

void SessionLockMonitor::handleLock() {
    setLockedState(true);
}

void SessionLockMonitor::handleUnlock() {
    setLockedState(false);
}

void SessionLockMonitor::handlePrepareForSleep(bool goingToSleep) {
    setLockedState(goingToSleep);
}

void SessionLockMonitor::handleLockedHint(bool locked) {
    setLockedState(locked);
}

void SessionLockMonitor::onLock() {
    handleLock();
}

void SessionLockMonitor::onUnlock() {
    handleUnlock();
}

void SessionLockMonitor::onPrepareForSleep(bool goingToSleep) {
    handlePrepareForSleep(goingToSleep);
}

void SessionLockMonitor::onPropertiesChanged(const QString &interfaceName, const QVariantMap &changed,
                                             const QStringList &) {
    if (!m_enabled || interfaceName != QLatin1String(kLogin1SessionIface))
        return;
    if (!changed.contains(QStringLiteral("LockedHint")))
        return;
    handleLockedHint(changed.value(QStringLiteral("LockedHint")).toBool());
}
