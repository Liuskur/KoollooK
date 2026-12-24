# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
# DJänk mascot layer-shell helper (phase-1 mascot half).
# Build: cmake -B build -DCMAKE_BUILD_TYPE=Release && cmake --build build
cmake_minimum_required(VERSION 3.21)
project(koollook-djank-mascot VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_AUTOMOC ON)

include(GNUInstallDirs)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Qml Quick DBus)

qt_add_executable(koollook-djank-mascot
    src/main.cpp
)

# QML embedded as a resource; main.cpp loads qrc:/qml/Main.qml.
qt_add_resources(koollook-djank-mascot "djank-mascot-qml"
    PREFIX "/"
    FILES
        qml/Main.qml
        qml/AvatarPlayer.qml
)

target_link_libraries(koollook-djank-mascot PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Qml
    Qt6::Quick
    Qt6::DBus
)

# Optional LayerShellQt (wlr-layer-shell via KDE's Qt integration).
# With it, the mascot is a true overlay layer surface: anchored to the
# output, above panels, keyboard interactivity none, click-through.
# Without it the app still builds and runs as a plain frameless
# transparent always-on-top window, but Wayland gives such a window no
# positioning/anchoring guarantee -- see the runtime warning in
# src/main.cpp and "Fallback behaviour" in README.md.
# NOTE(verify on Queen/Castle): CMake package name, imported target
# name and header path below are from LayerShellQt upstream convention
# (package LayerShellQt, target LayerShellQt::Interface, header
# <LayerShellQt/Window>); confirm against the installed package, e.g.
#   pacman -Ql layer-shell-qt | grep -E 'cmake|include'
find_package(LayerShellQt QUIET)
if(LayerShellQt_FOUND)
    if(TARGET LayerShellQt::Interface)
        set(KOOLLOOK_LAYER_SHELL_TARGET LayerShellQt::Interface)
    elseif(TARGET LayerShellQt::LayerShellQt)
        set(KOOLLOOK_LAYER_SHELL_TARGET LayerShellQt::LayerShellQt)
    endif()
endif()
if(KOOLLOOK_LAYER_SHELL_TARGET)
    message(STATUS "LayerShellQt found (${KOOLLOOK_LAYER_SHELL_TARGET}): "
                   "building with layer-shell overlay support")
    target_compile_definitions(koollook-djank-mascot PRIVATE
        KOOLLOOK_HAVE_LAYERSHELL)
    target_link_libraries(koollook-djank-mascot PRIVATE
        ${KOOLLOOK_LAYER_SHELL_TARGET})
else()
    message(WARNING "LayerShellQt not found: building fallback plain "
                    "frameless transparent always-on-top window. "
                    "Wayland positioning/anchoring will NOT be "
                    "guaranteed; install layer-shell-qt for the "
                    "real overlay surface.")
endif()

install(TARGETS koollook-djank-mascot
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
)
install(FILES org.koollook.DjankMascot.xml
    DESTINATION ${CMAKE_INSTALL_DATADIR}/dbus-1/interfaces
)
# D-Bus activation template: Exec=/usr/bin/... in the file; the deploy
# script rewrites it for user-local installs (~/.local/bin). Installing
# this file alone does not enable anything until it lands in a
# dbus-1/services directory the session bus searches.
install(FILES org.koollook.DjankMascot.service
    DESTINATION ${CMAKE_INSTALL_DATADIR}/dbus-1/services
)
# systemd user unit template, opt-in: installed here for packaging,
# enabled only by an explicit `systemctl --user enable` (deploy script
# elsewhere owns that decision; nothing auto-enables from this build).
install(FILES koollook-djank-mascot.service
    DESTINATION ${CMAKE_INSTALL_LIBDIR}/systemd/user
)
install(FILES README.md
    DESTINATION ${CMAKE_INSTALL_DATADIR}/doc/koollook-djank-mascot
)
