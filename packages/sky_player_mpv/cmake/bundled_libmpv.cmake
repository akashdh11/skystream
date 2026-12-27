# For linux/CMakeLists.txt and windows/CMakeLists.txt: finds the libmpv that the
# app's bundle gets, and stops the build when it is a wrong one. They set
#   SKY_PLAYER_MPV_SYSTEM   linux or windows
#   SKY_PLAYER_MPV_ARCH     the processor
#   SKY_PLAYER_MPV_NAME     the library's file name
#   SKY_PLAYER_MPV_WITHOUT  what an app without the file does
# and SKY_PLAYER_MPV_LIBRARY is its path, or empty where there is none.
#
# .github/workflows/libmpv.yml builds the file, tool/fetch_libmpv.sh puts it into
# <system>/prebuilt/<arch>/.
set(SKY_PLAYER_MPV_DIR
  "${CMAKE_CURRENT_SOURCE_DIR}/prebuilt/${SKY_PLAYER_MPV_ARCH}")
set(SKY_PLAYER_MPV_LIBRARY "${SKY_PLAYER_MPV_DIR}/${SKY_PLAYER_MPV_NAME}")
set(sky_player_mpv_get "Get the right one with tool/fetch_libmpv.sh "
  "${SKY_PLAYER_MPV_SYSTEM}-${SKY_PLAYER_MPV_ARCH}.")
string(REPLACE "." "\\." sky_player_mpv_name "${SKY_PLAYER_MPV_NAME}")

# Set for a release: then the file has to be there, and from this very recipe.
if("$ENV{SKY_PLAYER_MPV_REQUIRE_BUNDLED}" STREQUAL "")
  set(sky_player_mpv_severity WARNING)
else()
  set(sky_player_mpv_severity FATAL_ERROR)
endif()

if(EXISTS "${SKY_PLAYER_MPV_LIBRARY}")
  file(STRINGS "${SKY_PLAYER_MPV_DIR}/SHA256SUMS" sky_player_mpv_sum
    REGEX " \\*?${sky_player_mpv_name}$")
  string(REGEX MATCH "^[0-9a-f]+" sky_player_mpv_sum "${sky_player_mpv_sum}")
  file(SHA256 "${SKY_PLAYER_MPV_LIBRARY}" sky_player_mpv_actual_sum)
  if(NOT sky_player_mpv_actual_sum STREQUAL sky_player_mpv_sum)
    message(FATAL_ERROR
      "${SKY_PLAYER_MPV_LIBRARY} does not match its SHA256SUMS "
      "(expected '${sky_player_mpv_sum}', got '${sky_player_mpv_actual_sum}').")
  endif()

  # SHA256SUMS came with the file, so it only shows damage. BUILDINFO says which
  # machine the file is for, and which scripts and patches it was built from.
  file(STRINGS "${SKY_PLAYER_MPV_DIR}/BUILDINFO" sky_player_mpv_for
    REGEX "^${sky_player_mpv_name} for ${SKY_PLAYER_MPV_ARCH}, ")
  if(NOT sky_player_mpv_for)
    message(FATAL_ERROR
      "${SKY_PLAYER_MPV_LIBRARY} is not for ${SKY_PLAYER_MPV_ARCH}.")
  endif()
  # As tool/libmpv_common.sh counts them.
  set(sky_player_mpv_tool "${CMAKE_CURRENT_SOURCE_DIR}/../tool")
  file(GLOB sky_player_mpv_patches RELATIVE "${sky_player_mpv_tool}"
    "${sky_player_mpv_tool}/patches/*.patch")
  list(SORT sky_player_mpv_patches)
  set(sky_player_mpv_recipe "")
  foreach(sky_player_mpv_file IN ITEMS
      "build_libmpv_${SKY_PLAYER_MPV_SYSTEM}.sh" libmpv_common.sh
      ${sky_player_mpv_patches})
    file(SHA256 "${sky_player_mpv_tool}/${sky_player_mpv_file}" sky_player_mpv_sum)
    string(APPEND sky_player_mpv_recipe
      "${sky_player_mpv_sum}  ${sky_player_mpv_file}\n")
  endforeach()
  string(SHA256 sky_player_mpv_recipe "${sky_player_mpv_recipe}")
  file(STRINGS "${SKY_PLAYER_MPV_DIR}/BUILDINFO" sky_player_mpv_built_from
    REGEX "^recipe ${sky_player_mpv_recipe}$")
  if(NOT sky_player_mpv_built_from)
    message(${sky_player_mpv_severity}
      "${SKY_PLAYER_MPV_LIBRARY} was built by another "
      "build_libmpv_${SKY_PLAYER_MPV_SYSTEM}.sh, or with other patches. "
      ${sky_player_mpv_get})
  endif()
else()
  message(${sky_player_mpv_severity}
    "${SKY_PLAYER_MPV_LIBRARY} is missing: ${SKY_PLAYER_MPV_WITHOUT} "
    ${sky_player_mpv_get})
  set(SKY_PLAYER_MPV_LIBRARY "")
endif()
