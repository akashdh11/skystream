# The Flutter tooling requires that developers have CMake 3.10 or later
# installed. You should not increase this version, as doing so will cause
# the plugin to fail to compile for some customers of the plugin.
cmake_minimum_required(VERSION 3.10)

# There is nothing to compile: this puts libmpv.so.2 into the bundle's lib/.
project(sky_player_mpv LANGUAGES NONE)

set(SKY_PLAYER_MPV_SYSTEM linux)
if(FLUTTER_TARGET_PLATFORM STREQUAL "linux-x64")
  set(SKY_PLAYER_MPV_ARCH x86_64)
elseif(FLUTTER_TARGET_PLATFORM STREQUAL "linux-arm64")
  set(SKY_PLAYER_MPV_ARCH aarch64)
else()
  message(FATAL_ERROR
    "sky_player_mpv has no libmpv for '${FLUTTER_TARGET_PLATFORM}'.")
endif()
set(SKY_PLAYER_MPV_NAME libmpv.so.2)
string(CONCAT SKY_PLAYER_MPV_WITHOUT "the app would play with the system's "
  "libmpv.so.2, which has to be from mpv 0.42 or newer.")
include("${CMAKE_CURRENT_SOURCE_DIR}/../cmake/bundled_libmpv.cmake")

# List of absolute paths to libraries that should be bundled with the plugin.
set(sky_player_mpv_bundled_libraries
  "${SKY_PLAYER_MPV_LIBRARY}"
  PARENT_SCOPE
)
