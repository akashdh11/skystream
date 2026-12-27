cmake_minimum_required(VERSION 3.13)
project(runner LANGUAGES CXX)

# Define the application target. To change its name, change BINARY_NAME in the
# top-level CMakeLists.txt, not the value here, or `flutter run` will no longer
# work.
#
# Any new source files that you add to the application should be added here.
add_executable(${BINARY_NAME}
  "main.cc"
  "my_application.cc"
  "${FLUTTER_MANAGED_DIR}/generated_plugin_registrant.cc"
)

# Apply the standard set of build settings. This can be removed for applications
# that need different build settings.
apply_standard_settings(${BINARY_NAME})

# Add preprocessor definitions for the application ID, the window title and,
# in a preview build, SKYSTREAM_PREVIEW (all from the top-level CMakeLists.txt).
add_definitions(-DAPPLICATION_ID="${APPLICATION_ID}")
add_definitions(-DSKYSTREAM_TITLE="${SKYSTREAM_TITLE}")
if(SKYSTREAM_PREVIEW)
  add_definitions(-DSKYSTREAM_PREVIEW=1)
endif()

# libgcc's unwinder has to be the first one the loader finds. Flutter's library
# exports ten functions of LLVM's own (_Unwind_RaiseException and others), and
# whichever comes first in the program's list of libraries is used by all of
# them. With Flutter's in front libstdc++ mixes the two, no C++ exception is
# caught any more, and the first one in a plugin ends the app: the secure store
# throws one on a computer without a key ring. A link option stands before every
# library, also before those of flutter/generated_plugins.cmake.
target_link_options(${BINARY_NAME} PRIVATE
  "LINKER:--push-state,--no-as-needed" "-lgcc_s" "LINKER:--pop-state")

# Add dependency libraries. Add any application-specific dependencies here.
target_link_libraries(${BINARY_NAME} PRIVATE flutter)
target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::GTK)
target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::X11)

target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}")
