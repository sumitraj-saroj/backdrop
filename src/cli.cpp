#include "cli.h"
#include "backend.h"

#include <QCoreApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocalSocket>
#include <cstdio>
#include <unistd.h>

QString defaultBackdropSocketName() {
    return QStringLiteral("backdrop-%1").arg(static_cast<unsigned long>(::getuid()));
}

namespace {

int sendCommand(const QString &socketName, const QByteArray &command, bool jsonOutput) {
    QLocalSocket socket;
    socket.connectToServer(socketName);
    if (!socket.waitForConnected(500)) {
        std::fprintf(stderr, "backdrop: not running (could not connect to %s)\n",
                     qPrintable(socketName));
        return 1;
    }

    socket.write(command + '\n');
    socket.flush();
    if (!socket.waitForReadyRead(1000)) {
        std::fprintf(stderr, "backdrop: timed out waiting for response\n");
        return 1;
    }

    const QByteArray reply = socket.readAll().trimmed();
    if (jsonOutput) {
        std::printf("%s\n", reply.constData());
        return 0;
    }

    const QJsonObject obj = QJsonDocument::fromJson(reply).object();
    if (command.startsWith("focus:")) {
        const bool focusActive = obj["focusActive"].toBool();
        const QString stage = obj["focusStage"].toString("idle");
        const int rem = obj["focusRemainingSeconds"].toInt();
        const int cycle = obj["focusCycle"].toInt();
        const int totalCycles = obj["focusLongBreakInterval"].toInt(4);
        if (!focusActive)
            std::printf("focus: idle\n");
        else
            std::printf("focus: %s (%d:%02d, cycle %d/%d)\n",
                        qPrintable(stage), rem / 60, rem % 60, cycle, totalCycles);
        return 0;
    }

    const bool playing = obj["playing"].toBool();
    const int vol = qRound(obj["masterVolume"].toDouble() * 100.0);
    const int count = obj["activeCount"].toInt();
    std::printf("%s (%d active, volume %d%%)\n", playing ? "playing" : "paused", count, vol);
    return 0;
}

void printHelp() {
    std::printf(
        "Usage: backdrop [OPTION]\n"
        "\n"
        "Ambient sound mixer for Omarchy.\n"
        "\n"
        "Options:\n"
        "  --toggle        Toggle playback on the running Backdrop instance\n"
        "  --play          Start playback on the running instance\n"
        "  --pause         Pause playback on the running instance\n"
        "  --stop          Stop and silence all active sounds\n"
        "  --preset NAME   Apply a saved mix preset by name\n"
        "  --preset-next   Switch to the next saved mix preset\n"
        "  --preset-prev   Switch to the previous saved mix preset\n"
        "  --random        Build and play a pleasant random mix\n"
        "  --import STR    Import and apply a shared mix (e.g. backdrop://rain:55)\n"
        "  --timer MIN     Start sleep timer for MIN minutes (0 cancels)\n"
        "  --focus ACT     Control focus session (start, stop, or status)\n"
        "  --volume VAL    Set master volume (0-100, or +5 / -5)\n"
        "  --raise         Show and focus the running window\n"
        "  --mini          Toggle compact mini mode (or launch in mini mode)\n"
        "  --quit          Quit the running instance\n"
        "  --status        Print current playback status\n"
        "  --json          Format status output as JSON\n"
        "  -v, --version   Show version and exit\n"
        "  -h, --help      Show this help and exit\n");
}

} // namespace

std::optional<int> handleCliArguments(int argc, char *argv[], const QString &socketOverride, bool *launchMini) {
    QString action;
    bool json = false;
    bool miniFlag = false;

    for (int i = 1; i < argc; ++i) {
        const QString arg = QString::fromLocal8Bit(argv[i]);
        if (arg == "-v" || arg == "--version") {
            std::printf("backdrop 0.3.0\n");
            return 0;
        }
        if (arg == "-h" || arg == "--help") {
            printHelp();
            return 0;
        }
        if (arg == "--json") {
            json = true;
        } else if (arg == "--toggle") {
            action = "toggle";
        } else if (arg == "--play") {
            action = "play";
        } else if (arg == "--pause") {
            action = "pause";
        } else if (arg == "--stop") {
            action = "stop";
        } else if (arg == "--preset") {
            if (i + 1 >= argc) {
                std::fprintf(stderr, "backdrop: --preset requires a preset name\n");
                return 1;
            }
            action = "preset:" + QString::fromLocal8Bit(argv[++i]);
        } else if (arg == "--preset-next") {
            action = "preset-next";
        } else if (arg == "--preset-prev") {
            action = "preset-prev";
        } else if (arg == "--random") {
            action = "random";
        } else if (arg == "--import") {
            if (i + 1 >= argc) {
                std::fprintf(stderr, "backdrop: --import requires a mix string\n");
                return 1;
            }
            action = "import:" + QString::fromLocal8Bit(argv[++i]);
        } else if (arg == "--timer") {
            if (i + 1 >= argc) {
                std::fprintf(stderr, "backdrop: --timer requires minutes (0 to cancel)\n");
                return 1;
            }
            action = "timer:" + QString::fromLocal8Bit(argv[++i]);
        } else if (arg == "--focus") {
            if (i + 1 >= argc) {
                std::fprintf(stderr, "backdrop: --focus requires start, stop, or status\n");
                return 1;
            }
            const QString sub = QString::fromLocal8Bit(argv[++i]).trimmed().toLower();
            if (sub != "start" && sub != "stop" && sub != "status") {
                std::fprintf(stderr, "backdrop: --focus expects start, stop, or status\n");
                return 1;
            }
            action = "focus:" + sub;
        } else if (arg == "--volume") {
            if (i + 1 >= argc) {
                std::fprintf(stderr, "backdrop: --volume requires a value (e.g. 80, +5, -5)\n");
                return 1;
            }
            action = "volume:" + QString::fromLocal8Bit(argv[++i]);
        } else if (arg == "--raise") {
            action = "raise";
        } else if (arg == "--mini") {
            action = "mini";
            miniFlag = true;
        } else if (arg == "--quit") {
            action = "quit";
        } else if (arg == "--status") {
            action = "status";
        } else if (arg.startsWith('-')) {
            std::fprintf(stderr, "backdrop: unknown option '%s'\nTry 'backdrop --help' for more information.\n",
                         qPrintable(arg));
            return 1;
        }
    }

    if (action.isEmpty())
        return std::nullopt;

    const QString sock = socketOverride.isEmpty() ? defaultBackdropSocketName() : socketOverride;
    if (miniFlag && action == "mini" && launchMini != nullptr) {
        QLocalSocket probe;
        probe.connectToServer(sock);
        if (!probe.waitForConnected(150)) {
            *launchMini = true;
            return std::nullopt;
        }
    }
    return sendCommand(sock, action.toUtf8(), json);
}

bool tryRaiseRunningInstance(const QString &socketOverride) {
    const QString sock = socketOverride.isEmpty() ? defaultBackdropSocketName() : socketOverride;
    QLocalSocket socket;
    socket.connectToServer(sock);
    if (!socket.waitForConnected(150))
        return false;
    socket.write("raise\n");
    socket.flush();
    socket.waitForReadyRead(300);
    return true;
}

CliServer::CliServer(Backend *backend, const QString &socketName, QObject *parent)
    : QObject(parent),
      m_backend(backend),
      m_socketName(socketName.isEmpty() ? defaultBackdropSocketName() : socketName) {
    // Only remove a stale socket if no live instance answers on it.
    QLocalSocket probe;
    probe.connectToServer(m_socketName);
    if (!probe.waitForConnected(100)) {
        QLocalServer::removeServer(m_socketName);
        if (m_server.listen(m_socketName))
            connect(&m_server, &QLocalServer::newConnection, this, &CliServer::handleConnection);
    }
}

CliServer::~CliServer() {
    if (m_server.isListening()) {
        m_server.close();
        QLocalServer::removeServer(m_socketName);
    }
}

void CliServer::handleConnection() {
    while (QLocalSocket *client = m_server.nextPendingConnection()) {
        auto buffer = std::make_shared<QByteArray>();
        connect(client, &QLocalSocket::readyRead, this, [this, client, buffer] {
            buffer->append(client->readAll());
            const int nl = buffer->indexOf('\n');
            if (nl < 0)
                return;
            const QByteArray cmd = buffer->left(nl).trimmed();
            buffer->remove(0, nl + 1);
            if (cmd == "toggle")
                m_backend->togglePlayback();
            else if (cmd == "play")
                m_backend->play();
            else if (cmd == "pause")
                m_backend->pause();
            else if (cmd == "stop")
                m_backend->stopAll();
            else if (cmd.startsWith("preset:"))
                m_backend->applyPreset(QString::fromUtf8(cmd.mid(7)));
            else if (cmd == "preset-next")
                m_backend->applyNextPreset();
            else if (cmd == "preset-prev")
                m_backend->applyPreviousPreset();
            else if (cmd == "random")
                m_backend->surpriseMe();
            else if (cmd.startsWith("import:"))
                m_backend->importMixString(QString::fromUtf8(cmd.mid(7)));
            else if (cmd == "focus:start")
                m_backend->startFocusSession();
            else if (cmd == "focus:stop")
                m_backend->stopFocusSession();
            else if (cmd == "focus:status")
                {}
            else if (cmd.startsWith("timer:")) {
                bool ok = false;
                const int mins = QString::fromUtf8(cmd.mid(6)).trimmed().toInt(&ok);
                if (ok) {
                    if (mins <= 0)
                        m_backend->cancelSleepTimer();
                    else
                        m_backend->startSleepTimer(mins);
                }
            } else if (cmd.startsWith("volume:")) {
                const QString arg = QString::fromUtf8(cmd.mid(7)).trimmed();
                bool ok = false;
                if (arg.startsWith('+') || arg.startsWith('-')) {
                    const double delta = arg.toDouble(&ok) / 100.0;
                    if (ok)
                        m_backend->setMasterVolume(m_backend->masterVolume() + delta);
                } else {
                    const double pct = arg.toDouble(&ok);
                    if (ok)
                        m_backend->setMasterVolume(pct / 100.0);
                }
            } else if (cmd == "raise")
                emit raiseRequested();
            else if (cmd == "mini") {
                m_backend->toggleMiniMode();
                emit raiseRequested();
            } else if (cmd == "quit")
                emit quitRequested();

            client->write(m_backend->statusJson() + '\n');
            client->flush();
            client->disconnectFromServer();
        });
        connect(client, &QLocalSocket::disconnected, client, &QObject::deleteLater);
    }
}
