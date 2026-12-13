cmake_minimum_required(VERSION 3.16)
project(HatsuyukiSakuraMac LANGUAGES C CXX OBJCXX)

if(NOT APPLE OR NOT CMAKE_SYSTEM_NAME STREQUAL "Darwin")
    message(FATAL_ERROR "Hatsuyuki Sakura macOS wrapper requires macOS (Darwin).")
endif()

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_OBJCXX_STANDARD 17)
set(CMAKE_OBJCXX_STANDARD_REQUIRED ON)

# Embedded artemis-compat backend defaults (explicit on macOS desktop:
# upstream AUTO selects HEADLESS graphics and NULL audio).
set(ARTC_GRAPHICS_BACKEND "DESKTOP_GL" CACHE STRING "Renderer: AUTO, HEADLESS, GLES or DESKTOP_GL")
set(ARTC_AUDIO_BACKEND "APPLE" CACHE STRING "Audio: AUTO, OPENSL, OHAUDIO, APPLE or NULL")
set(ARTC_ENABLE_FFMPEG ON CACHE BOOL "Decode Artemis movies with FFmpeg")
set(ARTC_BUILD_CLI OFF CACHE BOOL "Build host CLI test tool (artc)")
set(ARTC_BUILD_TESTS OFF CACHE BOOL "Build the host regression suite")
set(ARTC_BUILD_MAC_HOST OFF CACHE BOOL "Build the upstream macOS GL host")

set(ARTEMIS_COMPAT_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../third_party/artemis-compat"
    CACHE PATH "Path to SIRENA-Core/artemis-compat checkout")
if(NOT EXISTS "${ARTEMIS_COMPAT_DIR}/CMakeLists.txt")
    message(FATAL_ERROR
        "artemis-compat not found at ${ARTEMIS_COMPAT_DIR}. "
        "Clone SIRENA-Core/artemis-compat and apply patches/ first.")
endif()

add_subdirectory("${ARTEMIS_COMPAT_DIR}" "${CMAKE_BINARY_DIR}/artemis-compat")

if(ARTC_ENABLE_FFMPEG AND NOT ARTC_FFMPEG_FOUND AND NOT FFMPEG_FOUND)
    message(FATAL_ERROR
        "ARTC_ENABLE_FFMPEG=ON but FFmpeg was not found by pkg-config. "
        "Set PKG_CONFIG_PATH=/opt/homebrew/lib/pkgconfig and CMAKE_PREFIX_PATH=/opt/homebrew.")
endif()

# Suppress macOS OpenGL 2.1 deprecation noise in the embedded core when using DESKTOP_GL.
if(ARTC_GRAPHICS_BACKEND STREQUAL "DESKTOP_GL")
    target_compile_options(artemis_core PRIVATE -Wno-deprecated-declarations)
endif()

# Optional locally-extracted .icns icon (never committed to source control).
set(HATSUYUKI_ICON_FILE "" CACHE FILEPATH "Optional path to locally generated AppIcon.icns")
if(NOT HATSUYUKI_ICON_FILE AND EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/../build/icon/AppIcon.icns")
    set(HATSUYUKI_ICON_FILE "${CMAKE_CURRENT_SOURCE_DIR}/../build/icon/AppIcon.icns")
endif()

set(BUNDLE_EXECUTABLE_NAME "HatsuyukiSakura")
set(BUNDLE_DISPLAY_NAME "Hatsuyuki Sakura")
set(BUNDLE_IDENTIFIER "org.hatsukisakura.macos")
set(BUNDLE_VERSION_SHORT "1.0.0")
set(BUNDLE_VERSION_BUILD "1")
set(BUNDLE_MIN_MACOS "12.0")

configure_file(
    "${CMAKE_CURRENT_SOURCE_DIR}/Info.plist.in"
    "${CMAKE_CURRENT_BINARY_DIR}/Info.plist"
    @ONLY
)

set(APP_SOURCES
    src/main.mm
    src/AppDelegate.h
    src/AppDelegate.mm
    src/EngineHost.h
    src/EngineHost.mm
    src/GameView.h
    src/GameView.mm
    src/InputMap.h
    src/InputMap.mm
    src/Paths.h
    src/Paths.mm
)

set(APP_RESOURCES "")
if(HATSUYUKI_ICON_FILE AND EXISTS "${HATSUYUKI_ICON_FILE}")
    message(STATUS "Bundling local AppIcon: ${HATSUYUKI_ICON_FILE}")
    list(APPEND APP_RESOURCES "${HATSUYUKI_ICON_FILE}")
    set_source_files_properties("${HATSUYUKI_ICON_FILE}" PROPERTIES
        MACOSX_PACKAGE_LOCATION "Resources"
    )
else()
    message(STATUS "No local AppIcon.icns found (run app/scripts/make_icon.sh to generate one).")
endif()

add_executable(HatsuyukiSakura MACOSX_BUNDLE
    ${APP_SOURCES}
    ${APP_RESOURCES}
)

set_target_properties(HatsuyukiSakura PROPERTIES
    OUTPUT_NAME "${BUNDLE_EXECUTABLE_NAME}"
    MACOSX_BUNDLE_INFO_PLIST "${CMAKE_CURRENT_BINARY_DIR}/Info.plist"
    RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/_stage"
)

target_include_directories(HatsuyukiSakura PRIVATE
    "${CMAKE_CURRENT_SOURCE_DIR}/src"
    "${ARTEMIS_COMPAT_DIR}/src"
)

target_compile_definitions(HatsuyukiSakura PRIVATE
    GL_SILENCE_DEPRECATION=1
)

target_compile_options(HatsuyukiSakura PRIVATE
    -Wall
    -Wextra
    -Wno-deprecated-declarations
    -fobjc-arc
)

target_link_libraries(HatsuyukiSakura PRIVATE
    artemis::core
    "-framework Cocoa"
    "-framework OpenGL"
    "-framework QuartzCore"
    "-framework CoreAudio"
    "-framework AudioToolbox"
    "-framework AVFoundation"
    "-framework Foundation"
)

# Assemble the final "Hatsuyuki Sakura.app" bundle with executable "HatsuyukiSakura".
set(FINAL_APP_BUNDLE "${CMAKE_BINARY_DIR}/${BUNDLE_DISPLAY_NAME}.app")
add_custom_command(TARGET HatsuyukiSakura POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E rm -rf "${FINAL_APP_BUNDLE}"
    COMMAND ${CMAKE_COMMAND} -E copy_directory "$<TARGET_BUNDLE_DIR:HatsuyukiSakura>" "${FINAL_APP_BUNDLE}"
    COMMENT "Assembling ${BUNDLE_DISPLAY_NAME}.app"
)
