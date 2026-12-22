# Same as x86-windows-sdk, but cross-compiled on macOS.
include("${CMAKE_CURRENT_LIST_DIR}/x86-windows-sdk.cmake")

set(VCPKG_CHAINLOAD_TOOLCHAIN_FILE "${CMAKE_CURRENT_LIST_DIR}/../toolchains/macos-clang-cl.cmake")
set(VCPKG_LOAD_VCVARS_ENV OFF)
set(VCPKG_ENV_PASSTHROUGH_UNTRACKED XWIN_DIR)

# Without this, ports with an old cmake_minimum_required ignore CMAKE_MSVC_RUNTIME_LIBRARY and use
# the dynamic runtime.
set(VCPKG_CMAKE_CONFIGURE_OPTIONS -DCMAKE_POLICY_DEFAULT_CMP0091=NEW)
