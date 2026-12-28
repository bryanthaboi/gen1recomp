cmake_minimum_required(VERSION 3.22)
project(black_android LANGUAGES C CXX)
string(REGEX REPLACE "^android-" "" WORKER_API "${ANDROID_PLATFORM}")
if(NOT ANDROID OR NOT ANDROID_ABI STREQUAL "arm64-v8a" OR WORKER_API LESS 28)
    message(FATAL_ERROR "The Android worker requires ARM64 fibers and API 28 posix_spawn")
endif()

get_filename_component(ROOT "${CMAKE_CURRENT_LIST_DIR}/../../.." ABSOLUTE)
set(BLACK_CACHE "${ROOT}/.build/black-full")
set(EIDOS "${ROOT}/.build/eidos")
set(MODULE "${BLACK_CACHE}/build/host")
set(WABT "${BLACK_CACHE}/toolchain/wabt-1.0.37/wasm2c")
set(WIRE "${ROOT}/src/core/game5/native")
find_package(SDL3 CONFIG REQUIRED COMPONENTS SDL3-static)
file(GLOB GAME CONFIGURE_DEPENDS "${MODULE}/game_*.c")
if(NOT GAME OR NOT EXISTS "${MODULE}/game.h")
    message(FATAL_ERROR "Generate the Black module with scripts/build_black.py first")
endif()

# The LÖVE activity owns the window and file picker. The child is an ordinary
# Android executable with the same socket and arguments as the desktop worker.
# Keep Eidos' Android ARM64 fiber stack allocator, but no second SDL Activity or
# Java VM exists in this process. Leave the shared generated sources untouched.
set(ENTRY "${EIDOS}/host/main.c")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${ENTRY}")
file(READ "${ENTRY}" SOURCE)
if(NOT SOURCE MATCHES "#define HOST_MOBILE 1" OR NOT SOURCE MATCHES "SDL_GetAndroidJNIEnv")
    message(FATAL_ERROR "Check Eidos' Android entry point")
endif()
string(REPLACE "#define HOST_MOBILE 1" "#define SDL_MAIN_HANDLED 1" SOURCE "${SOURCE}")
string(REPLACE "SDL_GetAndroidJNIEnv();" "SDL_SetMainReady();" SOURCE "${SOURCE}")
file(CONFIGURE OUTPUT worker_main.c CONTENT "${SOURCE}" @ONLY)
add_library(game_objects OBJECT
    "${CMAKE_CURRENT_BINARY_DIR}/worker_main.c"
    "${EIDOS}/host/fiber.c" "${EIDOS}/host/par.c" "${EIDOS}/host/net.c"
    "${EIDOS}/host/wasi.c" "${EIDOS}/host/sdl.c" "${EIDOS}/host/sdl_gpu.c" "${EIDOS}/host/speech.c"
    "${EIDOS}/install/picker.c" "${EIDOS}/install/location.c"
    "${EIDOS}/sdk/plat_save.c" "${EIDOS}/sdk/plat_dir.c" "${EIDOS}/sdk/crash_log.c" "${EIDOS}/sdk/discord_ipc.c"
    "${WABT}/wasm-rt-impl.c" "${WABT}/wasm-rt-mem-impl.c" "${WABT}/wasm-rt-exceptions-impl.c"
    "${MODULE}/gl_imports.c" ${GAME})
target_compile_options(game_objects PRIVATE -fsigned-char -O1 -g0)
target_compile_definitions(game_objects PRIVATE WASM_RT_NONCONFORMING_UNCHECKED_STACK_EXHAUSTION=1
    WASM_RT_SKIP_SIGNAL_RECOVERY=1 WASM_RT_TRAP_HANDLER=host_trap EIDOS_DISCORD_APP_ID="")
target_include_directories(game_objects PRIVATE "${MODULE}" "${EIDOS}/host" "${EIDOS}/sdk" "${EIDOS}/install" "${WABT}")
target_link_libraries(game_objects PRIVATE SDL3::SDL3-static)
add_executable(worker $<TARGET_OBJECTS:game_objects>)
target_link_libraries(worker PRIVATE SDL3::SDL3-static m dl)
# Android installs lib*.so under the immutable, executable native library dir.
# This PIE is launched via posix_spawn. Only libblack.so is loaded via LuaJIT.
set_target_properties(worker PROPERTIES OUTPUT_NAME "libblackcore.so")
# Use the very same ARM64 objects under OrbStack, linking the NDK's static
# Bionic libraries because Linux guests have no /system/bin/linker64.
add_executable(guest_worker EXCLUDE_FROM_ALL $<TARGET_OBJECTS:game_objects>)
target_link_libraries(guest_worker PRIVATE SDL3::SDL3-static m dl)
target_link_options(guest_worker PRIVATE -static -s -Wl,--gc-sections)
set_target_properties(guest_worker PROPERTIES OUTPUT_NAME "black-core")
add_library(black SHARED ../client.c)
target_include_directories(black PRIVATE "${WIRE}")
target_compile_options(black PRIVATE -Wall -Wextra -Werror)
foreach(target worker black)
    target_link_options(${target} PRIVATE -Wl,-z,max-page-size=16384 -Wl,--gc-sections)
endforeach()
