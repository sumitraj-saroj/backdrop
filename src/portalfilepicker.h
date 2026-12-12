#pragma once

#include <QObject>
#include <QString>
#include <QVariantMap>

// Opens the desktop's native file chooser over org.freedesktop.portal.FileChooser
// so Backdrop never falls back to Qt's non-native QFileDialog.
class PortalFilePicker : public QObject {
    Q_OBJECT

public:
    explicit PortalFilePicker(QObject *parent = nullptr);

    void pickAudioFile(const QString &title);

signals:
    void filePicked(const QString &localPath);
    void errorOccurred(const QString &message);

private slots:
    void onPortalResponse(uint response, const QVariantMap &results);

private:
    QString m_activeRequestPath;
};
