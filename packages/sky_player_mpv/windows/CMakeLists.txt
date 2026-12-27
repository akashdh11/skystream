# The Flutter tooling requires that developers have a version of Visual Studio
# installed that includes CMake 3.14 or later. You should not increase this
# version, as doing so will cause the plugin to fail to compile for some
# customers of the plugin.
cmake_minimum_required(VERSION 3.14)

# There is nothing to compile: this puts libmpv-2.dll beside the program.
project(sky_player_mpv LANGUAGES NONE)

set(SKY_PLAYER_MPV_SYSTEM windows)
if(FLUTTER_TARGET_PLATFORM STREQUAL "windows-x64")
  set(SKY_PLAYER_MPV_ARCH x86_64)
else()
  message(FATAL_ERROR
    "sky_player_mpv has no libmpv for '${FLUTTER_TARGET_PLATFORM}'.")
endif()
set(SKY_PLAYER_MPV_NAME libmpv-2.dll)
set(SKY_PLAYER_MPV_WITHOUT "without it the app can't play anything.")
include("${CMAKE_CURRENT_SOURCE_DIR}/../cmake/bundled_libmpv.cmake")

# List of absolute paths to libraries that should be bundled with the plugin.
set(sky_player_mpv_bundled_libraries
  "${SKY_PLAYER_MPV_LIBRARY}"
  PARENT_SCOPE
)
