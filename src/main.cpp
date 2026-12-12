// Backdrop — calm ambient sound mixer for Omarchy.

#include <QGuiApplication>
#include <QIcon>
#include <QKeySequence>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QTimer>
#include <QUrl>

#include "backend.h"
#include "cli.h"
#include "mpris.h"
#include "theme.h"
#include "translator.h"

int main(int argc, char *argv[]) {
    bool launchMini = false;
    if (const auto exitCode = handleCliArguments(argc, argv, {}, &launchMini))
        return *exitCode;

    const bool isOffscreenLook = !qEnvironmentVariable("OMARCHY_LOOK_SCREENSHOT").isEmpty();
    if (!isOffscreenLook && tryRaiseRunningInstance())
        return 0;

    QGuiApplication app(argc, argv);
    app.setQuitOnLastWindowClosed(false);
    app.setApplicationName("backdrop");
    app.setApplicationVersion("0.3.0");

    // Matches the window to backdrop.desktop, so the compositor (Wayland app_id)
    // and the launcher pick up the installed icon. The compiled-in copy covers
    // a run from build/, and needs qt6-svg's icon engine.
    app.setDesktopFileName("backdrop");
    app.setWindowIcon(QIcon::fromTheme("backdrop", QIcon(":/backdrop.svg")));

    QQuickStyle::setStyle("Material");

    // Installed before anything is translated, and every qsTr() binding is
    // re-evaluated when the Omarchy language changes.
    Translator translator;
    app.installTranslator(&translator);

    Theme theme;
    Backend backend({}, {}, !isOffscreenLook);
    if (launchMini)
        backend.setMiniMode(true);

    QObject::connect(&theme, &Theme::activeWindowClassChanged, &backend, &Backend::handleActiveWindowClass);
    QObject::connect(&backend, &Backend::windowRulesChanged, &theme, [&theme, &backend] {
        theme.setWatchActiveWindow(backend.windowRulesEnabled());
    });
    theme.setWatchActiveWindow(backend.windowRulesEnabled());

    CliServer cliServer(&backend);
    MprisController mpris(&backend);

    QQmlApplicationEngine engine;
    QObject::connect(&translator, &Translator::changed, &backend, &Backend::retranslate);
    QObject::connect(&translator, &Translator::changed, &engine, &QQmlEngine::retranslate);
    engine.rootContext()->setContextProperty("translator", &translator);
    engine.rootContext()->setContextProperty("theme", &theme);
    engine.rootContext()->setContextProperty("backend", &backend);
    engine.load(QUrl("qrc:/Main.qml"));
    if (engine.rootObjects().isEmpty())
        return 1;

    if (auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst())) {
        QObject::connect(&cliServer, &CliServer::raiseRequested, window, [window] {
            window->show();
            window->raise();
            window->requestActivate();
        });
        QObject::connect(&cliServer, &CliServer::quitRequested, &app, &QCoreApplication::quit);
        QObject::connect(&mpris, &MprisController::raiseRequested, window, [window] {
            window->show();
            window->raise();
            window->requestActivate();
        });
        QObject::connect(&mpris, &MprisController::quitRequested, &app, &QCoreApplication::quit);
    }

    // `omarchy agent look app` runs the app offscreen with these set, to see
    // the window without a display: size it to OMARCHY_LOOK_SIZE when given,
    // press the keys in OMARCHY_LOOK_KEYS through the window's Shortcuts,
    // save it once it has settled, and quit.
    if (const QString shot = qEnvironmentVariable("OMARCHY_LOOK_SCREENSHOT"); !shot.isEmpty()) {
        const QStringList size = qEnvironmentVariable("OMARCHY_LOOK_SIZE").split('x');
        if (auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst()); window && size.size() == 2)
            window->resize(size[0].toInt(), size[1].toInt());
        const QStringList keys = qEnvironmentVariable("OMARCHY_LOOK_KEYS").split(' ', Qt::SkipEmptyParts);
        for (int i = 0; i < keys.size(); ++i) {
            QTimer::singleShot(800 + i * 300, &app, [&engine, key = QKeySequence(keys[i])] {
                for (QObject *shortcut : engine.rootObjects().constFirst()->findChildren<QObject *>()) {
                    if (qstrcmp(shortcut->metaObject()->className(), "QQuickShortcut") == 0
                        && shortcut->property("enabled").toBool()
                        && QKeySequence(shortcut->property("sequence").toString()) == key) {
                        QMetaObject::invokeMethod(shortcut, "activated");
                        break;
                    }
                }
            });
        }
        const int delay = qEnvironmentVariableIsSet("OMARCHY_LOOK_DELAY_MS") ? qEnvironmentVariableIntValue("OMARCHY_LOOK_DELAY_MS") : 1500;
        QTimer::singleShot(800 + keys.size() * 300 + delay, &app, [&engine, shot] {
            if (auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst()))
                window->grabWindow().save(shot);
            QCoreApplication::quit();
        });
    }

    return app.exec();
}
