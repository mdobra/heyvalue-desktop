# HeyCloud release link flags (decision 3, docs/size-comparison-35.0.3.md), loaded by scripts\package.ps1 with
# "cmake -C <this file>" (Craft splits its args on spaces, so multi-word flag values can't be passed as -D).
#
# CMake's RelWithDebInfo default for MSVC is "/debug /INCREMENTAL": incremental linking pads the code and turns off
# /OPT:REF and /OPT:ICF, which made our binaries ~2x the size of the official client's. /debug stays, so PDBs are
# still produced (Craft moves them to archive-dbg; package.ps1 archives them per release, they are not in the MSI).
set(HEYCLOUD_RELEASE_LINK_FLAGS "/debug /INCREMENTAL:NO /OPT:REF /OPT:ICF")
set(CMAKE_EXE_LINKER_FLAGS_RELWITHDEBINFO    "${HEYCLOUD_RELEASE_LINK_FLAGS}" CACHE STRING "" FORCE)
set(CMAKE_SHARED_LINKER_FLAGS_RELWITHDEBINFO "${HEYCLOUD_RELEASE_LINK_FLAGS}" CACHE STRING "" FORCE)
set(CMAKE_MODULE_LINKER_FLAGS_RELWITHDEBINFO "${HEYCLOUD_RELEASE_LINK_FLAGS}" CACHE STRING "" FORCE)
