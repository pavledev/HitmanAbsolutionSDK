# DirectXTK compiles its shaders with fxc.exe, which only runs on Windows. This port is the same
# version as the one in External/vcpkg, but it uses precompiled shaders instead.
#
# shaders.tar.xz contains the shaders listed in Src/Shaders/CompileShaders.cmd of this DirectXTK tag,
# compiled with d3dcompiler_47.dll and the same options. Regenerate it when changing the tag.
set(DIRECTXTK_TAG may2026)

vcpkg_from_github(
    OUT_SOURCE_PATH SOURCE_PATH
    REPO Microsoft/DirectXTK
    REF ${DIRECTXTK_TAG}
    SHA512 9306774b06f52b4c37938fe4b3a10df8c7a85652188a25dc25e60ae9ff6fbf9d2cf920b114de3fc3945c564054cbb166cc45fca073021129e75ce282a51636e7
    HEAD_REF main
)

set(SHADERS_PATH "${CURRENT_BUILDTREES_DIR}/shaders")
file(REMOVE_RECURSE "${SHADERS_PATH}")
file(ARCHIVE_EXTRACT INPUT "${CMAKE_CURRENT_LIST_DIR}/shaders.tar.xz" DESTINATION "${SHADERS_PATH}")

vcpkg_cmake_configure(
    SOURCE_PATH "${SOURCE_PATH}"
    OPTIONS
        -DUSE_PREBUILT_SHADERS=ON
        "-DCOMPILED_SHADERS=${SHADERS_PATH}"
        -DBUILD_TOOLS=OFF
        -DBUILD_GAMEINPUT=OFF
        -DBUILD_WGI=OFF
        -DBUILD_XAUDIO_WIN10=OFF
        -DBUILD_XAUDIO_WIN8=OFF
        -DBUILD_XAUDIO_REDIST=OFF
)

vcpkg_cmake_install()
vcpkg_fixup_pkgconfig()
vcpkg_cmake_config_fixup(CONFIG_PATH share/directxtk)

file(REMOVE_RECURSE "${CURRENT_PACKAGES_DIR}/debug/include")

file(INSTALL "${CMAKE_CURRENT_LIST_DIR}/usage" DESTINATION "${CURRENT_PACKAGES_DIR}/share/${PORT}")
vcpkg_install_copyright(FILE_LIST "${SOURCE_PATH}/LICENSE")
