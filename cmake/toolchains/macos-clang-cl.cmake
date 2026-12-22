# Cross-compiles for 32-bit Windows on macOS with clang-cl, lld-link and the MSVC headers and
# libraries downloaded by xwin. See "Building on macOS" in README.md.

find_program(HOMEBREW_EXECUTABLE brew PATHS /opt/homebrew/bin /usr/local/bin)

if(HOMEBREW_EXECUTABLE)
	get_filename_component(HOMEBREW_PREFIX "${HOMEBREW_EXECUTABLE}" DIRECTORY)
	get_filename_component(HOMEBREW_PREFIX "${HOMEBREW_PREFIX}" DIRECTORY)
endif()

set(LLVM_HINTS "${HOMEBREW_PREFIX}/opt/llvm/bin" "${HOMEBREW_PREFIX}/opt/lld/bin")

foreach(TOOL clang-cl lld-link llvm-lib llvm-rc llvm-mt)
	string(MAKE_C_IDENTIFIER "${TOOL}_EXECUTABLE" TOOL_VAR)
	find_program(${TOOL_VAR} ${TOOL} HINTS ${LLVM_HINTS})

	if(NOT ${TOOL_VAR})
		message(FATAL_ERROR "${TOOL} was not found. Install it with: brew install llvm lld")
	endif()
endforeach()

# XWIN_DIR is set in CMakePresets.json. vcpkg ports and try_compile projects don't get cache
# variables, so it's passed on to them through the environment.
if(XWIN_DIR)
	set(ENV{XWIN_DIR} "${XWIN_DIR}")
elseif(DEFINED ENV{XWIN_DIR})
	set(XWIN_DIR "$ENV{XWIN_DIR}")
else()
	set(XWIN_DIR "$ENV{HOME}/.xwin")
endif()

if(NOT EXISTS "${XWIN_DIR}/crt/lib/x86")
	message(FATAL_ERROR
		"The x86 Windows SDK was not found in ${XWIN_DIR}. Install it as described in README.md, "
		"or set XWIN_DIR in CMakePresets.json to its location."
	)
endif()

set(CMAKE_SYSTEM_NAME Windows)
set(CMAKE_SYSTEM_VERSION 10.0)
set(CMAKE_SYSTEM_PROCESSOR x86)

set(CMAKE_C_COMPILER "${clang_cl_EXECUTABLE}")
set(CMAKE_CXX_COMPILER "${clang_cl_EXECUTABLE}")
set(CMAKE_C_COMPILER_TARGET i686-pc-windows-msvc)
set(CMAKE_CXX_COMPILER_TARGET i686-pc-windows-msvc)
set(CMAKE_LINKER "${lld_link_EXECUTABLE}")
set(CMAKE_AR "${llvm_lib_EXECUTABLE}")
set(CMAKE_RC_COMPILER "${llvm_rc_EXECUTABLE}")
set(CMAKE_MT "${llvm_mt_EXECUTABLE}")

set(XWIN_INCLUDE_FLAGS "")
set(XWIN_RC_FLAGS "")

foreach(DIR crt/include sdk/include/ucrt sdk/include/um sdk/include/shared sdk/include/winrt)
	string(APPEND XWIN_INCLUDE_FLAGS " /imsvc \"${XWIN_DIR}/${DIR}\"")
	string(APPEND XWIN_RC_FLAGS " /I \"${XWIN_DIR}/${DIR}\"")
endforeach()

set(XWIN_LINKER_FLAGS "")

foreach(DIR crt/lib/x86 sdk/lib/ucrt/x86 sdk/lib/um/x86)
	string(APPEND XWIN_LINKER_FLAGS " /libpath:\"${XWIN_DIR}/${DIR}\"")
endforeach()

# Unlike MSVC, clang-cl only allows SSE4.1 intrinsics (used in ZMath.h) if they are enabled.
#
# clang miscompiles x86 __vectorcall functions with a non-trivial parameter passed by value, such as
# DirectX::SpriteBatch::Begin. The code after the call is removed, which crashes the game when a
# level is loaded. _XM_VECTORCALL_=0 makes DirectXMath and DirectXTK use __fastcall instead.
set(XWIN_COMPILE_FLAGS "${XWIN_INCLUDE_FLAGS} /DWIN32 /D_WINDOWS /D_XM_VECTORCALL_=0 -msse4.1")

# VCPKG_* flags are only set when this file is used to build the vcpkg dependencies.
set(CMAKE_C_FLAGS_INIT "${XWIN_COMPILE_FLAGS} ${VCPKG_C_FLAGS}")
set(CMAKE_CXX_FLAGS_INIT "${XWIN_COMPILE_FLAGS} /EHsc /GR ${VCPKG_CXX_FLAGS}")
set(CMAKE_RC_FLAGS_INIT "${XWIN_RC_FLAGS}")

foreach(TYPE EXE SHARED MODULE)
	set(CMAKE_${TYPE}_LINKER_FLAGS_INIT "${XWIN_LINKER_FLAGS} ${VCPKG_LINKER_FLAGS}")
endforeach()

if(VCPKG_CRT_LINKAGE STREQUAL "static")
	set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>" CACHE STRING "")
endif()

set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
