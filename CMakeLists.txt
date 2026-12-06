cmake_minimum_required(VERSION 3.24)
project(windowhost VERSION 0.1.0 LANGUAGES C)

include(CTest)
set(CMAKE_C_STANDARD 17)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_C_EXTENSIONS OFF)

if(BUILD_TESTING)
    add_executable(window_host_tests src/window_host.c tests/lifecycle.c)
    target_include_directories(window_host_tests PRIVATE include src)
    add_test(NAME window_host_lifecycle COMMAND window_host_tests)
endif()

if(NOT CMAKE_SYSTEM_NAME STREQUAL "Darwin")
    if(NOT BUILD_TESTING)
        message(FATAL_ERROR "The windowhost native backend requires macOS.")
    endif()
    message(STATUS "Only the portable lifecycle test is available on this platform.")
    return()
endif()

enable_language(OBJC)
set(CMAKE_OBJC_STANDARD 17)
set(CMAKE_OBJC_STANDARD_REQUIRED ON)
set(CMAKE_OBJC_EXTENSIONS OFF)
include(GNUInstallDirs)
include(CMakePackageConfigHelpers)

add_library(windowhost STATIC src/window_host.c src/macos/macos.m)
add_library(windowhost::windowhost ALIAS windowhost)
target_include_directories(windowhost
    PUBLIC
        "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>"
        "$<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>"
    PRIVATE src)
target_compile_options(windowhost PRIVATE $<$<COMPILE_LANGUAGE:OBJC>:-fobjc-arc>)
target_link_libraries(windowhost PRIVATE "$<LINK_LIBRARY:FRAMEWORK,AppKit,Foundation>" objc)

add_executable(window_host_demo MACOSX_BUNDLE examples/two-windows/main.m)
target_link_libraries(window_host_demo PRIVATE windowhost::windowhost)
target_compile_options(window_host_demo PRIVATE -fobjc-arc)
set_target_properties(window_host_demo PROPERTIES
    OUTPUT_NAME "Window Host Demo"
    MACOSX_BUNDLE_GUI_IDENTIFIER "org.libwindowhost.demo")

set(windowhost_package_dir "${CMAKE_INSTALL_LIBDIR}/cmake/windowhost")
configure_package_config_file(cmake/windowhostConfig.cmake.in
    "${CMAKE_CURRENT_BINARY_DIR}/windowhostConfig.cmake"
    INSTALL_DESTINATION "${windowhost_package_dir}")
write_basic_package_version_file("${CMAKE_CURRENT_BINARY_DIR}/windowhostConfigVersion.cmake"
    COMPATIBILITY SameMinorVersion)
install(TARGETS windowhost EXPORT windowhostTargets
    ARCHIVE DESTINATION "${CMAKE_INSTALL_LIBDIR}")
install(FILES include/windowhost/windowhost.h include/windowhost/macos.h
    DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}/windowhost")
install(EXPORT windowhostTargets NAMESPACE windowhost::
    DESTINATION "${windowhost_package_dir}")
install(FILES
    "${CMAKE_CURRENT_BINARY_DIR}/windowhostConfig.cmake"
    "${CMAKE_CURRENT_BINARY_DIR}/windowhostConfigVersion.cmake"
    DESTINATION "${windowhost_package_dir}")

if(BUILD_TESTING)
    add_executable(window_host_macos_smoke tests/macos_smoke.m)
    target_link_libraries(window_host_macos_smoke PRIVATE windowhost::windowhost)
    target_compile_options(window_host_macos_smoke PRIVATE -fobjc-arc)
    add_test(NAME window_host_macos_smoke COMMAND window_host_macos_smoke)

    add_test(NAME window_host_installed_package
        COMMAND "${CMAKE_COMMAND}"
            "-Dbuild_dir=${CMAKE_CURRENT_BINARY_DIR}"
            "-Dtest_dir=${CMAKE_CURRENT_BINARY_DIR}/Testing/windowhost-installed/$<CONFIG>"
            "-Dpackage_dir=${windowhost_package_dir}"
            "-Dconfig=$<CONFIG>"
            "-Dctest_command=${CMAKE_CTEST_COMMAND}"
            "-DCMAKE_OSX_ARCHITECTURES=${CMAKE_OSX_ARCHITECTURES}"
            "-DCMAKE_OSX_DEPLOYMENT_TARGET=${CMAKE_OSX_DEPLOYMENT_TARGET}"
            "-DCMAKE_OSX_SYSROOT=${CMAKE_OSX_SYSROOT}"
            -P "${CMAKE_CURRENT_SOURCE_DIR}/tests/installed-package.cmake")
endif()
