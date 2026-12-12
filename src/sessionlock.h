#pragma once

#include <QObject>
#include <QString>
#include <QStringList>
#include <QVariantMap>

// Event-driven org.freedesktop.login1 monitor on the system D-Bus.
// Emits lockedChanged(true) on session lock / sleep and lockedChanged(false) on
// unlock / resume, with zero polling and no D-Bus subscriptions while disabled.
class SessionLockMonitor : public QObject {
    Q_OBJECT

public:
    explicit SessionLockMonitor(QObject *parent = nullptr);
    ~SessionLockMonitor() override;

    void setEnabled(bool enabled);
    bool isEnabled() const { return m_enabled; }
    bool isLocked() const { return m_locked; }

    // Deterministic entry points (also called by D-Bus slots and unit tests).
    void handleLock();
    void handleUnlock();
    void handlePrepareForSleep(bool goingToSleep);
    void handleLockedHint(bool locked);

signals:
    void lockedChanged(bool locked);

private slots:
    void onLock();
    void onUnlock();
    void onPrepareForSleep(bool goingToSleep);
    void onPropertiesChanged(const QString &interfaceName, const QVariantMap &changed,
                             const QStringList &invalidated);

private:
    void connectSessionPath(const QString &path);
    void disconnectSessionPath(const QString &path);
    void resolveConcreteSession();
    void setLockedState(bool locked);

    bool m_enabled = false;
    bool m_signalsConnected = false;
    bool m_locked = false;
    QString m_concreteSessionPath;
};
