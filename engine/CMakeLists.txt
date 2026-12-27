# Built by linux/build_portable.sh or engine/build.sh.
cmake_minimum_required(VERSION 3.16)
project(aeolus_engine CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()

set(ZEPHYR_FFI_LIB "" CACHE FILEPATH "libzephyr_wallet_ffi.a, see linux/deps.env")
option(AEOLUS_TEST_STAGENET "for tests against a private stagenet only, never for a release" OFF)
if(NOT EXISTS "${ZEPHYR_FFI_LIB}")
  message(FATAL_ERROR "ZEPHYR_FFI_LIB not found: ${ZEPHYR_FFI_LIB}")
endif()
find_package(Threads REQUIRED)

add_executable(aeolus-engine aeolus_engine_main.cpp engine_sandbox.cpp)
target_include_directories(aeolus-engine PRIVATE third_party third_party/rapidjson/include)
if(AEOLUS_TEST_STAGENET)
  target_compile_definitions(aeolus-engine PRIVATE AEOLUS_TEST_STAGENET)
endif()
target_link_libraries(aeolus-engine PRIVATE "${ZEPHYR_FFI_LIB}" Threads::Threads ${CMAKE_DL_LIBS} m)

# engine/check_hardening.sh verifies the result.
include(CheckPIESupported)
check_pie_supported()
set_target_properties(aeolus-engine PROPERTIES POSITION_INDEPENDENT_CODE ON)
include(CheckCXXCompilerFlag)
set(AEOLUS_HARDEN_CFLAGS -Wall -Wextra -fstack-protector-strong -Wformat -Werror=format-security)
foreach(flag -fstack-clash-protection -fcf-protection)
  string(MAKE_C_IDENTIFIER "HAVE${flag}" var)
  check_cxx_compiler_flag(${flag} ${var})
  if(${var})
    list(APPEND AEOLUS_HARDEN_CFLAGS ${flag})
  endif()
endforeach()
# FORTIFY needs optimisation; undefine first so a distribution default (2) doesn't clash with ours.
target_compile_options(aeolus-engine PRIVATE ${AEOLUS_HARDEN_CFLAGS}
  $<$<NOT:$<CONFIG:Debug>>:-U_FORTIFY_SOURCE -D_FORTIFY_SOURCE=2>)
target_compile_definitions(aeolus-engine PRIVATE _GLIBCXX_ASSERTIONS)
target_link_options(aeolus-engine PRIVATE -pie -Wl,--gc-sections -Wl,-z,relro,-z,now -Wl,-z,noexecstack -Wl,--build-id=sha1)
install(TARGETS aeolus-engine RUNTIME DESTINATION bin)
