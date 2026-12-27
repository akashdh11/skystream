# Project-level configuration.
cmake_minimum_required(VERSION 3.13)
project(runner LANGUAGES CXX)

# The name of the executable created for the application. Change this to change
# the on-disk name of your application.
set(BINARY_NAME "skystream")

# The channel (overview §3.1), read the way AppChannel.resolve() reads it: --dart-define=SKYSTREAM_CHANNEL
# decides, and without it --flavor. flutter_tools writes both into flutter/ephemeral/generated_config.cmake:
# DART_DEFINES, one base64 entry per define (flutter_tools/lib/src/build_info.dart:1140-1156), and
# set(FLUTTER_APP_FLAVOR "<flavor>" PARENT_SCOPE) (flutter_tools/lib/src/cmake.dart:115-117).
# base64("SKYSTREAM_CHANNEL=") is the first token below: it is 18 bytes, so every such define with a value
# starts with it. base64("SKYSTREAM_CHANNEL=preview") is the second.
# A config that names neither stops the build, so that no build takes production's identity and data unasked:
# every desktop build names its channel, as Android, iOS and macOS builds name their flavor. With no config yet,
# as before flutter_tools has written one, the build stays production.
set(SKYSTREAM_PREVIEW FALSE)
set(_flutter_config "${CMAKE_CURRENT_SOURCE_DIR}/flutter/ephemeral/generated_config.cmake")
if(EXISTS "${_flutter_config}")
  file(READ "${_flutter_config}" _flutter_config_text)
  if(_flutter_config_text MATCHES "[=,]U0tZU1RSRUFNX0NIQU5ORUw9[A-Za-z0-9+/]")
    if(_flutter_config_text MATCHES "[=,]U0tZU1RSRUFNX0NIQU5ORUw9cHJldmlldw==[,\"]")
      set(SKYSTREAM_PREVIEW TRUE)
    endif()
  elseif(_flutter_config_text MATCHES "set\\(FLUTTER_APP_FLAVOR \"preview\"")
    set(SKYSTREAM_PREVIEW TRUE)
  elseif(NOT _flutter_config_text MATCHES "set\\(FLUTTER_APP_FLAVOR ")
    message(FATAL_ERROR "SkyStream desktop builds name their channel: --flavor preview for development, or --dart-define=SKYSTREAM_CHANNEL=production for a release.")
  endif()
endif()

# The unique GTK application identifier for this application. See:
# https://wiki.gnome.org/HowDoI/ChooseApplicationID
# It names the app's data and cache folders and its keyring entries, so a
# preview build has its own and never touches production's. Production's
# comes first: flutter_tools reads the first set(APPLICATION_ID …) line of this
# file, and BINARY_NAME above stays one literal line for the same reason.
set(APPLICATION_ID "dev.akash.skystream")
set(SKYSTREAM_TITLE "SkyStream")
if(SKYSTREAM_PREVIEW)
  set(APPLICATION_ID "dev.akash.skystream.preview")
  set(SKYSTREAM_TITLE "SkyStream Preview")
endif()

# Explicitly opt in to modern CMake behaviors to avoid warnings with recent
# versions of CMake.
cmake_policy(SET CMP0063 NEW)

# Load bundled libraries from the lib/ directory relative to the binary.
set(CMAKE_INSTALL_RPATH "$ORIGIN/lib")

# Root filesystem for cross-building.
if(FLUTTER_TARGET_PLATFORM_SYSROOT)
  set(CMAKE_SYSROOT ${FLUTTER_TARGET_PLATFORM_SYSROOT})
  set(CMAKE_FIND_ROOT_PATH ${CMAKE_SYSROOT})
  set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
  set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
  set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
  set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
endif()

# Define build configuration options.
if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
  set(CMAKE_BUILD_TYPE "Debug" CACHE
    STRING "Flutter build mode" FORCE)
  set_property(CACHE CMAKE_BUILD_TYPE PROPERTY STRINGS
    "Debug" "Profile" "Release")
endif()

# Compilation settings that should be applied to most targets.
#
# Be cautious about adding new options here, as plugin use this function by
# default. In most cases, you should add new options to specific targets instead
# of modifying this function.
function(APPLY_STANDARD_SETTINGS TARGET)
  target_compile_features(${TARGET} PUBLIC cxx_std_17)
  target_compile_options(${TARGET} PRIVATE -Wall -Werror)
  target_compile_options(${TARGET} PRIVATE "$<$<NOT:$<CONFIG:Debug>>:-O3>")
  target_compile_definitions(${TARGET} PRIVATE "$<$<NOT:$<CONFIG:Debug>>:NDEBUG>")
endfunction()

# Flutter library and tool build rules.
set(FLUTTER_MANAGED_DIR "${CMAKE_CURRENT_SOURCE_DIR}/flutter")
add_subdirectory(${FLUTTER_MANAGED_DIR})

# System-level dependencies.
find_package(PkgConfig REQUIRED)
pkg_check_modules(GTK REQUIRED IMPORTED_TARGET gtk+-3.0)
# GTK 3 brings it along, to build with and on every computer that runs the app.
pkg_check_modules(X11 REQUIRED IMPORTED_TARGET x11)

# Application build; see runner/CMakeLists.txt.
add_subdirectory("runner")

# Run the Flutter tool portions of the build. This must not be removed.
add_dependencies(${BINARY_NAME} flutter_assemble)

# Only the install-generated bundle's copy of the executable will launch
# correctly, since the resources must in the right relative locations. To avoid
# people trying to run the unbundled copy, put it in a subdirectory instead of
# the default top-level location.
set_target_properties(${BINARY_NAME}
  PROPERTIES
  RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/intermediates_do_not_run"
)


# Generated plugin build rules, which manage building the plugin and adding
# them to the application.
include(flutter/generated_plugins.cmake)


# === Installation ===
# By default, "installing" just makes a relocatable bundle in the build
# directory.
set(BUILD_BUNDLE_DIR "${PROJECT_BINARY_DIR}/bundle")
if(CMAKE_INSTALL_PREFIX_INITIALIZED_TO_DEFAULT)
  set(CMAKE_INSTALL_PREFIX "${BUILD_BUNDLE_DIR}" CACHE PATH "..." FORCE)
endif()

# Start with a clean build bundle directory every time.
install(CODE "
  file(REMOVE_RECURSE \"${BUILD_BUNDLE_DIR}/\")
  " COMPONENT Runtime)

set(INSTALL_BUNDLE_DATA_DIR "${CMAKE_INSTALL_PREFIX}/data")
set(INSTALL_BUNDLE_LIB_DIR "${CMAKE_INSTALL_PREFIX}/lib")

install(TARGETS ${BINARY_NAME} RUNTIME DESTINATION "${CMAKE_INSTALL_PREFIX}"
  COMPONENT Runtime)

install(FILES "${FLUTTER_ICU_DATA_FILE}" DESTINATION "${INSTALL_BUNDLE_DATA_DIR}"
  COMPONENT Runtime)

install(FILES "${FLUTTER_LIBRARY}" DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
  COMPONENT Runtime)

# The app's pictures for its windows under X11 (runner/my_application.cc).
foreach(size 32 48 64 128)
  install(FILES "${CMAKE_CURRENT_SOURCE_DIR}/packaging/icons/${size}.png"
    DESTINATION "${INSTALL_BUNDLE_DATA_DIR}/icons" COMPONENT Runtime)
endforeach()

foreach(bundled_library ${PLUGIN_BUNDLED_LIBRARIES})
  install(FILES "${bundled_library}"
    DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
    COMPONENT Runtime)
endforeach(bundled_library)

# Copy the native assets provided by the build.dart from all packages.
set(NATIVE_ASSETS_DIR "${PROJECT_BUILD_DIR}native_assets/linux/")
install(DIRECTORY "${NATIVE_ASSETS_DIR}"
   DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
   COMPONENT Runtime)

# Fully re-copy the assets directory on each build to avoid having stale files
# from a previous install.
set(FLUTTER_ASSET_DIR_NAME "flutter_assets")
install(CODE "
  file(REMOVE_RECURSE \"${INSTALL_BUNDLE_DATA_DIR}/${FLUTTER_ASSET_DIR_NAME}\")
  " COMPONENT Runtime)
install(DIRECTORY "${PROJECT_BUILD_DIR}/${FLUTTER_ASSET_DIR_NAME}"
  DESTINATION "${INSTALL_BUNDLE_DATA_DIR}" COMPONENT Runtime)

# Install the AOT library on non-Debug builds only.
if(NOT CMAKE_BUILD_TYPE MATCHES "Debug")
  install(FILES "${AOT_LIBRARY}" DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
    COMPONENT Runtime)
endif()
