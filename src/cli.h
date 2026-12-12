#pragma once

#include <QLocalServer>
#include <QObject>
#include <QString>
#include <optional>

class Backend;

// Runs headless CLI commands (--version, --help, --toggle, --play, --pause,
// --stop, --status) without needing a display. Returns an exit code when the
// command was handled, or std::nullopt when the GUI should launch.
std::optional<int> handleCliArguments(int argc, char *argv[], const QString &socketOverride = {},
                                        bool *launchMini = nullptr);
bool tryRaiseRunningInstance(const QString &socketOverride = {});

QString defaultBackdropSocketName();

// Listens on a per-user QLocalServer so CLI flags (e.g. a Hyprland keybinding
// running `backdrop --toggle`) can control the running window.
class CliServer : public QObject {
    Q_OBJECT

public:
    explicit CliServer(Backend *backend, const QString &socketName = {}, QObject *parent = nullptr);
    ~CliServer() override;

    bool isListening() const { return m_server.isListening(); }
    QString socketName() const { return m_socketName; }

signals:
    void raiseRequested();
    void quitRequested();

private:
    void handleConnection();

    Backend *m_backend;
    QString m_socketName;
    QLocalServer m_server;
};
