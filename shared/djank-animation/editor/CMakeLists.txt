# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
# DJänk animation timeline editor: Qt6 Quick/QML, C++23.
# Build: cmake -S . -B build && cmake --build build
cmake_minimum_required(VERSION 3.21)
project(djank-animation-editor VERSION 1.0.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Gui Qml Quick)

qt_add_executable(djank-animation-editor
    src/main.cpp
)

# QML + JS logic embedded as resources; --qml PATH overrides at
# runtime for editing the UI without rebuilding.
qt_add_resources(djank-animation-editor "djank-editor-qml"
    PREFIX "/"
    FILES
        qml/Main.qml
        qml/AvatarPlayer.qml
        qml/choreo.js
)

target_compile_definitions(djank-animation-editor PRIVATE
    DJANK_EDITOR_SOURCE_DIR="${CMAKE_CURRENT_SOURCE_DIR}"
)

target_link_libraries(djank-animation-editor PRIVATE
    Qt6::Gui
    Qt6::Qml
    Qt6::Quick
)

install(TARGETS djank-animation-editor
    RUNTIME DESTINATION bin
)
