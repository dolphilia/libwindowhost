cmake_minimum_required(VERSION 3.24)
project(windowhost_appkit_consumer LANGUAGES OBJC)

find_package(windowhost CONFIG REQUIRED)

add_executable(appkit_consumer main.m)
set_target_properties(appkit_consumer PROPERTIES
    OBJC_STANDARD 17
    OBJC_STANDARD_REQUIRED ON
    OBJC_EXTENSIONS OFF)
target_compile_options(appkit_consumer PRIVATE -fobjc-arc)
target_link_libraries(appkit_consumer PRIVATE windowhost::windowhost)

enable_testing()
add_test(NAME installed_appkit_consumer COMMAND appkit_consumer)
