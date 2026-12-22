cmake_minimum_required(VERSION 3.18.1)
project(opennox_android C CXX)

set(CMAKE_C_STANDARD 11)
set(CMAKE_CXX_STANDARD 17)

# I-compile ang SDL2 bilang shared library (libSDL2.so)
set(SDL_SHARED ON CACHE BOOL "" FORCE)
set(SDL_STATIC OFF CACHE BOOL "" FORCE)
set(SDL_TEST OFF CACHE BOOL "" FORCE)
add_subdirectory(SDL2)

# I-setup ang OpenNox native wrapper library (libopennox.so)
file(GLOB_RECURSE OPENNOX_C_SOURCES
    "${CMAKE_CURRENT_SOURCE_DIR}/opennox/src/*.c"
)
file(GLOB_RECURSE OPENNOX_CPP_SOURCES
    "${CMAKE_CURRENT_SOURCE_DIR}/opennox/src/*.cpp"
)

add_library(opennox SHARED
    ${OPENNOX_C_SOURCES}
    ${OPENNOX_CPP_SOURCES}
)

target_include_directories(opennox PRIVATE
    "${CMAKE_CURRENT_SOURCE_DIR}/native-deps/include"
    "${CMAKE_CURRENT_SOURCE_DIR}/opennox/src"
    "${CMAKE_CURRENT_SOURCE_DIR}/SDL2/include"
)

target_link_libraries(opennox
    SDL2
    android
    log
    GLESv2
    OpenSLES
)
