# Runs before every Flutter assemble (see CMakeLists.txt in this folder).
#
# Flutter deletes the previous configuration's outputs after each build,
# comparing paths as text. Builds started as "c:\..." (VS Code, PowerShell)
# and "C:\..." (other shells), or debug vs release, then delete the C++
# wrapper right after it was copied, and the next build fails with missing
# cpp_client_wrapper/*.cc files. Dropping the last-build marker skips that
# cleanup, and dropping the unpack stamps makes Flutter copy the wrapper
# (and the engine of the current mode) every time.
file(GLOB _stamps "${PROJECT_ROOT}/.dart_tool/flutter_build/*/unpack_windows.stamp")
if(_stamps)
  file(REMOVE ${_stamps})
endif()
file(REMOVE "${PROJECT_ROOT}/build/.last_build_id")
