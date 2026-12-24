// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Rait Liiv
// DJänk animation timeline editor entry point.
//
// Exposes a tiny FileIO object to QML (read/write/exists + lastError)
// and the initial choreography/poses paths from the command line:
//   djank-animation-editor [CHOREO.json] [--poses DIR] [--qml PATH]
// With no choreography argument it opens minimize-drag from the
// source tree (DJANK_EDITOR_SOURCE_DIR, set by CMake). All editing
// logic lives in qml/Main.qml + qml/choreo.js.
#include <QCoreApplication>
#include <QDebug>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QString>
#include <QUrl>

class FileIO : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString lastError READ lastError NOTIFY lastErrorChanged)

public:
    explicit FileIO(QObject *parent = nullptr) : QObject(parent) {}

    QString lastError() const { return m_lastError; }

    Q_INVOKABLE QString readFile(const QString &path) {
        QFile file(path);
        if (!file.open(QIODevice::ReadOnly | QIODevice::Text)) {
            setError(QStringLiteral("cannot read %1: %2")
                         .arg(path, file.errorString()));
            return QString();
        }
        setError(QString());
        return QString::fromUtf8(file.readAll());
    }

    Q_INVOKABLE bool writeFile(const QString &path,
                               const QString &text) {
        const QFileInfo info(path);
        QDir dir = info.absoluteDir();
        if (!dir.exists() && !dir.mkpath(QStringLiteral("."))) {
            setError(QStringLiteral("cannot create directory %1")
                         .arg(dir.absolutePath()));
            return false;
        }
        QFile file(path);
        if (!file.open(QIODevice::WriteOnly | QIODevice::Text
                       | QIODevice::Truncate)) {
            setError(QStringLiteral("cannot write %1: %2")
                         .arg(path, file.errorString()));
            return false;
        }
        if (file.write(text.toUtf8()) < 0) {
            setError(QStringLiteral("cannot write %1: %2")
                         .arg(path, file.errorString()));
            return false;
        }
        setError(QString());
        return true;
    }

    Q_INVOKABLE bool exists(const QString &path) const {
        return QFileInfo::exists(path);
    }

signals:
    void lastErrorChanged();

private:
    void setError(const QString &error) {
        if (m_lastError != error) {
            m_lastError = error;
            emit lastErrorChanged();
        }
    }

    QString m_lastError;
};

int main(int argc, char *argv[]) {
    QGuiApplication app(argc, argv);
    QGuiApplication::setApplicationName(
        QStringLiteral("djank-animation-editor"));
    QGuiApplication::setOrganizationName(QStringLiteral("KoollooK"));

    const QString sourceDir =
        QStringLiteral(DJANK_EDITOR_SOURCE_DIR);
    QString choreoPath = QDir(sourceDir).filePath(
        QStringLiteral("../animations/minimize-drag.choreo.json"));
    QString posesDir;
    QString qmlPath;

    const QStringList args = app.arguments().mid(1);
    for (int i = 0; i < args.size(); ++i) {
        const QString arg = args.at(i);
        if (arg == QStringLiteral("--poses") && i + 1 < args.size()) {
            posesDir = args.at(++i);
        } else if (arg == QStringLiteral("--qml")
                   && i + 1 < args.size()) {
            qmlPath = args.at(++i);
        } else if (arg == QStringLiteral("--help")
                   || arg == QStringLiteral("-h")) {
            qInfo("usage: djank-animation-editor [CHOREO.json] "
                  "[--poses DIR] [--qml PATH]");
            return 0;
        } else if (!arg.startsWith(QLatin1Char('-'))) {
            choreoPath = arg;
        }
    }
    choreoPath = QFileInfo(choreoPath).absoluteFilePath();
    if (posesDir.isEmpty()) {
        // animations/<id>.choreo.json -> ../poses next to animations/
        posesDir = QFileInfo(choreoPath)
                       .absoluteDir()
                       .filePath(QStringLiteral("../poses"));
    }
    posesDir = QFileInfo(posesDir).absoluteFilePath();

    FileIO fileIO;
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty(
        QStringLiteral("fileIO"), &fileIO);
    engine.rootContext()->setContextProperty(
        QStringLiteral("initialFile"), choreoPath);
    engine.rootContext()->setContextProperty(
        QStringLiteral("posesDir"), posesDir);

    const QUrl url = qmlPath.isEmpty()
        ? QUrl(QStringLiteral("qrc:/qml/Main.qml"))
        : QUrl::fromLocalFile(QFileInfo(qmlPath).absoluteFilePath());
    QObject::connect(
        &engine, &QQmlApplicationEngine::objectCreationFailed, &app,
        []() { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.load(url);
    if (engine.rootObjects().isEmpty()) {
        return 1;
    }
    return app.exec();
}

#include "main.moc"
