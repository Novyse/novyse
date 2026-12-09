# Deployment identity shared by linux/CMakeLists.txt and windows/CMakeLists.txt.
#
# Dart reads the branch from --dart-define=APP_BRANCH, which CMake cannot see.
# scripts/platform/common.sh exports the very same value as APP_BRANCH for every
# child process of the build, so the native runners resolve it from the
# environment and always match the identity compiled into the Dart code.
#
# Scanning global.dart for `const String branch = '...'` is not an option: the
# constant is built from String.fromEnvironment, so the scan silently fell back
# to development and shipped a dev-named runner in production builds.
#
# Usage:
#   set(GLOBAL_DART "<project>/lib/core/config/global.dart")
#   include("${CMAKE_CURRENT_SOURCE_DIR}/../cmake/dart_metadata.cmake")
#   novyse_resolve_branch(CURRENT_BRANCH)
#   novyse_load_dart_metadata()
#   novyse_extract_dart_meta("appName" "${CURRENT_BRANCH}" APP_NAME)

function(novyse_resolve_branch OUT_VAR)
  set(_branch "$ENV{APP_BRANCH}")
  if(NOT _branch)
    set(_branch "development")
  endif()
  if(NOT _branch STREQUAL "production" AND NOT _branch STREQUAL "development")
    message(FATAL_ERROR
      "APP_BRANCH='${_branch}' is not valid. Expected: development production")
  endif()
  set(${OUT_VAR} "${_branch}" PARENT_SCOPE)
endfunction()

function(novyse_load_dart_metadata)
  if(NOT GLOBAL_DART OR NOT EXISTS "${GLOBAL_DART}")
    message(FATAL_ERROR "Dart metadata not found: '${GLOBAL_DART}'")
  endif()
  file(READ "${GLOBAL_DART}" _content)
  string(REPLACE "\n" " " _flat "${_content}")
  string(REPLACE "\r" " " _flat "${_flat}")
  set(GLOBAL_DART_FLAT "${_flat}" PARENT_SCOPE)
endfunction()

function(novyse_extract_dart_meta VAR_NAME TARGET_BRANCH OUT_VAR)
  if(TARGET_BRANCH STREQUAL "production")
    if(GLOBAL_DART_FLAT MATCHES "const[ \t]+String[ \t]+${VAR_NAME}[ \t]*=[ \t]*branch[ \t]*==[ \t]*['\"]production['\"][ \t]*\\?[ \t]*['\"]([^'\"]+)['\"]")
      set(${OUT_VAR} "${CMAKE_MATCH_1}" PARENT_SCOPE)
      return()
    endif()
  else()
    if(GLOBAL_DART_FLAT MATCHES "const[ \t]+String[ \t]+${VAR_NAME}[ \t]*=[ \t]*[^;]*:[ \t]*['\"]([^'\"]+)['\"]")
      set(${OUT_VAR} "${CMAKE_MATCH_1}" PARENT_SCOPE)
      return()
    endif()
  endif()
  if(GLOBAL_DART_FLAT MATCHES "const[ \t]+String[ \t]+${VAR_NAME}[ \t]*=[ \t]*['\"]([^'\"]+)['\"]")
    set(${OUT_VAR} "${CMAKE_MATCH_1}" PARENT_SCOPE)
  endif()
endfunction()
