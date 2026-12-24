// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Rait Liiv
//
// koollook-djank-mascot -- DJänk mascot layer-shell helper (phase 1,
// mascot half of the window-drag animation; see ../README.md and the
// research notes kwin.md section 6.1 / plasma-helper.md section 5).
//
// A small pre-running Qt6/QML daemon. The companion KWin script calls
// Play(...) over D-Bus at the same moment the JS effect starts the
// window timeline; the mascot entrance phase is the synchronisation
// slack (the window does not move until the grab phase), so D-Bus +
// surface-configure latency hides inside entranceMs.
//
// Guarantees this process is built around:
//   * never steals focus (layer-shell keyboard interactivity none;
//     Qt::WindowDoesNotAcceptFocus in the fallback window too),
//   * click-through (empty Wayland input region; no MouseArea input),
//   * reduced motion respected (kdeglobals AnimationDurationFactor
//     == 0 collapses every phase duration to 0),
//   * degrades, never breaks the desktop: no LayerShellQt at build
//     time -> plain frameless transparent always-on-top window plus a
//     loud runtime warning; missing poses -> empty image, timeline
//     still runs and finishes.
//
// D-Bus: service org.koollook.DjankMascot,
//        object  /org/koollook/DjankMascot,
//        interface org.koollook.DjankMascot
//   Play(transition, edge, grabX, grabY, entranceMs, grabMs, dragMs,
//        sunglasses), Ping() -> bool, Stop()
// grabX/grabY are output-local logical pixels of the titlebar grab
// point (the screen containing the point, in global coordinates, is
// picked when one matches; see MascotController::play()).

#include <QCoreApplication>
#include <QDBusAbstractAdaptor>
#include <QDBusConnection>
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QHash>
#include <QObject>
#include <QQmlApplicationEngine>
#include <QQuickWindow>
#include <QRegion>
#include <QScreen>
#include <QSettings>
#include <QStandardPaths>
#include <QString>
#include <QTimer>
#include <QUrl>
#include <QWindow>
#include <QtGlobal>

#ifdef KOOLLOOK_HAVE_LAYERSHELL
// NOTE(verify on Queen/Castle): header path and every enum/method name
// in configureLayerShell() below must be checked against the installed
// LayerShellQt headers (/usr/include/LayerShellQt/window.h). All
// LayerShellQt use is isolated in that one function so correcting an
// API name is a one-place fix.
#include <LayerShellQt/Window>
#endif

namespace {

constexpr auto kServiceName = "org.koollook.DjankMascot";
constexpr auto kObjectPath = "/org/koollook/DjankMascot";

// Reduced motion, Plasma-wide: kdeglobals [KDE]
// AnimationDurationFactor == 0 is the "Instant" animation speed, i.e.
// the desktop's reduced-motion signal. Read fresh on every Play so
// toggling the setting works without restarting the daemon. A missing
// key/file means normal motion (factor 1).
bool reducedMotion()
{
    const QString kdeglobals =
        QDir(QStandardPaths::writableLocation(
                 QStandardPaths::ConfigLocation))
            .filePath(QStringLiteral("kdeglobals"));
    QSettings settings(kdeglobals, QSettings::IniFormat);
    settings.beginGroup(QStringLiteral("KDE"));
    const double factor =
        settings.value(QStringLiteral("AnimationDurationFactor"), 1.0)
            .toDouble();
    settings.endGroup();
    return factor <= 0.0;
}

// Pose directory resolution, first existing directory wins:
//   1. --pose-dir DIR (explicit; used even if it does not exist yet,
//      so a deploy that creates it later still works),
//   2. ../poses relative to the executable (repo layout:
//      shared/djank-animation/mascot/build/koollook-djank-mascot
//      with poses in shared/djank-animation/poses -- run from build/
//      via ../poses, or an installed bin/ next to a poses/ sibling),
//   3. ../share/koollook/djank-animation/poses relative to the
//      executable (installed layout: bin/ + share/),
//   4. XDG data: $XDG_DATA_HOME/koollook/djank-animation/poses
//      (default ~/.local/share/koollook/djank-animation/poses),
//   5. ../poses and ./poses relative to the working directory
//      (running from mascot/ or mascot/build/ during development).
// If none exists, the XDG path is returned and a warning printed:
// the timeline still runs, the mascot image is simply empty.
QString resolvePoseDir(const QString &explicitDir)
{
    if (!explicitDir.isEmpty()) {
        return QFileInfo(explicitDir).absoluteFilePath();
    }
    const QString exeDir = QCoreApplication::applicationDirPath();
    const QString xdgDir =
        QDir(QStandardPaths::writableLocation(
                 QStandardPaths::GenericDataLocation))
            .filePath(QStringLiteral("koollook/djank-animation/poses"));
    const QStringList candidates = {
        QDir(exeDir).filePath(QStringLiteral("../poses")),
        QDir(exeDir).filePath(
            QStringLiteral("../share/koollook/djank-animation/poses")),
        xdgDir,
        QDir::current().filePath(QStringLiteral("../poses")),
        QDir::current().filePath(QStringLiteral("poses")),
    };
    for (const QString &candidate : candidates) {
        const QString clean = QDir::cleanPath(candidate);
        if (QFileInfo(clean).isDir()) {
            return clean;
        }
    }
    qWarning("koollook-djank-mascot: no pose directory found "
             "(looked in ../poses next to the executable and %s); "
             "mascot will be invisible. Use --pose-dir DIR.",
             qPrintable(xdgDir));
    return xdgDir;
}

#ifdef KOOLLOOK_HAVE_LAYERSHELL
// THE one place LayerShellQt is touched. Verify every name here
// against the installed headers before trusting a build:
//   LayerShellQt::Window::get(QWindow*),
//   setLayer(LayerOverlay), setAnchors(Anchors flags AnchorTop /
//   AnchorBottom / AnchorLeft / AnchorRight), setExclusiveZone(int),
//   setKeyboardInteractivity(KeyboardInteractivityNone).
//
// Anchoring all four edges stretches the surface over the whole
// output, so QML coordinates are output-local pixels and the mascot
// moves inside the surface -- no margin/reconfigure round-trips
// mid-animation. exclusiveZone -1: reserve no space, ignore other
// surfaces' exclusive zones (panels must not push DJänk around).
// KeyboardInteractivityNone: the surface can never take keyboard
// focus -- the never-steal-focus guarantee.
void configureLayerShell(QWindow *window)
{
    LayerShellQt::Window *layerWindow =
        LayerShellQt::Window::get(window);
    if (layerWindow == nullptr) {
        qWarning("koollook-djank-mascot: LayerShellQt::Window::get "
                 "returned null; falling back to a plain window "
                 "(Wayland positioning not guaranteed).");
        return;
    }
    layerWindow->setLayer(LayerShellQt::Window::LayerOverlay);
    layerWindow->setAnchors(LayerShellQt::Window::AnchorTop
                            | LayerShellQt::Window::AnchorBottom
                            | LayerShellQt::Window::AnchorLeft
                            | LayerShellQt::Window::AnchorRight);
    layerWindow->setExclusiveZone(-1);
    layerWindow->setKeyboardInteractivity(
        LayerShellQt::Window::KeyboardInteractivityNone);
}
#else
void configureLayerShell(QWindow *window)
{
    Q_UNUSED(window)
    // Fallback build (no LayerShellQt): the window flags set in
    // MascotController already give a frameless, transparent,
    // always-on-top, focus-refusing window, but on Wayland a plain
    // toplevel cannot be positioned or anchored by the client -- the
    // compositor decides where it lands. Warn once per Play so the
    // degraded mode is never silent.
    qWarning("koollook-djank-mascot: built without LayerShellQt; "
             "using a plain frameless transparent always-on-top "
             "window. Wayland positioning needs layer-shell -- "
             "install layer-shell-qt and rebuild for the real "
             "overlay surface.");
}
#endif

} // namespace

// Owns the QML window and the playback lifecycle. D-Bus calls land in
// MascotAdaptor below and forward here; --test-play calls play()
// directly.
class MascotController : public QObject
{
    Q_OBJECT
public:
    MascotController(QQuickWindow *window, QObject *root, int sizePx,
                     bool quitAfterPlay, QObject *parent = nullptr)
        : QObject(parent)
        , m_window(window)
        , m_root(root)
        , m_sizePx(sizePx)
        , m_quitAfterPlay(quitAfterPlay)
    {
        // Safety net: if QML ever fails to report completion, do not
        // leave a fullscreen transparent surface up forever.
        m_hideTimer.setSingleShot(true);
        connect(&m_hideTimer, &QTimer::timeout, this,
                &MascotController::hide);
        connect(m_root, SIGNAL(playbackFinished()), this,
                SLOT(onPlaybackFinished()));
    }

    void play(const QString &transition, const QString &edge,
              int grabX, int grabY, int entranceMs, int grabMs,
              int dragMs, bool sunglasses)
    {
        const bool reduced = reducedMotion();
        const int entrance = reduced ? 0 : qMax(0, entranceMs);
        const int grab = reduced ? 0 : qMax(0, grabMs);
        const int drag = reduced ? 0 : qMax(0, dragMs);

        // Pick the output containing the grab point (global logical
        // coordinates) when one matches; otherwise keep the current /
        // primary screen and treat the point as already output-local.
        // Phase-1 limitation: the Play signature carries no output
        // name, so this containment test is the whole multi-monitor
        // story -- verify on a real multi-output Queen/Castle setup.
        QScreen *screen = m_window->screen();
        int localX = grabX;
        int localY = grabY;
        for (QScreen *candidate : QGuiApplication::screens()) {
            const QRect geometry = candidate->geometry();
            if (geometry.contains(grabX, grabY)) {
                screen = candidate;
                localX = grabX - geometry.x();
                localY = grabY - geometry.y();
                break;
            }
        }
        if (screen != nullptr && m_window->screen() != screen) {
            m_window->hide();
            m_window->setScreen(screen);
        }
        if (screen != nullptr) {
            const QRect geometry = screen->geometry();
            m_window->setGeometry(geometry);
        }

        configureLayerShell(m_window);

        // Click-through: on Wayland QWindow::setMask sets the input
        // region. A 1x1 region parked off-surface is effectively an
        // empty input region while staying a non-empty QRegion (an
        // empty region clears the mask in Qt, which would restore
        // full-surface input). NOTE(verify on Queen): confirm clicks
        // pass through everywhere, including over the mascot sprite.
        // Guarded to Wayland because on X11 the mask is also the
        // window shape and would clip painting.
        if (QGuiApplication::platformName().contains(
                QStringLiteral("wayland"), Qt::CaseInsensitive)) {
            m_window->setMask(QRegion(QRect(-2, -2, 1, 1)));
        }

        m_root->setProperty("transition", transition);
        m_root->setProperty("edge", edge);
        m_root->setProperty("grabX", localX);
        m_root->setProperty("grabY", localY);
        m_root->setProperty("entranceMs", entrance);
        m_root->setProperty("grabMs", grab);
        m_root->setProperty("dragMs", drag);
        m_root->setProperty("sunglasses", sunglasses);
        m_root->setProperty("reducedMotion", reduced);
        m_root->setProperty("mascotSize", m_sizePx);

        m_window->show();
        // Deliberately no requestActivate()/raise() focus calls: the
        // overlay layer puts DJänk above windows; focus must stay
        // exactly where the user left it.
        QMetaObject::invokeMethod(m_root, "play");
        m_hideTimer.start(entrance + grab + drag + 1000);
    }

    // Existing 5-second avatar animation corner cameo (waking /
    // working-waiting / making-something / milestone-level-up /
    // idle-connecting / djank-wink). Bounded loops mirror
    // avatar-animations.json; reduced motion shows nothing.
    void playAvatar(const QString &animation)
    {
        static const QHash<QString, int> loops = {
            {QStringLiteral("waking"), 1},
            {QStringLiteral("working-waiting"), 2},
            {QStringLiteral("making-something"), 2},
            {QStringLiteral("milestone-level-up"), 1},
            {QStringLiteral("idle-connecting"), 1},
            {QStringLiteral("djank-wink"), 1},
        };
        if (!loops.contains(animation) || reducedMotion()) {
            return;
        }
        if (QScreen *screen = QGuiApplication::primaryScreen()) {
            m_window->setGeometry(screen->geometry());
        }
        configureLayerShell(m_window);
        if (QGuiApplication::platformName().contains(
                QStringLiteral("wayland"), Qt::CaseInsensitive)) {
            m_window->setMask(QRegion(QRect(-2, -2, 1, 1)));
        }
        m_root->setProperty("reducedMotion", false);
        m_root->setProperty("mascotSize", m_sizePx);
        m_window->show();
        QMetaObject::invokeMethod(m_root, "playAvatar",
                                  Q_ARG(QVariant, animation));
        m_hideTimer.start(loops.value(animation) * 5000 + 1500);
    }

    void stop()
    {
        QMetaObject::invokeMethod(m_root, "stopPlayback");
        hide();
    }

private slots:
    void onPlaybackFinished()
    {
        hide();
        if (m_quitAfterPlay) {
            QCoreApplication::quit();
        }
    }

    void hide()
    {
        m_hideTimer.stop();
        m_window->hide();
    }

private:
    QQuickWindow *m_window;
    QObject *m_root;
    int m_sizePx;
    bool m_quitAfterPlay;
    QTimer m_hideTimer;
};

// Handwritten D-Bus adaptor (no qdbusxml2cpp dependency). The method
// signatures must match org.koollook.DjankMascot.xml and the KWin
// script's callDBus expectation:
//   Play(s transition, s edge, i grabX, i grabY, i entranceMs,
//        i grabMs, i dragMs, b sunglasses)
//   Ping() -> b
//   Stop()
class MascotAdaptor : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.koollook.DjankMascot")
public:
    MascotAdaptor(MascotController *controller, QObject *parent)
        : QDBusAbstractAdaptor(parent)
        , m_controller(controller)
    {
    }

public slots:
    void Play(const QString &transition, const QString &edge,
              int grabX, int grabY, int entranceMs, int grabMs,
              int dragMs, bool sunglasses)
    {
        m_controller->play(transition, edge, grabX, grabY, entranceMs,
                           grabMs, dragMs, sunglasses);
    }

    void PlayAvatar(const QString &animation)
    {
        m_controller->playAvatar(animation);
    }

    bool Ping()
    {
        return true;
    }

    void Stop()
    {
        m_controller->stop();
    }

private:
    MascotController *m_controller;
};

namespace {

void printHelp()
{
    qInfo("Usage: koollook-djank-mascot [options]\n"
          "\n"
          "DJänk mascot layer-shell helper. Pre-running daemon;\n"
          "the KWin script drives it over D-Bus:\n"
          "  service   org.koollook.DjankMascot\n"
          "  object    /org/koollook/DjankMascot\n"
          "  interface org.koollook.DjankMascot\n"
          "  Play(transition, edge, grabX, grabY, entranceMs,\n"
          "       grabMs, dragMs, sunglasses), PlayAvatar(animation),\n"
          "       Ping(), Stop()\n"
          "\n"
          "Options:\n"
          "  --pose-dir DIR  pose SVGs (peek/grab/drag[-sunglasses].svg)\n"
          "                  default: ../poses next to the executable,\n"
          "                  else XDG data koollook/djank-animation/poses\n"
          "  --size PX       mascot size in logical pixels (default 192)\n"
          "  --test-play     play once (bottom edge, screen centre)\n"
          "                  and exit; Queen smoke test\n"
          "  --help          this text\n");
}

} // namespace

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    QCoreApplication::setOrganizationName(QStringLiteral("KoollooK"));
    QCoreApplication::setApplicationName(
        QStringLiteral("koollook-djank-mascot"));
    QCoreApplication::setApplicationVersion(QStringLiteral("0.1.0"));
    // The window is hidden between plays; closing/hiding it must not
    // end the daemon.
    QGuiApplication::setQuitOnLastWindowClosed(false);

    QString poseDirArg;
    int sizePx = 192;
    bool testPlay = false;
    const QStringList args = QCoreApplication::arguments();
    for (int i = 1; i < args.size(); ++i) {
        const QString &arg = args.at(i);
        if (arg == QStringLiteral("--help")
            || arg == QStringLiteral("-h")) {
            printHelp();
            return 0;
        }
        if (arg == QStringLiteral("--test-play")) {
            testPlay = true;
        } else if (arg == QStringLiteral("--pose-dir")
                   && i + 1 < args.size()) {
            poseDirArg = args.at(++i);
        } else if (arg.startsWith(QStringLiteral("--pose-dir="))) {
            poseDirArg = arg.mid(QStringLiteral("--pose-dir=").size());
        } else if (arg == QStringLiteral("--size")
                   && i + 1 < args.size()) {
            sizePx = args.at(++i).toInt();
        } else if (arg.startsWith(QStringLiteral("--size="))) {
            sizePx = arg.mid(QStringLiteral("--size=").size()).toInt();
        } else {
            qWarning("koollook-djank-mascot: unknown argument %s "
                     "(see --help)",
                     qPrintable(arg));
            return 2;
        }
    }
    sizePx = qBound(32, sizePx, 1024);

    const QString poseDir = resolvePoseDir(poseDirArg);

    QQmlApplicationEngine engine;
    engine.load(QUrl(QStringLiteral("qrc:/qml/Main.qml")));
    if (engine.rootObjects().isEmpty()) {
        qWarning("koollook-djank-mascot: failed to load "
                 "qrc:/qml/Main.qml");
        return 1;
    }
    QObject *root = engine.rootObjects().constFirst();
    auto *window = qobject_cast<QQuickWindow *>(root);
    if (window == nullptr) {
        qWarning("koollook-djank-mascot: QML root is not a Window");
        return 1;
    }

    // Fallback-window shape (also harmless under layer-shell, where
    // the compositor owns placement): frameless, transparent (QML
    // color), always on top, never accepts focus, no taskbar entry.
    window->setFlags(Qt::FramelessWindowHint
                     | Qt::WindowStaysOnTopHint | Qt::Tool
                     | Qt::WindowDoesNotAcceptFocus);
    window->setColor(Qt::transparent);
    if (QScreen *screen = QGuiApplication::primaryScreen()) {
        window->setGeometry(screen->geometry());
    }

    root->setProperty(
        "poseDir",
        QUrl::fromLocalFile(poseDir + QLatin1Char('/')).toString());
    root->setProperty("mascotSize", sizePx);
    // Avatar animations sit beside poses in the installed bundle
    // (../avatar from poses/), else XDG bundle avatar dir.
    QString avatarDir = QDir(poseDir).filePath(QStringLiteral("../avatar"));
    if (!QDir(avatarDir).exists()) {
        avatarDir = QDir(QStandardPaths::writableLocation(
                             QStandardPaths::GenericDataLocation))
                        .filePath(QStringLiteral(
                            "koollook/djank-animation/avatar"));
    }
    root->setProperty(
        "avatarDir",
        QUrl::fromLocalFile(QFileInfo(avatarDir).absoluteFilePath()
                            + QLatin1Char('/'))
            .toString());

    MascotController controller(window, root, sizePx, testPlay);

    // D-Bus registration. A second instance must not fight the first
    // for the name: if registration fails we are almost certainly a
    // duplicate, so exit (except --test-play, which is a smoke test
    // and should still show the mascot once).
    QObject serviceObject;
    auto *adaptor = new MascotAdaptor(&controller, &serviceObject);
    Q_UNUSED(adaptor)
    QDBusConnection bus = QDBusConnection::sessionBus();
    const bool objectOk = bus.registerObject(
        QString::fromLatin1(kObjectPath), &serviceObject,
        QDBusConnection::ExportAdaptors);
    const bool serviceOk =
        bus.registerService(QString::fromLatin1(kServiceName));
    if (!objectOk || !serviceOk) {
        qWarning("koollook-djank-mascot: could not register %s on "
                 "the session bus (already running?)",
                 kServiceName);
        if (!testPlay) {
            return 1;
        }
    }

    if (testPlay) {
        // One bottom-edge play at screen centre, then quit on
        // playbackFinished. Grab point a third down the screen so
        // the entrance travel is clearly visible.
        QTimer::singleShot(300, &controller, [&controller]() {
            int grabX = 640;
            int grabY = 360;
            if (QScreen *screen = QGuiApplication::primaryScreen()) {
                const QRect geometry = screen->geometry();
                grabX = geometry.x() + geometry.width() / 2;
                grabY = geometry.y() + geometry.height() / 3;
            }
            controller.play(QStringLiteral("close"),
                            QStringLiteral("bottom"), grabX, grabY,
                            450, 250, 600, false);
        });
    }

    return QGuiApplication::exec();
}

#include "main.moc"
